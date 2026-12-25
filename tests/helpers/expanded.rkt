#lang racket/base
(provide alpha-datum)

;; Compare expanded terms, ignoring syntax properties and consistently renaming
;; generated uninterned binders. Binding-aware source fixtures are separate.
(define (alpha-datum syntax)
  (define names (make-hasheq))
  (define (walk datum)
    (cond [(and (symbol? datum) (not (symbol-interned? datum)))
           (hash-ref! names datum (lambda () (list 'fresh (hash-count names))))]
          [(pair? datum) (cons (walk (car datum)) (walk (cdr datum)))]
          [(vector? datum) (list->vector (map walk (vector->list datum)))]
          [else datum]))
  (walk (syntax->datum syntax)))
