#lang racket/base

(require rackunit "../lang/macro-expansion.rkt")

(define (source value) (datum->syntax #f value))
(define (prepare forms [base empty-scope]) (prepare-macros (map source forms) base))
(define (at stx . path)
  (for/fold ([item stx]) ([index (in-list path)])
    (list-ref (syntax->list item) index)))
(define (inspect u call [scope (macro-unit-scope u)])
  (expand-macros u (source call) (lambda (result env descend) (values result env)) scope))
(define (plain stx env descend)
  (define items (syntax->list stx))
  (if items (map descend items) (syntax-e stx)))

(test-case "literal identity includes value bindings, keywords and unbound names"
  (define tag (source 'tag))
  (define u
    (prepare '((define-syntax pick
                 (syntax-rules (tag otherwise later)
                   ((_ tag) 1) ((_ otherwise) 2) ((_ later) 3) ((_ _) 4)))
               (define-syntax later (syntax-rules () ((_) 7))))
             (bind-name empty-scope tag)))
  (define home (macro-unit-scope u))
  (define (pick name scope) (expand-macros u (source (list 'pick name)) plain scope))
  (for ([name '(tag otherwise later)] [result '(1 2 3)])
    (check-equal? (pick name home) result)
    (check-equal? (pick name (bind-name home (source name))) 4))
  (check-equal? (pick 'other home) 4)
  (check-equal? (pick 'alias (bind-name home (source 'alias) (binding-of home tag))) 1)
  (check-equal? (pick '(later) home) 4))

(test-case "a temporary cannot capture the caller, a caller cannot capture a helper"
  (define base (bind-name empty-scope (source 'zero?)))
  (define u
    (prepare '((define-syntax if-zero
                 (syntax-rules ()
                   ((_ test yes no) (let ((tmp test)) (if (zero? tmp) yes no)))))) base))
  (define local
    (bind-name (bind-name (macro-unit-scope u) (source 'tmp)) (source 'zero?)))
  (define (one)
    (define-values (stx env) (inspect u '(if-zero 0 tmp 9) local))
    (define binder (at stx 1 0 0))
    (define inner (bind-name env binder))
    (check-eq? (binding-of inner (at stx 2 1 1)) (binding-of inner binder))
    (check-eq? (binding-of inner (at stx 2 2)) (binding-of local (source 'tmp)))
    (check-not-eq? (binding-of inner binder) (binding-of inner (at stx 2 2)))
    (check-eq? (binding-of inner (at stx 2 1 0)) (binding-of base (source 'zero?)))
    (check-not-eq? (binding-of inner (at stx 2 1 0)) (binding-of local (source 'zero?)))
    binder)
  (check-false (bound-identifier=? (one) (one)))
  (define hidden (bind-name local (source 'if-zero)))
  (check-equal? (expand-macros u (source '(if-zero 1)) plain hidden) '(if-zero 1)))

(test-case "a supplied binder scopes only over the supplied body and cannot bind a free helper"
  (define u (prepare '((define-syntax bind-one
                         (syntax-rules () ((_ (x v) body) (let ((x v)) (helper body))))))))
  (define caller (bind-name (macro-unit-scope u) (source 'helper)))
  (define (one)
    (define-values (stx env)
      (inspect u '(bind-one (helper (add helper 1)) (add helper 2)) caller))
    (define name (at stx 1 0 0))
    (define body (bind-name env name))
    (check-eq? (binding-of env (at stx 1 0 1 1)) (binding-of caller (source 'helper)))
    (check-eq? (binding-of body (at stx 2 1 1)) (binding-of body name))
    (check-not-eq? (binding-of body name) (binding-of caller (source 'helper)))
    (check-false (binding-of body (at stx 2 0)))
    (binding-of body name))
  (check-not-eq? (one) (one)))

(test-case "generated and caller type variables remain distinct under type-lambda and forall"
  (define u (prepare '((define-syntax wrap
                         (syntax-rules () ((_ body) (type-lambda (a) body))))
                       (define-syntax rigid
                         (syntax-rules () ((_ t) (lambda ((: k (forall (a) (-> t a)))) k)))))))
  (define outer (bind-name empty-scope (source 'a)))
  (define-values (wrapped terms) (inspect u '(wrap (lambda ((: x a)) x))))
  (define inside (bind-name outer (at wrapped 1 0)))
  (check-eq? (binding-of inside (at wrapped 2 1 0 2)) (binding-of outer (source 'a)))
  (check-not-eq? (binding-of inside (at wrapped 1 0)) (binding-of outer (source 'a)))
  (define-values (rigid ignored) (inspect u '(rigid a)))
  (define universal (at rigid 1 0 2))
  (define inner (bind-name outer (at universal 1 0)))
  (check-eq? (binding-of inner (at universal 2 1)) (binding-of outer (source 'a)))
  (check-eq? (binding-of inner (at universal 2 2)) (binding-of inner (at universal 1 0)))
  (check-not-eq? (binding-of inner (at universal 2 1)) (binding-of inner (at universal 2 2))))

(test-case "nested generated calls use forward references despite a shadowing caller"
  (define u
    (prepare '((define-syntax twice (syntax-rules () ((_ x) (inc (inc x)))))
               (define-syntax inc (syntax-rules () ((_ x) (add x 1))))
               (define-syntax keep (syntax-rules () ((_ x _) x)))
               (define-syntax loop (syntax-rules () ((_) (loop)))))))
  (define local (bind-name (macro-unit-scope u) (source 'inc)))
  (check-equal? (expand-macros u (source '(twice 5)) plain local) '(add (add 5 1) 1))
  (check-equal? (expand-macros u (source '(twice (inc 0))) plain local)
                '(add (add (inc 0) 1) 1))
  (check-equal? (expand-macros u (source '(keep (inc 1) (loop))) plain) '(add 1 1)))

(test-case "each repeated binder has an independent identity and shadows a definition"
  (define outer (bind-name empty-scope (source 'x)))
  (define u
    (prepare '((define-syntax functions
                 (syntax-rules () ((_ y ...) (list (lambda (x) (list x y)) ...))))) outer))
  (define-values (stx env) (inspect u '(functions x x)))
  (define names
    (for/list ([fn (in-list (cdr (syntax->list stx)))])
      (define binder (at fn 1 0))
      (define inner (bind-name env binder))
      (check-eq? (binding-of inner (at fn 2 1)) (binding-of inner binder))
      (check-eq? (binding-of inner (at fn 2 2)) (binding-of outer (source 'x)))
      (check-not-eq? (binding-of inner binder) (binding-of outer (source 'x)))
      (binding-of inner binder)))
  (check-not-eq? (car names) (cadr names)))

(test-case "a generated binder survives passing its body through a second macro"
  (define u
    (prepare '((define-syntax protect (syntax-rules () ((_ x) (lambda (t) (pair-up t x)))))
               (define-syntax pair-up (syntax-rules () ((_ x y) (list x y)))))))
  (define local (bind-name (macro-unit-scope u) (source 't)))
  (define (visit stx scope descend)
    (define items (syntax->list stx))
    (cond
      [(identifier? stx) (binding-of scope stx)]
      [(eq? (syntax-e (car items)) 'lambda)
       (define binder (at stx 1 0))
       (define inner (bind-name scope binder))
       (cons (binding-of inner binder) (descend (at stx 2) inner))]
      [else (map descend (cdr items))]))
  (define bindings (expand-macros u (source '(protect t)) visit local))
  (check-eq? (car bindings) (cadr bindings))
  (check-not-eq? (car bindings) (caddr bindings))
  (check-eq? (caddr bindings) (binding-of local (source 't))))
