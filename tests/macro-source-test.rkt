#lang racket/base

;; Exercise the real reader, isolated module expansion and dependency graph.
;; The analysis request never instantiates the program.
(require rackunit racket/list
         "../runner/source-file.rkt" "../runner/static/frontend.rkt"
         "../lang/static-data.rkt" "../lang/macro-data.rkt")

(define (snapshot text) (validated-source 'macro.attl text 2 0 18))
(define (prepare text) (prepare-source (snapshot text) #:analysis? #t))
(define (preview text)
  (define result (prepare text))
  (check-true (macro-view? result) (format "~s" result))
  result)
(define (invalid text [reason #f] [line #f])
  (define result (prepare text))
  (check-true (source-problem? result) text)
  (check-eq? (source-problem-kind result) 'invalid)
  (when reason (check-regexp-match reason (source-problem-reason result)))
  (when line (check-equal? (source-problem-line result) line)))
(define (edges result)
  (map source-binding-dependencies (source-view-bindings (macro-view-source result))))
(define (uses result) (map macro-use-name (macro-view-uses result)))

;; Keep binding IDs, edges, syntax kinds and annotations. The expanded
;; and handwritten expressions deliberately have different source spans.
(define (shape view)
  (define (node value)
    (list (source-node-kind value) (source-node-data value)
          (and (parameter-node? value) (parameter-node-annotation value)
               (written-type-name (parameter-node-annotation value)))
          (map node (source-node-children value))))
  (list (for/list ([binding (in-list (source-view-bindings view))])
          (list (source-binding-id binding) (source-binding-dependencies binding)
                (source-binding-recursive? binding) (node (source-binding-value binding))))
        (map node (source-view-expressions view))))
(define (same-resolution source hand)
  (define result (prepare source))
  (check-equal? (shape (if (macro-view? result) (macro-view-source result) result))
                (shape (prepare-source (snapshot hand) #:analysis? #t))))

(define worked
  #<<PROGRAM
(def zero? (: n Rat) = (eq n 0))
(define-syntax if-zero
  (syntax-rules ()
    ((_ test yes no)
     (let ((tmp test))
       (if (zero? tmp) yes no)))))
(def client =
  (let ((tmp 7)
        (zero? (lambda ((: n Rat)) FALSE)))
    (if-zero 0 tmp 9)))
(print client)
PROGRAM
  )

(test-case "the worked expansion matches a typed helper despite shadowing in both directions"
  (same-resolution
   worked
   #<<PROGRAM
(def library-zero? (: n Rat) = (eq n 0))
(def client =
  (let ((tmp 7)
        (zero? (lambda ((: n Rat)) FALSE)))
    (let ((fresh 0))
      (if (library-zero? fresh) tmp 9))))
(print client)
PROGRAM
   )
  (define result (preview worked))
  (check-equal? (edges result) '(() (0)))
  (define use (first (macro-view-uses result)))
  (define (point at) (list (source-location-line at) (source-location-column at)))
  (check-equal? (map point (list (macro-use-call use) (macro-use-definition use)
                                 (macro-use-rule use))) '((11 4) (3 15) (5 4)))
  (check-equal? (uses result) '(if-zero))
  (for ([analysis? '(#t #f)])
    (check-false (source-problem? (prepare-source (snapshot worked) #:analysis? analysis?)))))

(test-case "caller binders, sequential initializers and one-argument let retain their scopes"
  (same-resolution
   "(define-syntax bind (syntax-rules () ((_ (x v) b) (let ((x v)) b))))
    (print (let ((x 20)) (bind (x (add x 1)) (add x 2))))"
   "(print (let ((x 20)) (let ((x (add x 1))) (add x 2))))")
  (same-resolution
   "(define-syntax use (syntax-rules () ((_ x) (let t = x (add t x)))))
    (def f (: t Rat) = (let ((t (add t 1)) (y (use t))) y))"
   "(def f (: t Rat) = (let ((t (add t 1)) (y (let z = t (add z t)))) y))"))

(test-case "generated forward references produce real dependencies and a nested trace"
  (define result
    (preview
     "(def client = (let ((helper 0) (later 1)) (twice 3)))
      (define-syntax twice (syntax-rules () ((_ x) (later (later x)))))
      (define-syntax later (syntax-rules () ((_ v) (helper v))))
      (def helper (: n Rat) = (add n 1))"))
  (check-equal? (edges result) '((1) ()))
  (check-equal? (uses result) '(twice later later))
  (check-equal? (map macro-use-parent (macro-view-uses result)) '(#f 0 1)))

(test-case "existing values, ordinary import calls and locally shadowed macros remain calls"
  (for ([text '("(def v = (define-syntax 4)) (def define-syntax n = n)"
                "(def syntax-rules n = n) (print (syntax-rules 4))"
                "(let ((define-syntax add)) (define-syntax 1 2))"
                "(def _ = 1) (def ... = 2) (add _ ...)"
                "(def def n = n) (def 4)"
                "(def rec n = n) (rec 4)")])
    (same-resolution text text))
  (define result
    (preview "(define-syntax m (syntax-rules () ((_ x) (import x))))
              (def import n = n)
              (def a = (m 3))
              (def b = (let ((m add)) (m 1 2)))"))
  (check-equal? (uses result) '(m))
  (check-equal? (edges result) '(() (0) ())))

(test-case "type abstraction and quantification do not capture caller annotations"
  (define text
    "(define-syntax wrap (syntax-rules () ((_ t)
       (type-lambda (a) (lambda ((: k (forall (a) (-> t a))) (: x t)) x)))))
     (def choose = (type-lambda (a) (wrap a)))")
  (define root (source-binding-value (first (source-view-bindings (macro-view-source (preview text))))))
  (define (child node) (first (source-node-children node)))
  (define outer (written-type-name (source-node-data root)))
  (define inner (written-type-name (source-node-data (child root))))
  (define fn (child (child root)))
  (define quantified (written-type-arguments (parameter-node-annotation fn)))
  (define local (written-type-name (car quantified)))
  (check-equal? (map symbol->string (list outer inner local)) '("a" "a" "a"))
  (check-equal? (length (remove-duplicates (list outer inner local) eq?)) 3)
  (check-equal? (map written-type-name (written-type-arguments (cadr quantified)))
                (list outer local))
  (check-eq? (written-type-name (parameter-node-annotation (child fn))) outer))

(test-case "a caller's type Symbol and the constructor (Symbol) stay distinct"
  (define result
    (preview "(define-syntax m (syntax-rules () ((_ body) (lambda ((: x (Symbol))) body))))
              (type-lambda (Symbol) (m (lambda ((: y Symbol)) y)))"))
  (define root (car (source-view-expressions (macro-view-source result))))
  (define outer (car (source-node-children root)))
  (define inner (car (source-node-children outer)))
  (check-equal? (written-type-name (parameter-node-annotation outer)) '(Symbol))
  (check-eq? (written-type-name (source-node-data root))
             (written-type-name (parameter-node-annotation inner))))

(test-case "a generated test named else stays a test, only the written final marker closes cond"
  (define prefix "(define-syntax pred (syntax-rules () ((_) else))) (def else = TRUE) ")
  (check-equal? (edges (preview (string-append prefix "(def x = (cond ((pred) 7) (else 9)))")))
                '(() (0)))
  (invalid (string-append prefix "(cond ((pred) 7))"))
  (invalid (string-append prefix "(cond (else 7) (else 9))"))
  (same-resolution "(define-syntax m (syntax-rules () ((_ n) (cond ((eq n 0) 7) (else 9))))) (m 0)"
   "(cond ((eq 0 0) 7) (else 9))"))

(test-case "quotation suspends expansion, only active insertions and splices restore it"
  (define inc "(define-syntax m (syntax-rules () ((_ x) (add x 1)))) ")
  (define (run text) (preview (string-append inc text)))
  (define result
    (run "(def x = '(m x)) (def y = `((m y) ,(m 1) ,@(list (m 2)) `(,(m y))))"))
  (check-equal? (edges result) '(() ()))
  (check-equal? (uses result) '(m m))
  (check-equal? (uses (run "(let ((unquote add)) `((unquote (m 1))))")) '())
  (check-equal? (uses (run "(let ((quote add)) (quote (m 1) 2))")) '(m))
  (check-equal? (uses (run "(let ((m add)) `(,(m 1 2)))")) '())
  (check-equal? (edges (preview "(define-syntax q (syntax-rules () ((_ v) (quote v))))
                                (def x = (q x))")) '(()))
  (invalid (string-append inc "(def x = `(,(m x)))") #rx"recursive def")
  (invalid (string-append inc "(def x = `(,@(list (m x))))") #rx"recursive def"))

(test-case "only the surviving dependency graph can justify recursion"
  (define inc "(define-syntax m (syntax-rules () ((_ x) (add x 1)))) ")
  (invalid (string-append inc "(def x = (m x))") #rx"recursive def")
  (invalid (string-append inc "(def x = (m y)) (def y = x)") #rx"module-binding recursion")
  (invalid "(define-syntax back (syntax-rules () ((_) x)))
            (def x = (let ((x 0)) (back)))" #rx"recursive def")
  (invalid "(define-syntax back (syntax-rules () ((_) x)))
            (rec x n = (y n)) (rec y n = ((back) n))" #rx"module-binding recursion")
  (define result
    (preview "(define-syntax step (syntax-rules () ((_ f x) (f (sub x 1)))))
              (rec (: down (-> Rat Rat)) (: n Rat) = (if (is-zero n) n (step down n)))"))
  (check-equal? (edges result) '(()))
  (check-true (recursive-binding? (car (source-view-bindings (macro-view-source result)))))
  (check-equal? (edges (preview "(define-syntax drop (syntax-rules () ((_ _) 7)))
                                (def x = (drop (x x)))")) '(())))

(test-case "generated declarations and host forms cannot escape expression context"
  (for ([bad '("(def y = 1)" "(rec y n = n)" "(define-syntax y (syntax-rules () ((_) 1)))"
               "(#%module-begin (def y = 1))" "(type-lambda (a) (def y = 1))"
               "(type-apply (rec y n = n) Rat)" "(require racket/base)" "(eval 1)"
               "(syntax-property 1 2 3)" "(lambda () 1)" "(if TRUE 1 (def y = 1))")])
    (invalid (string-append "(define-syntax m (syntax-rules () ((_) " bad "))) (m)")))
  (check-equal? (uses (preview "(define-syntax m (syntax-rules () ((_) (quote (def y = 1))))) (m)"))
                '(m))
  (check-equal? (uses (preview "(define-syntax m (syntax-rules () ((_) (lambda () 1)))) 7")) '())
  (invalid "(define-syntax m (syntax-rules () ((_ x x) 1))) 7")
  (invalid "(define-syntax m (syntax-rules () ((_ _) 7))) (m #reader \"ignored\")"))

(test-case "only source declarations enter the graph, even with later def or rec shadowing"
  (for ([head '(def rec)])
    (define shadow (format "(def ~a x = x)" head))
    (for ([binder '(y private)])
      (invalid
       (format "(define-syntax emit (syntax-rules () ((_ y) (~a ~a = 1)))) (emit z) ~a"
               head binder shadow)))
    (same-resolution
     (format "~a (define-syntax call (syntax-rules () ((_) (~a 7)))) (call)" shadow head)
     (format "~a (~a 7)" shadow head))))

(test-case "same-unit conflicts blame the second declaration and precede dependent uses"
  (define macro "(define-syntax m (syntax-rules () ((_) 7)))")
  (for ([text (list (string-append "(def m = 1)\n" macro)
                    (string-append macro "\n(def m = 1)")
                    (string-append macro "\n" macro))])
    (invalid text #rx"duplicate definition" 3)))

(test-case "preparation consumes no program input or output, including on late failure"
  (define in (open-input-string "first\n"))
  (define out (open-output-string))
  (define program
    "(define-syntax action (syntax-rules () ((_ x) (print x)))) (action (read-line UNIT))")
  (parameterize ([current-input-port in] [current-output-port out])
    (check-equal? (uses (preview program)) '(action))
    (invalid (string-append program " (action)")))
  (check-equal? (get-output-string out) "")
  (check-equal? (read-line in) "first"))
