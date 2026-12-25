#lang racket/base
(require rackunit "omega-source.rkt" "../../runner/static/analysis.rkt"
         "../../runner/static/coverage.rkt" "../../runner/static/inference.rkt"
         "../../runner/static/proof.rkt" "../../runner/static/systems.rkt"
         "../../runner/static/system-f-omega.rkt")
(provide analyze summary codes check-status result-types)

(define (analyze text [system system-f-omega])
  (analyze-view (omega-view text) #:system system))
(define (summary text [system system-f-omega])
  (summarize-analysis (analyze text system)))
(define (codes text [system system-f-omega])
  (map problem-code (check-summary-problems (summary text system))))
(define (check-status text expected [system system-f-omega])
  (check-eq? (check-summary-verdict (summary text system)) expected text))
(define (result-types text)
  (define result (summary text))
  (check-eq? (check-summary-verdict result) 'full text)
  (omega-types->strings
   (map judgment-type (analysis-expressions (check-summary-analysis result)))))
