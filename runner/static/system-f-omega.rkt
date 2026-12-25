#lang racket/base

;; Closed, kind-checked type syntax for the explicit checker. There is
;; no evaluator for terms here. Preserve the ordinary System F nodes
;; whenever all the children fit, including after specialization.
(require racket/list racket/string "system-f-types.rkt")
(provide (struct-out kind-arrow) kind? kind->string type-kind
         omega-proper? omega-binder omega-head omega-children omega-construct
         (rename-out [parts omega-parts])
         omega-variable omega-constant omega-arrow omega-forall
         type-lambda type-apply
         memo memo-pairs omega-normalize make-omega-normalizer omega-specialize omega=?
         omega-well-scoped? omega-independent-body omega-diagnostic=? omega-types->strings)

(struct kind-arrow (domain range) #:transparent
  #:guard (lambda (domain range who)
            (unless (and (kind? domain) (kind? range))
              (raise-arguments-error who "invalid kind" "domain" domain "range" range))
            (values domain range)))
(define (kind? k) (or (eq? k '*) (kind-arrow? k)))
(define (kind->string k)
  (if (eq? k '*) "*"
      (format "(-> ~a ~a)" (kind->string (kind-arrow-domain k))
              (kind->string (kind-arrow-range k)))))

;; Only the checked builders below construct these nodes. Cache their
;; result kinds so a shared subtree never has to be kinded again.
(struct higher (kind)) ; opaque identity, like rigid
(struct operator (variable body kind))
(struct application (function argument kind))
(struct quantified (variable body))
(struct compound (name arguments kind))

(define (known-kind t)
  (cond [(or (f-type? t) (quantified? t)) '*]
        [(higher? t) (higher-kind t)]
        [(operator? t) (operator-kind t)]
        [(application? t) (application-kind t)]
        [(compound? t) (compound-kind t)]
        [else #f]))

(define (omega-proper? t) (eq? (known-kind t) '*))

(define (type-kind t)
  (or (known-kind t) (raise-argument-error 'type-kind "type expression" t)))

(define (expect-kind who t expected)
  (define actual (type-kind t))
  (unless (equal? actual expected)
    (raise-arguments-error who "kind mismatch"
                           "expected" (kind->string expected) "actual" (kind->string actual))))

(define (omega-variable k)
  (unless (kind? k) (raise-argument-error 'omega-variable "kind?" k))
  (if (eq? k '*) (rigid) (higher k)))
(define (variable? t) (or (rigid? t) (higher? t)))
(define (binder-kind who v)
  (unless (variable? v) (raise-argument-error who "type variable" v))
  (type-kind v))

(define (omega-forall v body)
  (binder-kind 'omega-forall v)
  (expect-kind 'omega-forall body '*)
  (if (and (rigid? v) (f-type? body)) (universal v body) (quantified v body)))
(define (type-lambda v body)
  (operator v body (kind-arrow (binder-kind 'type-lambda v) (type-kind body))))

(define unary (kind-arrow '* '*))
(define (omega-constant name)
  (case name
    [(List Option Result) (compound name '() unary)]
    [(Map) (compound name '() (kind-arrow '* unary))]
    [else (constructor name '())]))

(define (build name args k)
  (if (and (eq? k '*) (andmap f-type? args))
      (constructor name args)
      (compound name args k)))

(define (omega-arrow domain range)
  (expect-kind 'omega-arrow domain '*)
  (expect-kind 'omega-arrow range '*)
  (build '-> (list domain range) '*))

;; Do not reduce here. The argument must be checked even if a later
;; beta step discards it, and an outer application may still be ill-kinded.
(define (type-apply function argument)
  (define k (type-kind function))
  (unless (kind-arrow? k)
    (raise-arguments-error 'type-apply "expected an operator" "actual" (kind->string k)))
  (expect-kind 'type-apply argument (kind-arrow-domain k))
  (define range (kind-arrow-range k))
  (if (compound? function)
      (build (compound-name function) (append (compound-arguments function) (list argument)) range)
      (application function argument range)))

;; Uniform views of the two representations. A named form contains
;; zero to two arguments. An application has an arbitrary operator.
(define (binding t)
  (cond [(operator? t) (operator-variable t)]
        [(quantified? t) (quantified-variable t)]
        [(universal? t) (universal-variable t)]
        [else #f]))
(define (body-of t)
  (cond [(operator? t) (operator-body t)]
        [(quantified? t) (quantified-body t)]
        [else (universal-body t)]))
(define (head t)
  (if (constructor? t) (constructor-name t) (compound-name t)))
(define (parts t)
  (if (constructor? t) (constructor-arguments t) (compound-arguments t)))

;; Read-only views for the checker. Higher-order variables and neutral
;; applications never have an established constructor head.
(define (omega-binder t)
  (and (or (universal? t) (quantified? t)) (binding t)))
(define (omega-head t) (and (or (constructor? t) (compound? t)) (head t)))
(define (omega-children t)
  (cond [(variable? t) '()]
        [(binding t) (list (body-of t))]
        [(application? t) (list (application-function t) (application-argument t))]
        [else (parts t)]))

;; Saturated forms in annotations and the catalog must be proper types.
(define (omega-construct name args)
  (cond [(andmap f-type? args) (constructor name args)]
        [(eq? name '->) (apply omega-arrow args)]
        [else
         (define result
           (for/fold ([fn (omega-constant name)]) ([arg (in-list args)]) (type-apply fn arg)))
         (expect-kind 'omega-construct result '*)
         result]))

;; Each table belongs to one traversal or lexical environment. Cache
;; only completed answers. A break propagates without leaving a result.
(define (memo compute)
  (define cache (make-hasheq))
  (lambda (t) (hash-ref! cache t (lambda () (compute t)))))
(define (memo-pairs compute)
  (define rows (memo (lambda (x) (memo (lambda (y) (compute x y))))))
  (lambda (x y) ((rows x) y)))

(define (make-free)
  (define free
    (memo
     (lambda (t)
       (cond [(variable? t) (list t)]
             [(binding t) => (lambda (v) (remq v (free (body-of t))))]
             [else (remove-duplicates (append-map free (omega-children t)) eq?)]))))
  free)

;; When a type argument is unavailable, only an input independent
;; of the binder can be used without instantiating it.
(define (omega-independent-body t)
  (define body (body-of t))
  (and (not (memq (omega-binder t) ((make-free) body))) body))

(define (omega-well-scoped? t [context '()])
  (and (known-kind t)
       (for/and ([v (in-list ((make-free) t))]) (and (memq v context) #t))))

;; A saturated constructor may already be a System F node. Recover
;; its final application for eta, except for the fixed binary arrow.
(define (eta v body free)
  (define candidate
    (cond [(application? body)
           (and (eq? (application-argument body) v) (application-function body))]
          [(or (compound? body) (constructor? body))
           (define args (parts body))
           (and (memq (head body) '(List Option Result Map))
                (pair? args) (eq? (last args) v)
                (if (pair? (cdr args))
                    (type-apply (omega-constant 'Map) (car args))
                    (omega-constant (head body))))]
          [else #f]))
  (if (and candidate (not (memq v (free candidate))))
      candidate
      (type-lambda v body)))

;; Fuse simultaneous substitution with strong normalization. Each
;; replacement is already normal, so lookup never re-enters it. Give
;; binders beneath a substitution new identities to prevent capture.
(define (make-omega-normalizer)
  (define free (make-free))
  (define normal (make-hasheq))
  (define beta
    (memo-pairs
     (lambda (fn arg)
       ((under (hasheq (operator-variable fn) arg)) (operator-body fn)))))
  (define (under env)
    ;; Only a walk without substitutions can reuse a normal form as is.
    (define cache (if env (make-hasheq) normal))
    (define (walk t)
      (hash-ref! cache t
                 (lambda ()
                   (define result (step t))
                   (unless (eq? t result) (hash-set! normal result result))
                   result)))
    (define (bind t v)
      (define fresh (if env (omega-variable (type-kind v)) v))
      (define descend (if env (under (hash-set env v fresh)) walk))
      (define body (descend (body-of t)))
      (if (operator? t) (eta fresh body free) (omega-forall fresh body)))
    (define (step t)
      (cond [(and (not env) (f-type? t)) t]
            [(variable? t) (if env (hash-ref env t t) t)]
            [(binding t) => (lambda (v) (bind t v))]
            [(application? t)
             (define fn (walk (application-function t)))
             (cond [(not (operator? fn)) (type-apply fn (walk (application-argument t)))]
                   [(memq (operator-variable fn) (free (operator-body fn)))
                    (beta fn (walk (application-argument t)))]
                   [else (operator-body fn)])]
            [else (build (head t) (map walk (parts t)) (type-kind t))]))
    walk)
  (under #f))

(define (omega-normalize t) ((make-omega-normalizer) t))

(define (omega-specialize type argument [normalize (make-omega-normalizer)])
  (define t (normalize type))
  (define v (omega-binder t))
  (unless v (raise-argument-error 'omega-specialize "universal type" t))
  (normalize (type-apply (type-lambda v (body-of t)) argument)))

;; A pair of shared nodes can compare differently under distinct
;; binders. Start a fresh comparison table whenever the scope changes.
(define (omega=? left right [normalize (make-omega-normalizer)])
  (define (under xs ys)
    (define same?
      (memo-pairs
       (lambda (x y)
         (cond
           [(variable? x)
            (and (variable? y)
                 (equal? (or (index-of xs x eq?) x) (or (index-of ys y eq?) y)))]
           [(binding x)
            (define a (binding x))
            (define b (binding y))
            (and b (eq? (operator? x) (operator? y))
                 (equal? (type-kind a) (type-kind b))
                 ((under (cons a xs) (cons b ys)) (body-of x) (body-of y)))]
           [(application? x)
            (and (application? y)
                 (same? (application-function x) (application-function y))
                 (same? (application-argument x) (application-argument y)))]
           [else
            (and (or (constructor? y) (compound? y))
                 (eq? (head x) (head y))
                 (= (length (parts x)) (length (parts y)))
                 (andmap same? (parts x) (parts y)))]))))
    same?)
  (and (equal? (type-kind left) (type-kind right))
       ((under '() '()) (normalize left) (normalize right))))

;; Only for identifying a repeated diagnostic at one source occurrence.
;; Specialization may have opened fresh binders between the two visits.
;; Close both sides together to preserve which variables they share.
;; Ordinary type comparison must always keep free variables rigid.
(define (omega-diagnostic=? expected actual prior-expected prior-actual normalize)
  (define (closed x y)
    ;; The arrow separates the fresh closure from a written forall,
    ;; even for a diagnostic that has only one of its two sides.
    (define pair (omega-arrow (or x y) (or y x)))
    (foldr omega-forall pair ((make-free) pair)))
  (and (eq? (not expected) (not prior-expected))
       (eq? (not actual) (not prior-actual))
       (or (and (not expected) (not actual))
           (omega=? (closed expected actual) (closed prior-expected prior-actual) normalize))))

(define (omega-types->strings types [normalize (make-omega-normalizer)])
  (define normal (map normalize types))
  (define free (make-free))
  (define variables (remove-duplicates (append-map free normal) eq?))
  (define names
    (for/hasheq ([v (in-list variables)] [index (in-naturals)])
      (values v (f-variable-name index))))
  ;; Build shared fragments, then copy the output once. Reusing a
  ;; fragment across scopes could turn a free name into a bound one.
  (define (under scope index)
    (define render
      (memo
       (lambda (t)
         (cond
           [(variable? t) (hash-ref scope t)]
           [(binding t)
            (define v (binding t))
            (define k (type-kind v))
            (define name (f-variable-name index))
            (define child (under (hash-set scope v name) (add1 index)))
            (list (if (operator? t) "(lambda (" "(forall (")
                  (if (eq? k '*) name (list "(: " name " " (kind->string k) ")"))
                  ") " (child (body-of t)) ")")]
           [(application? t)
            (list "(" (render (application-function t)) " " (render (application-argument t)) ")")]
           [else
            (define tag (head t))
            (define name (if (eq? tag 'Symbol) "(Symbol)" (symbol->string tag)))
            (if (null? (parts t)) name
                (list "(" name (for/list ([arg (in-list (parts t))]) (list " " (render arg))) ")"))]))))
    render)
  (define render (under names (length variables)))
  (map (lambda (t) (string-append* (flatten (render t)))) normal))
