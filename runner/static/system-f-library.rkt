#lang racket/base

;; Solve catalog variables only at the resolved occurrence. No equation
;; here can constrain a rigid variable or generalize a user's definition.
(require racket/list "../../lang/static-data.rkt" "types.rkt" "contracts.rkt"
         "system-f-omega.rkt" "system-f-annotations.rkt" "proof.rkt" "inference.rkt")
(provide library-instance check-input (struct-out abstract-inputs) (struct-out annotated-input)
         type-inputs input-shape specialize-inputs)

;; A partial row contributes only its remaining inputs. A pattern can
;; constrain an outer constructor even if some of its arguments are unknown.
;; It is never a type and cannot become a verified signature.
(struct pattern (name parts) #:transparent)
(struct abstract-inputs (variable inputs) #:transparent)
(struct annotated-input (evidence domain))
;; An opaque result can become an arrow or a universal under later
;; substitution. Its only use is to recover further input constraints.
(struct opaque-result (type))
;; Keep the binder until comparison can open both callbacks with the
;; same rigid variable. The enclosed type is never a signature.
(struct universal-pattern (type))
(define (type-inputs type [domain values])
  (cond [(not type) #f]
        [(omega-binder type)
         => (lambda (v) (abstract-inputs v (type-inputs (car (omega-children type)) domain)))]
        [(eq? (omega-head type) '->)
         (define parts (omega-parts type))
         (cons (domain (car parts)) (or (type-inputs (cadr parts) domain) '()))]
        [(not (omega-head type)) (opaque-result type)]
        [else #f]))

;; Mask unsupported data, preserving a callback's independent parts.
;; The inspector and the projection both share work on repeated types.
(define (input-shape inspect)
  (define seen (make-hasheq))
  (define (domain t)
    (and t
         (hash-ref! seen t
           (lambda ()
             (cond [(eq? (proof-status (inspect t)) 'established) t]
                   [(eq? (omega-head t) '->) (pattern '-> (map domain (omega-parts t)))]
                   [(omega-binder t) (universal-pattern t)]
                   [else #f])))))
  domain)

(define (specialize-inputs inputs substitute [domain values])
  ;; All replacements here use the same outer binder and argument.
  (define variable (and (abstract-inputs? inputs) (abstract-inputs-variable inputs)))
  (define (step item)
    (cond [(omega-proper? item) (domain (substitute (omega-forall variable item)))]
          [(universal-pattern? item)
           (domain (substitute (omega-forall variable (universal-pattern-type item))))]
          [(opaque-result? item)
           (type-inputs (substitute (omega-forall variable (opaque-result-type item))) domain)]
          [(pattern? item)
           (pattern (pattern-name item) (map replace (pattern-parts item)))]
          [(abstract-inputs? item)
           (abstract-inputs (abstract-inputs-variable item)
                            (replace (abstract-inputs-inputs item)))]
          ;; The last value input can lead to another type binder.
          [(pair? item) (cons (replace (car item)) (replace (cdr item)))]
          [(null? item) '()]
          [else #f]))
  (define replace (and variable (memo step)))
  (and variable (replace (abstract-inputs-inputs inputs))))

(define (check-input expected item location issue same? normalize)
  (define (head t) (if (pattern? t) (pattern-name t) (omega-head t)))
  (define (parts t) (if (pattern? t) (pattern-parts t) (omega-parts t)))
  (define (binder t)
    (omega-binder (if (universal-pattern? t) (universal-pattern-type t) t)))
  (define (open-body t variable)
    (cond [(universal-pattern? t)
           (define project (input-shape (make-container-check location issue)))
           (project (omega-specialize (universal-pattern-type t) variable normalize))]
          [else (omega-specialize t variable normalize)]))
  (define (compare left right)
    (cond [(or (not left) (not right)) #t]
          [(or (universal-pattern? left) (universal-pattern? right))
           (define x (binder left))
           (define y (binder right))
           (and x y (equal? (type-kind x) (type-kind y))
                (compatible? (open-body left x) (open-body right x)))]
          [(or (pattern? left) (pattern? right))
           (and (eq? (head left) (head right))
                (andmap compatible? (parts left) (parts right)))]
          [else (same? left right)]))
  (define compatible? (if normalize (memo-pairs compare) compare))
  (define actual (judgment-type item))
  (define (bad domain type [detail "application argument"])
    (cond
      [(or (universal-pattern? domain) (universal-pattern? type))
       (define x (binder domain))
       (define y (binder type))
       (cond [(and x y (equal? (type-kind x) (type-kind y)))
              (bad (open-body domain x) (open-body type x) detail)]
             [else (issue 'TYPE_CONFLICT location "The callback must match its declared type binder.")])]
      ;; The two functions already agree on the arrow. Point to the
      ;; mismatched part instead of claiming an arrow is required.
      [(and normalize (or (pattern? domain) (pattern? type))
            (eq? (head domain) '->) (eq? (head type) '->))
       (for/first ([left (in-list (parts domain))] [right (in-list (parts type))]
                   [part (in-list '("callback input" "callback result"))]
                   #:unless (compatible? left right))
         (bad left right part))]
      [else
       (issue 'TYPE_CONFLICT location
              (cond [(pattern? domain)
                     (format "The argument must have type constructor ~a." (pattern-name domain))]
                    [(pattern? type)
                     (format "The callback requires type constructor ~a." (pattern-name type))]
                    [else detail])
              (and (omega-proper? domain) domain) (and (omega-proper? type) type))]))
  (cond
    [actual (if (compatible? expected actual) established-proof (bad expected actual))]
    ;; A callback with no proved result can still contradict its input
    ;; contract. Stop exactly where the audited inputs stop.
    [else
     (let loop ([type expected] [inputs (judgment-inputs item)])
       (cond [(not type) established-proof]
             [(and normalize (abstract-inputs? inputs))
              (define required (binder type))
              (define variable (abstract-inputs-variable inputs))
              (cond [(not required)
                     (issue 'TYPE_CONFLICT location "The argument is polymorphic."
                            (and (omega-proper? type) type) #f)]
                    [(not (equal? (type-kind required) (type-kind variable)))
                     (issue 'TYPE_CONFLICT location
                            (format "Expected kind ~a, got ~a."
                                    (kind->string (type-kind required))
                                    (kind->string (type-kind variable))))]
                    [else
                     ;; Compare both bodies under the same rigid identity.
                     (loop (open-body type variable) (abstract-inputs-inputs inputs))])]
             [(not (pair? inputs)) established-proof]
             [(eq? (head type) '->)
              (define args (parts type))
              (proof-join (if (compatible? (car inputs) (car args)) established-proof
                              (bad (car args) (car inputs)))
                          (loop (cadr args) (cdr inputs)))]
             [else (issue 'TYPE_CONFLICT location "The argument is a function."
                          (and (omega-proper? type) type) #f)]))]))

(define (library-instance node explicit operands issue)
  (define name (source-node-data node))
  (define at (source-node-location node))
  (define row (contract-ref name))
  (define signature (library-contract-signature row))
  (define variables (scheme-variables signature))
  (define template (scheme-type signature))
  (define arity (library-contract-arity row))
  (define-values (domains result)
    (let loop ([type template] [count arity] [inputs '()])
      (if (zero? count) (values (reverse inputs) type)
          (let ([parts (type-form-arguments type)])
            (loop (cadr parts) (sub1 count) (cons (car parts) inputs))))))
  (define continuation '())
  (define instances (make-hasheqv))
  (define state
    (if (eq? 'complete (library-contract-status row)) established-proof
        (issue (library-contract-gap-code row) at (library-contract-reason row))))
  (define (assign! id type origin)
    (unless (hash-has-key? instances id)
      (hash-set! instances id type)
      (when (and type (memv id (scheme-restricted signature)) (not (data-type? type)))
        (set! state (proof-join state (issue 'UNSUPPORTED_DATA_DOMAIN origin (format "~s" name)))))))
  (for ([entry (in-list explicit)] [id (in-list variables)])
    (define item (annotated-input-evidence (cdr entry)))
    (set! state (proof-join state (judgment-proof item)))
    ;; An unsupported explicit operand can constrain a callback,
    ;; but cannot establish a catalog instance or a data contract.
    (cond [(judgment-type item)
           (assign! id (judgment-type item) (written-type-location (source-node-data (car entry))))]
          [else
           (hash-set! instances id (annotated-input-domain (cdr entry)))
           ;; Only an unrestricted result of a complete row can
           ;; return this function. Never follow a partial row's hint.
           (when (and (eq? 'complete (library-contract-status row))
                      (type-variable? result) (= id (type-variable-id result))
                      (not (memv id (scheme-restricted signature)))
                      (judgment-inputs item))
             (set! continuation (judgment-inputs item)))]))
  (define (head type)
    (if (eq? (type-form-name type) 'Arrow) '-> (type-form-name type)))
  (define (match! expected actual location)
    (cond [(type-variable? expected) (assign! (type-variable-id expected) actual location)]
          [(eq? (head expected) (omega-head actual))
           (for ([part (in-list (type-form-arguments expected))]
                 [value (in-list (omega-parts actual))])
             (match! part value location))]))
  (for ([entry (in-list operands)] [expected (in-list domains)])
    (define item (cdr entry))
    (define actual (judgment-type item))
    (define origin (source-node-location (cadr (source-node-children (car entry)))))
    (cond [actual (match! expected actual origin)]
          [else
           (let loop ([type expected] [inputs (judgment-inputs item)])
             (when (and (pair? inputs) (type-form? type) (eq? (head type) '->))
               (when (omega-proper? (car inputs))
                 (match! (car (type-form-arguments type)) (car inputs) origin))
               (loop (cadr (type-form-arguments type)) (cdr inputs))))]))
  (for ([id (in-list variables)] [index (in-naturals 1)]
        #:unless (hash-has-key? instances id))
    (set! state (proof-join state
                  (issue 'MISSING_TYPE_ARGUMENT at
                         (format "Supply type argument ~a of ~s with type-apply." index name)))))
  (define (convert type)
    (cond [(type-variable? type) (hash-ref instances (type-variable-id type) #f)]
          [else
           (define parts (map convert (type-form-arguments type)))
           (if (andmap omega-proper? parts)
               (omega-construct (head type) parts)
               (pattern (head type) parts))]))
  (define type (and (eq? (proof-status state) 'established) (convert template)))
  (judgment type state (and (pair? domains) (append (map convert domains) continuation))))
