#lang racket/base

;; Explicit checking on the validated source tree, before fixed-point
;; lowering. Terms are indexed by the frontend's binding IDs. Type binders
;; introduce new, rigid identities in a separate lexical environment.
(require racket/list "../../lang/static-data.rkt" "inference.rkt" "proof.rkt"
         "system-f-types.rkt")
(provide check-f)

(define (complete? state) (eq? (proof-status state) 'established))
(define (finish type [state established-proof] [inputs #f])
  (when (and (complete? state) (not (f-type? type)))
    (error 'system-f "missing type for a completed judgment"))
  (judgment (and (complete? state) type) state inputs))

(define (check-f root environment [source #f])
  (define owner (and source (source-binding-id source)))
  (define nodes (hasheqv))
  (define (issue code location detail [expected #f] [actual #f])
    (proof (list (problem code location owner detail expected actual)) '()))
  (define (compare expected actual at detail)
    (if (and expected actual (not (alpha=? expected actual)))
        (issue 'TYPE_CONFLICT at detail expected actual)
        established-proof))
  (define (annotation type context)
    (define name (written-type-name type))
    (define args (written-type-arguments type))
    (cond
      [(type-variable-name? name)
       (hash-ref context name
                 (lambda ()
                   (finish #f (issue 'TYPE_CONFLICT (written-type-location type)
                                     (format "Unbound type variable ~s." name)))))]
      [(eq? name 'forall)
       (define var (rigid))
       (define body (annotation (cadr args)
                                (hash-set context (written-type-name (car args)) (finish var))))
       (finish (and (judgment-type body) (universal var (judgment-type body)))
               (judgment-proof body))]
      [else
       (define parts (map (lambda (part) (annotation part context)) args))
       (define state (apply proof-join (map judgment-proof parts)))
       (finish (and (complete? state) (constructor name (map judgment-type parts))) state)]))

  (define (record node item)
    (define id (source-node-id node))
    (when id
      (when (hash-has-key? nodes id) (error 'system-f "duplicate source classification"))
      (set! nodes (hash-set nodes id item)))
    item)

  (define (application function argument operator operand)
    (define type (judgment-type operator))
    (define state (proof-join (judgment-proof operator) (judgment-proof operand)))
    (cond
      [(not type) (finish #f state)]
      [(and (constructor? type) (eq? (constructor-name type) '->))
       (define parts (constructor-arguments type))
       (finish (cadr parts)
               (proof-join state (compare (car parts) (judgment-type operand)
                                          (source-node-location argument) "application argument")))]
      [else
       (finish #f (proof-join state
                    (issue 'TYPE_CONFLICT (source-node-location function)
                           (if (universal? type)
                               "Apply a polymorphic function to a type with type-apply first."
                               "Value application requires a function.") #f type)))]))

  (define (instantiate node operator argument)
    (define type (judgment-type operator))
    (define state (proof-join (judgment-proof operator) (judgment-proof argument)))
    (cond [(and type (not (universal? type)))
           (finish #f (proof-join state
                        (issue 'TYPE_CONFLICT (source-node-location node)
                               "Type application requires a universal type." #f type)))]
          [else (finish (and (complete? state) (specialize type (judgment-type argument))) state)]))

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
         (finish (and (complete? state) (f-arrow (judgment-type input) (judgment-type body))) state)]
        [(type-lambda)
         (define var (rigid))
         (define body (walk (car children) terms (hash-set types (written-type-name data) (finish var))))
         (finish (and (judgment-type body) (universal var (judgment-type body))) (judgment-proof body))]
        [(type-apply) (instantiate (car children) (child (car children)) (annotation data types))]
        [(application)
         (application (car children) (cadr children) (child (car children)) (child (cadr children)))]
        [(let)
         (define initial (child (car children)))
         (define body (walk (cadr children) (hash-set terms data initial) types))
         (finish (judgment-type body) (proof-join (judgment-proof initial) (judgment-proof body))
                 (judgment-inputs body))]
        [(group) (child (car children))]
        [else (error 'system-f "unsupported source node")]))
    (record node result))

  (define (monomorphic? type)
    (and (constructor? type) (andmap monomorphic? (constructor-arguments type))))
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
    (define state (proof-join (judgment-proof assumption) (judgment-proof body)
                              (compare expected (judgment-type body) (source-binding-location source)
                                       "recursive definition")))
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
