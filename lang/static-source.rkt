#lang racket/base

;; Mechanical source view owned by the trusted frontend. The expander supplies
;; its existing binding, declaration, dependency, and sugar operations. There
;; are no type algorithms or runtime values in this module.
(require racket/list "static-data.rkt")
(provide make-source-view parameter-form? parameter-name read-type read-type-binder
         location location-key walk-quotation (struct-out splice))

;; All three consumers see the same active operands. Only a direct
;; element can be a splice, never a whole template or a marker operand.
(struct splice (value))
(define (walk-quotation stx marker atom sequence live
                        #:insertion [insertion (lambda (item value) value)])
  (define form (syntax->list stx))
  (unless (and form (= (length form) 2))
    (raise-syntax-error #f (if marker "expected (quasiquote template)" "expected (quote datum)") stx))
  (define (walk item depth element?)
    (define pieces (syntax->list item))
    (define value (syntax-e item))
    (define kind (and marker (pair? pieces) (identifier? (car pieces)) (marker (car pieces))))
    (cond
      [kind
       (unless (= (length pieces) 2)
         (raise-syntax-error #f "expected one template operand" item))
       (define operand (cadr pieces))
       (cond
         [(or (eq? kind 'quasiquote) (> depth 1))
          (sequence item (list (atom (car pieces))
                               (walk operand (if (eq? kind 'quasiquote) (add1 depth) (sub1 depth)) #f)))]
         [(eq? kind 'unquote-splicing)
          (unless element?
            (raise-syntax-error #f "a splice must be a template List element" item))
          (splice (insertion item (live operand)))]
         [else (insertion item (live operand))])]
      [pieces (sequence item (map (lambda (part) (walk part depth #t)) pieces))]
      [(or (identifier? item) (string? value)
           (and (rational? value) (exact? value))
           (and (char? value) (<= (char->integer value) 127)))
       (atom item)]
      [else (raise-syntax-error #f "unsupported quoted datum" item)]))
  (walk (cadr form) 1 #f))

(define location-key (gensym 'expansion-location))
(define (location stx)
  (or (syntax-property stx location-key) (original-location stx)))
(define (original-location stx)
  (define source (syntax-source stx))
  (define name
    (cond [(path? source) (path->string source)]
          [(symbol? source) (symbol->string source)]
          [(string? source) source] [else #f]))
  (source-location (and name (string->immutable-string name))
                   (syntax-line stx) (syntax-column stx)
                   (syntax-position stx) (syntax-span stx)))

(define (read-type-binder stx)
  (define pieces (syntax->list stx))
  (unless (and pieces (= (length pieces) 1) (type-variable-name? (syntax-e (car pieces))))
    (raise-syntax-error #f "expected a single type variable in parentheses" stx))
  (read-type (car pieces)))

(define (read-type stx)
  (define pieces (syntax->list stx))
  (define name (if (pair? pieces) (syntax-e (car pieces)) (syntax-e stx)))
  (define arity (type-arity name))
  (unless (and (symbol? name)
               (if (zero? arity)
                   (or (identifier? stx)
                       (and (eq? name 'Symbol) pieces (= (length pieces) 1)))
                   (and pieces (= (length pieces) (add1 arity)))))
    (raise-syntax-error #f "malformed type or wrong number of type arguments" stx))
  ;; Preserve (Symbol) as a distinct syntactic name. Bare Symbol can
  ;; be a type variable even in a scope that uses the constructor.
  (written-type (if (and pieces (eq? name 'Symbol)) '(Symbol) name) (location stx)
                (cond [(eq? name 'forall)
                       (list (read-type-binder (cadr pieces)) (read-type (caddr pieces)))]
                      [pieces (map read-type (cdr pieces))]
                      [else '()])))

(define (parameter-form? stx)
  (syntax-case stx ()
    [(marker name type) (and (eq? (syntax-e #'marker) ':) (identifier? #'name))]
    [_ (identifier? stx)]))

(define (parameter-name stx)
  (syntax-case stx ()
    [name (identifier? #'name) #'name]
    [(marker name type)
     (and (eq? (syntax-e #'marker) ':) (identifier? #'name))
     (begin (read-type #'type) #'name)]
    [_ (raise-syntax-error #f "expected a name or (: name type)" stx)]))
(define (annotation stx)
  (and (not (identifier? stx)) (read-type (caddr (syntax->list stx)))))

(define (make-source-view forms definitions definition-parts bound-name
                          dependencies sugar-expression syntax-bindings builtins)
  (define next-binding 0)
  (define next-expression 0)
  (define registry '())
  (define (fresh-binding)
    (begin0 next-binding (set! next-binding (add1 next-binding))))
  (define (register stx kind)
    (define id next-expression)
    (set! next-expression (add1 next-expression))
    (set! registry (cons (list id kind (location stx)) registry))
    id)
  (define parts (map definition-parts definitions))
  (define names (map car parts))
  (define globals (map (lambda (name) (cons name (fresh-binding))) names))
  (define (binding name environment)
    (define found (bound-name name (map car environment)))
    (and found (assq found environment)))
  (define (special? head kind environment)
    (and (identifier? head) (not (binding head environment))
         (free-identifier=? head (cdr (assq kind syntax-bindings)))))
  (define (node id kind stx data children)
    (source-node id kind (location stx) data children))
  (define (builtin id reference [origin reference])
    (define found
      (findf (lambda (entry) (free-identifier=? reference (car entry))) builtins))
    (unless found (error 'static-source "resolved public binding has no catalog identity"))
    (node id 'builtin origin (string->symbol (cdr found)) '()))
  (define (applications id stx function arguments)
    (for/fold ([value function]) ([argument (in-list arguments)] [index (in-naturals)])
      (node (and (= index (sub1 (length arguments))) id)
            'application stx #f (list value argument))))
  (define (abstraction id stx arguments body environment)
    (define binders (map (lambda (argument) (cons (parameter-name argument) (fresh-binding))) arguments))
    (define value (translate body (append (reverse binders) environment)))
    (for/fold ([value value]) ([entry (in-list (reverse binders))]
                               [argument (in-list (reverse arguments))])
      (parameter-node (and (eq? entry (car binders)) id) 'lambda (location stx)
                      (cdr entry) (list value) (location argument) (annotation argument))))
  ;; Sequential let lowering is supplied by the language, retaining each binding
  ;; boundary instead of translating it further into lambda application.
  (define (lower-let stx environment origin)
    (define pieces (syntax->list stx))
    (if (and pieces (pair? pieces) (special? (car pieces) 'unary-let environment))
        (let* ([name (cadr pieces)] [id (fresh-binding)]
               [value (translate (cadddr pieces) environment)]
               [body (lower-let (list-ref pieces 4) (cons (cons name id) environment) origin)])
          (node #f 'let origin id (list value body)))
        (translate stx environment)))
  (define (literal-node stx datum [id (register stx 'literal)])
    (node id 'literal stx
          (cond [(and (rational? datum) (exact? datum)) 'Rat]
                [(string? datum) 'String] [(char? datum) 'Char]
                [else (error 'static-source "invalid literal survived expansion")]) '()))
  (define (list-node id stx elements)
    (define tail (builtin #f (cdr (assq 'nil syntax-bindings)) stx))
    (define (prepend element rest)
      (applications #f stx (builtin #f (cdr (assq 'cons syntax-bindings)) stx)
                    (list element rest)))
    (node id 'group stx 'list (list (foldr prepend tail elements))))
  ;; Preserve insertion boundaries for homogeneous List checking. An
  ;; empty template has exactly the obligations of an unspecialized NIL.
  (define (quoted-list item elements)
    (if (null? elements)
        (builtin #f (cdr (assq 'nil syntax-bindings)) item)
        (node #f 'data-list item #f
              (for/list ([element (in-list elements)])
                (if (splice? element)
                    (let ([value (splice-value element)])
                      (source-node #f 'splice (source-node-location value) #f (list value)))
                    element)))))
  (define (quoted-atom item)
    (if (identifier? item)
        (applications #f item (builtin #f (cdr (assq 'make-symbol syntax-bindings)) item)
                      (list (node #f 'literal item 'String '())))
        (literal-node item (syntax-e item) #f)))
  (define (translate stx environment)
    (define pieces (syntax->list stx))
    (define datum (syntax-e stx))
    (cond
      [(identifier? stx)
       (define id (register stx 'reference))
       (define local (binding stx environment))
       (if local (node id 'reference stx (cdr local) '()) (builtin id stx))]
      [(and (pair? datum) (special? (car datum) 'datum environment))
       (literal-node stx (cdr (syntax->datum stx)))]
      [(not pieces) (literal-node stx datum)]
      [(and (pair? pieces) (special? (car pieces) 'type-lambda environment))
       (node (register stx 'type-lambda) 'type-lambda stx (read-type-binder (cadr pieces))
             (list (translate (caddr pieces) environment)))]
      [(and (pair? pieces) (special? (car pieces) 'type-apply environment))
       (node (register stx 'type-apply) 'type-apply stx (read-type (caddr pieces))
             (list (translate (cadr pieces) environment)))]
      [(and (pair? pieces) (special? (car pieces) 'lambda environment))
       (abstraction (register stx 'lambda) stx (syntax->list (cadr pieces))
                    (caddr pieces) environment)]
      [(and (pair? pieces) (special? (car pieces) 'let environment))
       (node (register stx 'let) 'group stx 'let
             (list (lower-let (sugar-expression stx) environment stx)))]
      [(and (pair? pieces) (or (special? (car pieces) 'quote environment)
                               (special? (car pieces) 'quasiquote environment)))
       (define template? (special? (car pieces) 'quasiquote environment))
       (define kind (if template? 'quasiquote 'quote))
       (define (marker head)
         (findf (lambda (name) (special? head name environment))
                '(quasiquote unquote unquote-splicing)))
       (node (register stx kind) 'group stx kind
             (list (walk-quotation stx (and template? marker) quoted-atom quoted-list
                                   (lambda (operand) (translate operand environment)))))]
      [(and (pair? pieces) (special? (car pieces) 'list environment))
       (define id (register stx 'list))
       (sugar-expression stx)
       (define elements (map (lambda (element) (translate element environment)) (cdr pieces)))
       (list-node id stx elements)]
      [(and (pair? pieces) (special? (car pieces) 'cond environment))
       (define id (register stx 'cond))
       (sugar-expression stx)
       (define (clauses remaining)
         (define clause (syntax->list (car remaining)))
         (if (null? (cdr remaining))
             (translate (cadr clause) environment)
             (applications #f stx (builtin #f (cdr (assq 'if syntax-bindings)) stx)
                           (list (translate (car clause) environment)
                                 (translate (cadr clause) environment)
                                 (clauses (cdr remaining))))))
       (node id 'group stx 'cond (list (clauses (cdr pieces))))]
      [else
       (define id (register stx 'application))
       (define application-pieces
         (if (special? (car pieces) 'application environment) (cdr pieces) pieces))
       (applications id stx (translate (car application-pieces) environment)
                     (map (lambda (argument) (translate argument environment)) (cdr application-pieces)))]))
  (define result-bindings '())
  (define result-expressions '())
  (define result-forms '())
  (for ([form (in-list forms)])
    (cond
      [(memq form definitions)
       (define definition (definition-parts form))
       (define name (car definition))
       (define arguments (cadr definition))
       (define recursive? (free-identifier=? (car (syntax->list form)) (cdr (assq 'rec syntax-bindings))))
       (define id (cdr (binding name globals)))
       (define raw (syntax->list form))
       (define self (and recursive? (annotation (cadr raw))))
       (define body (abstraction #f form (take (cddr raw) (length arguments)) (caddr definition) globals))
       (define edges
         (remove-duplicates
          (map (lambda (name) (cdr (binding name globals)))
               (dependencies (caddr definition) names (if recursive? (cons name arguments) arguments)))))
       (set! result-bindings
             (cons (if self
                       (recursive-binding id (syntax-e name) (location name) body #t edges self)
                       (source-binding id (syntax-e name) (location name) body recursive? edges))
                   result-bindings))
       (set! result-forms (cons (list 'binding id) result-forms))]
      [else
       (define value (translate form globals))
       (set! result-expressions (cons value result-expressions))
       (set! result-forms (cons (list 'expression (source-node-id value)) result-forms))]))
  (source-view (reverse result-bindings) (reverse result-expressions)
               (reverse registry) (reverse result-forms)))
