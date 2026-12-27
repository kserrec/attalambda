#lang racket/base
(require rackunit racket/list "../runner/source-file.rkt" "../runner/static/frontend.rkt"
         "../lang/static-data.rkt" "../lang/macro-data.rkt"
         "../runner/static/analysis.rkt" "../runner/static/inference.rkt"
         "../runner/static/occurrence.rkt" "../runner/static/coverage.rkt"
         "../runner/static/proof.rkt" "../runner/static/types.rkt"
         "../runner/static/type-display.rkt" "../runner/static/contracts.rkt"
         "../runner/static/report.rkt" "../runner/static/systems.rkt")

(define (analyze text)
  (define view (prepare-source (validated-source 'list.attl text 2 0 17) #:analysis? #t))
  (when (source-problem? view) (error 'analyze "~s" view))
  (define-values (result facts) (analyze-occurrence-view view))
  (check-equal? facts (occurrence-analysis-facts result))
  result)

(define (node result id) (hash-ref (analysis-nodes result) id))
(define (accesses result)
  (for/list ([id (in-list (sort (hash-keys (analysis-nodes result)) <))]
             #:do [(define proof (judgment-proof (node result id)))]
             #:when (guarded-proof? proof))
    proof))
(define (verdict result) (check-summary-verdict (summarize-analysis result)))
(define (codes result) (map problem-code (check-summary-problems (summarize-analysis result))))
(define first-source "(def first xs = (if (is-nil xs) 0 (head xs)))")

(test-case "an occurrence pass cannot be reported under a different system name"
  (define summary (summarize-analysis (analyze first-source)))
  (for ([system (list hm-system simple-system system-f system-f-omega)])
    (check-exn #rx"inconsistent checking system"
               (lambda () (render-report summary "list.attl" system)))))

(test-case "only the application gets a reusable value type"
  (define result (analyze first-source))
  (check-eq? (verdict result) 'full)
  (define access (car (accesses result)))
  (define operator (node result (guarded-proof-operator access)))
  (check-false (judgment-type operator))
  (check-false (judgment-inputs operator))
  (check-eq? (guarded-proof-name access) 'head)
  (check-eq? (branch-fact-kind (guarded-proof-fact access)) 'nonempty)
  (check-equal? (judgment-type (node result (guarded-proof-operand access)))
                (list-type (base-type 'Rat)))
  (check-equal? (judgment-type (node result (guarded-proof-application access))) (base-type 'Rat))
  (for ([name '(head tail)])
    (check-eq? (library-contract-status (contract-ref name)) 'partial)))

(test-case "coverage rejects missing, mismatched or reusable operator evidence"
  (define result (analyze first-source))
  (define access (car (accesses result)))
  (define fact (guarded-proof-fact access))
  (define op (guarded-proof-operator access))
  (define arg (guarded-proof-operand access))
  (define app (guarded-proof-application access))
  (define (bad value)
    (check-exn #rx"invalid final analysis" (lambda () (summarize-analysis value))))
  (define (replace id item)
    (bad (struct-copy occurrence-analysis result
           [nodes #:parent analysis (hash-set (analysis-nodes result) id item)])))
  (bad (struct-copy occurrence-analysis result [facts (hash)]))
  (for ([forged (list (struct-copy guarded-proof access [operator arg])
                      (struct-copy guarded-proof access [application op])
                      (struct-copy guarded-proof access [operand app])
                      (struct-copy guarded-proof access [name 'tail])
                      (struct-copy guarded-proof access
                        [fact (struct-copy branch-fact fact [positive? #t] [kind 'empty])])
                      (struct-copy guarded-proof access
                        [fact (struct-copy branch-fact fact [binding 999])])
                      (struct-copy guarded-proof access
                        [fact (struct-copy branch-fact fact [test app])]))])
    (replace op (judgment #f forged #f)))
  (define arrow (arrow-type (list-type (base-type 'Rat)) (base-type 'Rat)))
  (replace op (judgment arrow established-proof #f))
  (replace op (judgment arrow access #f))
  (replace arg (judgment (list-type (base-type 'Bool)) established-proof #f))
  (replace app (judgment (base-type 'Error) established-proof #f))
  (replace (branch-fact-test fact) (judgment (base-type 'Rat) established-proof #f)))

(test-case "no proof transfers to aliases, higher-order uses or unproved operands"
  (for ([source '("head" "tail" "(head (list 1))"
                  "(def pick = head) (def f xs = (if (is-nil xs) 0 (pick xs)))"
                  "(def f xs = (if (is-nil xs) 0 ((lambda (g) (g xs)) head)))"
                  "(def f xs = (let ((ys xs)) (if (is-nil xs) 0 (head ys))))"
                  "(def f xs ys = (if (is-nil xs) 0 (head ys)))"
                  "(def f xs = (if (is-nil xs) 0 (let ((xs (list))) (head xs))))"
                  "(def f xs = (if (is-list xs) (head xs) 0))"
                  "(def f xs = (if (is-nil xs) 0 (head ((lambda (x) x) xs))))"
                  "(let ((xs (tail (list)))) (if (is-nil xs) 0 (head xs)))"
                  "(let ((xs NIL)) (if (is-nil xs) 0 (head xs)))")])
    (define result (analyze source))
    (check-eq? (verdict result) 'partial source)
    (check-equal? (accesses result) '() source)))

(define (signature result)
  (scheme->string (definition-result-signature (car (analysis-definitions result)))))

(test-case "guarded sum and list-case infer the same type without specializing the next call"
  (define call " (print (sum (list 1 2 3)))")
  (define guarded
    (analyze (string-append "(rec sum xs = (if (is-nil xs) 0 (add (head xs) (sum (tail xs)))))" call)))
  (define cases
    (analyze (string-append "(rec sum xs = (list-case xs (lambda (h t) (add h (sum t))) 0))" call)))
  (for ([result (list guarded cases)])
    (define summary (summarize-analysis result))
    (check-eq? (check-summary-verdict summary) 'full)
    (check-equal? (check-summary-expressions-checked summary) (check-summary-expressions-total summary))
    (check-equal? (signature result) "List(Rat) -> Rat"))
  (check-equal? (map guarded-proof-name (accesses guarded)) '(head tail))
  (check-equal? (accesses cases) '())
  (define rest (analyze "(def rest xs = (if (is-nil xs) xs (tail xs)))"))
  (check-eq? (verdict rest) 'full)
  (check-equal? (signature rest) "forall a:data. List(a) -> List(a)"))

(test-case "access on an empty List produces Error, and the two branches must agree"
  (for ([op '(head tail)])
    (define reversed
      (analyze (format "(def f xs = (if (is-nil xs) (~a xs) 0))" op)))
    (check-eq? (verdict reversed) 'fail)
    (check-equal? (codes reversed) '(TYPE_CONFLICT))
    (define access (car (accesses reversed)))
    (check-equal? (judgment-type (node reversed (guarded-proof-application access))) (base-type 'Error))
    (define handled
      (analyze (format "(def f xs = (if (is-nil xs) (error-to-string (~a xs)) \"ok\"))" op)))
    (check-eq? (verdict handled) 'full)
    (check-equal? (signature handled) "forall a:data. List(a) -> String"))
  ;; A restricted element variable cannot be solved by binding it to Error.
  (define mixed (analyze "(def pick xs = (if (is-nil xs) (head xs) (head xs)))"))
  (check-eq? (verdict mixed) 'partial)
  (check-equal? (codes mixed) '(UNSUPPORTED_DATA_DOMAIN)))

(test-case "a possibly empty tail and an unrelated type conflict remain separate obligations"
  (define result (analyze "(def f xs = (if (is-nil xs) 0 (head (tail xs))))"))
  (check-eq? (verdict result) 'partial)
  (check-equal? (map guarded-proof-name (accesses result)) '(tail))
  (check-equal? (codes result) '(UNREPRESENTED_ERROR_ALTERNATIVE))
  (define both (analyze "(def f xs = (if (is-nil xs) (add TRUE 1) (head (tail xs))))"))
  (check-eq? (verdict both) 'fail)
  (check-equal? (codes both) '(TYPE_CONFLICT UNREPRESENTED_ERROR_ALTERNATIVE))
  (define dead (analyze "(def f xs = (if (is-nil xs) 0 (if (is-nil xs) (head xs) 1)))"))
  (check-eq? (verdict dead) 'partial)
  (check-equal? (accesses dead) '()))

(test-case "erasure, curried conditionals, generated arms and captured Lists preserve evidence"
  (for ([source '("(def f xs = (cond ((is-nil xs) 0) (else (head xs))))"
                  "(def f xs = (((if (is-nil xs)) 0) (head xs)))"
                  "(def f xs = (if (is-nil xs) (lambda (n) n) (lambda (n) (head xs))))"
                  "(def f (: xs Bool) = (if (is-nil xs) 0 (head xs)))"
                  "(def f = (type-lambda (a) (lambda ((: xs (List a))) (if (is-nil xs) 0 (head xs)))))"
                  "(def f xs = (if (is-nil xs) 0 (let ((ys (tail xs))) (if (is-nil ys) 0 (head ys)))))")])
    (check-eq? (verdict (analyze source)) 'full source)))

(test-case "one guarded macro copy leaves its unguarded twin and the written source partial"
  (define result
    (analyze "(define-syntax both (syntax-rules () ((_ xs e) (add (if (is-nil xs) 0 e) e))))
              (def double xs = (both xs (head xs)))
              (print (double (list 2)))"))
  (define summary (summarize-analysis result))
  (check-eq? (check-summary-verdict summary) 'partial)
  (check-equal? (check-summary-expressions-checked summary) 5)
  (check-equal? (check-summary-expressions-total summary) 11)
  (check-equal? (codes result) '(UNREPRESENTED_ERROR_ALTERNATIVE))
  (define registry (source-view-registry (analysis-view result)))
  (define operator (guarded-proof-operator (car (accesses result))))
  (define proven (caddr (assoc operator registry)))
  (define gap (problem-location (car (check-summary-problems summary))))
  (check-equal? (plain-location proven) (plain-location gap))
  (check-equal? (map expansion-site-serial (list proven gap)) '(6 10)))

(test-case "a failed recursive equation withdraws the test and the access in its sibling"
  (define result
    (analyze "(rec bad x = (let ((xs (bad x))) (if (is-nil xs) 0 (head xs))))\n(print 1)"))
  (define summary (summarize-analysis result))
  (check-eq? (check-summary-verdict summary) 'fail)
  (check-equal? (codes result) '(TYPE_CONFLICT))
  (define issue (car (check-summary-problems summary)))
  (check-equal? (problem-expected issue) (list-type (base-type 'Rat)))
  (check-equal? (problem-actual issue) (base-type 'Rat))
  (check-equal? (hash-count (occurrence-analysis-facts result)) 0)
  (check-equal? (accesses result) '())
  (define definition (car (analysis-definitions result)))
  (check-false (definition-result-signature definition))
  (define self (source-binding-id (definition-result-binding definition)))
  (define withdrawn
    (for/list ([entry (in-list (source-view-registry (analysis-view result)))]
               #:when (member (source-location-column (caddr entry)) '(37 45 51 52 57)))
      (define item (node result (car entry)))
      (check-false (judgment-type item))
      (proof-dependencies (judgment-proof item))))
  ;; The test and its argument, then the call, operator and operand.
  (check-equal? withdrawn (make-list 5 (list self)))
  (check-eq? (proof-status (judgment-proof (car (analysis-expressions result)))) 'established))

(test-case "withdrawal follows aliases and preserves an independent guard in the same body"
  (define result
    (analyze "(rec bad x =
                (let ((xs (bad x)) (ys xs))
                  (add (if (is-nil ys) 0 (head ys))
                       (if (is-nil x) 0 (head x)))))"))
  (check-eq? (verdict result) 'fail)
  (check-equal? (codes result) '(TYPE_CONFLICT))
  (check-equal? (length (accesses result)) 1)
  (check-false (branch-fact-assumption (guarded-proof-fact (car (accesses result)))))
  (define good
    (analyze "(rec good x = (let ((xs (good x))) (if (is-nil xs) xs (tail xs))))"))
  (check-eq? (verdict good) 'full)
  (define binding (definition-result-binding (car (analysis-definitions good))))
  (check-equal? (branch-fact-assumption (guarded-proof-fact (car (accesses good))))
                (source-binding-id binding)))
