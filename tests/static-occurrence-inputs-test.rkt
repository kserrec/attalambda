#lang racket/base
(require rackunit racket/list "helpers/data-program.rkt"
         "../lang/static-data.rkt" "../runner/static/analysis.rkt"
         "../runner/static/coverage.rkt" "../runner/static/occurrence.rkt"
         "../runner/static/inference.rkt" "../runner/static/proof.rkt"
         "../runner/static/types.rkt" "../runner/static/type-display.rkt"
         "../runner/static/two-inputs.rkt")

(define process "(def process x =\n  (if (is-list x)\n      (len x)\n      (mult x 2)))")
(define macro-process
  "(define-syntax split (syntax-rules () ((_ x) (if (is-list x) (len x) (mult x 2)))))
   (def process x = (split x))")

(define (candidates text)
  (define view (analysis-view (analyze-view (source-view-for text))))
  (define index (index-branches view #t))
  (define (visit node)
    (define split (case-function-at index node))
    (define nested (append-map visit (source-node-children node)))
    (if split (cons split nested) nested))
  (append-map visit (append (map source-binding-value (source-view-bindings view))
                            (source-view-expressions view))))

(test-case "recognize the expanded binder and the parameter tested by the outer conditional"
  (for ([text (list process macro-process
                    "(def f = (lambda (x) (if (is-list x) 1 0)))"
                    "(let ((f (lambda (x) (if (is-list x) 1 0)))) 1)"
                    "(def f x = (((if (is-list x)) 1) 0))"
                    "(def f x = (cond ((is-list x) 1) (else 0)))")])
    (check-equal? (length (candidates text)) 1 text)))

(test-case "no inference by spelling, alias, captured subject or nested branch"
  (for ([text '("(rec f x = (if (is-list x) 1 0))"
                "(lambda (x) (if (is-list x) 1 0))"
                "(def f x y = (if (is-list y) 1 0))"
                "(def f x = (if TRUE (if (is-list x) 1 0) 0))"
                "(def f x = (let ((g (lambda (y) (if (is-list x) 1 0)))) 0))"
                "(let ((p is-list) (f (lambda (x) (if (p x) 1 0)))) 0)"
                "(let ((is-list is-nil) (f (lambda (x) (if (is-list x) 1 0)))) 0)"
                "(let ((if if) (f (lambda (x) (if (is-list x) 1 0)))) 0)")])
    (check-equal? (candidates text) '() text)))

(define (infer text)
  (define-values (result facts) (analyze-occurrence-view (source-view-for text)))
  (summarize-analysis result)
  result)
(define (signature result)
  (definition-result-signature (car (analysis-definitions result))))
(define (at result id) (judgment-type (hash-ref (analysis-nodes result) id)))
(define (codes result) (map problem-code (proof-problems (analysis-proof result))))

(test-case "head requires List, even though its success hint proves neither result nor element"
  (define result (infer "(def f x = (if (is-list x) (head x) (mult x 2)))"))
  (check-false (signature result))
  (check-false (at result 5))
  (define input (at result 7))
  (check-eq? (type-form-name input) 'List)
  (check-true (type-variable? (car (type-form-arguments input))))
  (check-equal? (at result 10) (base-type 'Rat))
  (check-equal? (codes result) '(UNREPRESENTED_ERROR_ALTERNATIVE)))

(test-case "no pair of disjoint demands keeps the ordinary HM scheme and data restrictions"
  (for ([text '("(def f x = (if (is-list x) 1 0))"
                "(def f x = (if (is-list x) (len x) 0))"
                "(def f x = (if (is-list x) (len x) (len x)))"
                "(def f x = (if (is-list x) 0 (mult x 2)))"
                "(def f x = (if (is-list x) x x))")])
    (define hm (signature (analyze-view (source-view-for text))))
    (check-equal? (scheme->string (signature (infer text))) (scheme->string hm) text)))

(test-case "reversed requirements are conflicts at every incompatible argument"
  (define result (infer "(def f x = (if (is-list x) (mult x x) (len x)))"))
  (define problems (proof-problems (analysis-proof result)))
  (check-equal? (codes result) '(TYPE_CONFLICT TYPE_CONFLICT TYPE_CONFLICT))
  (check-equal? (map (compose source-location-column problem-location) problems) '(33 35 43))
  (for ([issue (in-list problems)])
    (check-regexp-match #rx"is-list at 2:15" (problem-detail issue)))
  (check-false (signature result)))

(test-case "the captured y has one type across the split and each arm has one type for x"
  (for ([text '("(def combine y =
                   (let ((f (lambda (x) (if (is-list x) (add (len x) (len y)) (mult x y)))))
                     (f 2)))"
                "(def f x = (if (is-list x) (add (len x) x) (mult x 2)))"
                "(def f x = (if (is-list x) (is-nil x) (mult x 2)))")])
    (define result (infer text))
    (check-equal? (codes result) '(TYPE_CONFLICT) text)
    (check-false (signature result))))

(test-case "independent result conflict survives an access gap and a reversed pair"
  (define result
    (infer "(def f x = (if (is-list x) (mult x 2) (is-nil x))) (head NIL)"))
  (check-equal? (count (lambda (code) (eq? code 'TYPE_CONFLICT)) (codes result)) 3)
  (check-not-false (memq 'UNREPRESENTED_ERROR_ALTERNATIVE (codes result))))

(test-case "failed result equation discards tentative y = Rat before checking len y"
  (define result
    (infer "(def outer y =
              (let ((f (lambda (x)
                         (if (is-list x)
                             (lambda (z) (let ((u (if TRUE y z))) (len x)))
                             (lambda (z) (let ((v (mult x z))) TRUE))))))
                (len y)))"))
  (check-equal? (codes result) '(TYPE_CONFLICT))
  (check-equal? (problem-expected (car (proof-problems (analysis-proof result)))) (base-type 'Rat)))

(test-case "the same occurs check applies to the common result"
  (define result
    (infer "(def outer y =
              (let ((f (lambda (x)
                         (if (is-list x)
                             (let ((n (len x))) y)
                             (let ((n (mult x 2))) (list y))))))
                y))"))
  (check-equal? (codes result) '(RECURSIVE_TYPE_REQUIRED)))

(define rat (base-type 'Rat))
(define bool (base-type 'Bool))
(define (verdict result) (check-summary-verdict (summarize-analysis result)))
(define (locals result)
  (filter case-signature? (map judgment-type (hash-values (analysis-nodes result)))))

(test-case "the definition alone proves two inputs, one result and both argument sites"
  (define result (infer process))
  (check-eq? (verdict result) 'full)
  (check-eq? (verdict (analyze-view (source-view-for process))) 'fail)
  (define sig (signature result))
  (define domain (case-signature-domain sig))
  (define ids (case-signature-variables sig))
  (check-equal? (length ids) 1)
  (check-equal? (case-signature-restricted sig) ids)
  (check-equal? (case-signature-result sig) rat)
  (check-equal? (at result 4) domain)
  (check-equal? (case-domain-yes domain) (input-case (list-type (type-variable (car ids))) '(7) '()))
  (check-equal? (case-domain-no domain) (input-case rat '(10) '())))

(test-case "surface equivalents infer the same alternatives"
  (for ([text (list macro-process
                    "(def f = (lambda (x) (if (is-list x) (len x) (mult x 2))))"
                    "(def f (: x Bool) = (if (is-list x) (len x) (mult x 2)))"
                    "(def f x = (cond ((is-list x) (len x)) (else (mult x 2))))"
                    "(def f x = (((if (is-list x)) (len x)) (mult x 2)))")])
    (define result (infer text))
    (check-eq? (verdict result) 'full text)
    (define domain (case-signature-domain (signature result)))
    (check-equal? (type->string (input-case-type (case-domain-yes domain))) "List(a)")
    (check-equal? (input-case-type (case-domain-no domain)) rat)))

(test-case "a Bool alternative and a result share the List element's quantifier"
  (define result
    (infer "(def f x = (if (is-list x) (let ((n (len x))) x) (if x NIL NIL)))"))
  (define sig (signature result))
  (define domain (case-signature-domain sig))
  (check-equal? (input-case-type (case-domain-no domain)) bool)
  (check-equal? (input-case-type (case-domain-yes domain)) (case-signature-result sig))
  (check-equal? (length (case-signature-variables sig)) 1)
  (check-equal? (case-signature-variables sig) (case-signature-restricted sig)))

(test-case "the nested guarded head constrains the element, separately from the outer List"
  (define result
    (infer "(def f x = (if (is-list x) (if (is-nil x) 0 (mult (head x) 2)) (mult x 2)))"))
  (define sig (signature result))
  (check-equal? (case-signature-variables sig) '())
  (check-equal? (case-domain-yes (case-signature-domain sig))
                (input-case (list-type rat) '(9 15) '(13))))

(test-case "a local definition never quantifies a capture even if it is solved later"
  (for ([body '("y" "(mult y 2)")])
    (define result
      (infer (format "(def hold y =
                        (let ((f (lambda (x)
                                   (if (is-list x)
                                       (let ((n (len x))) y)
                                       (let ((m (mult x 2))) y)))))
                          ~a))" body)))
    (define sig (car (locals result)))
    (define capture (car (type-form-arguments (scheme-type (signature result)))))
    (check-equal? (case-signature-result sig) capture)
    (check-equal? (length (case-signature-variables sig)) 1)
    (when (type-variable? capture)
      (check-false (memv (type-variable-id capture) (case-signature-variables sig))))))

(test-case "an alias can link the parameter to a capture constrained by the opposite arm"
  (define result
    (infer "(def outer y =
              (let ((f (lambda (x)
                         (if (is-list x)
                             (let ((z (if TRUE y (let ((v x)) v)))) 0)
                             (add (len y) (mult x 2))))))
                0))"))
  (define sig (car (locals result)))
  (define input (case-domain-yes (case-signature-domain sig)))
  (check-equal? (input-case-type input) (car (type-form-arguments (scheme-type (signature result)))))
  (check-equal? (case-signature-variables sig) '())
  (check-equal? (input-case-uses input) '(12)))

(test-case "nested functions classify each occurrence once and keep the outer capture"
  (define result
    (infer "(def f x =
              (if (is-list x)
                  (let ((g (lambda (y) (if (is-list y) (add (len x) (len y)) (mult y 2))))) 0)
                  (mult x 2)))"))
  (check-eq? (verdict result) 'full)
  (check-true (case-signature? (signature result)))
  (check-equal? (length (locals result)) 1))

(test-case "withdrawn recursive assumptions cannot leave a local case signature or domain"
  (define result
    (infer "(rec r y =
              (let ((f (lambda (x) (if (is-list x) (add (len x) (r y)) (mult x 2))))) TRUE))"))
  (check-equal? (codes result) '(TYPE_CONFLICT))
  (check-equal? (locals result) '())
  (check-true (type-variable? (at result 6))))

(test-case "no caller can prove a gap or use a case signature as an ordinary arrow"
  (for ([text '("process" "(process 2)" "(let ((p process)) (p 2))" "(process (list 1))")])
    (define result (infer (string-append process "\n" text)))
    (check-equal? (signature result) (signature (infer process)))
    (check-equal? (codes result) '(UNSUPPORTED_CONTRACT))
    (check-eq? (verdict result) 'partial))
  (define result (infer "(def f x = (if (is-list x) (head x) (mult x 2))) (f 2)"))
  (check-eq? (verdict result) 'partial)
  (check-false (signature result))
  (check-equal? (proof-dependencies (judgment-proof (car (analysis-expressions result)))) '(0)))

(test-case "coverage rejects misbound, forged, misplaced or leaked case evidence"
  (define result (infer process))
  (define nodes (analysis-nodes result))
  (define sig (signature result))
  (define domain (case-signature-domain sig))
  (define (bad value)
    (check-exn #rx"invalid final analysis" (lambda () (summarize-analysis value))))
  (define (replace id type)
    (hash-set nodes id (judgment type established-proof #f)))
  (bad (struct-copy occurrence-analysis result [facts (hash)]))
  (for ([id '(4 7 10)])
    (bad (struct-copy occurrence-analysis result [nodes #:parent analysis (replace id bool)])))
  (define (forged other)
    (define entry (struct-copy definition-result (car (analysis-definitions result)) [signature other]))
    (bad (struct-copy occurrence-analysis result
           [definitions #:parent analysis (list entry)]
           [nodes #:parent analysis (replace 4 (case-signature-domain other))])))
  (forged (struct-copy case-signature sig [restricted '()]))
  (forged (struct-copy case-signature sig [variables '()]))
  (forged (struct-copy case-signature sig [result bool]))
  (for ([fake (list (struct-copy case-domain domain [parameter 99])
                    (struct-copy case-domain domain [binding 99])
                    (struct-copy case-domain domain [test 99])
                    (struct-copy case-domain domain [no (input-case rat '(7) '())])
                    (struct-copy case-domain domain [no (input-case rat '(10) '(99))]))])
    (forged (struct-copy case-signature sig [domain fake])))
  (bad (analysis (analysis-view result) (analysis-definitions result) '() nodes)))
