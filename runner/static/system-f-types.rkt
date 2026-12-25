#lang racket/base

;; Rigid variables have object identity. A spelling from the source is never a
;; substitution key. The rank-1 solver and its flexible variables stay separate.
(require racket/list racket/string)
(provide (struct-out rigid) (struct-out universal) (struct-out constructor)
         f-type? well-scoped? f-arrow alpha=? specialize f-variable-name f-types->strings)

(struct rigid ())
(struct universal (variable body) #:transparent
  #:guard (lambda (variable body who)
            (unless (and (rigid? variable) (f-type? body))
              (raise-arguments-error who "invalid quantifier" "variable" variable "body" body))
            (values variable body)))
(struct constructor (name arguments) #:transparent
  #:guard (lambda (name arguments who)
            (define arity
              (case name
                [(Rat Bool String Symbol Char Byte Unit Error) 0]
                [(List Option Result) 1]
                [(-> Map) 2]
                [else #f]))
            (unless (and arity (list? arguments) (= arity (length arguments))
                         (andmap f-type? arguments))
              (raise-arguments-error who "invalid type" "name" name "arguments" arguments))
            (values name arguments)))

(define (f-type? type) (or (rigid? type) (universal? type) (constructor? type)))
(define (f-arrow domain range) (constructor '-> (list domain range)))

(define (free type [bound '()])
  (cond [(rigid? type) (if (memq type bound) '() (list type))]
        [(universal? type)
         (free (universal-body type) (cons (universal-variable type) bound))]
        [else (append-map (lambda (child) (free child bound)) (constructor-arguments type))]))

(define (well-scoped? type [context '()])
  (and (f-type? type) (null? (free type context))))

(define (alpha=? left right)
  (define (same? left right xs ys)
    (cond
      [(rigid? left)
       (and (rigid? right)
            (equal? (or (index-of xs left eq?) left)
                    (or (index-of ys right eq?) right)))]
      [(universal? left)
       (and (universal? right)
            (same? (universal-body left) (universal-body right)
                   (cons (universal-variable left) xs)
                   (cons (universal-variable right) ys)))]
      [else
       (and (constructor? right) (eq? (constructor-name left) (constructor-name right))
            (andmap (lambda (a b) (same? a b xs ys))
                    (constructor-arguments left) (constructor-arguments right)))]))
  (same? left right '() '()))

;; Refresh inner binders even when a polymorphic argument shares a subtree
;; with the input. Replacements themselves are never traversed.
(define (specialize type argument)
  (unless (and (universal? type) (f-type? argument))
    (raise-arguments-error 'specialize "invalid type application" "type" type "argument" argument))
  (define (walk current replacements)
    (cond [(rigid? current) (hash-ref replacements current current)]
          [(universal? current)
           (define fresh (rigid))
           (universal fresh
                      (walk (universal-body current)
                            (hash-set replacements (universal-variable current) fresh)))]
          [else
           (constructor (constructor-name current)
                        (map (lambda (part) (walk part replacements))
                             (constructor-arguments current)))]))
  (walk (universal-body type) (hasheq (universal-variable type) argument)))

(define (f-variable-name index)
  (string-append (string (integer->char (+ 97 (modulo index 26))))
                 (if (< index 26) "" (number->string (quotient index 26)))))

;; Assign free names once per diagnostic so that distinct rigid variables
;; are distinguishable even when the source used the same spelling for both.
(define (f-types->strings types)
  (define variables (remove-duplicates (append-map free types) eq?))
  (define names
    (for/hasheq ([var (in-list variables)] [index (in-naturals)])
      (values var (f-variable-name index))))
  (define (render type scope index)
    (cond
      [(rigid? type) (hash-ref scope type)]
      [(universal? type)
       (define binder (f-variable-name index))
       (format "(forall (~a) ~a)" binder
               (render (universal-body type)
                       (hash-set scope (universal-variable type) binder) (add1 index)))]
      [else
       (define head (if (eq? (constructor-name type) 'Symbol)
                        "(Symbol)" (symbol->string (constructor-name type))))
       (define args (constructor-arguments type))
       (if (null? args) head
           (format "(~a ~a)" head
                   (string-join (map (lambda (part) (render part scope index)) args) " ")))]))
  (map (lambda (type) (render type names (length variables))) types))
