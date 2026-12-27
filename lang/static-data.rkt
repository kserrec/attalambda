#lang racket/base

;; Private inert transport between compile-time source analysis and the runner.
;; Prefabs have the same identity across phases and executable embedding.
(require racket/list)
(provide analysis-request-key analysis-result-key analysis-request
         (struct-out source-location) (struct-out source-node) (struct-out reference-node)
         (struct-out source-binding) (struct-out source-view)
         (struct-out written-type) (struct-out written-kind) (struct-out kinded-binder)
         (struct-out parameter-node)
         (struct-out recursive-binding) (struct-out erased-view)
         type-variable-name? type-arity validate-source-view erase-source-view)

(define analysis-request-key 'attalambda-static-request)
(define analysis-result-key 'attalambda-static-result)
(define analysis-request 'attalambda-static-v1)
(struct source-location (source line column position span) #:prefab)
(struct source-node (id kind location data children) #:prefab)
;; Display only. The binding token in data remains the sole identity.
(struct reference-node source-node (spelling) #:prefab)
(struct source-binding (id name location value recursive? dependencies) #:prefab)
(struct source-view (bindings expressions registry forms annotations) #:prefab)
;; List tags (lambda) and (application) distinguish type syntax from
;; type variables with those spellings. (Symbol) retains its old meaning.
(struct written-type (name location arguments) #:prefab)
(struct written-kind (name location arguments) #:prefab)
(struct kinded-binder written-type (origin kind) #:prefab)
(struct parameter-node source-node (parameter-location annotation) #:prefab)
(struct recursive-binding source-binding (annotation) #:prefab)
(struct erased-view source-view () #:prefab)

;; A bare, non-reserved identifier is syntactically a type variable. Scope
;; and all data-domain checks belong to the explicit checker.
(define (type-arity name)
  (case name
    [(-> Map forall) 2]
    [(List Result Option) 1]
    [else 0]))
(define (type-variable-name? name)
  (and (symbol? name) (zero? (type-arity name))
       (not (memq name '(Rat Bool Char Byte String Unit Error)))))

(define (validate-source-view view expected-forms)
  (define (check condition reason)
    (unless condition (error 'static-source "invalid analysis metadata: ~a" reason)))
  (define (location? value)
    (and (source-location? value)
         (or (not (source-location-source value)) (string? (source-location-source value)))
         (andmap (lambda (n) (or (not n) (exact-nonnegative-integer? n)))
                 (list (source-location-line value) (source-location-column value)
                       (source-location-position value) (source-location-span value)))))
  (check (source-view? view) "missing or malformed view")
  (define bindings (source-view-bindings view))
  (define expressions (source-view-expressions view))
  (define registry (source-view-registry view))
  (define forms (source-view-forms view))
  (check (and (list? bindings) (andmap source-binding? bindings)
              (list? expressions) (list? registry) (list? forms)) "malformed collections")
  (check (= (length forms) expected-forms) "omitted source form")
  (define global-ids (map source-binding-id bindings))
  (check (and (andmap exact-nonnegative-integer? global-ids)
              (= (length global-ids) (length (remove-duplicates global-ids))))
         "duplicate declaration identity")
  (define binder-ids (make-hasheqv))
  (for ([id (in-list global-ids)]) (hash-set! binder-ids id #t))
  (define registered (make-hasheqv))
  (for ([entry (in-list registry)])
    (check (and (list? entry) (= (length entry) 3)
                (exact-nonnegative-integer? (car entry))
                (memq (cadr entry) '(literal reference application lambda let list cond quote quasiquote type-lambda type-apply))
                (location? (caddr entry))) "malformed source registry entry")
    (check (not (hash-has-key? registered (car entry))) "duplicate source ID")
    (hash-set! registered (car entry) entry))
  (define seen (make-hasheqv))
  (define visited (make-hasheq))
  (define annotations (source-view-annotations view))
  (check (and (hash? annotations) (immutable? annotations)) "missing annotation owners")
  (define pending annotations)
  (define type-binders (make-hasheq))
  (define scope (make-parameter (hasheq)))
  (define (extend binder)
    (hash-set (scope) (written-type-name binder) #t))
  (define (check-kind kind)
    (check (and (written-kind? kind) (not (hash-has-key? visited kind)))
           "missing, shared or cyclic kind")
    (hash-set! visited kind #t)
    (define args (written-kind-arguments kind))
    (check (and (location? (written-kind-location kind))
                (list? args)
                (case (written-kind-name kind)
                  [(*) (null? args)]
                  [(->) (= (length args) 2)]
                  [else #f])) "malformed kind")
    (for-each check-kind args))
  (define (check-type type [variable? #f])
    (check (and (written-type? type) (not (erased-view? view))
                (not (hash-has-key? visited type))) "missing, shared or cyclic type")
    (hash-set! visited type #t)
    (define name (written-type-name type))
    (define args (written-type-arguments type))
    (check (and (location? (written-type-location type)) (list? args)) "malformed type")
    (cond
      [variable?
       (check (and (type-variable-name? name) (null? args)
                   (not (symbol-interned? name)) (not (hash-has-key? type-binders name)))
              "invalid type binder")
       (hash-set! type-binders name #t)
       (when (kinded-binder? type)
         (check (location? (kinded-binder-origin type)) "missing kind annotation location")
         (check-kind (kinded-binder-kind type)))]
      [(kinded-binder? type) (check #f "kind outside binder")]
      [(or (eq? name 'forall) (equal? name '(lambda)))
       (check (= (length args) 2) "invalid type abstraction")
       (check-type (car args) #t)
       (parameterize ([scope (extend (car args))]) (check-type (cadr args)))]
      [else
       (check (cond [(equal? name '(application)) (= (length args) 2)]
                    [(equal? name '(Symbol)) (null? args)]
                    [(symbol? name)
                     ;; Interned free names survive for a checker diagnostic.
                     (and (or (symbol-interned? name) (hash-has-key? (scope) name))
                          (or (= (length args) (type-arity name))
                              (and (null? args) (memq name '(List Option Result Map)))))]
                    [else #f]) "malformed type")
       (for-each check-type args)]))
  ;; The original immutable types are shared with their owner records.
  ;; Reject a well-formed replacement or omission before erasing it.
  (define (check-annotation role id at type)
    (check-type type (eq? role 'type-lambda))
    (define key (list role id at))
    (check (equal? type (hash-ref pending key #f)) "inconsistent annotation owner")
    (set! pending (hash-remove pending key)))
  (define (binder id)
    (check (and (exact-nonnegative-integer? id) (not (hash-has-key? binder-ids id)))
           "duplicate lexical binder")
    (hash-set! binder-ids id #t))
  (define (walk node bound [element? #f])
    (check (source-node? node) "malformed node")
    (check (not (hash-has-key? visited node)) "shared or cyclic node")
    (hash-set! visited node #t)
    (define id (source-node-id node))
    (define kind (source-node-kind node))
    (define data (source-node-data node))
    (define children (source-node-children node))
    (when (reference-node? node)
      (check (and (eq? kind 'reference) (symbol? (reference-node-spelling node)))
             "invalid reference spelling"))
    (when (parameter-node? node)
      (check (and (eq? kind 'lambda) (location? (parameter-node-parameter-location node)))
             "invalid parameter metadata")
      (when (parameter-node-annotation node)
        (check-annotation 'lambda data (parameter-node-parameter-location node)
                          (parameter-node-annotation node))))
    (check (and (location? (source-node-location node)) (list? children)) "malformed node fields")
    (when id
      (check (and (exact-nonnegative-integer? id) (hash-has-key? registered id)
                  (not (hash-has-key? seen id))) "missing or duplicate source ID")
      (check (equal? (source-node-location node) (caddr (hash-ref registered id)))
             "inconsistent source origin")
      (check (eq? (cadr (hash-ref registered id))
                  (case kind [(builtin reference) 'reference] [(group) data] [else kind]))
             "inconsistent source kind")
      (hash-set! seen id #t))
    (case kind
      [(literal)
       (check (and (null? children) (memq data '(Rat String Char))) "invalid literal node")]
      [(builtin)
       (check (and (null? children) (symbol? data)) "invalid builtin node")]
      [(reference)
       (check (and (null? children) (exact-nonnegative-integer? data)
                   (memv data bound)) "unresolved binding token")]
      [(type-lambda type-apply)
       (check (and id (= (length children) 1)) "invalid typed expression")
       (check-annotation kind id (source-node-location node) data)
       (if (eq? kind 'type-lambda)
           (parameterize ([scope (extend data)]) (walk (car children) bound))
           (walk (car children) bound))]
      [(lambda)
       (check (= (length children) 1) "invalid lambda arity")
       (binder data)
       (walk (car children) (cons data bound))]
      [(let)
       (check (= (length children) 2) "invalid let arity")
       (binder data)
       (walk (car children) bound)
       (walk (cadr children) (cons data bound))]
      [(application)
       (check (and (not data) (= (length children) 2)) "invalid application arity")
       (for ([child (in-list children)]) (walk child bound))]
      [(data-list)
       (check (and (not id) (not data) (pair? children)) "invalid data List")
       (for ([child (in-list children)]) (walk child bound #t))]
      [(splice)
       (check (and element? (not id) (not data) (= (length children) 1)) "invalid splice")
       (walk (car children) bound)]
      [(group)
       (check (and (memq data '(let list cond quote quasiquote)) (= (length children) 1)) "invalid sugar group")
       (walk (car children) bound)]
      [else (check #f "unknown node kind")]))
  (for ([binding (in-list bindings)])
    (check (and (symbol? (source-binding-name binding))
                (location? (source-binding-location binding))
                (boolean? (source-binding-recursive? binding))
                (list? (source-binding-dependencies binding))
                (andmap (lambda (id) (memv id global-ids)) (source-binding-dependencies binding)))
           "invalid declaration")
    (when (recursive-binding? binding)
      (check (source-binding-recursive? binding) "annotation on nonrecursive name")
      (check-annotation 'rec (source-binding-id binding) (source-binding-location binding)
                        (recursive-binding-annotation binding)))
    (walk (source-binding-value binding) global-ids))
  (for ([node (in-list expressions)]) (walk node global-ids))
  (check (zero? (hash-count pending)) "unaccounted annotation")
  (check (= (hash-count seen) (hash-count registered)) "unaccounted source expression")
  (define expected
    (append (map (lambda (id) (list 'binding id)) global-ids)
            (map (lambda (node) (list 'expression (source-node-id node))) expressions)))
  (check (and (= (length forms) (length expected))
              (= (length forms) (length (remove-duplicates forms equal?)))
              (andmap (lambda (entry) (member entry expected equal?)) forms))
         "missing or duplicate top-level form")
  view)

;; Project validated source nodes, never re-read their printed text. Keep the
;; IDs of surviving expressions, including roots now exposed at top level.
(define (erase-source-view view)
  (define forms (source-view-forms view))
  (validate-source-view view (length forms))
  (define changed? #f)
  (define (erase node)
    (define children (map erase (source-node-children node)))
    (when (and (parameter-node? node) (parameter-node-annotation node)) (set! changed? #t))
    (cond [(memq (source-node-kind node) '(type-lambda type-apply))
           (set! changed? #t)
           (car children)]
          [(reference-node? node) node]
          [else (struct-copy source-node node [children children])]))
  (define bindings
    (for/list ([binding (in-list (source-view-bindings view))])
      (when (recursive-binding? binding) (set! changed? #t))
      (struct-copy source-binding binding [value (erase (source-binding-value binding))])))
  (define roots (make-hasheqv))
  (define expressions
    (for/list ([node (in-list (source-view-expressions view))])
      (define result (erase node))
      (hash-set! roots (source-node-id node) (source-node-id result))
      result))
  (if changed?
      (erased-view bindings expressions
                   (filter (lambda (entry) (not (memq (cadr entry) '(type-lambda type-apply))))
                           (source-view-registry view))
                   (for/list ([form (in-list forms)])
                     (if (eq? (car form) 'expression)
                         (list 'expression (hash-ref roots (cadr form))) form))
                   (hash))
      view))
