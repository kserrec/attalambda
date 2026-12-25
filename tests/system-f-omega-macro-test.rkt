#lang racket/base

(require rackunit racket/list
         "helpers/omega-source.rkt" "helpers/program.rkt" "helpers/expanded.rkt"
         "../lang/static-data.rkt" "../lang/macro-data.rkt"
         "../runner/source-reader.rkt" "../runner/session.rkt")

(define (child node) (car (source-node-children node)))
(define (arg type) (car (written-type-arguments type)))
(define (body type) (cadr (written-type-arguments type)))
(define (head type) (written-type-name (arg type)))
(define (name node) (written-type-name (source-node-data node)))
(define (root trace) (car (source-view-expressions (macro-view-source trace))))
(define (both trace)
  (define typed (macro-view-source trace))
  (validate-projection trace typed)
  (validate-projection trace (erase-source-view typed)))

(define wrap
  "(define-syntax wrap
     (syntax-rules ()
       ((_ T k)
        (type-lambda ((: F k))
          (lambda ((: x (T Rat))
                   (: y (F Rat))
                   (: z (forall ((: F k)) (-> (T Bool) (F Bool))))
                   (: f ((lambda ((: F k)) (-> (T Rat) (F Rat))) T)))
            x)))))")
(define (use keyword)
  (format "(type-lambda ((: F (-> * *))) (~a F (-> * *)))" keyword))

(define (check-scopes outer caller library)
  (define inner (child outer))
  (define x (child inner))
  (define y (child x))
  (define z (child y))
  (define app (parameter-node-annotation (child z)))
  (define universal (parameter-node-annotation z))
  (define fn (arg app))
  (define keys (list (name outer) (name inner) (head universal) (head fn)))
  (check-equal? (map symbol->string keys) '("F" "F" "F" "F"))
  (check-equal? (length (remove-duplicates keys eq?)) 4)
  (check-eq? (head (parameter-node-annotation x)) (name outer))
  (check-eq? (head (parameter-node-annotation y)) (name inner))
  (check-eq? (written-type-name (body app)) (name outer))
  (for ([binder (list universal fn)])
    (check-eq? (head (arg (body binder))) (name outer))
    (check-eq? (head (body (body binder))) (head binder)))
  (define copied (written-type-location (arg (parameter-node-annotation x))))
  (define introduced (written-type-location (arg (parameter-node-annotation y))))
  (define kind (written-kind-location (kinded-binder-kind (source-node-data inner))))
  (for ([at (list copied kind)])
    (check-equal? (source-location-source at) caller)
    (check-eq? (expansion-site-previous at) 'source))
  (check-equal? (source-location-source introduced) library)
  (check-false (expansion-site-previous introduced)))

(test-case "template binders cannot capture the caller's operator in any type position"
  (define trace (omega-view (string-append wrap (use "wrap"))))
  (both trace)
  (check-scopes (root trace) "types.attl" "types.attl"))

(test-case "a renamed import preserves the binding and source of each head and kind"
  (define input
    (load-program
     (list (list "main.attl"
                 (format "(module main (import (lib (rename wrap use))) (export) ~a)"
                         (use "use")))
           (list "lib.attl" (format "(module lib (import) (export wrap) ~a)" wrap)))))
  (define trace (omega-view input))
  (both trace)
  (check-scopes (root trace) "main.attl" "lib.attl"))

(test-case "a caller can supply both binder and body without capturing a free template head"
  (define trace
    (omega-view
     "(define-syntax bind (syntax-rules () ((_ T A)
         (type-lambda ((: T (-> * *))) (lambda ((: x A) (: y (F Rat))) x)))))
      (bind F (F Rat))"))
  (both trace)
  (define x (child (root trace)))
  (check-eq? (head (parameter-node-annotation x)) (name (root trace)))
  (check-eq? (head (parameter-node-annotation (child x))) 'F))

(test-case "Symbol, lambda and * are contextual even in operator position"
  (define trace
    (omega-view
     "(define-syntax id (syntax-rules () ((_ x) x)))
      (id (type-lambda ((: Symbol (-> * *)))
            (type-lambda ((: lambda (-> * *)))
              (type-lambda ((: * (-> * *)))
                (lambda ((: x (Symbol Rat)) (: y (lambda Rat)) (: z (* Rat))
                         (: w (Symbol)) (: f (lambda (a) a))) x)))))"))
  (both trace)
  (define first (root trace))
  (define second (child first))
  (define third (child second))
  (define w
    (for/fold ([p (child third)]) ([binder (list first second third)])
      (check-eq? (head (parameter-node-annotation p)) (name binder))
      (child p)))
  (check-equal? (written-type-name (parameter-node-annotation w)) '(Symbol))
  (check-equal? (written-type-name (parameter-node-annotation (child w))) '(lambda)))

(test-case "discarded and quoted types are inert while live insertions retain their owners"
  (define keep "(define-syntax keep (syntax-rules () ((_ x _) x)))")
  (define ignored "(type-lambda ((: Bad (-> *))) nothing)")
  (define live "(type-apply (type-lambda ((: F (-> * *))) 7) List)")
  (define (trace item)
    (omega-view (string-append keep "(keep " item " " ignored ")")))
  (define quoted (trace (format "(quote ~a)" ignored)))
  (both quoted)
  (check-equal? (source-view-annotations (macro-view-source quoted)) (hash))
  (define inserted (trace (format "(quasiquote ((unquote ~a)))" live)))
  (both inserted)
  (define view (macro-view-source inserted))
  (check-equal? (hash-count (source-view-annotations view)) 2)
  (check-equal? (map cadr (source-view-registry view))
                '(quasiquote type-apply type-lambda literal))
  (check-equal? (map cadr (source-view-registry (erase-source-view view)))
                '(quasiquote literal))
  (check-exn exn:fail:syntax? (lambda () (trace (format "(quasiquote ((unquote ~a)))" ignored)))))

(test-case "changing only a kind or operator cannot replace a validated projection"
  (define (trace name kind)
    (omega-view
     (format "(define-syntax m (syntax-rules () ((_ T k)
               (type-lambda ((: F k)) (lambda ((: x (T Rat))) x)))))
              (m ~a ~a)" name kind)))
  (define original (trace "List" "(-> * *)"))
  (define typed (macro-view-source original))
  (define erased (erase-source-view typed))
  (for ([other (list (trace "List" "(-> * *)") (trace "List" "*") (trace "Some" "(-> * *)"))])
    (define replacement (macro-view-source other))
    (check-exn #rx"invalid macro expansion metadata"
               (lambda () (validate-projection original replacement)))
    (define swapped (struct-copy macro-view original [source replacement]))
    (for ([projection (list typed erased)])
      (check-exn #rx"invalid macro expansion metadata"
                 (lambda () (validate-projection swapped projection)))))
  (check-exn #rx"invalid macro expansion metadata"
             (lambda () (validate-projection original
                         (struct-copy source-view erased
                                      [annotations (source-view-annotations typed)])))))

(test-case "the expansion trace must account for each captured kind location"
  (define text
    "(define-syntax m (syntax-rules () ((_ k) (type-lambda ((: F k)) 1)))) (m (-> * *))")
  (define trace (omega-view text))
  (define source (macro-view-source trace))
  (define node (root trace))
  (define binder (source-node-data node))
  (define k (kinded-binder-kind binder))
  ;; Build a structurally consistent tree whose kind reuses the term's
  ;; retained site. It must fail the independent origin check.
  (define bad
    (struct-copy kinded-binder binder
                 [kind (struct-copy written-kind k [location (source-node-location node)])]))
  (define changed
    (struct-copy source-view source
                 [expressions (list (struct-copy source-node node [data bad]))]
                 [annotations (hash (car (hash-keys (source-view-annotations source))) bad)]))
  (check-eq? (validate-source-view changed 1) changed)
  (define forms (source-buffer-forms (parse-source-buffer 'types.attl text)))
  (define forged
    (record-macro-view forms changed (macro-view-declarations trace)
                       (macro-view-uses trace) (macro-view-count trace)
                       (macro-view-emitted trace) (macro-view-retained trace)))
  (check-exn #rx"invalid macro expansion metadata" (lambda () (validate-macro-view forged forms))))

(define share
  "(define-syntax share (syntax-rules ()
     ((_ T expr)
      (type-apply (type-lambda ((: F (-> * *)))
                    (let ((t expr)) (list t t))) T))))")

(test-case "ordinary expansion matches hand erasure even for ill-kinded or unused terms"
  (for ([typed (list "(type-apply (type-lambda ((: F (-> * *))) 7) (List Rat))"
                     "(def hidden = (type-apply (stdout \"unused\") (lambda (a) (List a)))) 7"
                     "(rec (: f (forall ((: F (-> * *))) (-> (F Rat) Rat))) (: y (F Rat)) = (f y))"
                     (string-append share " (share (Map Rat) (read-line UNIT))"))]
        [plain '("7" "(def hidden = (stdout \"unused\")) 7" "(rec f y = (f y))"
                 "(let ((t (read-line UNIT))) (list t t))")])
    (check-equal? (alpha-datum (expand-omega typed)) (alpha-datum (expand-omega plain)) typed)))

(test-case "a saved rule erases once and preserves lazy demand and sharing across entries"
  (define input (open-input-bytes #"first\nsecond\n"))
  (define output (open-output-bytes))
  (with-omega-syntax
   (lambda ()
     (define session (open-session #:input input #:output output))
     (define (enter text)
       (define shown '())
       (evaluate-entry session (parse-source-buffer 'shell text)
                       (lambda (value) (set! shown (cons (render-result session value) shown))))
       (reverse shown))
     (dynamic-wind
       void
       (lambda ()
         (enter share)
         (enter "(def ignored = (type-apply (stdout \"unused\") List))
                 (def pair = (share (lambda (a) (List a)) (read-line UNIT)))")
         (check-equal? (file-position input) 0)
         (check-exn exn:fail:syntax?
                    (lambda () (enter "(share (lambda ((: a (-> *))) a) (read-line UNIT))")))
         (check-equal? (file-position input) 0)
         (check-equal? (enter "pair (read-line UNIT)")
                       '("[OK(SOME(\"first\")), OK(SOME(\"first\"))]" "OK(SOME(\"second\"))"))
         (check-equal? (get-output-bytes output) #""))
       (lambda () (close-session session) (close-input-port input) (close-output-port output))))))

(test-case "a recursive self annotation and a macro call in the body use the same grammar"
  (define trace
    (omega-view
     "(define-syntax id (syntax-rules () ((_ x) x)))
      (rec (: f (forall ((: F (-> * *))) (-> (F Rat) Rat))) x = (id x))"))
  (both trace)
  (define view (macro-view-source trace))
  (define self (recursive-binding-annotation (car (source-view-bindings view))))
  (check-eq? (head self) (head (arg (body self))))
  (check-equal? (hash-count (source-view-annotations view)) 1)
  (check-false (recursive-binding? (car (source-view-bindings (erase-source-view view))))))
