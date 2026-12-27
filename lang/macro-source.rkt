#lang racket/base

;; The language supplies its actual syntax bindings, definition parser and
;; sugar validation. Resolve before dependency analysis, lowering or erasure.
(require (only-in racket/list last drop-right)
         "macro-data.rkt" "macro-expansion.rkt" "static-source.rkt"
         "static-data.rkt")
(provide macro-declarations? prepare-macro-forms condition-key prepared-forms
         prepared-definitions prepared-attach prepared-macros prepared-imports prepared-exports)
(struct prepared (forms definitions macros imports exports attach))

(define keyword (string->symbol "define-syntax"))
;; A test may expand to a variable spelled else. Only a marker present
;; before expansion can close the cond. Source cannot create this key.
(define condition-key (gensym 'condition))
(define (rebuild original parts) (datum->syntax original parts original original))

;; Written types use symbols as context keys. Give a bound variable a
;; distinct identity with the same spelling, even under nested quantifiers.
(define (type-binder binder types)
  (define-values (name written) (read-type-binding binder))
  (define key (written-type-name written))
  (define item (car (syntax->list binder)))
  (define fields (syntax->list item))
  (define fresh (rebuild name key))
  (define result
    (if fields
        (rebuild item (list (car fields) fresh (caddr fields)))
        fresh))
  (values (rebuild binder (list result)) (bind-name types name key)))

(define (resolve-type type types)
  (read-type type)
  (define (walk stx env)
    (define parts (syntax->list stx))
    (cond
      [(not parts)
       (define key (binding-of env stx))
       (if key (rebuild stx key) stx)]
      [(and (= (length parts) 3) (memq (syntax-e (car parts)) '(forall lambda)))
       (define-values (binder inner) (type-binder (cadr parts) env))
       (rebuild stx (list (car parts) binder (walk (caddr parts) inner)))]
      ;; (Symbol) is the nullary base type. In (Symbol T) and (lambda T)
      ;; the head is a variable, with the same scope rules as the operand.
      [(null? (cdr parts)) stx]
      [else (rebuild stx (map (lambda (arg) (walk arg env)) parts))]))
  (walk type types))

(define (bind-parameter param scope types)
  (define id (parameter-name param))
  (define target ((make-syntax-introducer) id 'add))
  (define parts (syntax->list param))
  (values (if parts
              (rebuild param (list (car parts) target (resolve-type (caddr parts) types)))
              target)
          (bind-name scope id target)))

(define (bind-parameters params scope types)
  (for/fold ([result '()] [env scope] #:result (values (reverse result) env))
            ([param (in-list params)])
    (define-values (binder inner) (bind-parameter param env types))
    (values (cons binder result) inner)))

(define (reject-properties stx)
  (when (or (syntax-property stx analysis-request-key)
            (syntax-property stx analysis-result-key)
            (syntax-property stx 'attalambda-interaction)
            (syntax-property stx 'attalambda-program)
            (syntax-property stx 'attalambda-macros)
            (syntax-property stx 'attalambda-recursion)
            (syntax-property stx 'attalambda-duplicate)
            (syntax-property stx location-key)
            (syntax-property stx 'attalambda-macro-error)
            (syntax-property stx 'attalambda-macro-call)
            (syntax-property stx 'attalambda-macro-context)
            (syntax-property stx condition-key))
    (error 'static-source "unexpected metadata on macro input"))
  (define items (syntax->list stx))
  (when items (for-each reject-properties items)))

;; Leave ordinary files on the original path, including forward references
;; to a value named define-syntax.
(define (declaration-head? form)
  (define parts (syntax-e form))
  (and (pair? parts) (eq? (syntax-e (car parts)) keyword)))

(define (macro-declarations? forms definitions definition-parts imports)
  (and (ormap declaration-head? forms) (not (assq keyword imports))
       (not (for/or ([form (in-list definitions)])
              (eq? keyword (syntax-e (car (definition-parts form))))))))

(define (prepare-macro-forms forms definitions definition? definition-parts sugar syntax-bindings
                             [analysis #f] [interaction #f] [context #f] [declaring? #t]
                             [imported '()] [program #f])
  (for-each reject-properties forms)
  (define values-by-form
    (for/hasheq ([form (in-list definitions)])
      (values form (car (definition-parts form)))))
  (define (declaration? form) (and declaring? (declaration-head? form)))
  (define declarations (filter declaration? forms))
  ;; A term link names an exact module export. A keyword carries a
  ;; checked rule group instead. Local declarations shadow either kind.
  (define inherited
    (for/fold ([scope empty-scope]) ([binding (in-list (if interaction (car interaction) '()))])
      (bind-name scope (datum->syntax context (car binding))
                 (if (cadr binding) binding (caddr binding)))))
  (define base
    (for/fold ([scope inherited]) ([id (in-hash-values values-by-form)])
      (define name (syntax-e id))
      (bind-name scope id (if (and interaction (not program)) (list name (caddr interaction) name) id))))
  (define seen empty-scope)
  (for ([form (in-list forms)])
    (define parts (syntax->list form))
    (define id (or (hash-ref values-by-form form #f)
                   (and (declaration? form) parts (pair? (cdr parts)) (cadr parts))))
    (when (and id (identifier? id))
      (when (binding-of seen id)
        (raise-syntax-error #f "duplicate definition"
                            (syntax-property id 'attalambda-duplicate #t)))
      (set! seen (bind-name seen id #t))))
  ;; The runner gave each file a distinct scope before the language
  ;; module added its own. Reconstruct both ends inside those scopes.
  ;; An empty importer has no references to resolve.
  (define (link scope)
    (define contexts
      (for/hash ([form (in-list forms)]) (values (syntax-source form) form)))
    (for/fold ([env scope]) ([(local remote) (in-hash (caddr program))]
                             #:when (hash-has-key? contexts (car local)))
      (define (id key) (datum->syntax (hash-ref contexts (car key)) (cdr key)))
      (define target (binding-of scope (id remote)))
      (unless target (error 'static-source "missing module binding"))
      (bind-name env (id local) target)))
  (define unit (prepare-macros declarations base (and program link)))
  (define home (macro-unit-scope unit))
  ;; A template may refer to a term superseded since its declaration.
  ;; Import that exact export in a fresh scope, invisible to user syntax.
  (define aliases (hash))
  (define (term-id binding)
    (define id (datum->syntax context (car binding)))
    (cond [(equal? binding (binding-of home id)) id]
          [(hash-ref aliases binding #f)]
          [else
           (define alias ((make-syntax-introducer) id 'add))
           (set! aliases (hash-set aliases binding alias))
           alias]))
  (define (reference id scope)
    (define target (binding-of scope id))
    (cond [(pair? target) (datum->syntax (term-id target) (syntax-e id) id id)]
          [(syntax? target)
           (define resolved (datum->syntax target (syntax-e target) id id))
           (if (eq? (syntax-e target) (syntax-e id)) resolved
               (syntax-property resolved spelling-key (syntax-e id)))]
          [else id]))
  (define count 0)
  (define uses '())
  ;; One serial per emitted syntax occurrence, including intermediate
  ;; replacements. A copy points back to its input, never to a spelling.
  (define serial 0)
  (define emitted '())
  (define (record call name rule parent pieces)
    (define id count)
    (set! count (add1 count))
    (define copies (make-hasheq))
    (for ([piece (in-list pieces)]) (hash-set! copies (cdr piece) '()))
    (define (finish)
      (macro-use id parent (syntax-e name) (location call) (location name) (location rule)
                 (for/list ([piece (in-list pieces)])
                   (define input (cdr piece))
                   (macro-capture (car piece) (location input) (reverse (hash-ref copies input))))))
    (set! uses (cons finish uses))
    (define (mark original output copied?)
      (define at (location original))
      (define previous
        (and copied? (if (expansion-site? at) (expansion-site-serial at) 'source)))
      (define items (syntax->list output))
      (define site
        (expansion-site (source-location-source at) (source-location-line at)
                        (source-location-column at) (source-location-position at)
                        (source-location-span at) serial id previous
                        (and items (map (lambda (item) (expansion-site-serial (location item)))
                                        items))))
      (when (hash-has-key? copies original)
        (hash-set! copies original (cons serial (hash-ref copies original))))
      (set! serial (add1 serial))
      (set! emitted (cons site emitted))
      (syntax-property output location-key site))
    (values id mark))
  (define (special? id scope kind)
    (and (identifier? id) (not (binding-of scope id))
         (free-identifier=? id (cdr (assq kind syntax-bindings)))))
  (define (visitor types)
    (lambda (stx scope descend)
      (define items (syntax->list stx))
      (define head (and (pair? items) (car items)))
      (define (form? kind) (and head (special? head scope kind)))
      (define (invalid) (raise-syntax-error #f "expected one expression" stx))
      (cond
        [(identifier? stx) (reference stx scope)]
        [(not items) stx]
        [(or (form? 'def) (form? 'rec) (form? 'module-begin)
             (and head (eq? (syntax-e head) keyword) (not (binding-of scope head))))
         (invalid)]
        [(or (form? 'quote) (form? 'quasiquote))
         (define (marker id)
           (for/or ([kind '(quasiquote unquote unquote-splicing)])
             (and (special? id scope kind) kind)))
         (define (atom item)
           (define target (binding-of scope item))
           ;; A keyword hiding an insertion marker is inert in the datum.
           (if (and target (or program (and (not (syntax? target)) (not (pair? target)))))
               (datum->syntax #f (syntax-e item) item item)
               (reference item scope)))
         (define (sequence item parts)
           (rebuild item (map (lambda (part) (if (splice? part) (splice-value part) part)) parts)))
         (define datum
           (walk-quotation stx (and (form? 'quasiquote) marker) atom sequence descend
                           #:insertion (lambda (item value)
                                         (rebuild item (list (car (syntax->list item)) value)))))
         (rebuild stx (list head datum))]
        [(form? 'lambda)
         (sugar stx)
         (define params (cadr items))
         (define-values (args inner) (bind-parameters (syntax->list params) scope types))
         (rebuild stx (list head (rebuild params args) (descend (caddr items) inner)))]
        [(form? 'let)
         (sugar stx)
         (cond
           [(= (length items) 5)
            (define-values (name inner) (bind-parameter (cadr items) scope types))
            (rebuild stx (list head name (caddr items) (descend (cadddr items))
                               (descend (last items) inner)))]
           [else
            (define-values (bindings inner)
              (for/fold ([bindings '()] [env scope])
                        ([binding (in-list (syntax->list (cadr items)))])
                (define pair (syntax->list binding))
                (define-values (name next) (bind-parameter (car pair) env types))
                (define init (descend (cadr pair) env))
                (values (cons (rebuild binding (list name init)) bindings) next)))
            (rebuild stx (list head (rebuild (cadr items) (reverse bindings))
                               (descend (caddr items) inner)))])]
        [(form? 'cond)
         (sugar stx)
         (rebuild stx
                  (cons head
                        (for/list ([clause (in-list (cdr items))])
                          (define pair (syntax->list clause))
                          (define test (car pair))
                          (define condition
                            (cond [(eq? (syntax-e test) 'else) test]
                                  [else
                                   (define value (descend test))
                                   (if (eq? (syntax-e value) 'else)
                                       (syntax-property value condition-key #t)
                                       value)]))
                          (rebuild clause (list condition (descend (cadr pair)))))))]
        [(form? 'type-lambda)
         (unless (= (length items) 3) (invalid))
         (define-values (binder inner) (type-binder (cadr items) types))
         (rebuild stx (list head binder (descend (caddr items) scope (visitor inner))))]
        [(form? 'type-apply)
         (unless (= (length items) 3) (invalid))
         (rebuild stx (list head (descend (cadr items)) (resolve-type (caddr items) types)))]
        [else (rebuild stx (map descend items))])))
  (define (expand-term stx scope)
    (expand-macros unit stx (visitor empty-scope) scope #:on-use (and analysis record)))
  ;; Only original definitions can enter the graph. A later value called
  ;; def or rec cannot retroactively change a top-level declaration head.
  (define preceding imported)
  (define expanded-definitions '())
  (define expanded
    (for/list ([form (in-list forms)] #:unless (declaration? form))
      (cond
        [(hash-has-key? values-by-form form)
         (define parts (syntax->list form))
         (define-values (args scope)
           (bind-parameters (drop-right (cddr parts) 2) home empty-scope))
         (define body (expand-term (last parts) scope))
         (define result
           (rebuild form (append (list (car parts) (cadr parts)) args
                                 (list (cadr (reverse parts)) body))))
         (set! preceding (cons (hash-ref values-by-form form) preceding))
         (set! expanded-definitions (cons result expanded-definitions))
         result]
        [else
         (define result (expand-term form home))
         (when (definition? result preceding)
           (raise-syntax-error #f "a macro cannot produce a declaration" result))
         result])))
  (define metadata
    (for/list ([form (in-list declarations)])
      (define parts (syntax->list form))
      (define name (cadr parts))
      (macro-declaration (syntax-e name) (location name)
                         (map location (cddr (syntax->list (caddr parts)))))))
  ;; Racket's only-in requires interned export names. Reserve every
  ;; public name before generating the hidden links for saved macros.
  (define (private-name)
    (define name (string->symbol (symbol->string (gensym 'private))))
    (if (hash-has-key? (cadr program) name) (private-name) name))
  (define (visible? id)
    (or (not program)
        (and (equal? (syntax-source id) (car program)) (hash-has-key? (cadr program) (syntax-e id)))))
  (define exports
    (and program interaction
         (for/hasheq ([(form id) (in-hash values-by-form)])
           (values id (if (visible? id) (syntax-e id) (private-name))))))
  (define (saved-link id target)
    (if (and exports (syntax? target))
        (list (syntax-e id) (caddr interaction) (hash-ref exports target))
        target))
  (prepared expanded (reverse expanded-definitions)
            (if interaction (save-macros unit declarations saved-link visible?) '())
            (for/list ([(binding alias) (in-hash aliases)]) (cons alias (cdr binding)))
            (and exports (map (lambda (form) (hash-ref exports (hash-ref values-by-form form)))
                              definitions))
            (lambda (view)
              (define retained '())
              (define (visit piece)
                (define site (syntax-property piece location-key))
                (when site (set! retained (cons (expansion-site-serial site) retained)))
                (define items (syntax->list piece))
                (when items (for-each visit items)))
              (for-each visit expanded)
              (if (null? metadata) view
                  (record-macro-view forms view metadata
                                     (map (lambda (finish) (finish)) (reverse uses))
                                     count (reverse emitted) (reverse retained))))))
