#lang racket/base
(require rackunit racket/list racket/string
         "../runner/source-file.rkt" "../runner/static/frontend.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/inference.rkt" "../runner/static/proof.rkt"
         "../runner/static/report.rkt" "../runner/static/systems.rkt"
         "../runner/static/two-inputs.rkt")

(define first-source "(def first-or-zero xs =
  (if (is-nil xs) 0 (head xs)))
(print (first-or-zero (list 7)))")
(define process "(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))")
(define (analyze text [path "test.attl"])
  (define view (prepare-source (validated-source (string->symbol path) text 2 0 17) #:analysis? #t))
  (define-values (result facts) (analyze-occurrence-view view))
  (check-equal? (check-summary-expressions-total (summarize-analysis result))
                (check-summary-expressions-total (summarize-analysis (analyze-view view))))
  result)
(define (report text [path "test.attl"])
  (render-report (summarize-analysis (analyze text path)) path occurrence-system))

(test-case "the complete guarded access report identifies the false arm at the predicate"
  (check-equal? (report first-source "first.attl")
                "Static type check: FULL PASS
Scope: first.attl; all source definitions and expressions
System: occurrence
Definitions: 1/1 fully checked (100.0%)
Expressions: 15/15 fully checked (100.0%)
Unproved regions: 0
Type conflicts: 0

Inferred definitions:
  first-or-zero : List(Rat) -> Rat

Evidence:
  first.attl:3:21 head uses nonempty xs from is-nil false at first.attl:3:7.
"))

(test-case "one use per application, in registry order, with shared names and precise requirements"
  (define result (report (string-append process "\n(print (process 5))\n(print (process (list 1 2 3)))")
                         "process.attl"))
  (check-true
   (string-suffix? result
                   "Inferred definitions:
  process accepts (List a) or Rat and returns Rat for every data type a.

Evidence:
  process.attl:6:16 process accepts Rat from is-list false at process.attl:3:7, required at process.attl:5:12.
  process.attl:7:16 process accepts (List Rat) from is-list true at process.attl:3:7, required at process.attl:4:11.
"))
  (check-false (string-contains? (report process) "Evidence:"))
  (check-true (string-contains?
               (report "(def copy x = (if (is-list x) (let ((n (len x))) x) (if x NIL NIL)))")
               "copy accepts (List a) or Bool and returns (List a) for every data type a."))
  (define generated (report "(def f x = (if (is-list x) (lambda (z) (add (len x) z))
                                               (lambda (z) (mult x z)))) (f 1 2)"))
  (check-true (string-contains? generated "(-> Rat Rat)"))
  (check-true (string-contains? generated "(child path (0))")))

(test-case "all four facts name the checked binding and actual branch"
  (for ([source '("(def f xs = (if (is-nil xs) (head xs) 1))"
                  "(def f xs = (if (is-nil xs) xs (tail xs)))"
                  "(def f r = (if (is-ok r) (unwrap-ok r) 0))"
                  "(def f r = (if (is-err r) (error-to-string (unwrap-ok r)) \"ok\"))")]
        [line '("head uses empty xs from is-nil true" "tail uses nonempty xs from is-nil false"
                "unwrap-ok uses Ok r from is-ok true" "unwrap-ok uses Err r from is-err true")])
    (check-true (string-contains? (report source) line) source)))

(test-case "diagnostics distinguish outer tags, element equations and reversed demands"
  (define wrong (report (string-append process "\n(process TRUE)")))
  (check-true (string-contains? wrong "test.attl:6:9 [TYPE_CONFLICT]"))
  (check-true (string-contains? wrong "process accepts (List a) or Rat. This argument has type Bool."))
  (define specific
    (report "(def twice x = (if (is-list x) (if (is-nil x) 0 (mult (head x) 2)) (mult x 2)))
             (twice (list TRUE FALSE))"))
  (check-true (string-contains? specific "twice selects its List input from is-list true"))
  (check-true (string-contains? specific "Expected Rat, found Bool for the component constrained at test.attl:2:54"))
  (define reversed (report "(def f x = (if (is-list x) (mult x 2) (len x)))"))
  (check-true (string-contains? reversed "is-list at test.attl:2:16 excludes Rat in the true arm"))
  (check-true (string-contains? reversed "excludes (List a) in the false arm")))

(test-case "a copied access keeps the expansion and occurrence of its own proof"
  (define text
    (report "(define-syntax both (syntax-rules () ((_ xs e) (add (if (is-nil xs) 0 e) e))))
(def double xs = (both xs (head xs)))
(print (double (list 2)))"))
  (check-true (string-contains? text "test.attl:3:27 [expansion #1, occurrence 7] head uses nonempty xs"))
  (check-true (string-contains? text "expansion #1, occurrence 11\n  No guard establishes"))
  (check-equal? (length (regexp-match* #rx"head uses" text)) 1))

(test-case "duplicated, missing and unrelated evidence cannot produce a completed report"
  (define result (analyze first-source))
  (define facts (occurrence-analysis-facts result))
  (define id (car (hash-keys facts)))
  (define uses (hash-ref facts id))
  (define (reject value)
    (check-exn #rx"invalid final analysis" (lambda () (summarize-analysis value))))
  (for ([bad (list (hash) (hash-set facts id (append uses uses)) (hash-set facts 999 uses))])
    (reject (struct-copy occurrence-analysis result [facts bad])))
  (define pair (analyze process))
  (define entry (car (analysis-definitions pair)))
  (define sig (definition-result-signature entry))
  (define domain (case-signature-domain sig))
  (define subject (hash-ref (analysis-nodes pair) 4))
  (for ([sites '((7 7) (6) (10))])
    (define fake (struct-copy case-domain domain
                   [yes (struct-copy input-case (case-domain-yes domain) [uses sites])]))
    (define binding (struct-copy definition-result entry
                      [signature (struct-copy case-signature sig [domain fake])]))
    (reject (struct-copy occurrence-analysis pair
              [definitions #:parent analysis (list binding)]
              [nodes #:parent analysis
                     (hash-set (analysis-nodes pair) 4 (struct-copy judgment subject [type fake]))]))))
