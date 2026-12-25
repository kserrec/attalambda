#lang racket/base

(require rackunit racket/list racket/string "helpers/omega-analysis.rkt" "helpers/omega-source.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/inference.rkt" "../runner/static/proof.rkt"
         "../runner/static/system-f-annotations.rkt" "../runner/static/system-f-library.rkt"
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

(test-case "computed types preserve independent gaps and ignore discarded data arguments"
  (define (issues type)
    (check-summary-problems (summary (format "(lambda ((: x ~a)) x)" type))))
  (for ([type '("(-> (List Error) ((lambda (a) a) missing))"
                "(-> ((lambda (a) (List a)) Error) missing)"
                "(forall (b) (-> (List b) ((lambda (a) a) missing)))")])
    (check-equal? (map problem-code (issues type))
                  '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT) type))
  (for ([type '("(-> ((lambda (a) (List a)) Error) (Option Error))"
                "((lambda (a) (-> (List a) (Option a))) Error)")])
    (check-equal? (map problem-detail (issues type)) '("List" "Option") type))
  (for ([arg '("(List Error)" "(-> (List Error) (Option Error))"
               "((lambda (a) (List a)) Error)")])
    (check-equal? (issues (format "((lambda (a) Rat) ~a)" arg)) '() arg)))

(test-case "the two Map spellings retain the same independent data obligations"
  (for* ([key '("Error" "missing" "Bool")] [value '("Error" "missing" "Bool")])
    (define (report pattern)
      (define t (format pattern key value))
      (define text (format "(lambda ((: x ~a)) x)" t))
      (map problem-detail (check-summary-problems (summary text))))
    (check-equal? (report "((Map ~a) ~a)") (report "(Map ~a ~a)"))))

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

(test-case "alternating type and value arguments retain their independent obligations"
  (define (pending binder)
    (format "(def p (: n Rat) = (type-lambda ~a (lambda ((: x a)) (head (list 1)))))
             (def q = (p 7)) " binder))
  (for ([binder '("(a)" "((: a *))")])
    (define prefix (pending binder))
    (for ([use '("(type-apply q List)" "((type-apply q ((lambda (b) b) Rat)) TRUE)")])
      (check-equal? (codes (string-append prefix use))
                    '(UNREPRESENTED_ERROR_ALTERNATIVE TYPE_CONFLICT) use))
    (check-status (string-append prefix "((type-apply q ((lambda (b) b) Rat)) 7)") 'partial))
  (define nested
    "(def p (: n Rat) = (type-lambda (a) (lambda ((: x a))
       (type-lambda ((: F (-> * *))) (head (list 1))))))
     (def g = (type-apply (p 7) Rat)) ")
  (for ([use '("(type-apply (g 7) Rat)" "(type-apply (g TRUE) List)" "(type-apply g List)")])
    (check-equal? (codes (string-append nested use))
                  '(UNREPRESENTED_ERROR_ALTERNATIVE TYPE_CONFLICT) use))
  (check-status (string-append nested "(type-apply (g 7) List)") 'partial))

(test-case "incomplete polymorphic values still require matching binders and callback inputs"
  (define incomplete "(type-lambda ((: F (-> * *))) (head (list 1)))")
  (for ([template '("(~a 42)" "(add ~a 1)" "(type-apply ~a Rat)")])
    (check-status (format template incomplete) 'fail))
  (define use "(def use (: f (forall ((: F (-> * *))) (-> (F Rat) Rat))) = 7) ")
  (define (callback binder type)
    (format "~a(use (type-lambda (~a) (lambda ((: x ~a)) (head (list 1)))))" use binder type))
  (check-status (callback "(: a *)" "a") 'fail)
  (check-status (callback "(: G (-> * *))" "(G Bool)") 'fail)
  (check-status (callback "(: G (-> * *))" "(G Rat)") 'partial)
  (check-status (string-append use "(use " incomplete ")") 'partial))

(test-case "a known function type keeps input constraints after an unproved operand"
  (define (call arg)
    (format "(lambda ((: f (-> Rat (forall ((: F (-> * *))) (-> (F Rat) Rat)))))
               ~a)" arg))
  (check-status (call "(type-apply (f (head (list 1))) Rat)") 'fail)
  (check-status (call "((type-apply (f (head (list 1))) List) TRUE)") 'fail)
  (check-status (call "((type-apply (f (head (list 1))) List) (list 7))") 'partial))

(test-case "missing lambda annotations preserve the known inputs of returned values"
  (define (returned constructor)
    (format "(lambda ((: f (forall ((: F (-> * *))) Rat)))
               (type-apply ((lambda (x) f) 7) ~a))" constructor))
  (check-equal? (codes (returned "Rat")) '(MISSING_ANNOTATION TYPE_CONFLICT))
  (check-equal? (codes (returned "List")) '(MISSING_ANNOTATION))
  (check-equal? (codes "(type-lambda ((: G (-> * *)))
                          (lambda ((: f (-> (G Rat) Rat))) ((lambda (x) f) 7 TRUE)))")
                '(MISSING_ANNOTATION TYPE_CONFLICT)))

(test-case "an unsupported specialized type leaves independent inputs usable"
  (for ([signature '("(-> Bool (F (-> Rat Rat)))" "(-> (F (-> Rat Rat)) (-> Bool Rat))")]
        [args '("" "7 ")])
    (define (call last)
      (format "(lambda ((: f (forall ((: F (-> * *))) ~a))) ((type-apply f List) ~a~a))"
              signature args last))
    (check-equal? (codes (call "7")) '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT))
    (check-equal? (codes (call "TRUE")) '(UNSUPPORTED_DATA_DOMAIN))))

(test-case "a missing type argument proves nothing about inputs that depend on it"
  (define (call signature argument)
    (format "((type-apply (type-lambda ((: a *)) (lambda ((: x ~a)) x))
                          (List Error)) ~a)" signature argument))
  (check-equal? (codes (call "a" "7")) '(UNSUPPORTED_DATA_DOMAIN))
  ;; The type argument cannot determine a value input, but an arrow
  ;; or forall still excludes a plain number independently of that gap.
  (for ([type '("(-> a Bool)" "(-> a (List Error))" "(forall (b) (-> a b))")])
    (check-status (call type "7") 'fail))
  (check-status (call "(-> a Bool)" "(lambda ((: z Rat)) TRUE)") 'partial)
  (check-status (call "(-> a Bool)" "(lambda ((: z Rat)) 7)") 'fail)
  (check-status (call "(forall (b) (-> a b))" "(type-lambda (c) (lambda ((: z Rat)) 7))") 'fail)
  (check-equal? (codes (call "Bool" "7")) '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT))
  (check-equal? (codes (call "Bool" "TRUE")) '(UNSUPPORTED_DATA_DOMAIN)))

(test-case "generated cons and append retain the same input constraints as explicit calls"
  (define prefix "(def p = (type-lambda ((: F (-> * *))) (head (list 1)))) ")
  (for ([expr '("(cons p (list 1))" "(list p 1)" "(list 1 p)"
                "(quasiquote ((unquote p) 1))" "(quasiquote (1 (unquote-splicing p)))"
                "(quasiquote ((unquote-splicing p)))" "(append p (list 1))")])
    (check-equal? (codes (string-append prefix expr))
                  '(UNREPRESENTED_ERROR_ALTERNATIVE TYPE_CONFLICT) expr))
  (check-status (string-append prefix "(list p)") 'partial)
  (check-status (string-append prefix "(list (type-apply p List) 1)") 'partial)
  (check-status (string-append prefix "(quasiquote ((unquote-splicing (type-apply p List))))")
                'partial))

(test-case "a later constructor can expose inputs in an opaque return type"
  (define (call op arg)
    (format "(lambda ((: f (-> Rat (forall ((: F (-> * *))) (F Rat)))))
               ((type-apply (f (head (list 1))) ~a) ~a))" op arg))
  (for ([op '("(lambda (a) (-> Bool Rat))" "(lambda (a) (-> Bool a))")])
    (check-equal? (codes (call op "7")) '(UNREPRESENTED_ERROR_ALTERNATIVE TYPE_CONFLICT))
    (check-equal? (codes (call op "TRUE")) '(UNREPRESENTED_ERROR_ALTERNATIVE)))
  (check-equal? (codes (call "(lambda (a) (-> Bool (List Error)))" "7"))
                '(UNREPRESENTED_ERROR_ALTERNATIVE UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT)))

(test-case "a data gap in a result does not hide independent domains or callback inputs"
  (for ([tail '("((lambda (a) (List a)) Error)" "(List ((lambda (a) a) Error))")])
    (for ([function (list (format "(-> Bool ~a)" tail) (format "(-> ~a (-> Bool Rat))" tail))]
          [args '("" "7 ")])
      (define (call n) (format "(lambda ((: f ~a)) (f ~a~a))" function args n))
      (check-equal? (codes (call "7")) '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT))
      (check-equal? (codes (call "TRUE")) '(UNSUPPORTED_DATA_DOMAIN))))
  (define (callback input)
    (format "(lambda ((: f (forall ((: F (-> * *))) (-> (-> Bool (F (-> Rat Rat))) Rat))))
               ((type-apply f List) (lambda ((: n ~a)) 7)))" input))
  (define problems (check-summary-problems (summary (callback "Rat"))))
  (check-equal? (map problem-code problems) '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT))
  (define conflict (second problems))
  (check-equal? (list (problem-expected conflict) (problem-actual conflict))
                (map omega-constant '(Bool Rat)))
  (check-equal? (codes (callback "Bool")) '(UNSUPPORTED_DATA_DOMAIN)))

(test-case "a polymorphic callback with an unsupported result still binds its input"
  (define (invoke expected callback)
    (format "(lambda ((: f (forall ((: F (-> * *))) (-> (forall (a) (-> ~a (F Error))) Rat))))
               ((type-apply f List) ~a))" expected callback))
  (define (callback binder parameter body)
    (format "(type-lambda (~a) (lambda ((: x ~a)) ~a))" binder parameter body))
  (for ([body '("7" "(head (list 1))")])
    (check-status (invoke "Bool" (callback "b" "Rat" body)) 'fail)
    (check-status (invoke "a" (callback "b" "b" body)) 'partial)
    (check-status (invoke "a" (callback "b" "Bool" body)) 'fail)
    (check-status (invoke "Bool" (callback "(: G (-> * *))" "Bool" body)) 'fail))
  (check-equal? (codes (invoke "Bool" "7")) '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT)))

(test-case "specializing and comparing shared callback inputs visits each leaf once"
  (define (gap . args) (proof '() '(0)))
  (define project (input-shape (make-container-check #f gap)))
  (define a (omega-variable '*))
  (define unsupported (type-apply (omega-constant 'List) (omega-constant 'Error)))
  (define tree
    (for/fold ([type (omega-arrow a unsupported)]) ([i (in-range 10)])
      (omega-arrow type type)))
  (define visits 0)
  (define (substitute t)
    (set! visits (add1 visits))
    (omega-specialize t a))
  (define inputs (specialize-inputs (abstract-inputs a (list (project tree))) substitute))
  (check-equal? visits 1)
  (define comparisons 0)
  (define (same? x y)
    (set! comparisons (add1 comparisons))
    (eq? x y))
  (check-equal? (check-input (project (omega-arrow tree a))
                             (judgment #f (gap) inputs) #f gap same? omega-normalize)
                established-proof)
  (check-equal? comparisons 1))

(test-case "an explicit catalog argument retains its independent callback obligations"
  (define (branch type)
    (format "(lambda ((: n ~a)) 7)" type))
  (define (choice left right)
    (format "((type-apply if (-> Bool ((lambda (a) (List a)) Error))) TRUE ~a ~a)" left right))
  (check-equal? (codes (choice "7" "7"))
                '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT TYPE_CONFLICT))
  (check-equal? (codes (choice (branch "Rat") (branch "Bool")))
                '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT))
  (check-equal? (codes (choice (branch "Bool") (branch "Bool"))) '(UNSUPPORTED_DATA_DOMAIN))
  (define chosen (choice (branch "Bool") (branch "Bool")))
  (check-equal? (codes (format "(~a 7)" chosen)) '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT))
  (check-equal? (codes (format "(~a TRUE)" chosen)) '(UNSUPPORTED_DATA_DOMAIN))
  (check-equal? (codes (format "(def alias = ~a) (alias 7)" chosen))
                '(UNSUPPORTED_DATA_DOMAIN TYPE_CONFLICT))
  ;; A partial row's result is only a hint, even if explicitly supplied.
  (check-status "((type-apply head (-> Bool ((lambda (a) (List a)) Error)))
                   (list (lambda ((: n Bool)) 7)) 7)" 'partial)
  ;; Even a complete row cannot return a function through a variable
  ;; restricted to data. Check reduce's declared arguments only.
  (for ([result '("((lambda (a) (List a)) Error)" "((lambda (a) a) Rat)")])
    (define text
      (format "((type-apply (type-apply reduce Rat) (-> Bool ~a))
                (lambda ((: acc (-> Bool Rat)) (: x Rat)) acc)
                (lambda ((: n Bool)) 7) (list 1) 7)" result))
    (check-status text 'partial))
  (check-equal? (codes "((type-apply if ((lambda (a) (List a)) Error)) TRUE 7 7)")
                '(UNSUPPORTED_DATA_DOMAIN)))

(test-case "unrelated extensions leave earlier partial judgments alone"
  (define shared
    "(def p (: n Rat) = (type-lambda (a) (lambda ((: x a)) (head (list 1)))))
     (def q = (p 7)) ((type-apply q Rat) TRUE) ")
  (for ([extra '("" "(type-lambda ((: a *)) 1)" "(def other = (type-lambda ((: a *)) 1))")])
    (check-status (string-append shared extra) 'partial))
  (check-status (string-append shared "(type-apply q List)") 'fail)
  (check-status "((type-lambda (a) (head (list 1))) 7) (type-lambda ((: a *)) 1)" 'partial))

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

(test-case "withdrawing a recursive assumption reports each independent conflict once"
  (define (errors body)
    (codes (format "(rec (: r Rat) = (let f = ~a r))" body)))
  (for ([f '("(type-lambda ((: F (-> * *))) (lambda ((: x (F Rat))) (add x 1)))"
             "(lambda ((: x (forall ((: F (-> * *))) (F Rat)))) (add x 1))"
             "(type-lambda ((: F (-> * *)))
                (add (type-apply (type-lambda (a) (lambda ((: x (F a))) x)) Rat) 1))")])
    (check-equal? (errors f) '(TYPE_CONFLICT) f))
  (check-equal? (errors "(type-lambda ((: F (-> * *))) (lambda ((: x (F Rat))) (add x x)))")
                '(TYPE_CONFLICT TYPE_CONFLICT)))

(test-case "opening a callback during recursive rechecking preserves its type binder"
  (for ([form '("(lambda ((: g (forall ((: a *)) (-> a (List Error))))) (use g))"
                "(lambda ((: g (forall ((: a *)) (-> a Rat))))
                   (use (let z = (head (list 1)) g)))"
                "(lambda ((: g (forall ((: F (-> * *))) (forall (a) (-> a (F Error))))))
                   (use (type-apply g List)))")])
    (define text (format "(def use (: h (forall (b) (-> Bool Rat))) = 7)
                          (rec (: r Rat) = (let k = ~a r))" form))
    (check-equal? (count (lambda (code) (eq? code 'TYPE_CONFLICT)) (codes text)) 1)))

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
                "(def p (: n Rat) = (type-lambda (a) (lambda ((: x a)) (head (list 1)))))
                 ((type-apply (p 7) Rat) TRUE)"
                "((type-lambda (a) (head (list 1))) 7)"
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
