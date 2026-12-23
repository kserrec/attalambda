#lang racket/base
(require rackunit "../runner/static/frontend.rkt" "../runner/source-file.rkt"
         "../runner/static/analysis.rkt" "../runner/static/inference.rkt"
         "../runner/static/proof.rkt" "../runner/static/system-f-types.rkt")
(define (analyze text)
  (analyze-f-view (prepare-source (validated-source 'core.attl text 2 0 17) #:analysis? #t)))
(define (status text) (proof-status (analysis-proof (analyze text))))
(define (types text)
  (f-types->strings (map judgment-type (analysis-expressions (analyze text)))))
(define identity "(def id = (type-lambda (a) (lambda ((: x a)) x))) ")

(test-case "higher rank arguments, results and impredicative self-application"
  (check-equal?
   (types (string-append identity
            "(def copy = ((type-apply id (forall (b) (-> b b))) id))
             (def higher (: f (forall (a) (-> a a))) = f)
             (higher copy) ((type-apply copy Rat) 1) higher"))
   '("(forall (a) (-> a a))" "Rat" "(-> (forall (a) (-> a a)) (forall (a) (-> a a)))"))
  (check-equal? (types (string-append "(let ((x id) (y (type-apply x Rat))) (y 7)) " identity))
                '("Rat")))

(test-case "nested type binders, free variables and separate namespaces"
  (check-equal? (types "(type-lambda (a) (lambda ((: a a)) (type-lambda (a) a)))")
                '("(forall (a) (-> a (forall (b) a)))"))
  (check-equal? (types "(def keep = (type-lambda (a) (type-lambda (b) (lambda ((: x a) (: y b)) x))))
                       (type-lambda (b) (type-apply keep b))")
                '("(forall (a) (forall (b) (-> a (-> b a))))"))
  (for ([bad '("(lambda ((: x a)) x)" "(type-apply 1 Rat)" "(1 2)"
               "(id 1)" "((type-apply id String) 1)" "(type-apply id escaped)"
               "(type-lambda (a) (lambda ((: f (-> Rat Rat)) (: x a)) (f x)))")])
    (check-eq? (status (string-append identity bad)) 'conflict bad))
  (check-eq? (status "(lambda (x) x)") 'unproved)
  (check-eq? (status "(lambda (x) (1 x))") 'conflict))

(test-case "provisional recursive assumptions are discharged or withdrawn through aliases"
  (check-eq? (status "(rec (: loop (-> Rat Rat)) (: n Rat) = (loop n))") 'established)
  (check-eq? (status "(rec loop (: n Rat) = (loop n))") 'unproved)
  (check-eq? (status "(rec (: f (forall (a) a)) = f)") 'unproved)
  (check-eq? (status "(rec f = (1 f))") 'conflict)
  (define result (analyze "(rec (: f Rat) = (let g = f (let h = g \"bad\"))) (def alias = f) alias"))
  (check-eq? (proof-status (analysis-proof result)) 'conflict)
  (for ([d (in-list (analysis-definitions result))])
    (check-false (definition-result-signature d)))
  (check-equal? (for/sum ([item (in-hash-values (analysis-nodes result))])
                  (if (judgment-type item) 1 0)) 1))
