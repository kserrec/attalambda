#lang racket/base

(require rackunit racket/list "../lang/macro-expansion.rkt" "../runner/source-reader.rkt")

(define (source datum) (datum->syntax #f datum))
(define (unit . declarations) (prepare-macros (map source declarations)))
(define (walk stx env descend)
  (define items (syntax->list stx))
  (if items (map descend items) (syntax-e stx)))
(define (run u form) (expand-macros u (source form) walk))
(define (limit? message)
  (lambda (e) (and (exn:fail:syntax? e) (regexp-match? message (exn-message e)))))

(define identity '(define-syntax id (syntax-rules () ((_ x) x))))
(define (nested count)
  (for/fold ([form 7]) ([i (in-range count)]) (list 'id form)))

(test-case "64 active calls are allowed, including calls under an ordinary expression"
  (check-equal? (run (unit identity) (nested 64)) 7)
  (check-equal? (run (unit identity) (cons 'list (make-list 100 (nested 3))))
                (cons 'list (make-list 100 7)))
  (for ([form (list (nested 65) (list 'id (list 'list (nested 64))))])
    (check-exn (limit? #rx"depth limit .*64") (lambda () (run (unit identity) form)))))

(test-case "depth stops direct, mutual and growing recursion without banning recursive rules"
  (define u
    (unit '(define-syntax forever (syntax-rules () ((_) (forever))))
          '(define-syntax a (syntax-rules () ((_) (b))))
          '(define-syntax b (syntax-rules () ((_) (a))))
          '(define-syntax grow (syntax-rules () ((_ x ...) (grow 1 x ...))))
          '(define-syntax shrink (syntax-rules () ((_) 7) ((_ x xs ...) (shrink xs ...))))))
  (check-equal? (run u '(shrink 1 2 3 4)) 7)
  (for ([form '((forever) (a) (grow))])
    (check-exn (limit? #rx"depth limit .*64") (lambda () (run u form)))))

(test-case "nested mismatch retains the originating call, definition and rule spans"
  (define code
    (string-append "(define-syntax outer (syntax-rules ()\n"
                   "  ((_) (inner 1))))\n"
                   "(define-syntax inner (syntax-rules () ((_) 7)))\n"
                   "(outer)"))
  (define forms (source-buffer-forms (parse-source-buffer 'nested code)))
  (define u (prepare-macros (take forms 2)))
  (check-exn
   (lambda (e)
     (and ((limit? #rx"no matching") e)
          (equal? (map syntax-line (exn:fail:syntax-exprs e)) '(2 3 4 1 2))))
   (lambda () (expand-macros u (caddr forms) walk))))

(test-case "interrupts during a replacement propagate without a partial result"
  (define u (unit identity))
  (check-exn exn:break?
             (lambda ()
               (parameterize-break #t
                 (expand-macros u (source '(id (id 7)))
                                (lambda (stx scope descend)
                                  (break-thread (current-thread))
                                  (sync/timeout 1 never-evt))))))
  (check-equal? (run (unit identity) '(id 7)) 7))

(define flat '(define-syntax m (syntax-rules () ((_ x ...) (list x ...)))))
(define (emit u count)
  (expand-macros u (source (cons 'm (make-list count 7)))
                 (lambda (stx env descend) (length (syntax->list stx)))))

(test-case "the output budget counts syntax nodes across all replacements in one unit"
  (define exact (unit flat))
  (check-equal? (emit exact 65534) 65535)
  (check-exn (limit? #rx"output limit .*65536") (lambda () (emit exact 0)))
  (check-exn (limit? #rx"output limit .*65536") (lambda () (emit (unit flat) 65535)))
  (define q '(define-syntax q (syntax-rules () ((_ x) (quote (x x))))))
  (define u (unit q))
  ;; Each copy contains 32,767 nodes plus the template's three nodes.
  (check-exn (limit? #rx"output limit .*65536")
             (lambda () (run u (list 'q (make-list 32766 1))))))

(test-case "intermediate replacements consume output even if later discarded"
  (define u
    (unit '(define-syntax drop (syntax-rules () ((_ _) 7)))
          '(define-syntax m (syntax-rules () ((_ x) (drop x))))))
  ;; List, keyword, argument list and 65,533 atoms. The final 7 is over budget.
  (check-exn (limit? #rx"output limit .*65536")
             (lambda () (run u (list 'm (make-list 65533 0))))))

(test-case "breadth exhausts output before recursion depth"
  (define tree '(define-syntax tree
                  (syntax-rules () ((_) 7) ((_ x xs ...) (list (tree xs ...) (tree xs ...))))))
  (define (branch n) (run (unit tree) (cons 'tree (make-list n 0))))
  (check-equal? (length (filter number? (flatten (branch 12)))) 4096)
  (check-exn (limit? #rx"output limit .*65536") (lambda () (branch 13))))

(define large-call (cons 'm (make-list 2046 1)))
(test-case "even early mismatches cost the complete pattern and call"
  (define text (string-append "(define-syntax m (syntax-rules ()\n"
                              (apply string-append (make-list 512 "((_ 0) 7)\n")) "))"))
  (define declarations (source-buffer-forms (parse-source-buffer 'limits text)))
  ;; 2,566 + 510 * (2,048 + 3) = 1,048,576. Rule 511 is on line 512.
  (check-exn
   (lambda (e)
     (and ((limit? #rx"work limit .*1048576") e)
          (equal? (map syntax-line (exn:fail:syntax-exprs e)) '(#f 1 512))))
   (lambda () (run (prepare-macros declarations) large-call))))

(test-case "charge the winning template before emitting it"
  (define (many first)
    (unit (list 'define-syntax 'm
                (append (list 'syntax-rules '() (list '(_ 0) first))
                        (make-list 508 '((_ 0) 7))
                        (list '((_ 1 xs ...) (list 1)))))))
  ;; Each of the 509 misses has a three-node pattern. The winner adds
  ;; two pattern nodes to both declaration size and match cost.
  (define (try first) (run (many first) large-call))
  (check-equal? (try '(a)) '(list 1))
  (check-exn (limit? #rx"work limit .*1048576") (lambda () (try '(a b)))))
