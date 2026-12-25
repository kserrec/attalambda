#lang racket/base

;; Interpret validated type syntax only in the selected explicit checker.
;; Term checking consumes proper types. A type operand may have any kind.
(require "../../lang/static-data.rkt" "system-f-types.rkt" "system-f-omega.rkt"
         "inference.rkt" "proof.rkt")
(provide extension check-annotation check-type-binder data-type? make-container-check)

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

(define (make-container-check at issue)
  (define seen (make-hasheq))
  (define (visit t)
    (hash-ref! seen t
      (lambda ()
        (define name (omega-head t))
        (cond [(and (container? name) (omega-proper? t))
               (if (data-type? t)
                   established-proof
                   (issue 'UNSUPPORTED_DATA_DOMAIN at (format "~a" name)))]
              [else (apply proof-join (map visit (omega-children t)))]))))
  visit)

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

(define (map-key type)
  (define args (written-type-arguments type))
  (and (equal? (written-type-name type) '(application))
       (eq? (written-type-name (car args)) 'Map)
       (null? (written-type-arguments (car args)))
       (cadr args)))

(define (check-annotation written context expected issue normalize [check-data? #t])
  (define extra (and (not normalize) (extension written)))
  ;; Check independent parts of a proper type separately. Inside an
  ;; application, wait for reduction: an operator may discard its argument.
  (define (walk type scope want inspect?)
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
       (define body (walk (cadr args) inner (and (eq? name 'forall) '*)
                          (and inspect? (eq? name 'forall))))
       (define build (if (eq? name 'forall) omega-forall type-lambda))
       (if (judgment-type body)
           (expect (valid (build (judgment-type variable) (judgment-type body))))
           body)]
      ;; ((Map k) v) has the same two argument locations and checks
      ;; as (Map k v). Unlike an arbitrary operator it discards neither.
      [(and (equal? name '(application)) (map-key (car args)))
       => (lambda (key) (walk (written-type 'Map at (list key (cadr args))) scope want inspect?))]
      [(equal? name '(application))
       (define operator (walk (car args) scope #f #f))
       (define fn (judgment-type operator))
       (define k (and fn (type-kind fn)))
       (define operand (walk (cadr args) scope (and (kind-arrow? k) (kind-arrow-domain k)) #f))
       (define state
         (proof-join (judgment-proof operator) (judgment-proof operand)
                     (if (and k (not (kind-arrow? k)))
                         (issue 'TYPE_CONFLICT (written-type-location (car args))
                                "Expected an operator of arrow kind, got *.")
                         established-proof)))
       (cond [(not (eq? (proof-status state) 'established)) (invalid state)]
             [else
              (define item (expect (valid (type-apply fn (judgment-type operand)))))
              (cond [(and inspect? (omega-proper? (judgment-type item)))
                     (define normal (normalize (judgment-type item)))
                     (define checked ((make-container-check at issue) normal))
                     (if (eq? (proof-status checked) 'established) (valid normal) (invalid checked))]
                    [else item])])]
      [(null? args) (expect (valid (omega-constant name)))]
      [else
       (define parts (map (lambda (arg) (walk arg scope '* inspect?)) args))
       (define state
         (apply proof-join
                (for/list ([part (in-list parts)] [arg (in-list args)])
                  (if (and inspect? (container? name) (judgment-type part)
                           (not (data-type? (judgment-type part))))
                      (issue 'UNSUPPORTED_DATA_DOMAIN (written-type-location arg) (format "~a" name))
                      (judgment-proof part)))))
       (if (eq? (proof-status state) 'established)
           (expect (valid (omega-construct name (map judgment-type parts))))
           (invalid state))]))
  (cond
    [extra (unsupported extra issue)]
    ;; A higher-kinded parameter must reject a proper type before a
    ;; data gap can hide that kind mismatch.
    [else (walk written context expected (and check-data? (not (kind-arrow? expected))))]))
