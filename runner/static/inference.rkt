#lang racket/base

;; Syntax-directed inference over the trusted source view. A conditional input
;; cursor can check remaining arguments, but is never an established value type.
(require racket/list "../../lang/static-data.rkt" "types.rkt" "proof.rkt"
         "substitution.rkt" "unification.rkt" "contracts.rkt" "systems.rkt" "occurrence.rkt"
         "two-inputs.rkt")
(provide (struct-out judgment) (struct-out call-inputs) (struct-out binding-contract)
         infer-expression bind-judgment input-obligations)
(struct judgment (type proof inputs) #:transparent)
(struct call-inputs (type remaining name position) #:transparent)
(struct binding-contract (signature proof inputs) #:transparent)
(struct input-template (signature remaining name position) #:transparent)
(struct pending (value) #:mutable)
(define (current item)
  (if (pending? item) (current (pending-value item)) item))
(define (established? state) (eq? (proof-status state) 'established))
(define (arrow? type) (and (type-form? type) (eq? (type-form-name type) 'Arrow)))
(define (arrow-count type)
  (if (arrow? type) (add1 (arrow-count (cadr (type-form-arguments type)))) 0))

;; Only these remaining domains are evidence. Replace the success-hint tail,
;; preserving parameter identities and nested callback contracts verbatim.
;; The resulting shape constrains inputs; it never establishes a value type.
(define (input-obligations inputs fresh)
  (and inputs
       (let loop ([type (call-inputs-type inputs)] [remaining (call-inputs-remaining inputs)])
         (if (zero? remaining) (fresh)
             (arrow-type (car (type-form-arguments type))
                         (loop (cadr (type-form-arguments type)) (sub1 remaining)))))))

(define (signatures environment)
  (append-map
   (lambda (binding)
     (define inputs (binding-contract-inputs binding))
     (environment-schemes (or (binding-contract-signature binding)
                              (and (input-template? inputs) (input-template-signature inputs)))))
   (hash-values environment)))

;; Under a non-generalizing system the binding keeps its solved monotype open:
;; every later reference shares the same variables through the shared state.
(define (bind-judgment item state environment #:proof [proof (judgment-proof item)] #:name [name #f]
                       #:generalize? [generalize? #t])
  (define (close type)
    (if generalize? (generalize state (signatures environment) type) (scheme '() (apply-type state type) '())))
  (define inputs (judgment-inputs item))
  (cond
    [(case-signature? (judgment-type item)) (binding-contract (judgment-type item) proof #f)]
    [(established? (judgment-proof item))
     (define signature (close (judgment-type item)))
     (binding-contract signature proof
                       (or inputs (and (arrow? (scheme-type signature))
                                       (call-inputs (scheme-type signature) (arrow-count (scheme-type signature)) name 1))))]
    [else
     ;; Only the remaining audited INPUT obligations are reusable. This template
     ;; is never a value signature, and its success tail never proves an output.
     ;; Captured monomorphic variables stay tied to the substituted environment.
     (binding-contract
      #f proof
      (and inputs (input-template (close (call-inputs-type inputs))
                                  (call-inputs-remaining inputs) (call-inputs-name inputs)
                                  (call-inputs-position inputs))))]))

(define (infer-expression root [environment (hasheqv)]
                          #:fresh [fresh (make-fresh)] #:initial [initial empty-solution]
                          #:owner [owner #f] #:system [system hm-system] #:branches [index #f]
                          #:self [self #f])
  (define state initial)
  (define nodes (hasheqv))
  (define observe #f)
  (define assumption #f)
  ;; Pending calls initially contribute only a gap. Propagate changed
  ;; judgments to their parents without rewalking any source expression.
  (define tasks '())
  (define (schedule! step)
    (define observer observe)
    (define (run)
      (define saved observe)
      (set! observe observer)
      (define changed? (step))
      (set! observe saved)
      changed?)
    (set! tasks (cons run tasks)))
  (define (settle!)
    (let loop ()
      (when (for/fold ([changed? #f]) ([run (in-list (reverse tasks))])
              (or (run) changed?))
        (loop))))
  (define (before-generalization visit)
    (define saved tasks)
    (set! tasks '())
    (define result (visit))
    (settle!)
    (set! tasks saved)
    (current result))
  (define (after arguments build)
    (cond
      [(ormap pending? arguments)
       (define previous (map current arguments))
       (define result (pending (apply build previous)))
       (schedule!
        (lambda ()
          (define inputs (map current arguments))
          (and (not (andmap eq? previous inputs))
               (begin (set! previous inputs)
                      (set-pending-value! result (apply build inputs))
                      #t))))
       result]
      [else (apply build arguments)]))
  (define (finish type proof [inputs #f])
    (when (and (established? proof) (not (monotype? type)))
      (error 'static-inference "established obligation has no monotype"))
    (judgment (and (established? proof) type) proof inputs))
  (define (check-equation expected actual node detail)
    (define result (unify expected actual state))
    (cond [(solution? result)
           (when observe (observe state result expected actual node))
           (set! state result)
           established-proof]
          [else
           (proof (map (lambda (item)
                         (problem (equation-problem-code item) (source-node-location node) owner detail
                                  (equation-problem-expected item) (equation-problem-actual item)))
                       (unsatisfied-problems result)) '())]))
  (define (instantiate-here signature)
    (define-values (type next) (instantiate signature fresh state))
    (set! state next)
    type)
  (define (solved type) (and type (apply-type state type)))
  (define (residual inputs type)
    (and inputs (> (call-inputs-remaining inputs) 1)
         (call-inputs type (sub1 (call-inputs-remaining inputs))
                      (call-inputs-name inputs) (add1 (call-inputs-position inputs)))))
  (define (call-detail inputs)
    (if (and inputs (call-inputs-name inputs))
        (format "~s argument ~a" (call-inputs-name inputs) (call-inputs-position inputs))
        "application argument"))
  (define (application node function argument environment facts)
    (define signature
      (and index (branches-refine? index) (eq? 'reference (source-node-kind function))
           (binding-contract-signature (hash-ref environment (source-node-data function)))))
    (define direct? (case-signature? signature))
    (define operator (and (not direct?) (walk function environment facts)))
    ;; Only a complete conditional can have indexed branch operands.
    ;; Both arms still contribute equations to the same solution.
    (define operand (walk argument environment (and facts (enter-arm index argument facts))))
    (if direct?
        (direct-call node function argument signature operand)
        (after (list operator operand)
               (lambda (op arg) (combine node function argument op arg facts)))))
  (define (direct-call node function argument signature operand)
    (define-values (replacements next) (instantiate-cases signature fresh state))
    (set! state next)
    (define-values (yes no output) (case-types signature replacements))
    (define at (source-node-location argument))
    (define operator (pending #f))
    (record! function operator)
    (define (reject reason)
      (define failed (finish #f reason))
      (set-pending-value! operator failed)
      failed)
    (define (decide item)
      (define input (solved (judgment-type item)))
      (cond
        [(not input) (reject (judgment-proof item))]
        [(type-variable? input)
         ;; No equation mentions the output until the argument has a tag.
         (define gap
           (reject (proof (list (problem 'UNSUPPORTED_CONTRACT at owner
                                         "unknown input to a two-input function" #f #f)) '())))
         (define waiting (pending gap))
         (schedule!
          (lambda ()
            (and (eq? gap (pending-value waiting)) (type-form? (solved input))
                 (begin (set-pending-value! waiting (decide item)) #t))))
         waiting]
        [else (select input)]))
    (define (select input)
      (cond
        [(unsatisfied? (restrict-data input))
         (reject (proof (list (problem 'UNSUPPORTED_DATA_DOMAIN at owner
                                       "two-input function requires data" #f input)) '()))]
        [else
         (define tag (type-form-name input))
         (define positive? (eq? tag 'List))
         (define selected (if positive? yes no))
         (define (conflict issue [other #f])
           (if (eq? 'TYPE_CONFLICT (problem-code issue))
               (input-conflict 'TYPE_CONFLICT at owner (problem-detail issue)
                               (problem-expected issue) (problem-actual issue)
                               other (site index function) (case-signature-domain signature) positive?)
               issue))
         (define agreement
           (if (eq? tag (type-form-name selected))
               (let ([match (check-equation selected input argument (format "~s input of two-input function" tag))])
                 (proof (map conflict (proof-problems match)) '()))
               (proof (list (conflict (problem 'TYPE_CONFLICT at owner "neither input matches"
                                               (solved yes) input) (solved no))) '())))
         (cond
           [(not (established? agreement)) (reject agreement)]
           [else
            (define evidence
              (case-use '() '() (source-node-data function) (site index function)
                        (site index node) (site index argument) positive? replacements assumption))
            (set-pending-value! operator (judgment #f evidence #f))
            (finish (solved output) established-proof)])]))
    (after (list operand) decide))
  (define (combine node function argument operator operand facts)
    (define function-type (solved (judgment-type operator)))
    (define argument-type
      (solved (or (judgment-type operand) (input-obligations (judgment-inputs operand) fresh))))
    (define inherited (proof-join (judgment-proof operator) (judgment-proof operand)))
    (define inputs
      (or (judgment-inputs operator)
          (and function-type (call-inputs function-type (arrow-count function-type) #f 1))))
    (define shape (or function-type (and inputs (solved (call-inputs-type inputs)))))
    (cond
      [(arrow? shape)
       (define domain (car (type-form-arguments shape)))
       (define codomain (cadr (type-form-arguments shape)))
       (define local
         (if argument-type (check-equation domain argument-type argument (call-detail inputs)) established-proof))
       ;; The ordinary input equation runs first, including its data
       ;; restriction. A partial argument's input cursor cannot prove it.
       (define access
         (and facts (branches-refine? index) (established? local)
              (established? (judgment-proof operand)) (access-proof node facts)))
       (cond
         [access
          (set! nodes (hash-set nodes (guarded-proof-operator access) (judgment #f access #f)))
          (finish (if (memq (branch-fact-kind (guarded-proof-fact access)) '(empty err))
                      (base-type 'Error) (solved codomain))
                  established-proof)]
         [else
          (define complete (proof-join inherited local))
          (define output (solved codomain))
          (define remaining (residual inputs output))
          (finish output complete
                  (or remaining (and (established? complete) (arrow? output)
                                     (call-inputs output (arrow-count output) #f 1))))])]
      [(and function-type (type-variable? function-type))
       ;; An unproved argument still requires a callable operator; the
       ;; application's own result stays unproved through the joined proof.
       (define output (fresh))
       (define local
         (check-equation function-type (arrow-type (or argument-type (fresh)) output) node "function application"))
       (finish (solved output) (proof-join inherited local))]
      [(and function-type (not (type-variable? function-type)))
       (finish #f (proof-join inherited
                              (check-equation (arrow-type (fresh) (fresh)) function-type function "callable value")))]
      [else (finish #f inherited)]))
  (define (record! node result)
    (define id (source-node-id node))
    (when id
      (when (hash-has-key? nodes id) (error 'static-inference "duplicate expression classification"))
      (set! nodes (hash-set nodes id result)))
    result)
  (define (bind environment id variable)
    (hash-set environment id (binding-contract (scheme '() variable '()) established-proof #f)))
  (define (plain-lambda parameter body)
    (define inputs (judgment-inputs body))
    (define type
      (arrow-type (solved parameter)
                  (solved (or (judgment-type body) (input-obligations inputs fresh) (fresh)))))
    (finish type (judgment-proof body)
            (call-inputs type (if (judgment-type body) (arrow-count type)
                                  (add1 (if inputs (call-inputs-remaining inputs) 0)))
                         #f 1)))
  (define (guarded-lambda split environment facts id parameter body)
    (define whole (case-function-conditional split))
    (define second (car (source-node-children whole)))
    (define first (car (source-node-children second)))
    (define yes (case-function-yes split))
    (define no (case-function-no split))
    (define start (walk first (bind environment id parameter) facts))
    (define (infer-arm node)
      (define variable (fresh))
      (set! state (restrict-data variable state))
      (define previous observe)
      (define (visit observer)
        (set! observe observer)
        (define result (walk node (bind environment id variable) (enter-arm index node facts)))
        (set! observe previous)
        result)
      (collect-arm id variable visit previous))
    ;; Keep the captured environment and solution shared. Defer both if
    ;; argument equations until the input constraints are known.
    (define-values (positive left-input) (infer-arm yes))
    (define-values (negative right-input) (infer-arm no))
    (settle!)
    (define left (left-input))
    (define right (right-input))
    (define order (input-order (solved (arm-variable left)) (solved (arm-variable right))))
    (define inputs-proof
      (case order
        [(ordered) established-proof]
        [(reversed) (reversed-inputs owner (case-function-test split) left right solved)]
        [else
         (proof-join (check-equation parameter (arm-variable left) yes "true arm input")
                     (check-equation parameter (arm-variable right) no "false arm input"))]))
    (unless order (settle!))
    (define middle (record! second (combine second first yes start (current positive) facts)))
    (define end (combine whole second no middle (current negative) facts))
    (define result (finish (judgment-type end) (proof-join (judgment-proof end) inputs-proof)
                           (judgment-inputs end)))
    (record! whole result)
    (unless (eq? body whole) (record! body result))
    (cond
      [(not order) (plain-lambda parameter result)]
      [(not (established? (judgment-proof result))) (judgment #f (judgment-proof result) #f)]
      [else
       (define-values (signature evidence)
         (close-cases state (signatures environment) index split id left right (judgment-type result)))
       (define subject (cadr (source-node-children (case-function-test split))))
       (set! nodes (hash-set nodes (source-node-id subject)
                             (judgment (case-signature-domain signature) evidence #f)))
       (judgment signature established-proof #f)]))
  (define (walk node environment facts)
    (define kind (source-node-kind node))
    (define data (source-node-data node))
    (define children (source-node-children node))
    (define result
      (case kind
        [(literal) (finish (base-type data) established-proof)]
        [(builtin)
         (define entry (contract-ref data))
         (define type (instantiate-here (library-contract-signature entry)))
         (define complete? (eq? (library-contract-status entry) 'complete))
         (define reason
           (case (and index (branches-refine? index) data)
             [(head tail) "No guard establishes whether this List is empty. An empty List returns Error."]
             [(unwrap-ok) "No guard establishes the Result variant. Unwrapping Err returns Error."]
             [else (library-contract-reason entry)]))
         (define obligation
           (if complete? established-proof
               (proof (list (problem (library-contract-gap-code entry) (source-node-location node) owner
                                     reason #f #f)) '())))
         (finish type obligation
                 (and (positive? (library-contract-arity entry))
                      (call-inputs type (library-contract-arity entry) data 1)))]
        [(reference)
         (define binding (hash-ref environment data (lambda () (error 'static-inference "unresolved binding token"))))
         (define signature (binding-contract-signature binding))
         (define type (and (scheme? signature) (instantiate-here signature)))
         (define inputs (binding-contract-inputs binding))
         (define current-inputs
           (cond [(input-template? inputs)
                  (call-inputs (instantiate-here (input-template-signature inputs))
                               (input-template-remaining inputs) (input-template-name inputs) (input-template-position inputs))]
                 [inputs (struct-copy call-inputs inputs [type type])]
                 [else #f]))
         (if (case-signature? signature)
             (finish #f (proof (list (problem 'UNSUPPORTED_CONTRACT (source-node-location node) owner
                                              "two-input function requires a checked direct call" #f #f)) '()))
             (finish type (binding-contract-proof binding) current-inputs))]
        [(lambda)
         (define parameter (fresh))
         (define split (and facts (branches-refine? index) (case-function-at index node)))
         (if split
             (guarded-lambda split environment facts data parameter (car children))
             (after (list (walk (car children) (bind environment data parameter) facts))
                    (lambda (body) (plain-lambda parameter body))))]
        [(application) (application node (car children) (cadr children) environment facts)]
        [(let)
         (define initializer (before-generalization (lambda () (walk (car children) environment facts))))
         (define binding
           (bind-judgment initializer state environment #:generalize? (type-system-generalize? system)))
         (define body (walk (cadr children) (hash-set environment data binding) facts))
         (after (list body)
                (lambda (value)
                  (finish (judgment-type value) (proof-join (judgment-proof initializer) (judgment-proof value))
                          (judgment-inputs value))))]
        [(data-list)
         ;; Constrain every element independently against the same List
         ;; contract, even if a neighboring insertion lacks a proof.
         (define output (instantiate-here (library-contract-signature (contract-ref 'NIL))))
         (define element (car (type-form-arguments output)))
         (define proofs
           (for/list ([item (in-list children)])
             (define splice? (eq? (source-node-kind item) 'splice))
             (define operand (if splice? (car (source-node-children item)) item))
             (after (list (walk operand environment facts))
                    (lambda (value)
                      (define type
                        (solved (or (judgment-type value) (input-obligations (judgment-inputs value) fresh))))
                      (proof-join (judgment-proof value)
                                  (if type (check-equation (if splice? output element) type operand
                                                           (if splice? "List splice" "list element"))
                                      established-proof))))))
         (after proofs (lambda states (finish (solved output) (apply proof-join states))))]
        [(group) (walk (car children) environment facts)]
        [else (error 'static-inference "unsupported source node in elementary inference")]))
    (when (and facts (established? (judgment-proof (current result))))
      (case kind
        [(reference) (record-reference! index node facts)]
        [(application)
         (define subject (tested-binding index node))
         (when subject
           ;; A fresh instance cannot inherit another instance's evidence.
           (define signature (binding-contract-signature (hash-ref environment subject)))
           (when (and (scheme? signature) (null? (scheme-variables signature)))
             (enable-guard! index node)))]))
    (record! node result))
  (define result (walk root environment (and index (hasheqv))))
  (settle!)
  ;; A recursive call can independently constrain a parameter. Connect
  ;; only the audited inputs before closing the binding. Analysis still
  ;; checks the full recursive equation and discharges this assumption.
  (when (and self (pending? result) (not (judgment-type (current result))))
    (define inputs (input-obligations (judgment-inputs (current result)) fresh))
    (define linked (and inputs (unify self inputs state)))
    (when (solution? linked)
      (set! assumption owner)
      (set! state linked)
      (settle!)))
  (define (freeze entry)
    (define item (current entry))
    (define inputs (judgment-inputs item))
    (judgment (apply-inferred-type state (judgment-type item)) (solve-use state (judgment-proof item))
              (and inputs (struct-copy call-inputs inputs [type (solved (call-inputs-type inputs))]))))
  (values (freeze result)
          (for/hasheqv ([(id item) (in-hash nodes)]) (values id (freeze item))) state))
