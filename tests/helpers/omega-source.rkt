#lang racket/base

(require "../../runner/source-file.rkt" "../../runner/static/frontend.rkt")
(provide expand-omega omega-view)

(define (expand-omega input [analysis? #f])
  (define source (if (string? input) (validated-source 'types.attl input 1 0 1) input))
  (prepare-source source #:analysis? analysis?))

(define (omega-view input) (expand-omega input #t))
