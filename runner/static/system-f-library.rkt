#lang racket/base

;; Solve catalog variables only at the resolved occurrence. No equation
;; here can constrain a rigid variable or generalize a user's definition.
(require racket/list "../../lang/static-data.rkt" "types.rkt" "contracts.rkt"
         "system-f-types.rkt" "proof.rkt" "inference.rkt")
(provide data-type? library-instance check-input (struct-out abstract-inputs)
         specialize-inputs)

(define (data-type? type)
  (and (constructor? type)
       (memq (constructor-name type) '(Rat Bool Char String Symbol Byte Unit List Option Result Map))
       (andmap data-type? (constructor-arguments type))))

;; A partial row contributes only its remaining inputs. A pattern can
;; constrain an outer constructor even if some of its arguments are unknown.
;; It is never a type and cannot become a verified signature.
(struct pattern (name parts) #:transparent)
(struct abstract-inputs (variable inputs) #:transparent)
(define (specialize-inputs inputs argument)
  (define (replace variable item)
    (cond [(f-type? item) (specialize (universal variable item) argument)]
          [(pattern? item)
           (pattern (pattern-name item) (map (lambda (x) (replace variable x)) (pattern-parts item)))]
          [(abstract-inputs? item)
           (abstract-inputs (abstract-inputs-variable item)
                            (replace variable (abstract-inputs-inputs item)))]
          [(list? item) (map (lambda (x) (replace variable x)) item)]
          [else #f]))
  (and (abstract-inputs? inputs) argument
       (replace (abstract-inputs-variable inputs) (abstract-inputs-inputs inputs))))

(define (compatible? expected actual)
  (cond [(or (not expected) (not actual)) #t]
        [(and (f-type? expected) (f-type? actual)) (alpha=? expected actual)]
        [(and (pattern? expected) (pattern? actual))
         (and (eq? (pattern-name expected) (pattern-name actual))
              (andmap compatible? (pattern-parts expected) (pattern-parts actual)))]
        [(pattern? expected)
         (and (constructor? actual) (eq? (pattern-name expected) (constructor-name actual))
              (andmap compatible? (pattern-parts expected) (constructor-arguments actual)))]
        [else (compatible? actual expected)]))

(define (check-input expected item location issue)
  (define actual (judgment-type item))
  (define (bad domain type)
    (issue 'TYPE_CONFLICT location
           (cond [(pattern? domain)
                  (format "The argument must have type constructor ~a." (pattern-name domain))]
                 [(pattern? type)
                  (format "The callback requires type constructor ~a." (pattern-name type))]
                 [else "application argument"])
           (and (f-type? domain) domain) (and (f-type? type) type)))
  (cond
    [actual (if (compatible? expected actual) established-proof (bad expected actual))]
    ;; A callback with no proved result can still contradict its input
    ;; contract. Stop exactly where the audited inputs stop.
    [else
     (let loop ([type expected] [inputs (judgment-inputs item)])
       (cond [(or (not type) (not (pair? inputs))) established-proof]
             [(or (and (constructor? type) (eq? (constructor-name type) '->))
                  (and (pattern? type) (eq? (pattern-name type) '->)))
              (define args (if (pattern? type) (pattern-parts type) (constructor-arguments type)))
              (proof-join (if (compatible? (car inputs) (car args)) established-proof
                              (bad (car args) (car inputs)))
                          (loop (cadr args) (cdr inputs)))]
             [else (issue 'TYPE_CONFLICT location "The argument is a function."
                          (and (f-type? type) type) #f)]))]))

(define (library-instance node explicit operands issue)
  (define name (source-node-data node))
  (define at (source-node-location node))
  (define row (contract-ref name))
  (define signature (library-contract-signature row))
  (define variables (scheme-variables signature))
  (define template (scheme-type signature))
  (define arity (library-contract-arity row))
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
    (define item (cdr entry))
    (set! state (proof-join state (judgment-proof item)))
    (assign! id (judgment-type item) (written-type-location (source-node-data (car entry)))))
  (define (head type)
    (if (eq? (type-form-name type) 'Arrow) '-> (type-form-name type)))
  (define (match! expected actual location)
    (cond [(type-variable? expected) (assign! (type-variable-id expected) actual location)]
          [(and (constructor? actual) (eq? (head expected) (constructor-name actual)))
           (for ([part (in-list (type-form-arguments expected))]
                 [value (in-list (constructor-arguments actual))])
             (match! part value location))]))
  (define domains
    (let loop ([type template] [count arity])
      (if (zero? count) '()
          (let ([parts (type-form-arguments type)])
            (cons (car parts) (loop (cadr parts) (sub1 count)))))))
  (for ([entry (in-list operands)] [expected (in-list domains)])
    (define item (cdr entry))
    (define actual (judgment-type item))
    (define origin (source-node-location (cadr (source-node-children (car entry)))))
    (cond [actual (match! expected actual origin)]
          [else
           (let loop ([type expected] [inputs (judgment-inputs item)])
             (when (and (pair? inputs) (type-form? type) (eq? (head type) '->))
               (when (f-type? (car inputs)) (match! (car (type-form-arguments type)) (car inputs) origin))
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
           (if (andmap f-type? parts)
               (constructor (head type) parts)
               (pattern (head type) parts))]))
  (define type (and (eq? (proof-status state) 'established) (convert template)))
  (judgment type state (and (pair? domains) (map convert domains))))
