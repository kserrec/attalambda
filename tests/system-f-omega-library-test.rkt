#lang racket/base

(require rackunit racket/list racket/string "helpers/omega-analysis.rkt" "helpers/omega-source.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/inference.rkt" "../runner/static/proof.rkt"
         "../runner/static/report.rkt" "../runner/static/systems.rkt"
         "../runner/static/system-f-types.rkt" "../runner/static/system-f-omega.rkt")

(test-case "the same constructor determines both sides of the callback"
  (define transform
    "(def transform =
    (type-lambda ((: F (-> * *)))
      (lambda ((: change (-> (F Rat) (F Bool))) (: xs (F Rat))) (change xs)))) ")
  (define (run op body value)
    (format "~a(def change (: xs (~a Rat)) = ~a)
             (print ((type-apply transform ~a) change ~a))" transform op body op value))
  (check-status (run "List" "(list (is-nil xs))" "(list 7)") 'full)
  (check-status (run "Option" "(some (is-some xs))" "(some 7)") 'full)
  (define result (summary (run "List" "(some (is-nil xs))" "(list 7)")))
  (check-eq? (check-summary-verdict result) 'fail)
  (define mismatch
    (findf (lambda (p) (eq? (problem-code p) 'TYPE_CONFLICT)) (check-summary-problems result)))
  (check-equal? (omega-types->strings (list (problem-expected mismatch) (problem-actual mismatch)))
                '("(-> (List Rat) (List Bool))" "(-> (List Rat) (Option Bool))")))

(test-case "catalog variables admit opaque proper types and compare normalized arguments"
  (define (choose op body)
    (format "(type-lambda ((: H (-> (-> * *) *)))
               (lambda ((: x (H List)) (: y (H ~a))) ~a))" op body))
  (for ([body '("(if TRUE x y)" "((if TRUE) x y)" "((type-apply if (H List)) TRUE x y)"
                "(cond (TRUE x) (else y))")])
    (check-status (choose "(lambda (a) (List a))" body) 'full)
    (check-status (choose "Option" body) 'fail))
  (check-status (choose "List" "(print x)") 'partial)
  (check-status (choose "List" "(list x y)") 'partial)
  (check-status (choose "Option" "(list x y)") 'fail)
  (check-status (choose "List" "(quasiquote ((unquote-splicing x)))") 'fail)
  (check-status "(type-apply NIL List)" 'fail)
  (check-equal? (result-types "(type-apply NIL ((lambda (a) (List a)) Rat))")
                '("(List (List Rat))")))

(test-case "lists, quotation and map use the computed data type"
  (define (with-xs body)
    (format "(lambda ((: xs ((lambda (a) (List a)) Rat))) ~a)" body))
  (for ([body '("(quasiquote (1 (unquote-splicing xs)))" "(cons 1 xs)"
                "(map (lambda ((: x ((lambda (a) a) Rat))) x) xs)")])
    (check-equal? (result-types (with-xs body)) '("(-> (List Rat) (List Rat))")))
  (check-status (with-xs "(list xs (list 1))") 'full)
  (check-status (with-xs "(quasiquote (TRUE (unquote-splicing xs)))") 'fail)
  (for ([arg '("(-> Rat Rat)" "(forall (b) (-> b b))" "Error")])
    (for ([body '("(List a)" "(Map a Rat)" "(Map Bool (Option a))" "(Result a)")])
      (define text (format "(lambda ((: x ((lambda (a) ~a) ~a))) x)" body arg))
      (check-equal? (codes text) '(UNSUPPORTED_DATA_DOMAIN) text))))

(test-case "substitution rechecks the whole result, even at an intermediate universal"
  (define lift
    "(def lift = (type-lambda ((: F (-> * *))) (lambda ((: x (F (-> Rat Rat)))) x))) ")
  (check-equal? (result-types (string-append lift "(type-apply lift (lambda (a) Bool))"))
                '("(-> Bool Bool)"))
  (for ([op '("List" "(lambda (a) (Option a))" "(Map Bool)")])
    (define text (format "~a(type-apply lift ~a)" lift op))
    (define result (summary text))
    (check-eq? (check-summary-verdict result) 'partial)
    (check-false (judgment-type (first (analysis-expressions (check-summary-analysis result))))))
  (define nested
    "(def f = (type-lambda ((: F (-> * *)))
                (type-lambda (a) (lambda ((: x (F a))) x))))
     (def middle = (type-apply f List)) (type-apply middle Rat)")
  (check-equal? (codes nested) '(UNSUPPORTED_DATA_DOMAIN))
  (check-status nested 'partial))

(test-case "a missing result preserves kind and input obligations through aliases"
  (check-equal? (codes "(type-apply (type-lambda ((: F (-> * *))) (head (list 1))) Rat)")
                '(UNREPRESENTED_ERROR_ALTERNATIVE TYPE_CONFLICT))
  (define pending
    "(def p = (type-lambda ((: F (-> * *)))
                (lambda ((: x (F Rat))) (head (list 1)))))
     (def q = (type-apply p List)) (def alias = q) ")
  (define ok (summary (string-append pending "(alias (list 1))")))
  (check-eq? (check-summary-verdict ok) 'partial)
  (check-equal? (hash-ref (check-summary-paths ok) 2) '(2 1 0))
  (check-equal? (codes (string-append pending "(alias 7)"))
                '(UNREPRESENTED_ERROR_ALTERNATIVE TYPE_CONFLICT))
  (check-equal? (codes (string-append pending "(map alias (list 1))"))
                '(UNREPRESENTED_ERROR_ALTERNATIVE MISSING_TYPE_ARGUMENT TYPE_CONFLICT))
  (check-equal? (codes (string-replace pending "(F Rat)" "(F (-> Rat Rat))"))
                '(UNREPRESENTED_ERROR_ALTERNATIVE UNSUPPORTED_DATA_DOMAIN)))

(test-case "a value argument can precede a constructor argument in an incomplete call"
  (define source
    "(def u = (type-lambda (a) (lambda ((: x a))
                (type-lambda ((: F (-> * *)))
                  (lambda ((: y (F a))) (head (list 1)))))))
     (def p = ((type-apply u Rat) 7)) ")
  (check-status (string-append source "((type-apply p List) (list 7))") 'partial)
  (for ([use '("(type-apply p Rat)" "((type-apply p List) TRUE)")])
    (check-equal? (codes (string-append source use))
                  '(UNREPRESENTED_ERROR_ALTERNATIVE TYPE_CONFLICT))))

(test-case "recursive assumptions are monomorphic after reduction and provisional"
  (check-status "(rec (: f ((lambda (a) (-> a a)) Rat)) (: x Rat) = (f x))" 'full)
  (check-equal? (codes "(rec (: f ((lambda (a) (-> a Rat)) (forall (b) (-> b b))))
                          (: x (forall (b) (-> b b))) = 1) f")
                '(UNSUPPORTED_CONTRACT))
  (define bad
    "(rec (: f ((lambda (a) (-> a a)) Rat)) (: x Rat) = (let g = f (if TRUE TRUE (g x))))
     (def copy = f) 1 copy")
  (define result (summary bad))
  (check-eq? (check-summary-verdict result) 'fail)
  (check-equal? (hash-ref (check-summary-paths result) 1) '(1 0))
  (define a (check-summary-analysis result))
  (for ([d (analysis-definitions a)]) (check-false (definition-result-signature d)))
  (check-equal? (map (lambda (j) (and (judgment-type j) #t)) (analysis-expressions a)) '(#t #f)))

(test-case "one validated program, four analyses, no change in erasure or expression counts"
  (define view
    (omega-view
     "(def at-seven =
    (type-lambda ((: F (-> * *)))
      (lambda ((: inject (-> Rat (F Rat)))) (inject 7))))
   (def singleton (: n Rat) = (list n))
   (def present (: n Rat) = (some n))
   (print ((type-apply at-seven List) singleton))
   (print ((type-apply at-seven Option) present))"))
  (define (check system)
    (define result (summarize-analysis (analyze-view view #:system system)))
    (list (check-summary-verdict result)
          (check-summary-definitions-checked result)
          (check-summary-expressions-checked result)
          (check-summary-expressions-total result)))
  (check-equal? (check simple-system) '(fail 3 17 19))
  (check-equal? (check hm-system) '(full 3 19 19))
  (check-eq? (first (check system-f)) 'fail)
  (check-equal? (check system-f-omega) '(full 3 22 22))
  (check-equal? (check hm-system) '(full 3 19 19)))

(test-case "System F and F omega agree on reports and every node type in the original fragment"
  (define (node-types result display-types)
    (define nodes (analysis-nodes (check-summary-analysis result)))
    (for/hash ([(id j) (in-hash nodes)])
      (define type (judgment-type j))
      (values id (and type (first (display-types (list type)))))))
  (for ([text '("(def id = (type-lambda (a) (lambda ((: x a)) x)))
                 ((type-apply id (forall (b) (-> b b))) id)"
                "(type-lambda (a) (type-lambda (b) (lambda ((: x a) (: y b)) (if TRUE x y))))"
                "(rec (: f (-> Rat Rat)) (: x Rat) = (f x)) (def alias = f) (alias TRUE)"
                "(type-lambda (a) (lambda ((: x (List a))) x))"
                "(def p = (type-apply head Bool)) (map p (list 7))"
                "(lambda (x) (let y = x (1 y)))"
                "(list (quote first) (quote second)) (quasiquote (1 (unquote-splicing (list 2))))"
                "(define-syntax twice (syntax-rules () ((_ x) (list x x))))
                 (twice (type-apply NIL Rat))")])
    (define view (omega-view text))
    (define f (summarize-analysis (analyze-view view #:system system-f)))
    (define w (summarize-analysis (analyze-view view #:system system-f-omega)))
    (check-equal? (node-types w omega-types->strings) (node-types f f-types->strings) text)
    (check-equal? (string-replace (render-report w "trial" system-f-omega)
                                  "System: system-f-omega\n" "System: system-f\n")
                  (render-report f "trial" system-f) text)))
