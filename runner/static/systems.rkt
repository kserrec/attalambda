#lang racket/base

;; Only inference systems consult the generalization switch.
(provide (struct-out type-system) hm-system simple-system system-f system-f-omega occurrence-system system-ref)
(struct type-system (name generalize?) #:transparent)
(define hm-system (type-system "hm" #t))
(define simple-system (type-system "simple" #f))
(define system-f (type-system "system-f" #f))
(define system-f-omega (type-system "system-f-omega" #f))
(define occurrence-system (type-system "occurrence" #t))
(define (system-ref name)
  (cond [(equal? name "hm") hm-system]
        [(equal? name "simple") simple-system]
        [(equal? name "system-f") system-f]
        [(equal? name "system-f-omega") system-f-omega]
        [(equal? name "occurrence") occurrence-system]
        [else #f]))
