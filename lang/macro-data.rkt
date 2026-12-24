#lang racket/base

;; Private expansion evidence. Only locations and the validated inert view
;; cross the phase boundary. No executable syntax or session state crosses it.
(require "static-data.rkt" (only-in "static-source.rkt" location parameter-name))
(provide macro-request (struct-out macro-view) (struct-out macro-declaration)
         (struct-out macro-use) validate-macro-view)

(define macro-request 'attalambda-macro-preview)
(struct macro-view (source declarations uses count) #:prefab)
(struct macro-declaration (name location rules) #:prefab)
(struct macro-use (id parent name call definition rule) #:prefab)

;; Compare the transport with the original reader snapshot. A declaration
;; consumes a source form but contributes no term binding or expression.
(define (validate-macro-view result forms)
  (define (check condition)
    (unless condition (error 'static-source "invalid macro expansion metadata")))
  (check (macro-view? result))
  (define declarations (macro-view-declarations result))
  (define uses (macro-view-uses result))
  (check (and (list? declarations) (list? uses)
              (equal? (length uses) (macro-view-count result))))
  (define view
    (validate-source-view (macro-view-source result) (- (length forms) (length declarations))))
  (define bindings (source-view-bindings view))
  (define values-bound (map source-binding-name bindings))
  (define keyword (string->symbol "define-syntax"))
  (define (declaration? form)
    (define parts (syntax-e form))
    (and (pair? parts) (eq? (syntax-e (car parts)) keyword)
         (not (memq keyword values-bound))))
  (define originals (filter declaration? forms))
  (check (= (length originals) (length declarations)))
  (define by-name (make-hasheq))
  (for ([form (in-list originals)] [decl (in-list declarations)])
    (define parts (syntax->list form))
    (check (and parts (= (length parts) 3) (identifier? (cadr parts))))
    (define name (syntax-e (cadr parts)))
    (define rules (syntax->list (caddr parts)))
    (check (and rules (>= (length rules) 3)
                (eq? (syntax-e (car rules)) (string->symbol "syntax-rules"))
                (not (memq name values-bound)) (not (hash-has-key? by-name name))
                (equal? decl (macro-declaration name (location (cadr parts))
                                                (map location (cddr rules))))))
    (hash-set! by-name name decl))
  ;; Every reported term binding must occupy its original declaration
  ;; slot, with its original name. An expansion may contribute no new slot.
  (define ordinary (filter (lambda (form) (not (declaration? form))) forms))
  (define by-id
    (for/hasheqv ([binding (in-list bindings)]) (values (source-binding-id binding) binding)))
  (for ([raw (in-list ordinary)] [entry (in-list (source-view-forms view))]
        #:when (eq? (car entry) 'binding))
    (define binding (hash-ref by-id (cadr entry)))
    (define parts (syntax->list raw))
    (check (and parts (>= (length parts) 4)
                (eq? (syntax-e (car parts)) (if (source-binding-recursive? binding) 'rec 'def))))
    (define id (parameter-name (cadr parts)))
    (check (and (eq? (syntax-e id) (source-binding-name binding))
                (equal? (location id) (source-binding-location binding)))))
  (define lists (hash))
  (define (index stx)
    (define parts (syntax->list stx))
    (when parts
      (set! lists (hash-set lists (location stx) stx))
      (for-each index parts)))
  (unless (null? uses) (for-each index forms))
  ;; A parent must still be on the active path. Only nested calls can
  ;; acquire a different keyword by substitution into a template head.
  (define path '())
  (for ([use (in-list uses)] [id (in-naturals)])
    (check (and (macro-use? use) (equal? id (macro-use-id use))))
    (define parent (macro-use-parent use))
    (define ancestors (if parent (memv parent path) '()))
    (define decl (hash-ref by-name (macro-use-name use) #f))
    (define call (hash-ref lists (macro-use-call use) #f))
    (check (and ancestors (< (length ancestors) 64) decl call
                (equal? (macro-use-definition use) (macro-declaration-location decl))
                (member (macro-use-rule use) (macro-declaration-rules decl))
                (or parent (and (pair? (syntax-e call))
                                (eq? (syntax-e (car (syntax-e call))) (macro-use-name use))))))
    (set! path (cons id ancestors)))
  result)
