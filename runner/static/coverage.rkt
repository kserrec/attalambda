#lang racket/base

;; Final source-accounting validation. Counts describe discharged source
;; obligations, never library implementation coverage or execution probability.
(require racket/list "../../lang/static-data.rkt" "../../lang/macro-data.rkt"
         "analysis.rkt" "inference.rkt" "proof.rkt" "types.rkt" "contracts.rkt"
         "system-f-types.rkt" "system-f-omega.rkt" "occurrence.rkt" "unification.rkt")
(provide (struct-out check-summary) summarize-analysis coverage-percentage)
(struct check-summary (analysis verdict definitions-checked definitions-total
                                expressions-checked expressions-total problems paths) #:transparent)
(define (established? state) (eq? (proof-status state) 'established))
(define (coverage-percentage checked total)
  (unless (and (exact-nonnegative-integer? checked) (exact-nonnegative-integer? total)
               (<= checked total))
    (error 'static-coverage "invalid coverage counts"))
  (if (zero? total) "n/a"
      (let ([tenths (quotient (+ (* checked 1000) (quotient total 2)) total)])
        (format "~a.~a%" (quotient tenths 10) (remainder tenths 10)))))

;; Aggregate only after checking every expanded occurrence. Propagate
;; failures from inner calls to outer calls, and intersect the judgments
;; of every copy at the same original source position.
(define (written-counts trace view checked?)
  (validate-projection trace view)
  (define written (make-hasheqv))
  (for ([site (in-list (macro-view-emitted trace))])
    (define previous (expansion-site-previous site))
    (hash-set! written (expansion-site-serial site)
               (or (eq? previous 'source) (and previous (hash-ref written previous)))))
  (define counts (hash))
  (define failed (make-hasheqv))
  (define (record at ok?)
    (when (or (not (expansion-site? at)) (hash-ref written (expansion-site-serial at)))
      (define key (plain-location at))
      (set! counts (hash-set counts key (and ok? (hash-ref counts key #t)))))
    (when (and (expansion-site? at) (not ok?))
      (hash-set! failed (expansion-site-use at) #t)))
  (for ([entry (in-list (source-view-registry view))])
    (record (caddr entry) (checked? (car entry))))
  (for ([use (in-list (reverse (macro-view-uses trace)))])
    (record (macro-use-call use) (not (hash-ref failed (macro-use-id use) #f))))
  (values (count values (hash-values counts)) (hash-count counts)))

(define (summarize-analysis result)
  (define (check condition reason)
    (unless condition (error 'static-coverage "invalid final analysis: ~a" reason)))
  (check (analysis? result) "missing analysis")
  (define omega? (omega-analysis? result))
  (define explicit? (or omega? (system-f-analysis? result)))
  (define type? (cond [omega? omega-proper?] [explicit? f-type?] [else monotype?]))
  (define (signature? type)
    (cond [omega? (and (omega-proper? type) (omega-well-scoped? type))]
          [explicit? (well-scoped? type)]
          [else (scheme? type)]))
  (validate-catalog catalog)
  (define view (analysis-view result))
  (check (source-view? view) "missing source view")
  (validate-source-view view (length (source-view-forms view)))
  (define definitions (analysis-definitions result))
  (define expressions (analysis-expressions result))
  (define nodes (analysis-nodes result))
  (check (and (list? definitions) (andmap definition-result? definitions)
               (list? expressions) (andmap judgment? expressions) (hash? nodes))
         "malformed final states")
  (check (equal? (map definition-result-binding definitions) (source-view-bindings view))
         "missing, reordered, or duplicate declaration state")
  (check (= (length expressions) (length (source-view-expressions view))) "missing top-level state")
  (define ids (map car (source-view-registry view)))
  (check (and (andmap exact-nonnegative-integer? (hash-keys nodes))
               (equal? (sort (hash-keys nodes) <) (sort ids <))) "missing or extra source classification")
  (define by-id
    (for/hasheqv ([item (in-list definitions)])
      (values (source-binding-id (definition-result-binding item)) item)))
  (define (validate-proof state)
    (check (proof? state) "missing proof state")
    (for ([issue (in-list (proof-problems state))])
      (check (and (source-location? (problem-location issue))
                   (or (not (problem-owner issue)) (hash-has-key? by-id (problem-owner issue)))
                   (or (not (problem-expected issue)) (type? (problem-expected issue)))
                   (or (not (problem-actual issue)) (type? (problem-actual issue))))
             "malformed diagnostic"))
    (for ([id (in-list (proof-dependencies state))])
      (check (and (hash-has-key? by-id id)
                   (not (established? (definition-result-proof (hash-ref by-id id)))))
             "unresolved or established gap dependency")))
  (define confirmed (and (occurrence-analysis? result) (occurrence-analysis-facts result)))
  (define (validate-judgment item [id #f])
    (check (judgment? item) "missing source judgment")
    (validate-proof (judgment-proof item))
    (check (cond [(guarded-proof? (judgment-proof item))
                  (and confirmed id (established? (judgment-proof item))
                       (not (judgment-type item)) (not (judgment-inputs item)))]
                 [(established? (judgment-proof item)) (type? (judgment-type item))]
                 [else (not (judgment-type item))])
           "unfinished or speculative source type"))
  (for ([item (in-list definitions)])
    (validate-proof (definition-result-proof item))
    (check (not (guarded-proof? (definition-result-proof item))) "operator proof on declaration")
    (check (if (established? (definition-result-proof item))
               (signature? (definition-result-signature item)) (not (definition-result-signature item)))
           "unfinished or speculative declaration signature"))
  (for ([id (in-list ids)]) (validate-judgment (hash-ref nodes id) id))
  (for ([item (in-list expressions)]) (validate-judgment item))

  ;; Reconstruct arm membership from the erased tree. Only replay tests
  ;; with surviving evidence, so a generalized binding cannot start a guard.
  (define index (and confirmed (index-branches view)))
  (define live-tests
    (and confirmed
         (for*/hasheqv ([uses (in-hash-values confirmed)] [fact (in-list uses)])
           (values (branch-fact-test fact) #t))))
  (define tests (make-hasheqv))
  (define (node-type node)
    (judgment-type (hash-ref nodes (source-node-id node))))
  (define (validate-access node parent scope evidence)
    (check (and parent (eq? 'application (source-node-kind parent))
                (eq? node (car (source-node-children parent)))
                (equal? evidence (access-proof parent scope)))
           "operator proof outside its guarded application")
    (define fact (guarded-proof-fact evidence))
    (define test (hash-ref tests (branch-fact-test fact) #f))
    (define assumption (branch-fact-assumption fact))
    (check (and test (member fact (hash-ref confirmed (guarded-proof-operand evidence) '()))
                (or (not assumption)
                    (established? (definition-result-proof (hash-ref by-id assumption)))))
           "missing guard or failed assumption")
    (define name (guarded-proof-name evidence))
    (define input (node-type (cadr (source-node-children parent))))
    (define bool (base-type 'Bool))
    (check (and (type-form? input)
                (eq? (type-form-name input) (if (eq? name 'unwrap-ok) 'Result 'List))
                (not (unsatisfied? (restrict-data input)))
                (equal? (node-type test) bool)
                (equal? (node-type (car (source-node-children test))) (arrow-type input bool))
                (equal? (node-type (cadr (source-node-children test))) input))
           "guard and operand disagree")
    ;; Reconstruct the outcome from the actual test and arm independently
    ;; of the variant used by inference.
    (define success?
      (case (branch-fact-predicate fact)
        [(is-ok) (branch-fact-positive? fact)]
        [(is-err is-nil) (not (branch-fact-positive? fact))]))
    (define expected
      (cond [(not success?) (base-type 'Error)]
            [(eq? name 'tail) input]
            [else (car (type-form-arguments input))]))
    (check (equal? (node-type parent) expected) "incorrect guarded result"))

  (define (walk node [parent #f] [scope (and index (hasheqv))])
    (define children
      (for/list ([child (in-list (source-node-children node))])
        (walk child node (and scope (enter-arm index child scope)))))
    (define children-complete? (andmap values children))
    (define id (source-node-id node))
    (define complete? (or (not id) (established? (judgment-proof (hash-ref nodes id)))))
    (when (and id complete?)
      (check children-complete? "established parent has incomplete source children")
      (define evidence (judgment-proof (hash-ref nodes id)))
      (when (and scope (hash-has-key? live-tests id) (tested-binding index node))
        (hash-set! tests id node)
        (enable-guard! index node))
      (cond [(guarded-proof? evidence) (validate-access node parent scope evidence)]
            [(and (not explicit?) (eq? 'builtin (source-node-kind node))
                  (memq (source-node-data node) '(head tail unwrap-ok)))
             (check #f "missing guarded operator proof")])
      (when (and (eq? (source-node-kind node) 'reference)
                 (hash-has-key? by-id (source-node-data node)))
        (check (established? (definition-result-proof (hash-ref by-id (source-node-data node))))
               "established reference has incomplete declaration")))
    (and complete? children-complete?))
  (for ([item (in-list definitions)])
    (define complete? (walk (source-binding-value (definition-result-binding item))))
    (when (established? (definition-result-proof item))
      (check complete? "established declaration has incomplete body")))
  (for ([node (in-list (source-view-expressions view))] [item (in-list expressions)])
    (walk node)
    (when (and explicit? (judgment-type item))
      (check (signature? (judgment-type item)) "free type variable at top level"))
    (check (equal? item (hash-ref nodes (source-node-id node))) "inconsistent top-level classification"))

  ;; One memoized explanation per binding, not an enumeration of paths through
  ;; a shared dependency graph. Visit even primary nodes' edges to reject cycles.
  (define paths (make-hasheqv))
  (define visiting (make-hasheqv))
  (define (explain id)
    (check (not (hash-ref visiting id #f)) "cyclic gap dependency")
    (hash-ref
     paths id
     (lambda ()
       (hash-set! visiting id #t)
       (define state (definition-result-proof (hash-ref by-id id)))
       (define dependencies (sort (remove-duplicates (proof-dependencies state)) <))
       (define tails (map explain dependencies))
       (define path
         (cond [(pair? (proof-problems state)) (list id)]
               [(pair? tails) (cons id (car tails))]
               [else (error 'static-coverage "incomplete declaration has no primary reason")]))
       (hash-remove! visiting id)
       (hash-set! paths id path)
       path)))
  (for ([item (in-list definitions)] #:unless (established? (definition-result-proof item)))
    (explain (source-binding-id (definition-result-binding item))))
  (define all-proof
    (apply proof-join (append (map definition-result-proof definitions)
                              (map judgment-proof expressions)
                              (map (lambda (id) (judgment-proof (hash-ref nodes id))) ids))))
  (define problems
    (sort (proof-problems all-proof) <
          #:key (lambda (item) (or (source-location-position (problem-location item)) 0))))
  (define dc (count (lambda (item) (established? (definition-result-proof item))) definitions))
  (define (checked? id) (established? (judgment-proof (hash-ref nodes id))))
  (define ec (count checked? ids))
  (define verdict
    (cond [(ormap (lambda (item) (eq? (problem-code item) 'TYPE_CONFLICT)) problems) 'fail]
          [(and (= dc (length definitions)) (= ec (length ids))
                (established? all-proof)) 'full]
          [else 'partial]))
  (define trace (analysis-macros result))
  (define-values (checked total)
    (if trace (written-counts trace view checked?) (values ec (length ids))))
  (check-summary result verdict dc (length definitions) checked total problems
                 (for/hasheqv ([(id path) (in-hash paths)]) (values id path))))
