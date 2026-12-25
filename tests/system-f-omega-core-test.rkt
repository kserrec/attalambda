#lang racket/base

(require rackunit racket/list "helpers/omega-analysis.rkt" "helpers/omega-source.rkt"
         "../lang/static-data.rkt" "../runner/static/analysis.rkt"
         "../runner/static/coverage.rkt" "../runner/static/inference.rkt"
         "../runner/static/proof.rkt" "../runner/static/report.rkt"
         "../runner/static/systems.rkt" "../runner/static/system-f-omega.rkt")

(define seven "(def seven = (type-lambda ((: F (-> * *))) 7)) ")
(define id "(def id = (type-lambda (a) (lambda ((: x a)) x))) ")

(test-case "a constructor and a complete type make opposite kind demands"
  (check-equal? (result-types (string-append seven "(type-apply seven List)
    (type-apply seven (Map Rat)) (type-apply seven (lambda (a) (List (Option a))))"))
                '("Rat" "Rat" "Rat"))
  (for ([type '("(List Rat)" "(List (-> Rat Rat))" "Bool" "(forall (a) a)")])
    (define use (format "~a(type-apply seven ~a)" seven type))
    (define result (summary use))
    (check-eq? (check-summary-verdict result) 'fail use)
    (define issue (first (check-summary-problems result)))
    (check-eq? (problem-code issue) 'TYPE_CONFLICT)
    (check-equal? (problem-detail issue) "Expected kind (-> * *), got *.")
    (check-equal? (source-location-span (problem-location issue)) (string-length type)))
  (check-equal? (result-types (string-append id "(type-apply id (List Rat))"))
                '("(-> (List Rat) (List Rat))"))
  (check-status (string-append id "(type-apply id List)") 'fail))

(test-case "improper kinds and free variables conflict even in discarded operands"
  (for ([bad '("List" "(-> Rat Map)" "(forall (a) Option)" "(Rat Bool)"
               "((lambda (a) Rat) List)" "((lambda (a) Rat) free)"
               "((lambda ((: F (-> * *))) Rat) Map)" "(Unknown Rat)"
               "(lambda (a) a)" "((lambda (a) (a Bool)) Rat)")])
    (check-status (format "(lambda ((: x ~a)) x)" bad) 'fail))
  (check-equal? (codes "(lambda ((: x (unknown missing))) x)")
                '(TYPE_CONFLICT TYPE_CONFLICT))
  (check-equal? (codes "(lambda ((: x (-> List Map))) x)")
                '(TYPE_CONFLICT TYPE_CONFLICT)))

(test-case "old System F rejects the first extension per operand with its own source span"
  (define text "(lambda ((: x (-> (F Rat) Map)) (: y (forall ((: a *)) (a a)))) x)")
  (define issues (check-summary-problems (summary text system-f)))
  (check-equal? (map problem-code issues) '(TYPE_CONFLICT TYPE_CONFLICT))
  (check-equal?
   (for/list ([p issues])
     (define at (problem-location p))
     (define offset (sub1 (source-location-position at)))
     (substring text offset (+ offset (source-location-span at))))
   '("(F Rat)" "(: a *)"))
  (for ([source '("(type-lambda ((: a *)) 7)" "(lambda ((: x List)) x)"
                  "(type-apply 7 (lambda (a) a))" "(type-apply 7 ((Map Bool) Rat))")])
    (check-status source 'fail system-f))
  (check-eq? (system-ref "system-f-omega") system-f-omega))

(test-case "higher-order quantification, impredicativity and equality under opaque heads"
  (define poly "(forall ((: F (-> * *))) (-> (F Rat) (F Rat)))")
  (define body "(type-lambda ((: G (-> * *))) (lambda ((: x (G Rat))) x))")
  (check-equal? (result-types (format "~a(type-apply ((type-apply id ~a) ~a) List)" id poly body))
                '("(-> (List Rat) (List Rat))"))
  (define (opaque op)
    (format "(type-lambda ((: H (-> (-> * *) *)))
               (lambda ((: f (-> (H List) Rat)) (: x (H ~a))) (f x)))" op))
  (check-status (opaque "(lambda (x) (List x))") 'full)
  (check-status (opaque "Option") 'fail)
  (check-status "(type-lambda ((: F (-> * *))) (type-lambda ((: G (-> * *)))
                  (lambda ((: f (-> (F Rat) Rat)) (: x (G Rat))) (f x))))" 'fail)
  (check-status "(type-lambda ((: F (-> * *))) (lambda ((: x (F Rat))) (x 7)))" 'fail)
  (check-status "(type-lambda ((: F (-> * *))) (lambda ((: x (F Rat))) (type-apply x Rat)))" 'fail))

(test-case "aliases retain explicit polymorphism, exact types and dependency failures"
  (define choose
    "(def alias = identity)
     (def identity = (type-lambda ((: F (-> * *))) (lambda ((: x (F Rat))) x))) ")
  (check-equal? (result-types (string-append choose
                  "(let f = alias (type-apply f (lambda (a) (-> a Bool))))"))
                '("(-> (-> Rat Bool) (-> Rat Bool))"))
  (check-status (string-append choose "(alias 1)") 'fail)
  (define text (string-append choose
    "(def bad = (type-apply alias Rat)) (def dependent = bad) dependent"))
  (define result (summary text))
  (check-eq? (check-summary-verdict result) 'fail)
  (check-equal? (hash-ref (check-summary-paths result) 3) '(3 2))
  (check-equal? (check-summary-definitions-checked result) 2)
  (check-false (judgment-type (first (analysis-expressions (check-summary-analysis result))))))

(test-case "missing annotations never infer from context or mask independent conflicts"
  (check-status "(def use (: f (-> Rat Rat)) = (f 7)) (use (lambda (x) x))" 'partial)
  (define text
    "(def unused = (type-lambda ((: F (-> * *))) (lambda (x) (1 x))))
     (if TRUE 1 (type-apply (type-lambda ((: G (-> * *))) 7) Bool))")
  (check-equal? (codes text) '(MISSING_ANNOTATION TYPE_CONFLICT TYPE_CONFLICT))
  (check-status text 'fail))

(test-case "coverage requires closed proper signatures and keeps the two systems distinct"
  (define view (omega-view seven))
  (define result (analyze-view view #:system system-f-omega))
  (define s (summarize-analysis result))
  (check-eq? (check-summary-verdict s) 'full)
  (check-exn exn:fail? (lambda () (render-report s "trial" system-f)))
  (check-exn exn:fail? (lambda () (analyze-view (erase-source-view view) #:system system-f-omega)))
  (check-regexp-match #rx"seven : \\(forall" (render-report s "trial" system-f-omega))
  ;; Rebuild the private subtype so this exercises omega signature
  ;; validation, rather than failing because the mode itself was lost.
  (define-values (descriptor skipped?) (struct-info result))
  (check-false skipped?)
  (define rebuild (struct-type-make-constructor descriptor))
  (define variable (omega-variable (kind-arrow '* '*)))
  (for ([bad (list (omega-constant 'List) (type-apply variable (omega-constant 'Rat)))])
    (define original (first (analysis-definitions result)))
    (define changed (struct-copy definition-result original [signature bad]))
    (define forged
      (rebuild view (list changed) (analysis-expressions result) (analysis-nodes result) #f))
    (check-true (omega-analysis? forged))
    (check-exn #rx"declaration signature" (lambda () (summarize-analysis forged)))))
