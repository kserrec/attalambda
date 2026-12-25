#lang racket/base

(require rackunit racket/list
         "helpers/omega-source.rkt" "../lang/static-data.rkt"
         "../runner/source-file.rkt")

(define (root view) (car (source-view-expressions view)))
(define (child node) (car (source-node-children node)))
(define (head type) (car (written-type-arguments type)))
(define (body type) (cadr (written-type-arguments type)))

(test-case "ordinary expansion accepts the extended grammar before checking kinds"
  (for ([source '("(lambda ((: n List)) n)" "(type-apply 1 (Map Rat))"
                  "(type-lambda ((: a *)) 1)" "(type-apply 1 (F Rat))"
                  "(type-apply 1 (lambda (a) (List a)))")])
    (check-true (source-view? (omega-view source)))
    (check-true (syntax? (expand-omega source)) source)))

(test-case "shape errors are distinct from questions about scope or kinds"
  (for ([type '("Rat" "List" "Map" "Option" "Result" "(Map Rat)" "((Map Rat) Bool)"
                "(Map Rat Bool)" "(F Rat)" "(Rat Bool)" "(Symbol)" "Symbol" "(Symbol A)"
                "(lambda T)" "(lambda (T) T)" "((lambda (a) (List a)) Rat)"
                "(forall ((: H (-> (-> * *) *))) (H (lambda (a) (H List))))"
                "(forall ((: a *)) (a a))" "(lambda ((: F (-> * *))) F)")])
    (define text (format "(type-apply 1 ~a)" type))
    (check-true (syntax? (expand-omega text)) text)
    (check-true (source-view? (omega-view text)) text))
  (for ([type '("()" "(Rat)" "(List)" "(Map)" "(List Rat Bool)" "(-> Rat)"
                "->" "forall" "(forall A)" "(forall (a b) a)" "(lambda (a b) a)"
                "(lambda (Rat) a)" "(forall ((: x (-> *))) x)" "(lambda ((: a K)) a)"
                "(lambda ((: a (*))) a)" "(lambda ((: x * *)) x)"
                "(lambda ((: a (-> * * *))) a)" "(F a b)" "(1 Rat)" "((Rat) Bool)")])
    (define text (format "(def unused = (type-apply 1 ~a))" type))
    (for ([analysis? '(#t #f)])
      (check-true (source-problem? (expand-omega text analysis?)) text))))

(test-case "malformed types and binders are syntax errors even if a token names a term"
  (for* ([analysis? '(#f #t)]
         [case '(("(type-lambda ((: F (-> * TRUE))) 0)" 25)
                 ("(type-apply 0 (lambda ((: F K)) Rat))" 28)
                 ("(lambda ((: x (forall ((: F Rat)) Rat))) x)" 28)
                 ("(type-apply 1 ->)" 14)
                 ("(lambda ((: x forall)) x)" 14)
                 ("(type-lambda a 1)" 13))])
    (check-equal? (expand-omega (car case) analysis?)
                  (source-problem 'invalid "source has invalid syntax" 1 (cadr case))))
  (check-equal? (expand-omega "missing")
                (source-problem 'invalid "unknown AttaLambda name: missing" 1 0)))

(test-case "a binary marker missing its second operand is a malformed form"
  (for* ([marker '("->" "forall")] [analysis? '(#t #f)])
    (define source (format "(lambda ((: x (~a Rat))) x)" marker))
    (check-equal? (expand-omega source analysis?)
                  (source-problem 'invalid "source has invalid syntax" 1 14)))
  (check-true (source-view? (omega-view "(type-apply 1 (Map Rat))"))))

(test-case "binders, nested operator heads and kind operands keep exact spans and scopes"
  (define text
    "(type-lambda ((: F (-> (-> * *) *))) (type-apply 1 (F (lambda ((: F *)) (List F)))))")
  (define (source at)
    (define start (sub1 (source-location-position at)))
    (substring text start (+ start (source-location-span at))))
  (define term (root (omega-view text)))
  (define outer (source-node-data term))
  (define k (kinded-binder-kind outer))
  (check-equal? (source (written-type-location outer)) "F")
  (check-equal? (source (kinded-binder-origin outer)) "(: F (-> (-> * *) *))")
  (check-equal? (source (written-kind-location k)) "(-> (-> * *) *)")
  (check-equal? (map (lambda (part) (source (written-kind-location part)))
                     (written-kind-arguments k)) '("(-> * *)" "*"))
  (define app (source-node-data (child term)))
  (check-equal? (written-type-name app) '(application))
  (check-equal? (source (written-type-location (head app))) "F")
  (check-eq? (written-type-name (head app)) (written-type-name outer))
  (define fn (body app))
  (check-equal? (written-type-name fn) '(lambda))
  (check-not-eq? (written-type-name (head fn)) (written-type-name outer))
  (check-eq? (written-type-name (head fn)) (written-type-name (head (body fn)))))

(test-case "kind and type variables never create term edges or inflate coverage"
  (define view
    (omega-view "(def F = 1) (def * = 2)
                 (def f = (type-lambda ((: F (-> * *))) (lambda ((: x (F Rat))) *)))
                 (rec (: g (forall ((: F (-> * *))) (-> (F Rat) Rat))) (: x (F Rat)) = F)
                 (type-apply f (lambda (x) (Option x)))"))
  (define erased (erase-source-view view))
  (for ([result (list view erased)])
    (check-equal? (map source-binding-dependencies (source-view-bindings result))
                  '(() () (1) (0))))
  (check-equal? (map cadr (source-view-registry view))
                '(literal literal type-lambda lambda reference reference type-apply reference))
  (check-equal? (map car (source-view-registry erased)) '(0 1 3 4 5 7))
  (check-equal? (last (source-view-forms erased)) '(expression 7))
  (check-equal? (hash-count (source-view-annotations view)) 5)
  (check-equal? (source-view-annotations erased) (hash))
  (check-eq? (validate-source-view erased 5) erased))

(define (replace-root view node)
  (struct-copy source-view view [expressions (list node)]))
(define (reject view [reason #rx"invalid analysis metadata"])
  (check-exn reason (lambda () (validate-source-view view 1)))
  (check-exn reason (lambda () (erase-source-view view))))
(define (cycle build)
  (define hole (make-placeholder #f))
  (placeholder-set! hole (build hole))
  (make-reader-graph hole))

(test-case "validate every kind field before trusting or erasing its annotation"
  (define view (omega-view "(type-lambda ((: F (-> * *))) 1)"))
  (define node (root view))
  (define binder (source-node-data node))
  (define k (kinded-binder-kind binder))
  (define a (car (written-kind-arguments k)))
  (define (replace kind)
    (replace-root view
                  (struct-copy source-node node
                               [data (struct-copy kinded-binder binder [kind kind])])))
  (define (arrow x y) (struct-copy written-kind k [arguments (list x y)]))
  (for ([bad (list #f binder (struct-copy written-kind k [location #f])
                   (struct-copy written-kind k [name 'bad])
                   (struct-copy written-kind a [arguments (list a)])
                   (struct-copy written-kind k [arguments (list a)]))])
    (reject (replace bad)))
  (for ([bad (list (arrow a a) (cycle (lambda (self) (arrow self a))))])
    (reject (replace bad) #rx"shared or cyclic kind"))
  (reject (replace a) #rx"inconsistent annotation owner")
  (reject (struct-copy source-view view [annotations (hash)]))
  (reject (struct-copy source-view view [annotations #f])))

(test-case "reject missing, shared, cyclic and substituted type operands"
  (define view (omega-view "(type-apply 1 (H List))"))
  (define node (root view))
  (define t (source-node-data node))
  (define (apply-to x y) (struct-copy written-type t [arguments (list x y)]))
  (define (replace type) (replace-root view (struct-copy source-node node [data type])))
  (for ([bad (list (apply-to (head t) (head t))
                   (cycle (lambda (self) (apply-to self (body t)))))])
    (reject (replace bad) #rx"shared or cyclic type"))
  (for ([bad (list #f (struct-copy written-type t [arguments (list (head t))])
                   (struct-copy written-type t [name '(unknown)])
                   (apply-to (body t) (head t))
                   (apply-to (struct-copy written-type (head t) [name 'Other]) (body t)))])
    (reject (replace bad)))
  (define other (omega-view "(type-lambda ((: H (-> (-> * *) *))) 1)"))
  (define binder (source-node-data (root other)))
  (reject (replace binder) #rx"kind outside binder")
  (reject (replace (apply-to (struct-copy written-type (head t) [name (written-type-name binder)])
                             (body t))) #rx"malformed type"))

(test-case "erasure cannot silently lose a parameter or recursive annotation"
  (define view (omega-view "(lambda ((: x (F Rat)) (: y (G Rat))) x)"))
  (define first (root view))
  (define second (child first))
  (reject (replace-root view (struct-copy parameter-node first [annotation #f]))
          #rx"unaccounted annotation")
  (reject (replace-root view
                        (struct-copy parameter-node first
                                     [annotation (parameter-node-annotation second)]))
          #rx"inconsistent annotation owner")
  (define rec-view (omega-view "(rec (: g (forall ((: f (-> * *))) (f Rat))) x = x)"))
  (define rec (car (source-view-bindings rec-view)))
  (reject (struct-copy source-view rec-view [bindings (list (struct-copy source-binding rec))])
          #rx"unaccounted annotation"))
