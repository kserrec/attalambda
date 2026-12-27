#lang racket/base

(require rackunit racket/list "helpers/data-program.rkt" "../runner/source-file.rkt"
         "../runner/static/analysis.rkt" "../runner/static/contracts.rkt"
         "../runner/static/coverage.rkt" "../runner/static/inference.rkt"
         "../runner/static/occurrence.rkt" "../runner/static/proof.rkt"
         "../runner/static/type-display.rkt" "../runner/static/types.rkt")

(define (analyze text)
  (define view (source-view-for text))
  (when (source-problem? view) (error 'analyze "~s" view))
  (define-values (result facts) (analyze-occurrence-view view))
  result)

(define (verdict result) (check-summary-verdict (summarize-analysis result)))
(define (node result id) (hash-ref (analysis-nodes result) id))
(define (accesses result)
  (for/list ([item (in-hash-values (analysis-nodes result))]
             #:when (guarded-proof? (judgment-proof item)))
    (judgment-proof item)))

(define ok-first "(def ratio r = (if (is-ok r) (unwrap-ok r) 0))")
(define err-first "(def ratio r = (if (is-err r) 0 (unwrap-ok r)))")

(test-case "both predicates give a payload on Ok and an Error on Err"
  (for ([row (list (list ok-first 'is-ok #t 'ok 'Rat)
                   (list err-first 'is-err #f 'ok 'Rat)
                   (list "(def f r = (if (is-ok r) 0 (unwrap-ok r)))" 'is-ok #f 'err 'Error)
                   (list "(def f r = (if (is-err r) (unwrap-ok r) 0))" 'is-err #t 'err 'Error))])
    (define result (analyze (car row)))
    (define summary (summarize-analysis result))
    (check-equal? (length (accesses result)) 1)
    (define access (car (accesses result)))
    (define fact (guarded-proof-fact access))
    (check-eq? (guarded-proof-name access) 'unwrap-ok)
    (check-false (judgment-type (node result (guarded-proof-operator access))))
    (check-false (judgment-inputs (node result (guarded-proof-operator access))))
    (check-equal? (list (branch-fact-predicate fact) (branch-fact-positive? fact)
                        (branch-fact-kind fact)
                        (type-form-name (judgment-type (node result (guarded-proof-application access)))))
                  (cdr row))
    (cond
      [(eq? (branch-fact-kind fact) 'ok)
       (check-eq? (check-summary-verdict summary) 'full)
       (check-equal? (check-summary-expressions-checked summary) (check-summary-expressions-total summary))
       (check-equal? (scheme->string (definition-result-signature (car (analysis-definitions result))))
                     "Result(Rat) -> Rat")]
      [else
       (check-eq? (check-summary-verdict summary) 'fail)
       (check-equal? (map problem-code (check-summary-problems summary)) '(TYPE_CONFLICT))])))

(test-case "coverage rejects an unrelated guard, input or output and an ordinary operator type"
  (define result (analyze err-first))
  (define access (car (accesses result)))
  (define fact (guarded-proof-fact access))
  (define op (guarded-proof-operator access))
  (define (reject id type [proof established-proof])
    (define nodes (hash-set (analysis-nodes result) id (judgment type proof #f)))
    (check-exn #rx"invalid final analysis"
               (lambda () (summarize-analysis
                           (struct-copy occurrence-analysis result [nodes #:parent analysis nodes])))))
  (define rat (base-type 'Rat))
  (reject op (arrow-type (result-type rat) rat))
  (reject op #f (struct-copy guarded-proof access
                  [fact (struct-copy branch-fact fact [predicate 'is-ok] [kind 'err])]))
  (reject (branch-fact-test fact) rat)
  (reject (guarded-proof-operand access) (list-type rat))
  (reject (guarded-proof-operand access) (result-type (base-type 'Bool)))
  (reject (guarded-proof-application access) (base-type 'Error)))

(test-case "unwrap-err keeps its unconditional Error contract and unknown unwrap-ok stays partial"
  (check-eq? (library-contract-status (contract-ref 'unwrap-ok)) 'partial)
  (check-eq? (library-contract-status (contract-ref 'unwrap-err)) 'complete)
  (for ([text '("(unwrap-err (div 6 2))" "(unwrap-err (div 6 0))")])
    (define result (analyze text))
    (check-eq? (verdict result) 'full)
    (check-equal? (accesses result) '())
    (check-equal? (judgment-type (car (analysis-expressions result))) (base-type 'Error)))
  (for ([text '("unwrap-ok" "(unwrap-ok (div 6 2))" "(def f r = (unwrap-ok r))")])
    (define result (analyze text))
    (check-eq? (verdict result) 'partial)
    (check-equal? (accesses result) '())))

(define (codes result)
  (map problem-code (check-summary-problems (summarize-analysis result))))

(test-case "both guard directions cover successful division and division by zero"
  (for ([definition (list ok-first err-first)])
    (define program
      (string-append definition "\n(print (list (ratio (div 6 2)) (ratio (div 6 0))))"))
    (check-eq? (verdict (analyze program)) 'full)
    (check-run program #"[3, 0]")))

(test-case "a wrong-variant Error can be handled explicitly"
  (define program
    "(def describe r = (if (is-err r) (error-to-string (unwrap-ok r)) \"ok\"))
     (print (describe (div 6 0)))")
  (check-eq? (verdict (analyze program)) 'full)
  (check-run program #"\"ERROR(WRONG-RESULT-VARIANT\\n  -> unwrap-ok(result))\""))

(test-case "an Err contains an Error, while make-ok propagates an incoming Error"
  (define carried "(print (is-err (make-err (unwrap-err (div 6 0)))))")
  (define propagated "(print (make-ok (unwrap-err (div 6 0))))")
  (check-eq? (verdict (analyze carried)) 'full)
  (check-run carried #"TRUE")
  (check-equal? (codes (analyze propagated)) '(UNSUPPORTED_DATA_DOMAIN))
  (check-run propagated #"ERROR(DIVIDE-BY-ZERO)")
  (define wrong-input
    (analyze "(let ((r (unwrap-err (div 6 0)))) (if (is-ok r) (unwrap-ok r) 0))"))
  (check-eq? (verdict wrong-input) 'fail)
  (check-equal? (accesses wrong-input) '()))

(test-case "a test proves nothing about another Result, a fresh call or an alias"
  (for ([text '("(def f r s = (if (is-ok r) (unwrap-ok s) 0)) (f (div 6 2) (div 6 0))"
                "(def f r = (if (is-ok r) (let ((r (div 6 0))) (unwrap-ok r)) 0))"
                "(def f r = (let ((s r)) (if (is-ok r) (unwrap-ok s) 0)))"
                "(def f r = (if (is-ok r) (unwrap-ok (div 6 2)) 0))"
                "(def get = unwrap-ok) (def f r = (if (is-ok r) (get r) 0))"
                "(def is-ok r = TRUE) (def f r = (if (is-ok r) (unwrap-ok r) 0))"
                "(def f r = (if (is-ok r) (if (is-err r) (unwrap-ok r) 0) 0))")])
    (define result (analyze text))
    (check-eq? (verdict result) 'partial text)
    (check-equal? (accesses result) '() text)))

(test-case "Result and List proofs compose only after each binding has its own test"
  (define both
    (analyze "(def first r =
                (if (is-err r) 0
                    (let ((xs (unwrap-ok r))) (if (is-nil xs) 0 (head xs)))))
              (first (make-ok (list 7)))"))
  (check-eq? (verdict both) 'full)
  (check-equal? (sort (map guarded-proof-name (accesses both)) symbol<?) '(head unwrap-ok))
  (define missing (analyze "(def first r = (if (is-err r) 0 (head (unwrap-ok r))))"))
  (check-equal? (map guarded-proof-name (accesses missing)) '(unwrap-ok))
  (check-equal? (codes missing) '(UNREPRESENTED_ERROR_ALTERNATIVE))
  (define unproved (analyze "(let ((r (head (list (div 6 2))))) (if (is-ok r) (unwrap-ok r) 0))"))
  (check-equal? (accesses unproved) '())
  (check-equal? (codes unproved) '(UNREPRESENTED_ERROR_ALTERNATIVE UNREPRESENTED_ERROR_ALTERNATIVE)))

(test-case "the unwrapped value cannot solve a restricted payload variable with Error"
  (define mixed (analyze "(def f r = (if (is-ok r) (unwrap-ok r) (unwrap-ok r)))"))
  (check-eq? (verdict mixed) 'partial)
  (check-equal? (codes mixed) '(UNSUPPORTED_DATA_DOMAIN)))

(test-case "failed recursion withdraws the guarded unwrap reached through a let"
  (define bad (analyze "(rec bad x = (let ((r (bad x))) (if (is-err r) 0 (unwrap-ok r))))"))
  (check-eq? (verdict bad) 'fail)
  (check-equal? (codes bad) '(TYPE_CONFLICT))
  (check-equal? (accesses bad) '())
  (check-equal? (hash-count (occurrence-analysis-facts bad)) 0))

(define shared "(let ((r (read-line UNIT))) (print (if (is-ok r) (unwrap-ok r) NONE)))")
(define separate "(print (if (is-ok (read-line UNIT)) (unwrap-ok (read-line UNIT)) NONE))")

(test-case "only a shared read supplies evidence for the unwrap"
  (define shared-result (analyze shared))
  (define separate-result (analyze separate))
  (check-eq? (verdict shared-result) 'full)
  (check-equal? (map guarded-proof-name (accesses shared-result)) '(unwrap-ok))
  (check-eq? (verdict separate-result) 'partial)
  (check-equal? (accesses separate-result) '()))

(test-case "unchecked runs preserve sharing, order and lazy branch selection"
  (define input #"first\nsecond\n")
  (check-run shared #"SOME(\"first\")" input)
  (check-run separate #"SOME(\"second\")" input)
  (define lazy-branch
    "(rec loop x = (loop x))
     (let ((r (div 6 2))) (print (if (is-err r) (loop 0) (unwrap-ok r))))")
  (check-eq? (verdict (analyze lazy-branch)) 'full)
  (check-run lazy-branch #"3"))
