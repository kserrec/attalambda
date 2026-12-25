#lang racket/base

(require rackunit "../runner/static/system-f-types.rkt" "../runner/static/system-f-omega.rkt")

(define rat (omega-constant 'Rat))
(define bool (omega-constant 'Bool))
(define lists (omega-constant 'List))
(define options (omega-constant 'Option))
(define maps (omega-constant 'Map))
(define unary (kind-arrow '* '*))
(define higher (kind-arrow unary '*))
(define a (omega-variable '*))
(define b (omega-variable '*))
(define f (omega-variable unary))
(define h (omega-variable higher))

(test-case "kinded constructors share saturated System F representations"
  (for ([name '(Rat Bool Char Byte String Unit Error Symbol)])
    (check-equal? (omega-constant name) (constructor name '())))
  (for ([name '(List Option Result)])
    (define op (omega-constant name))
    (check-equal? (type-kind op) unary)
    (check-equal? (type-apply op a) (constructor name (list a))))
  (check-equal? (type-kind maps) (kind-arrow '* unary))
  (define partial (type-apply maps rat))
  (check-equal? (type-kind partial) unary)
  (check-equal? (type-apply partial bool) (constructor 'Map (list rat bool)))
  (check-equal? (omega-forall a (omega-arrow a a)) (universal a (f-arrow a a)))
  (check-exn exn:fail:contract? (lambda () (constructor 'List '())))
  (check-exn exn:fail:contract? (lambda () (constructor 'List (list f)))))

(test-case "higher-order inputs, partial application and rigid kinds"
  (define use-rat (type-lambda f (type-apply f rat)))
  (check-equal? (type-kind use-rat) higher)
  (check-equal? (kind->string higher) "(-> (-> * *) *)")
  (check-equal? (type-kind (type-lambda h (type-apply h f))) (kind-arrow higher '*))
  (check-equal? (type-kind (type-apply h lists)) '*)
  (check-equal? (type-kind (type-apply use-rat (type-apply maps bool))) '*)
  (check-equal? (type-kind (omega-forall f (type-apply f rat))) '*)
  (check-equal? (type-kind (type-lambda a f)) (kind-arrow '* unary))
  (check-false (f-type? (type-apply f rat)))
  (check-false (f-type? (omega-forall f rat))))

(test-case "reject malformed kinds and mismatches even in discarded operands"
  (for ([bad (list (lambda () (kind-arrow '* 'unknown))
                   (lambda () (omega-variable #f))
                   (lambda () (omega-constant 'Nat))
                   (lambda () (omega-constant '->))
                   (lambda () (omega-forall rat rat))
                   (lambda () (omega-forall a lists))
                   (lambda () (omega-arrow maps rat))
                   (lambda () (omega-arrow rat f))
                   (lambda () (type-lambda bool a))
                   (lambda () (type-lambda a #f))
                   (lambda () (type-apply a rat))
                   (lambda () (type-apply (type-apply lists a) b))
                   (lambda () (type-apply (type-lambda a rat) lists))
                   (lambda () (type-apply (type-lambda f rat) rat))
                   (lambda () (type-apply h maps))
                   (lambda () (type-apply f f)))])
    (check-exn exn:fail:contract? bad))
  (check-false (omega-well-scoped? #f))
  (check-equal? (type-kind a) '*)
  (check-equal? (type-kind f) unary))

(test-case "beta reduction under binders, inside arrows and in both application positions"
  (define id (type-lambda a a))
  (define select-rat (type-lambda f (type-apply f rat)))
  (define wrap (type-lambda a (type-apply lists (type-apply options a))))
  (define wrapped (constructor 'List (list (constructor 'Option (list rat)))))
  (check-equal? (omega-normalize (type-apply select-rat wrap)) wrapped)
  (check-equal? (omega-normalize (type-apply (type-apply (type-lambda f f) wrap)
                                            (type-apply id rat)))
                wrapped)
  (define body (omega-arrow (type-apply id b) (type-apply select-rat wrap)))
  (check-true (omega=? (omega-forall b body) (universal a (f-arrow a wrapped))))
  (check-true (omega=? (type-lambda b body) (type-lambda a (f-arrow a wrapped))))
  (check-true (omega=? (type-apply h (type-apply (type-lambda f f) options))
                       (type-apply h options)))
  (check-equal? (omega-normalize (type-apply (type-apply maps (type-apply id rat))
                                            (type-apply id bool)))
                (constructor 'Map (list rat bool))))

(test-case "eta applies to partial and saturated constructors and through an opaque head"
  (for ([op (list lists options (omega-constant 'Result) (type-apply maps bool) f)])
    (define forward (type-lambda a (type-apply op a)))
    (check-true (omega=? op forward))
    (check-true (omega=? (type-apply h op) (type-apply h forward))))
  (check-true (omega=? maps (type-lambda a (type-lambda b (type-apply (type-apply maps a) b)))))
  (check-false (omega=? (type-apply h lists) (type-apply h options)))
  (check-false (omega=? (type-lambda a (type-apply (type-apply maps a) a))
                        (type-apply maps a)))
  (define g (omega-variable (type-kind maps)))
  (define diagonal (type-lambda a (type-apply (type-apply g a) a)))
  (check-false (omega=? diagonal (type-apply g a)))
  (check-true (omega=? (type-apply diagonal bool) (type-apply (type-apply g bool) bool)))
  (check-false (omega=? (type-lambda a (f-arrow rat a)) (type-lambda a a))))

(test-case "specialization avoids capture and respects shadowing at any kind"
  (define nested (omega-forall a (omega-forall b (omega-arrow a b))))
  (define keep-b (omega-specialize nested b))
  (check-true (omega=? keep-b (universal a (f-arrow b a))))
  (check-false (omega=? keep-b (universal b (f-arrow b b))))
  (check-equal? (omega-types->strings (list keep-b)) '("(forall (b) (-> a b))"))
  (define g (omega-variable unary))
  (define keep-f (type-lambda g (type-lambda f (type-apply g (type-apply f rat)))))
  (define open (type-apply keep-f f))
  (check-true (omega=? (type-apply open lists) (type-apply f (type-apply lists rat))))
  (check-false (omega-well-scoped? (omega-normalize open)))
  (check-true (omega-well-scoped? (omega-normalize open) (list f)))
  (check-true (omega=? (omega-specialize (omega-forall f (omega-forall f (type-apply f rat))) lists)
                       (omega-forall g (type-apply g rat))))
  (define poly (omega-forall f (omega-arrow (type-apply f rat) (type-apply f bool))))
  (check-equal? (omega-specialize poly lists)
                (f-arrow (type-apply lists rat) (type-apply lists bool)))
  (check-true (omega=? (omega-specialize (universal a a) poly) poly))
  (check-exn exn:fail:contract? (lambda () (omega-specialize poly rat)))
  (check-exn exn:fail:contract? (lambda () (omega-specialize (type-lambda a a) rat))))

(test-case "equality preserves free identities, binder kind and the scope of shared nodes"
  (define g (omega-variable unary))
  (check-false (omega=? f g))
  (check-false (omega=? (type-apply f a) (type-apply g a)))
  (check-false (omega=? (omega-forall f rat) (omega-forall h rat)))
  (check-false (omega=? (omega-forall a rat) (omega-forall f rat)))
  (check-false (omega=? (type-lambda a a) (universal a a)))
  (check-false (omega=? (type-apply maps rat) maps))
  ;; The pair (a,b) compares equal under the first quantifiers only.
  (check-false (omega=? (f-arrow (universal a a) a) (f-arrow (universal b b) b)))
  (check-false (omega=? (universal a a) (universal b a)))
  (check-true (omega=? (omega-forall f (omega-forall h (type-apply h f)))
                       (omega-forall g (omega-forall h (type-apply h g))))))

(test-case "repeat diagnostics preserve sharing between expected and actual types"
  (define normalize (make-omega-normalizer))
  (check-true (omega-diagnostic=? a (f-arrow a b) b (f-arrow b a) normalize))
  (check-false (omega-diagnostic=? a (f-arrow a b) b (f-arrow a b) normalize))
  (check-false (omega-diagnostic=? a #f #f b normalize))
  (check-false (omega-diagnostic=? a #f (omega-forall b b) #f normalize))
  (check-false (omega-diagnostic=? #f (omega-forall b b) #f a normalize))
  (check-false (omega=? a b normalize)))

(test-case "display normalizes applications and keeps free names distinct in one report"
  (define t (omega-forall f (omega-arrow (type-apply f a) (type-apply f bool))))
  (define terms
    (list t (type-lambda f (type-apply f b)) (type-apply maps rat)
          (type-apply h (type-lambda a (type-apply lists a))) (omega-constant 'Symbol)))
  (define expected
    '("(forall ((: d (-> * *))) (-> (d a) (d Bool)))"
      "(lambda ((: d (-> * *))) (d b))" "(Map Rat)" "(c List)" "(Symbol)"))
  (check-equal? (omega-types->strings terms) expected)
  (check-equal? (omega-types->strings terms) expected)
  (check-equal? (omega-types->strings (list (type-lambda a (f-arrow a a))))
                '("(lambda (a) (-> a a))")))

(test-case "rendering visits a shared type once per scope and prints every occurrence"
  (define visits 0)
  (define leaf
    (chaperone-struct rat constructor-name
                      (lambda (_ name) (set! visits (add1 visits)) name)))
  (define-values (tree expected)
    (for/fold ([t leaf] [text "Rat"]) ([i (in-range 10)])
      (values (f-arrow t t) (format "(-> ~a ~a)" text text))))
  (check-equal? (omega-types->strings (list tree tree)) (list expected expected))
  (check-true (<= visits 2))
  (define shared (f-arrow a b))
  (check-equal? (omega-types->strings (list shared (universal a shared) (universal b shared)))
                '("(-> a b)" "(forall (c) (-> c b))" "(forall (c) (-> a c))")))

(test-case "the System F fragment agrees on scope, equality, specialization and display"
  (define c (rigid))
  (define leaves
    (append (list a b c) (map omega-constant '(Rat Bool Char Byte String Unit Error Symbol))))
  (define terms
    (append leaves
            (for*/list ([name '(List Option Result)] [x (in-list leaves)])
              (constructor name (list x)))
            (for/list ([x (in-list leaves)]) (constructor 'Map (list a x)))
            (for/list ([x (in-list leaves)]) (f-arrow x b))
            (for*/list ([x (in-list (list a b c))] [y (in-list (list a b c))])
              (universal x (f-arrow (universal y (f-arrow x y)) (universal y x))))
            (list (universal a a) (universal b b)
                  (universal a (universal a a)) (universal b (universal c c)))))
  (define normalize (make-omega-normalizer))
  (check-equal? (omega-types->strings terms normalize) (f-types->strings terms))
  (check-equal? (omega-types->strings (for/list ([i (in-range 30)]) (rigid)))
                (f-types->strings (for/list ([i (in-range 30)]) (rigid))))
  (for ([x (in-list terms)])
    (check-eq? (normalize x) x)
    (for ([scope (list '() (list a b) leaves)])
      (check-equal? (omega-well-scoped? x scope) (well-scoped? x scope)))
    (for ([y (in-list terms)])
      (check-equal? (omega=? x y normalize) (alpha=? x y))
      (when (universal? x)
        (check-true (alpha=? (omega-specialize x y normalize) (specialize x y)))))))

(test-case "duplicating a type shares work inside a reduction and across a single check"
  (define dup (type-lambda a (f-arrow a a)))
  (define source
    (for/fold ([t rat]) ([i (in-range 64)]) (type-apply dup t)))
  (define normalize (make-omega-normalizer))
  (define answer (normalize source))
  (check-eq? answer (normalize source))
  (check-true (omega=? answer (omega-normalize source)))
  (check-true (omega-well-scoped? answer))
  ;; Follow one path. An expanded tree would contain 2^64 leaf occurrences.
  (define leaf
    (for/fold ([t answer]) ([i (in-range 64)])
      (check-eq? (constructor-name t) '->)
      (define args (constructor-arguments t))
      (check-eq? (car args) (cadr args))
      (car args)))
  (check-eq? leaf rat)
  ;; Distinct applications of the same function to the same argument.
  (define pair (normalize (omega-arrow (type-apply dup rat) (type-apply dup rat))))
  (check-eq? (car (constructor-arguments pair)) (cadr (constructor-arguments pair))))

(test-case "breaks during substitution and comparison leave no partial answer"
  (define normalize (make-omega-normalizer))
  (define stop? #t)
  ;; Substitution reads the inner head. Checking the outer eta rule
  ;; and collecting free variables do not. No race against a timer.
  (define inner
    (chaperone-struct
     (f-arrow a a) constructor-name
     (lambda (_ name)
       (when stop?
         (set! stop? #f)
         (break-thread (current-thread))
         (sleep 0))
       name)))
  (define source (type-apply (type-lambda a (f-arrow a inner)) rat))
  (check-exn exn:break? (lambda () (normalize source)))
  (check-equal? (normalize source) (f-arrow rat (f-arrow rat rat)))
  (set! stop? #t)
  (check-exn exn:break? (lambda () (omega=? inner (f-arrow a a) normalize)))
  (check-true (omega=? inner (f-arrow a a) normalize))
  (check-false (omega=? inner (f-arrow a b) normalize)))

(test-case "normal forms are shared and unused type operands need no reduction"
  (define normalize (make-omega-normalizer))
  (define t (omega-forall f (type-apply f (type-apply (type-lambda b b) a))))
  (define result (normalize t))
  (check-eq? result (normalize result))
  (check-true (omega=? result (omega-forall f (type-apply f a))))
  (define visits 0)
  (define observed
    (chaperone-struct (f-arrow a a) constructor-arguments
                      (lambda (_ args) (set! visits (add1 visits)) args)))
  (define argument (type-apply (type-lambda a observed) rat))
  (check-eq? (normalize (type-apply (type-lambda b bool) argument)) bool)
  (check-equal? visits 0)
  (check-equal? (normalize argument) (f-arrow rat rat))
  (check-true (positive? visits)))
