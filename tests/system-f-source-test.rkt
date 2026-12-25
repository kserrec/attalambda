#lang racket/base
(require rackunit "../lang/static-data.rkt" "../runner/static/frontend.rkt"
         "../runner/source-file.rkt" "../runner/static/analysis.rkt"
         "../runner/static/coverage.rkt" "../runner/static/report.rkt"
         "../runner/static/systems.rkt")

(define (view text)
  (prepare-source (validated-source 'typed.attl text 2 0 17) #:analysis? #t))
(define (report view system)
  (render-report (summarize-analysis (analyze-view view #:system system)) "typed.attl" system))

(test-case "typed source and erased reports count surviving expressions exactly once"
  (define program
    (view "(def identity = (type-lambda (a) (lambda ((: x a)) x)))
           (def use-both (: f (forall (a) (-> a a))) =
             (if ((type-apply f Bool) TRUE) ((type-apply f Rat) 1) 0))
           (print (use-both identity))"))
  (check-equal? (length (source-view-registry program)) 19)
  (for ([system (list simple-system hm-system)])
    (define text (report program system))
    (check-regexp-match #rx"FAIL" text)
    (check-regexp-match #rx"Input: erased\nDefinitions: 1/2" text)
    (check-regexp-match #rx"Expressions: 11/16" text)
    (check-regexp-match #rx"Input: erased" (report (view "(lambda ((: x free)) x)") system))
    (check-regexp-match #rx"FULL PASS" (report (view "(type-apply 7 Rat)") system))))

(test-case "old identifiers, forward references and local shadowing remain ordinary terms"
  (for ([text '("(def result = (type-apply (lambda (n) n) 5)) (def type-apply f x = (f x)) result"
                "(def result = (type-lambda 3)) (def type-lambda x = x) result"
                "(lambda (x : a) x)" "(lambda (type-lambda) (type-lambda 1))"
                "(let type-apply = (lambda (n) n) (type-apply 4))"
                "(def forall = 1) (def -> = 2) (def : = 3)")])
    (define program (view text))
    (check-true (source-view? program) text)
    (check-false (regexp-match? #rx"Input: erased" (report program hm-system)) text)))

(test-case "type positions never add or conceal value dependencies"
  (for ([text '("(def a = (type-lambda (a) (lambda ((: x a)) x)))"
                "(def a = (type-apply 7 a))" "(rec (: loop (-> Rat Rat)) (: n Rat) = (loop n))"
                "(let else = (type-lambda (a) FALSE) (cond ((type-apply else Rat) 1) (else 0)))")])
    (check-regexp-match #rx"FULL PASS" (report (view text) hm-system)))
  (for ([text '("(def a = (type-lambda (a) a))"
                "(def a = (type-apply b Rat)) (def b = a)"
                "(def a = (lambda ((: b a)) a))")])
    (check-true (source-problem? (view text)) text)))

(test-case "malformed syntax fails during expansion even in unused code"
  (for ([text '("(lambda ((: x (-> Rat))) x)" "(lambda ((: x (F Rat Bool))) x)"
                "(lambda ((: x (List))) x)" "(lambda ((: x (Rat))) x)"
                "(type-lambda (a b) 1)" "(type-lambda (Rat) 1)" "(type-apply 1 2)"
                "(type-apply 1 (forall (a b) a))" "(type-apply 1 (Map Rat Bool Char))"
                "(def (: f Rat) = 1)" "(rec (: f Rat) (: m) = 1)"
                "(let (: x Rat) = 1 x)" "(def f = (type-apply 1))")])
    (check-true (source-problem? (view text)) text)))

(test-case "erasure rejects bad type metadata before discarding anything"
  (define program (view "(type-apply 1 Rat)"))
  (define node (car (source-view-expressions program)))
  (for ([data (list #f (written-type '-> (source-node-location node) '()))])
    (check-exn #rx"invalid analysis metadata"
               (lambda ()
                 (erase-source-view
                  (struct-copy source-view program
                               [expressions (list (struct-copy source-node node [data data]))]))))))
