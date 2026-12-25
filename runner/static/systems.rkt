#lang racket/base

;; Only the two inference systems consult the generalization switch.
(provide (struct-out type-system) hm-system simple-system system-f system-f-omega system-ref)
(struct type-system (name generalize?) #:transparent)
(define hm-system (type-system "hm" #t))
(define simple-system (type-system "simple" #f))
(define system-f (type-system "system-f" #f))
;; Internal analyses only until O5 enables both syntax and selection.
(define system-f-omega (type-system "system-f-omega" #f))
(define (system-ref name)
  (cond [(equal? name "hm") hm-system]
        [(equal? name "simple") simple-system]
        [(equal? name "system-f") system-f]
        [else #f]))
