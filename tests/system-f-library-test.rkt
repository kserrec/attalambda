#lang racket/base
(require rackunit "../lang/static-data.rkt" "../runner/static/frontend.rkt" "../runner/source-file.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/inference.rkt" "../runner/static/proof.rkt" "../runner/static/system-f-types.rkt")

(define (analyze text)
  (analyze-f-view (prepare-source (validated-source 'library.attl text 2 0 17) #:analysis? #t)))
(define (check text verdict)
  (check-eq? (check-summary-verdict (summarize-analysis (analyze text))) verdict text))
(define comparison
  "(def identity = (type-lambda (a) (lambda ((: x a)) x)))
   (def use-both (: f (forall (a) (-> a a))) =
     (if ((type-apply f Bool) TRUE) ((type-apply f Rat) 1) 0))")

(test-case "two uses of one polymorphic argument"
  (define result (analyze (string-append comparison "(print (use-both identity))")))
  (define summary (summarize-analysis result))
  (check-eq? (check-summary-verdict summary) 'full)
  (check-equal? (check-summary-definitions-checked summary) 2)
  (check-equal? (check-summary-expressions-checked summary) 19)
  (check-equal? (f-types->strings (map definition-result-signature (analysis-definitions result)))
                '("(forall (a) (-> a a))" "(-> (forall (a) (-> a a)) Rat)"))
  (check (string-append comparison "(def inc (: n Rat) = (add n 1)) (print (use-both inc))") 'fail)
  (check (string-append comparison "(use-both (type-lambda (z) (lambda ((: x z)) x)))") 'full)
  (check (string-append comparison "((type-apply (if TRUE identity identity) Rat) 1)") 'full))

(test-case "local library instantiation, curried applications and syntactic sugar"
  (for ([text '("((if TRUE) 1 0)" "(def choose = ((type-apply if Rat) TRUE)) (choose 1 0)"
                "(type-apply NIL Rat)" "(cons 1 (type-apply NIL Rat))" "(list 1 2)"
                "(map is-zero (list 1 2))" "(map (type-apply (type-lambda (a) (lambda ((: x a)) x)) Rat) (list 1))"
                "(def m = ((type-apply (type-apply make-map Rat) String) eq)) (map-set m 1 \"a\")"
                "(cond (TRUE \"one\") (else \"two\"))" "(if TRUE add sub 1 2)"
                "(type-lambda (a) (lambda ((: x a)) (if TRUE x x)))"
                "(rec (: f (-> Rat Rat)) (: n Rat) = (if (is-zero n) 1 (f (sub n 1))))")])
    (check text 'full))
  (for ([text '("NIL" "(list)" "(cons 1 NIL)" "(if TRUE)" "(def choose = (if TRUE)) (choose 1 2)"
                "(type-lambda (a) (lambda ((: x a)) (print x)))" "(type-apply NIL (-> Rat Rat))"
                "(type-apply NIL Error)" "(lambda ((: x (Map Bool (List Error)))) x)"
                "(type-lambda (a) (lambda ((: x (Option a))) x))"
                "(map (lambda ((: n Rat)) (lambda ((: x Bool)) x)) (list 1))"
                "(head (list 1))" "((head (list 1)) 1)"
                "(rec (: f (-> Rat Rat)) (: n Rat) = (head (list 1)))"
                "(map head (list (list 1)))"
                "(def unproved = (type-apply head Rat)) (unproved (list 1))"
                "(map (lambda ((: x Rat)) (head (list x))) (list 1))")])
    (check text 'partial))
  (for ([text '("(type-lambda (a) (lambda ((: x a)) (add x 1)))"
                "(list 1 TRUE)" "(if TRUE 1 TRUE)" "(type-apply TRUE Rat)"
                "((type-apply if Rat) FALSE TRUE TRUE)" "(map 1 (list TRUE))"
                "(map is-zero (list TRUE))" "(map (head (list 1)) TRUE)"
                "(map head (list 1))"
                "(rec (: f (-> Rat Rat)) (: n Bool) = (head (list 1)))"
                "(1 (head (list 1)))" "(if (head (list 1)) TRUE 1)"
                "(def send = (write-file (head (list \"s\")))) (send TRUE)"
                "(def first = (type-apply head Rat)) (first (list TRUE))"
                "(def first = (type-apply head Rat)) (map first (list 1))"
                "(def bad = (type-lambda (a) (lambda ((: x a)) (head (list 1)))))
                 ((type-apply bad Rat) TRUE)"
                "(def pending = (add (head (list 1)))) (pending \"bad\")"
                "(type-apply (type-apply NIL Rat) Bool)")])
    (check text 'fail)))

(test-case "a failure, independent gap, and dependency all survive accounting"
  (define summary (summarize-analysis (analyze "(def bad = (add TRUE (head (list 1)))) (def next = bad) next")))
  (check-eq? (check-summary-verdict summary) 'fail)
  (check-equal? (map problem-code (check-summary-problems summary))
                '(TYPE_CONFLICT UNREPRESENTED_ERROR_ALTERNATIVE))
  (check-equal? (hash-ref (check-summary-paths summary) 1) '(1 0)))

(test-case "erased, omitted, and cross-system evidence cannot be certified"
  (define result (analyze "(def id = (type-lambda (a) (lambda ((: x a)) x)))"))
  (define view (analysis-view result))
  (check-exn exn:fail? (lambda () (analyze-f-view (erase-source-view view))))
  (check-exn exn:fail? (lambda () (summarize-analysis (struct-copy analysis result [nodes (hasheqv)]))))
  (check-exn exn:fail? (lambda () (summarize-analysis
                                   (analysis view (analysis-definitions result) '() (analysis-nodes result))))))
