#lang racket/base

(require rackunit racket/list "../lang/macro-expansion.rkt" "../runner/source-reader.rkt")

(define (source value) (datum->syntax #f value))
(define (prepare . forms) (prepare-macros (map source forms)))
(define (run unit call)
  (expand-macros unit (source call) (lambda (stx scope descend) (syntax->datum stx))))
(define (rejects? reason thunk)
  (check-exn (lambda (e) (and (exn:fail:syntax? e) (regexp-match? reason (exn-message e)))) thunk))

(test-case "the complete declaration is validated before any rule wins"
  (for ([form '((define-syntax)
                (define-syntax 1 (syntax-rules () ((_) 1)))
                (define-syntax m bad)
                (define-syntax m (lambda (stx) stx))
                (define-syntax m (syntax-rules ()))
                (define-syntax m (syntax-rules (x x) ((_) 1)))
                (define-syntax m (syntax-rules (_) ((_) 1)))
                (define-syntax m (syntax-rules (...) ((_) 1)))
                (define-syntax m (syntax-rules (7) ((_) 1)))
                (define-syntax m (syntax-rules x ((_) 1))))])
    (check-exn exn:fail:syntax? (lambda () (prepare form))))
  (for ([name '(def rec define-syntax syntax-rules _ ... #%app #%top #%datum #%module-begin)])
    (rejects? #rx"invalid macro name"
              (lambda () (prepare (list 'define-syntax name '(syntax-rules () ((_) 1)))))))
  (define valid '(define-syntax m (syntax-rules () ((_ x) x))))
  (rejects? #rx"duplicate macro" (lambda () (prepare valid valid)))
  (for ([bad '((() 1) (x x) ((other x) x) ((_) 1 2) ((_ x (x)) x)
               ((_ ...) 1) ((_ x ... y ...) x) ((_ x ... y) y) ((_ x ... ...) x)
               ((_ x ...) x) ((_ ((x ...) ...)) (list x ...))
               ((_ x) (list x ...)) ((_ x ...) (x ... 1)) ((_ x ...) ...)
               ((_ x ...) (list 7 ...)) ((_ x ...) (list x ... ...))
               ((_ x ...) (list (list x ...) ...)) ((_ x) (quote ...))
               ((_ x) #t) ((_ (x . y)) 1) ((_ x) #(1 2)) ((_ x) #\λ))])
    (check-exn exn:fail:syntax?
               (lambda () (prepare (list 'define-syntax 'm
                                         (list 'syntax-rules '() '((_ x) 1) bad))))
               (format "~s" bad))))

(test-case "a failed prefix leaves no bindings, success commits to the first rule"
  (define u (prepare '(define-syntax m
                        (syntax-rules ()
                          ((m) empty)
                          ((_ x (1)) (first x))
                          ((_ _ (y)) (second y))
                          ((_ _ _) fallback)))))
  (check-equal? (run u '(m)) 'empty)
  (check-equal? (run u '(m 7 (1))) '(first 7))
  (check-equal? (run u '(m 7 (2))) '(second 2))
  (check-equal? (run u '(m 7 2)) 'fallback)
  (rejects? #rx"no matching" (lambda () (run u '(m 1))))
  (rejects? #rx"proper macro call" (lambda () (run u '(m . bad))))
  (rejects? #rx"proper macro call" (lambda () (run u 'm))))

(test-case "literals compare syntax, wildcards discard only supported pieces"
  (define u (prepare '(define-syntax m
                        (syntax-rules ()
                          ((_ 1/2 "a" #\a () x) (quote x))
                          ((_ _ ...) 0)))))
  (check-equal? (run u '(m 2/4 "a" #\a () (m ...))) '(quote (m ...)))
  (for ([call '((m 1 "a" #\a () x) (m 1/2 "b" #\a () x)
                (m 1/2 "a" #\b () x) (m 1/2 "a" #\a (1) x) (m (lambda () 1)))])
    (check-equal? (run u call) 0))
  (for ([piece '(#t #f 0.5 #\λ #(1 2) (y . z) #"text" (a . 0))])
    (rejects? #rx"unsupported macro syntax" (lambda () (run u (list 'm piece))))))

(test-case "independent columns align, including empty lengths, without retry"
  (define u (prepare '(define-syntax m
                        (syntax-rules ()
                          ((_ (x ...) (y ...)) (list (list x y) ...))
                          ((_ _ _) fallback)))))
  (check-equal? (run u '(m () ())) '(list))
  (check-equal? (run u '(m (1 2) (3 4))) '(list (list 1 3) (list 2 4)))
  (for ([call '((m () (1)) (m (1) ()) (m (1 2) (3)))])
    (rejects? #rx"unequal repetition" (lambda () (run u call)))))

(test-case "nested rows align locally and scalar captures survive extra dimensions"
  (define u
    (prepare '(define-syntax m
                (syntax-rules ()
                  ((_ p (a (x ...) (y ...)) ...)
                   (list (list (list p a x y x) ...) ...))))))
  (check-equal? (run u '(m p)) '(list))
  (check-equal? (run u '(m 0 (1 (2 3) (4 5)) (6 () ()) (7 (8) (9))))
                '(list (list (list 0 1 2 4 2) (list 0 1 3 5 3)) (list) (list (list 0 7 8 9 8))))
  (rejects? #rx"unequal repetition" (lambda () (run u '(m 0 (1 () ()) (2 (3) ()))))))

(test-case "independent ragged columns agree at each level, including empty rows"
  (define decl
    '(define-syntax zip
       (syntax-rules ()
         ((_ ((x ...) ...) ((y ...) ...)) (list (list (list x y) ...) ...)))))
  (define u (prepare decl))
  (define rows '(() (1) (2 3)))
  (define matrices
    (append (list '()) (map list rows)
            (for*/list ([a (in-list rows)] [b (in-list rows)]) (list a b))))
  (for* ([left (in-list matrices)] [right (in-list matrices)])
    (define call (list 'zip left right))
    (cond
      [(equal? (map length left) (map length right))
       (check-equal? (run u call)
                     (cons 'list
                           (for/list ([xs (in-list left)] [ys (in-list right)])
                             (cons 'list (map (lambda (x y) (list 'list x y)) xs ys)))))]
      [else (rejects? #rx"unequal repetition" (lambda () (run u call)))])))

(test-case "a repeated capture can be selected independently in many template lists"
  (define names (cons 'x (build-list 999 (lambda (i) (gensym 'unused)))))
  (define output (cons 'list (make-list 500 '(list x ...))))
  (define rule (list (list '_ names '...) output))
  (define u (prepare (list 'define-syntax 'm (list 'syntax-rules '() rule))))
  (check-equal? (run u (list 'm (make-list 1000 1) (make-list 1000 2)))
                (cons 'list (make-list 500 '(list 1 2)))))

(test-case "capture copies are distinct occurrences with the original source spans"
  (define forms
    (source-buffer-forms
     (parse-source-buffer 'example
       "(define-syntax twice (syntax-rules () ((_ x) (list x x))))\n(twice (add 1 2))")))
  (define u (prepare-macros (list (car forms))))
  (define result (expand-macros u (cadr forms) (lambda (stx scope descend) stx)))
  (define items (syntax->list result))
  (check-equal? (syntax-line (car items)) 1)
  (define original (cadr (syntax->list (cadr forms))))
  (define (locations orig left right)
    (check-not-eq? left right)
    (for ([field (list syntax-source syntax-line syntax-column syntax-position syntax-span)])
      (check-equal? (field left) (field orig))
      (check-equal? (field right) (field orig)))
    (when (syntax->list orig)
      (for-each locations (syntax->list orig) (syntax->list left) (syntax->list right))))
  (locations original (cadr items) (caddr items)))
