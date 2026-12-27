#lang racket/base

;; Dependency order is for analysis only. No runtime module is reordered or run.
(require racket/list "../../lang/static-data.rkt" "../../lang/macro-data.rkt"
         "inference.rkt" "proof.rkt" "types.rkt" "substitution.rkt" "unification.rkt"
         "contracts.rkt" "systems.rkt" "system-f.rkt" "system-f-omega.rkt" "occurrence.rkt"
         "two-inputs.rkt")
(provide (struct-out definition-result) (struct-out analysis) analyze-view analysis-proof
         analyze-f-view system-f-analysis? omega-analysis? analysis-macros analyze-occurrence-view
         (struct-out occurrence-analysis))
(struct definition-result (binding signature proof) #:transparent)
(struct analysis (view definitions expressions nodes) #:transparent)
(struct system-f-analysis analysis () #:transparent)
(struct omega-analysis analysis (trace) #:transparent)
(struct expanded-analysis analysis (trace) #:transparent)
(struct expanded-f-analysis system-f-analysis (trace) #:transparent)
(struct occurrence-analysis analysis (trace facts) #:transparent)
(define (analysis-macros result)
  (cond [(occurrence-analysis? result) (occurrence-analysis-trace result)]
        [(omega-analysis? result) (omega-analysis-trace result)]
        [(expanded-analysis? result) (expanded-analysis-trace result)]
        [(expanded-f-analysis? result) (expanded-f-analysis-trace result)]
        [else #f]))
(define (analysis-proof result)
  (apply proof-join
         (append (map definition-result-proof (analysis-definitions result))
                 (map judgment-proof (analysis-expressions result)))))

(define (analyze-view original #:system [system hm-system])
  (cond [(equal? system occurrence-system)
         (define-values (result facts) (analyze-occurrence-view original))
         result]
        [(equal? system system-f) (analyze-f-view original)]
        [(equal? system system-f-omega) (analyze original system #t)]
        [(or (equal? system hm-system) (equal? system simple-system))
         (analyze original system #f)]
        [else (error 'static-analysis "unknown checking system")]))

(define (analyze-f-view view) (analyze view #f #t))

;; Internal comparison hook. Disabling refinement keeps the HM baseline.
(define (analyze-occurrence-view view #:refine? [refine? #t])
  (analyze view hm-system #f (if refine? 'refine 'track)))

(define (analyze original system explicit? [tracking #f])
  (define normalize (and (equal? system system-f-omega) (make-omega-normalizer)))
  (define trace (and (macro-view? original) original))
  (define typed (if trace (macro-view-source trace) original))
  (when (and explicit? (erased-view? typed)) (error 'static-analysis "missing typed source"))
  (define view (if explicit? typed (erase-source-view typed)))
  (when trace (validate-projection trace view))
  (define (finish definitions expressions nodes)
    (cond [normalize (omega-analysis view definitions expressions nodes trace)]
          [trace ((if explicit? expanded-f-analysis expanded-analysis)
                  view definitions expressions nodes trace)]
          [else ((if explicit? system-f-analysis analysis) view definitions expressions nodes)]))
  (define generalize? (and system (type-system-generalize? system)))
  ;; Monomorphic bindings stay open, so a non-generalizing system threads one
  ;; solution through every binding and top-level expression in order. Under
  ;; hm each top-level inference still starts from the empty solution.
  (define running empty-solution)
  (define (initial-state) (if generalize? empty-solution running))
  (define (advance! state) (unless generalize? (set! running state)))
  (validate-catalog catalog)
  (validate-source-view view (length (source-view-forms view)))
  (define refine? (eq? tracking 'refine))
  (define index (and tracking (index-branches view refine?)))
  (define bindings (source-view-bindings view))
  (define sources (for/hasheqv ([binding (in-list bindings)]) (values (source-binding-id binding) binding)))
  (define (global-references node)
    (append (if (and (eq? (source-node-kind node) 'reference) (hash-has-key? sources (source-node-data node)))
                (list (source-node-data node)) '())
            (append-map global-references (source-node-children node))))
  (for ([binding (in-list bindings)])
    (define actual
      (remove-duplicates
       (filter (lambda (id) (not (and (source-binding-recursive? binding) (= id (source-binding-id binding)))))
               (global-references (source-binding-value binding)))))
    (unless (equal? (sort actual <) (sort (source-binding-dependencies binding) <))
      (error 'static-analysis "incomplete source dependency metadata")))
  (define fresh (make-fresh))
  (define environment (hasheqv))
  (define extended (make-hasheqv))
  ;; Keep the original System F proof, signature and coverage for a
  ;; shared definition. Only an Fω caller can need its extra inputs.
  ;; Reconstruct those once, on demand, never for a recursive assumption.
  (define retained (make-hasheqv))
  (define (omega-reference terms id)
    (define entry (hash-ref terms id))
    (define source (hash-ref sources id #f))
    (cond [(or (not source) (judgment-type entry) (source-binding-recursive? source)
               (hash-has-key? extended id)) entry]
          [else
           (hash-ref! retained id
             (lambda ()
               (define-values (extra _) (check-f (source-binding-value source)
                                                 environment source normalize omega-reference))
               (struct-copy judgment entry [inputs (judgment-inputs extra)])))]))
  (define (explicit-form root source)
    (cond [(and normalize (omega-form? root source extended))
           (when source (hash-set! extended (source-binding-id source) #t))
           (check-f root environment source normalize omega-reference)]
          [else (check-f root environment source)]))
  (define results (hasheqv))
  (define nodes (hasheqv))
  (define (collect new)
    (for ([(id judgment) (in-hash new)])
      (when (hash-has-key? nodes id) (error 'static-analysis "duplicate source classification"))
      (set! nodes (hash-set nodes id judgment))))
  (define (infer-binding source)
    (define id (source-binding-id source))
    (define recursive? (source-binding-recursive? source))
    (define assumption (and recursive? (fresh)))
    (define context
      (if recursive?
          (hash-set environment id (binding-contract (scheme '() assumption '()) established-proof #f))
          environment))
    (define-values (body classified state)
      (infer-expression (source-binding-value source) context #:fresh fresh #:owner id #:system system
                        #:initial (initial-state) #:branches index #:self (and refine? assumption)))
    (define consistency
      (and recursive?
           (let ([obligations (or (judgment-type body) (input-obligations (judgment-inputs body) fresh))])
             (and obligations (unify assumption obligations state)))))
    (define final-state (if (solution? consistency) consistency state))
    (define final-proof
      (if (unsatisfied? consistency)
          (proof-join
           (judgment-proof body)
           (proof (map (lambda (item)
                         (problem (equation-problem-code item) (source-binding-location source) id
                                  "recursive definition must match its monomorphic self assumption"
                                  (equation-problem-expected item) (equation-problem-actual item)))
                       (unsatisfied-problems consistency)) '()))
          (judgment-proof body)))
    (define complete? (eq? (proof-status final-proof) 'established))
    (define (normalize item)
      (define inputs (judgment-inputs item))
      (judgment (apply-inferred-type final-state (judgment-type item))
                (solve-use final-state (judgment-proof item))
                (and inputs (struct-copy call-inputs inputs [type (apply-type final-state (call-inputs-type inputs))]))))
    (define final-nodes
      (for/hasheqv ([(key item) (in-hash classified)]) (values key (normalize item))))
    ;; The self assumption is local proof context. Success discharges it. On
    ;; failure, only nodes using that failed assumption lose their provisional
    ;; classification; independent literals and references keep their evidence.
    (when (and recursive? (not complete?))
      (define (invalidate-self node)
        (define children (map invalidate-self (source-node-children node)))
        (define key (source-node-id node))
        (define evidence (and refine? key (judgment-proof (hash-ref final-nodes key))))
        ;; A let reference or a guarded operator can depend on self even
        ;; when the self call belongs to a different subtree.
        (define depends?
          (or (and (eq? (source-node-kind node) 'reference)
                   (or (= (source-node-data node) id)
                       (and refine? (eqv? (assumed-binding index (source-node-data node)) id))))
              (and (guarded-proof? evidence)
                   (eqv? (branch-fact-assumption (guarded-proof-fact evidence)) id))
              (and (case-use? evidence) (eqv? (case-use-assumption evidence) id))
              (ormap values children)))
        ;; A selection depends on its sibling argument, even when currying
        ;; generated the enclosing application without a registry entry.
        (when (and depends? refine? (eq? (source-node-kind node) 'application))
          (define operator (source-node-id (car (source-node-children node))))
          (when (and operator (case-use? (judgment-proof (hash-ref final-nodes operator))))
            (set! final-nodes (hash-set final-nodes operator (judgment #f (proof '() (list id)) #f)))))
        (when (and depends? key)
          (define item (hash-ref final-nodes key))
          ;; A local function can capture self. Withdraw its paired input
          ;; evidence too, keeping the ordinary data input checked by is-list.
          (when (case-signature? (judgment-type item))
            (define test (case-function-test (case-function-at index node)))
            (define operands (source-node-children test))
            (define predicate (hash-ref final-nodes (source-node-id (car operands))))
            (define input (car (type-form-arguments (judgment-type predicate))))
            (set! final-nodes
                  (hash-set final-nodes (source-node-id (cadr operands))
                            (judgment input established-proof #f))))
          (set! final-nodes
                (hash-set final-nodes key
                          (judgment #f (proof-join (judgment-proof item) (proof '() (list id))) #f))))
        depends?)
      (invalidate-self (source-binding-value source)))
    (define item (normalize body))
    (values (judgment (and complete? (judgment-type item)) final-proof
                      (and (or (not recursive?) complete?) (judgment-inputs item)))
            final-nodes final-state))
  (define (visit id visiting)
    (when (memv id visiting) (error 'static-analysis "cyclic source dependency metadata"))
    (unless (hash-has-key? results id)
      (define source (hash-ref sources id (lambda () (error 'static-analysis "unknown source dependency"))))
      (for ([dependency (in-list (source-binding-dependencies source))])
        (visit dependency (cons id visiting)))
      (define-values (item classified state)
        (if explicit?
            (let-values ([(item nodes) (explicit-form (source-binding-value source) source)])
              (values item nodes #f))
            (infer-binding source)))
      (unless explicit? (advance! state))
      (define evidence (if (eq? (proof-status (judgment-proof item)) 'established)
                           established-proof (proof '() (list id))))
      (define entry
        (if explicit?
            (struct-copy judgment item [proof evidence])
            (bind-judgment item state environment #:name (source-binding-name source)
                           #:generalize? generalize? #:proof evidence)))
      (define signature (if explicit? (judgment-type entry) (binding-contract-signature entry)))
      (collect classified)
      (set! environment (hash-set environment id entry))
      (set! results (hash-set results id (definition-result source signature (judgment-proof item))))))
  (for ([source (in-list bindings)]) (visit (source-binding-id source) '()))
  (define expressions
    (for/list ([source (in-list (source-view-expressions view))])
      (define-values (item classified)
        (if explicit?
            (explicit-form source #f)
            (let-values ([(item classified state)
                          (infer-expression source environment #:fresh fresh #:system system
                                            #:initial (initial-state) #:branches index)])
              (advance! state)
              (values item classified))))
      (collect classified)
      item))
  (unless (equal? (sort (hash-keys nodes) <) (sort (map car (source-view-registry view)) <))
    (error 'static-analysis "missing source classification"))
  ;; Signatures and judgments reflect the final shared state under a
  ;; non-generalizing system; an unsolved variable stays a letter.
  (define (finalize-judgment item)
    (define inputs (judgment-inputs item))
    (judgment (and (judgment-type item) (apply-type running (judgment-type item)))
              (judgment-proof item)
              (and inputs (struct-copy call-inputs inputs [type (apply-type running (call-inputs-type inputs))]))))
  (define (finalize-definition item)
    (define signature (definition-result-signature item))
    (struct-copy definition-result item [signature (and signature (apply-scheme running signature))]))
  (define definitions (map (lambda (source) (hash-ref results (source-binding-id source))) bindings))
  (cond
    [index
     (define failed
       (for/hasheqv ([item (in-list definitions)]
                     #:unless (eq? 'established (proof-status (definition-result-proof item))))
         (values (source-binding-id (definition-result-binding item)) #t)))
     (define facts (confirmed-facts index failed))
     (values (if refine? (occurrence-analysis view definitions expressions nodes trace facts)
                 (finish definitions expressions nodes))
             facts)]
    [(or explicit? generalize?) (finish definitions expressions nodes)]
    [else
     (finish (map finalize-definition definitions) (map finalize-judgment expressions)
             (for/hasheqv ([(id item) (in-hash nodes)]) (values id (finalize-judgment item))))]))
