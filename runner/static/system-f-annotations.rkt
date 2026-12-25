#lang racket/base

;; Interpret validated type syntax only in the selected explicit checker.
;; Term checking consumes proper types. A type operand may have any kind.
(require "../../lang/static-data.rkt" "system-f-types.rkt" "system-f-omega.rkt"
         "inference.rkt" "proof.rkt")
(provide check-annotation check-type-binder data-type? unsupported-container)

(define (container? name) (memq name '(List Map Option Result)))

;; Normal forms can share both sides of an arrow or a Map. Inspect each
;; distinct subtree at most once, including under opaque applications.
(define (data-type? type)
  (define seen (make-hasheq))
  (define (data? t)
    (hash-ref! seen t
      (lambda ()
        (and (constructor? t)
             (memq (constructor-name t) '(Rat Bool Char String Symbol Byte Unit List Option Result Map))
             (andmap data? (constructor-arguments t))))))
  (data? type))

(define (unsupported-container type)
  (define seen (make-hasheq))
  (define (visit t)
    (hash-ref! seen t
      (lambda ()
        (define name (omega-head t))
        (cond [(and (container? name) (omega-proper? t)) (and (not (data-type? t)) name)]
              [else (ormap visit (omega-children t))]))))
  (visit type))

(define (read-kind k)
  (if (eq? (written-kind-name k) '*) '*
      (apply kind-arrow (map read-kind (written-kind-arguments k)))))

(define (extension type)
  (define name (written-type-name type))
  (cond [(kinded-binder? type) (kinded-binder-origin type)]
        [(or (equal? name '(application)) (equal? name '(lambda))
             (and (container? name) (null? (written-type-arguments type))))
         (written-type-location type)]
        [else (ormap extension (written-type-arguments type))]))

(define (invalid state) (judgment #f state #f))
(define (valid type) (judgment type established-proof #f))
(define (unsupported at issue)
  (invalid (issue 'TYPE_CONFLICT at "This syntax requires System F omega. Use --check=system-f-omega.")))

(define (check-type-binder binder issue normalize)
  (cond [(not (kinded-binder? binder)) (valid (rigid))]
        [normalize (valid (omega-variable (read-kind (kinded-binder-kind binder))))]
        [else (unsupported (kinded-binder-origin binder) issue)]))

(define (check-annotation written context expected issue normalize)
  (define extra (extension written))
  ;; A higher-kinded parameter can reject even an ordinary System F
  ;; type. Its kind must be checked before a data gap hides the type.
  (define defer-data? (or extra (kind-arrow? expected)))
  (define (walk type scope want)
    (define name (written-type-name type))
    (define args (written-type-arguments type))
    (define at (written-type-location type))
    (define (conflict text) (invalid (issue 'TYPE_CONFLICT at text)))
    (define (expect item)
      (define value (judgment-type item))
      (if (and normalize want value (not (equal? want (type-kind value))))
          (conflict (format "Expected kind ~a, got ~a."
                            (kind->string want) (kind->string (type-kind value))))
          item))
    (cond
      [(equal? name '(Symbol)) (expect (valid (constructor 'Symbol '())))]
      [(type-variable-name? name)
       (expect (hash-ref scope name (lambda () (conflict (format "Unbound type variable ~s." name)))))]
      [(or (eq? name 'forall) (equal? name '(lambda)))
       (define param (car args))
       (define variable (check-type-binder param issue normalize))
       (define inner (hash-set scope (written-type-name param) variable))
       (define body (walk (cadr args) inner (and (eq? name 'forall) '*)))
       (define build (if (eq? name 'forall) omega-forall type-lambda))
       (if (judgment-type body)
           (expect (valid (build (judgment-type variable) (judgment-type body))))
           body)]
      [(equal? name '(application))
       (define operator (walk (car args) scope #f))
       (define fn (judgment-type operator))
       (define k (and fn (type-kind fn)))
       (define operand (walk (cadr args) scope (and (kind-arrow? k) (kind-arrow-domain k))))
       (define state
         (proof-join (judgment-proof operator) (judgment-proof operand)
                     (if (and k (not (kind-arrow? k)))
                         (issue 'TYPE_CONFLICT (written-type-location (car args))
                                "Expected an operator of arrow kind, got *.")
                         established-proof)))
       (if (eq? (proof-status state) 'established)
           (expect (valid (type-apply fn (judgment-type operand))))
           (invalid state))]
      [(null? args) (expect (valid (omega-constant name)))]
      [else
       (define parts (map (lambda (arg) (walk arg scope '*)) args))
       ;; Preserve System F's exact operand locations and independent
       ;; gaps. An operator can discard its argument, so in the extended
       ;; grammar inspect data only after the entire type has reduced.
       (define state
         (apply proof-join
                (for/list ([part (in-list parts)] [arg (in-list args)])
                  (if (and (not defer-data?) (container? name) (judgment-type part)
                           (not (data-type? (judgment-type part))))
                      (issue 'UNSUPPORTED_DATA_DOMAIN (written-type-location arg) (format "~a" name))
                      (judgment-proof part)))))
       (if (eq? (proof-status state) 'established)
           (expect (valid (omega-construct name (map judgment-type parts))))
           (invalid state))]))
  (cond
    [(and extra (not normalize)) (unsupported extra issue)]
    [else
     (define item (walk written context expected))
     (cond [(and normalize defer-data? (judgment-type item))
            (define normal (normalize (judgment-type item)))
            (define gap (and (omega-proper? normal) (unsupported-container normal)))
            (if gap
                (invalid (issue 'UNSUPPORTED_DATA_DOMAIN (written-type-location written) (format "~a" gap)))
                (valid normal))]
           [else item])]))
