#lang racket/base

;; Explicit checking on the validated source tree, before fixed-point
;; lowering. Terms are indexed by the frontend's binding IDs. Type binders
;; introduce new, rigid identities in a separate lexical environment.
(require racket/list "../../lang/static-data.rkt" "inference.rkt" "proof.rkt"
         "system-f-types.rkt" "system-f-omega.rkt" "system-f-annotations.rkt"
         "system-f-library.rkt" "types.rkt" "contracts.rkt")
(provide check-f)

(define (complete? state) (eq? (proof-status state) 'established))
(define (finish type [state established-proof] [inputs #f])
  (when (and (complete? state) (not (omega-proper? type)))
    (error 'system-f "missing type for a completed judgment"))
  (judgment (and (complete? state) type) state inputs))

(define (check-f root environment [source #f] [normalize #f])
  (define owner (and source (source-binding-id source)))
  (define nodes (hasheqv))
  (define (issue code location detail [expected #f] [actual #f])
    (proof (list (problem code location owner detail expected actual)) '()))
  (define (same? left right)
    (if normalize (omega=? left right normalize) (alpha=? left right)))
  (define (check expected item at)
    (check-input expected item at issue same?))
  (define (compare expected actual at detail)
    (if (and expected actual (not (same? expected actual)))
        (issue 'TYPE_CONFLICT at detail expected actual)
        established-proof))
  (define (annotation type context [kind '*])
    (check-annotation type context kind issue normalize))

  (define (record node item)
    (define id (source-node-id node))
    (when id
      (when (hash-has-key? nodes id) (error 'system-f "duplicate source classification"))
      (set! nodes (hash-set nodes id item)))
    item)

  (define (application function argument operator operand)
    (define type (judgment-type operator))
    (define inputs (judgment-inputs operator))
    (define remaining (and (pair? inputs) (not (null? (cdr inputs))) (cdr inputs)))
    (define state (proof-join (judgment-proof operator) (judgment-proof operand)))
    (cond
      [(not type)
       (finish #f (proof-join state
                    (if (pair? inputs)
                        (check (car inputs) operand (source-node-location argument))
                        established-proof)) remaining)]
      [(eq? (omega-head type) '->)
       (define parts (omega-parts type))
       (finish (cadr parts)
               (proof-join state (check (car parts) operand (source-node-location argument)))
               remaining)]
      [else
       (finish #f (proof-join state
                    (issue 'TYPE_CONFLICT (source-node-location function)
                           (if (omega-binder type)
                               "Apply a polymorphic function to a type with type-apply first."
                               "Value application requires a function.") #f type)))]))

  (define (instantiate node operator types)
    (define type (judgment-type operator))
    (define inputs (judgment-inputs operator))
    (define var (if type (omega-binder type)
                    (and (abstract-inputs? inputs) (abstract-inputs-variable inputs))))
    (define written (source-node-data node))
    (define at (written-type-location written))
    (define argument (annotation written types (and var (type-kind var))))
    (define arg (judgment-type argument))
    (define state (proof-join (judgment-proof operator) (judgment-proof argument)))
    (cond
      [(and type (not var))
       (finish #f (proof-join state
                    (issue 'TYPE_CONFLICT (source-node-location (car (source-node-children node)))
                           "Type application requires a universal type." #f type)))]
      [else
       (define (replace universal-type)
         (define result
           (if normalize (omega-specialize universal-type arg normalize)
               (specialize universal-type arg)))
         (define gap (and normalize (unsupported-container result)))
         (when gap
           (set! state (proof-join state (issue 'UNSUPPORTED_DATA_DOMAIN at (format "~a" gap)))))
         (and (not gap) result))
       (define result (and type arg (replace type)))
       (define remaining (and arg (specialize-inputs inputs replace)))
       (finish result state remaining)]))

  ;; Gather one left-associated call. Only leading type arguments and the
  ;; first contiguous value arguments can determine a catalog instance.
  ;; Rebuild the judgments in source order, including intermediate calls.
  (define (call node child types)
    (define (type-step? step) (eq? (source-node-kind (car step)) 'type-apply))
    (define (apply-steps initial steps)
      (for/fold ([operator initial]) ([step (in-list steps)])
        (define current (car step))
        (define children (source-node-children current))
        (record current
                (if (type-step? step)
                    (instantiate current operator types)
                    (application (car children) (cadr children) operator (cdr step))))))
    (let collect ([head node] [steps '()])
      (define children (source-node-children head))
      (case (source-node-kind head)
        [(application type-apply)
         ;; A type argument's expected kind comes from its operator.
         (define operand
           (and (eq? (source-node-kind head) 'application) (child (cadr children))))
         (collect (car children) (cons (cons head operand) steps))]
        [(builtin)
         (define row (contract-ref (source-node-data head)))
         (define count (length (scheme-variables (library-contract-signature row))))
         (define leading (takef steps type-step?))
         (define explicit (take leading (min count (length leading))))
         (define remaining (drop steps (length explicit)))
         (define operands (takef remaining (lambda (step) (not (type-step? step)))))
         (define arguments
           (for/list ([step (in-list explicit)])
             (cons (car step) (annotation (source-node-data (car step)) types))))
         (define initial (library-instance head arguments operands issue))
         (record head initial)
         (for ([step (in-list explicit)]) (record (car step) initial))
         (apply-steps initial remaining)]
        [else (apply-steps (child head) steps)])))

  ;; A nonempty list supplies the element type to the generated NIL.
  ;; Walk only the generated cons chain, never a user-written cons call.
  (define (list-group node child)
    (define (elements tail)
      (define parts (source-node-children tail))
      (define (generated? node kind data)
        (and (not (source-node-id node)) (eq? (source-node-kind node) kind)
             (eq? (source-node-data node) data)))
      (cond [(generated? tail 'builtin 'NIL) '()]
            [(and (generated? tail 'application #f)
                  (generated? (car parts) 'application #f)
                  (generated? (car (source-node-children (car parts))) 'builtin 'cons))
             (cons (cadr (source-node-children (car parts))) (elements (cadr parts)))]
            [else (error 'system-f "invalid list expansion")]))
    (define items (if (eq? (source-node-kind node) 'data-list)
                      (source-node-children node) (elements node)))
    (define results
      (for/list ([item (in-list items)])
        (cond
          [(eq? (source-node-kind item) 'splice)
           (define value (child (car (source-node-children item))))
           (define type (judgment-type value))
           (cond [(not type) value]
                 [(eq? (omega-head type) 'List)
                  (finish (car (omega-parts type)))]
                 [else (finish #f (issue 'TYPE_CONFLICT (source-node-location item)
                                         "A splice requires a List."))])]
          [else (child item)])))
    (define element (ormap judgment-type results))
    (define state
      (apply proof-join
             (for/list ([item (in-list items)] [result (in-list results)])
               (define at (source-node-location item))
               (proof-join (judgment-proof result)
                           (compare element (judgment-type result) at "list element")
                           (if (and (judgment-type result) (not (data-type? (judgment-type result))))
                               (issue 'UNSUPPORTED_DATA_DOMAIN at "list element") established-proof)))))
    (finish (and (complete? state) (constructor 'List (list element))) state))

  ;; System F retains consecutive value inputs up to a returned
  ;; universal. A returned constructor abstraction also fixes the
  ;; kind of a later argument, even if it has no proved result.
  (define (constructor-inputs? inputs)
    (and (abstract-inputs? inputs)
         (or (kind-arrow? (type-kind (abstract-inputs-variable inputs)))
             (constructor-inputs? (abstract-inputs-inputs inputs)))))

  (define (walk node terms types)
    (define data (source-node-data node))
    (define children (source-node-children node))
    (define (child n) (walk n terms types))
    (define result
      (case (source-node-kind node)
        [(literal) (finish (constructor data '()))]
        [(reference) (hash-ref terms data)]
        [(lambda)
         (define written (parameter-node-annotation node))
         (define input
           (if written (annotation written types)
               (finish #f (issue 'MISSING_ANNOTATION (parameter-node-parameter-location node)
                                "Give this parameter a type with (: name type)."))))
         (define body (walk (car children) (hash-set terms data input) types))
         (define state (proof-join (judgment-proof input) (judgment-proof body)))
         (define more (judgment-inputs body))
         (finish (and (complete? state) (omega-arrow (judgment-type input) (judgment-type body))) state
                 (cons (judgment-type input)
                       (if (or (pair? more) (constructor-inputs? more)) more '())))]
        [(type-lambda)
         (define binder (check-type-binder data issue normalize))
         (define var (judgment-type binder))
         (define body (walk (car children) terms (hash-set types (written-type-name data) binder)))
         (finish (and var (judgment-type body) (omega-forall var (judgment-type body)))
                 (proof-join (judgment-proof binder) (judgment-proof body))
                 ;; Even a body without a result or known inputs fixes
                 ;; the kind required by the next type application.
                 (and var (abstract-inputs var (judgment-inputs body))))]
        [(application type-apply builtin) (call node child types)]
        [(let)
         (define initial (child (car children)))
         (define body (walk (cadr children) (hash-set terms data initial) types))
         (finish (judgment-type body) (proof-join (judgment-proof initial) (judgment-proof body))
                 (judgment-inputs body))]
        [(data-list) (list-group node child)]
        [(group)
         (if (and (eq? data 'list) (eq? (source-node-kind (car children)) 'application))
             (list-group (car children) child)
             (child (car children)))]
        [else (error 'system-f "unsupported source node")]))
    (if (memq (source-node-kind node) '(application type-apply builtin))
        result (record node result)))

  (define (monomorphic? type)
    ;; A closed normal form with no quantifier contains only
    ;; saturated constructors. Both sides of an arrow can share a type.
    (define seen (make-hasheq))
    (define (visit t)
      (hash-ref! seen t
        (lambda () (and (constructor? t) (andmap visit (constructor-arguments t))))))
    (visit type))
  (define (check-recursive)
    (define self
      (if (recursive-binding? source)
          (annotation (recursive-binding-annotation source) (hasheq))
          (finish #f (issue 'MISSING_ANNOTATION (source-binding-location source)
                            "Give the recursive name a closed type with (: name type)."))))
    (define assumption
      (if (and (judgment-type self) (not (monomorphic? (judgment-type self))))
          (finish #f (issue 'UNSUPPORTED_CONTRACT (source-binding-location source)
                           "A recursive signature must contain no forall."))
          self))
    (define expected (judgment-type assumption))
    (define body (walk root (hash-set environment owner assumption) (hasheq)))
    (define location (source-binding-location source))
    (define state
      (proof-join (judgment-proof assumption) (judgment-proof body)
                  (if (judgment-type body)
                      (compare expected (judgment-type body) location "recursive definition")
                      (check expected body location))))
    ;; Recheck without a failed assumption. This also withdraws evidence
    ;; through local aliases of self, which a lexical tree walk would miss.
    (when (and expected (not (complete? state)))
      (set! nodes (hasheqv))
      (walk root (hash-set environment owner (finish #f (proof '() (list owner)))) (hasheq)))
    (finish expected state))

  (define result
    (if (and source (source-binding-recursive? source))
        (check-recursive)
        (walk root environment (hasheq))))
  (values result nodes))
