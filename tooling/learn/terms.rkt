#lang racket/base

;; Display-only projections. Binding IDs and substitutions come from the
;; expander. Printed names are never looked up to decide what a term means.
(require racket/list racket/pretty racket/string
         "../../lang/static-data.rkt" "../../lang/macro-data.rkt"
         (only-in "../../lang/static-source.rkt" location)
         "../../runner/diagnostics.rkt")
(provide show-terms matching-entries coordinates where safe)

(define (safe text) (diagnostic-fragment text #f))
(define (coordinates at)
  (list (source-location-source at) (source-location-line at) (source-location-column at)))
(define (where at)
  (string-append (safe (apply format "~a:~a:~a" (coordinates at)))
                 (if (expansion-site? at)
                     (format " [expansion #~a]" (add1 (expansion-site-use at))) "")))

(define (block value)
  (for ([line (in-list (string-split (pretty-format value 74 #:mode 'write) "\n"))])
    (printf "  ~a\n" (safe line))))

;; Store syntax from the restricted reader, including template atoms and
;; inactive data. Only the selected pieces are converted to printed data.
(define (index-forms forms trace focus)
  (define index (make-hash))
  (define owners (make-hash))
  (define selected (make-hasheq))
  (for ([form (in-list forms)])
    (let visit ([stx form])
      (define at (location stx))
      (hash-set! index at stx)
      (hash-set! owners at form)
      (when (equal? focus (coordinates at)) (hash-set! selected form #t))
      (for-each visit (or (syntax->list stx) '()))))
  (when (and focus (hash-empty? selected)) (raise 'unknown-location))
  ;; Associate generated terms with the written call, even for nested
  ;; calls. Selecting a rule also shows each form in which it expanded.
  (define callers (make-hasheqv))
  (define (owner at)
    (if (expansion-site? at)
        (hash-ref callers (expansion-site-use at))
        (hash-ref owners at)))
  (when trace
    (for ([use (in-list (macro-view-uses trace))])
      (define form (owner (macro-use-call use)))
      (hash-set! callers (macro-use-id use) form)
      (when (hash-ref selected (owner (macro-use-rule use)) #f)
        (hash-set! selected form #t))))
  (values (lambda (at) (syntax->datum (hash-ref index (plain-location at))))
          (lambda (at) (or (not focus) (hash-ref selected (owner at) #f)))))

;; Each validated replacement is a tree in child-before-parent order.
;; Its last site is its root, even for a single captured identifier.
(define (replacement-roots trace)
  (define roots (make-hasheqv))
  (for ([site (in-list (macro-view-emitted trace))])
    (hash-set! roots (expansion-site-use site) (expansion-site-serial site)))
  roots)

(define (matching-entries original focus)
  (define trace (and (macro-view? original) original))
  (define selected (make-hasheqv))
  (define (matches? at)
    (or (equal? focus (coordinates at))
        (and (expansion-site? at) (hash-ref selected (expansion-site-serial at) #f))))
  ;; A call may expand to another call. Follow only roots, never count
  ;; unrelated expressions introduced by the same template as results.
  (when trace
    (define roots (replacement-roots trace))
    (for ([use (in-list (macro-view-uses trace))] #:when (matches? (macro-use-call use)))
      (hash-set! selected (hash-ref roots (macro-use-id use)) #t)))
  (filter (lambda (entry) (matches? (caddr entry)))
          (source-view-registry (if trace (macro-view-source trace) original))))

(define (show-expansions trace read-at visible?)
  (define roots (replacement-roots trace))
  (define emitted (make-hasheqv))
  (for ([site (in-list (macro-view-emitted trace))])
    (define children (expansion-site-children site))
    (hash-set! emitted (expansion-site-serial site)
               (if children
                   (for/list ([child (in-list children)]) (hash-ref emitted child))
                   (read-at site))))
  (for ([use (in-list (macro-view-uses trace))]
        #:when (visible? (macro-use-call use)))
    (define call (macro-use-call use))
    (define id (macro-use-id use))
    (printf "\nExpansion #~a at ~a\n" (add1 id) (where call))
    (block (if (expansion-site? call)
               (hash-ref emitted (expansion-site-serial call))
               (read-at call)))
    (printf "Definition at ~a. Rule at ~a produced\n"
            (where (macro-use-definition use)) (where (macro-use-rule use)))
    (block (hash-ref emitted (hash-ref roots id)))))

(define (show-erased typed view read-at visible?)
  ;; Let nodes carry binding tokens but no spelling. A reference supplies
  ;; a readable hint. Unused binders can always be shown by number alone.
  (define names (make-hasheqv))
  (define (collect node)
    (define id (source-node-data node))
    (case (source-node-kind node)
      [(reference)
       (unless (hash-has-key? names id)
         (hash-set! names id (read-at (source-node-location node))))]
      [(lambda)
       (when (parameter-node? node)
         (define param (read-at (parameter-node-parameter-location node)))
         (hash-set! names id (if (pair? param) (cadr param) param)))])
    (for-each collect (source-node-children node)))
  (for ([b (in-list (source-view-bindings typed))])
    (hash-set! names (source-binding-id b) (source-binding-name b))
    (collect (source-binding-value b)))
  (for-each collect (source-view-expressions typed))
  (define (name id)
    (string->symbol (format "~a·~a" (hash-ref names id 'unused) id)))
  (define external (make-hasheqv))
  (define (term node)
    (define data (source-node-data node))
    (define children (source-node-children node))
    (case (source-node-kind node)
      [(reference)
       (when (hash-has-key? definitions data) (hash-set! external data #t))
       (name data)]
      [(builtin) data]
      [(literal)
       (define value (read-at (source-node-location node)))
       ;; A quoted name is the byte string passed to make-symbol.
       (if (and (eq? data 'String) (symbol? value)) (symbol->string value) value)]
      [(group) (term (car children))]
      [(lambda) (list 'lambda (list (name data)) (term (car children)))]
      [(application) (map term children)]
      [(let) (list (list 'lambda (list (name data)) (term (cadr children)))
                   (term (car children)))]
      [(data-list)
       (foldr (lambda (item tail)
                (if (eq? 'splice (source-node-kind item))
                    (list (list 'append (term (car (source-node-children item)))) tail)
                    (list (list 'cons (term item)) tail)))
              'NIL children)]
      [else (error 'learn "unexpected erased node")]))
  (define definitions
    (for/hasheqv ([b (in-list (source-view-bindings view))])
      (values (source-binding-id b) b)))
  (define expressions
    (for/hasheqv ([e (in-list (source-view-expressions view))])
      (values (source-node-id e) e)))
  (printf "\nAfter expansion and type erasure\n")
  (printf "Each ·number identifies one binding. Library names and literals abbreviate their encodings.\n")
  (for ([form (in-list (source-view-forms view))])
    (define id (cadr form))
    (case (car form)
      [(binding)
       (define b (hash-ref definitions id))
       (when (visible? (source-binding-location b))
         (define body (term (source-binding-value b)))
         (printf "~a =\n" (format-user-name (name id)))
         (block (if (source-binding-recursive? b)
                    (list 'raw-fix (list 'lambda (list (name id)) body)) body)))]
      [(expression)
       (define node (hash-ref expressions id))
       (when (visible? (source-node-location node))
         (displayln "Expression")
         (block (term node)))]))
  (for ([b (in-list (source-view-bindings view))]
        #:when (and (hash-has-key? external (source-binding-id b))
                    (not (visible? (source-binding-location b)))))
    (printf "~a is defined at ~a\n" (format-user-name (name (source-binding-id b)))
            (where (source-binding-location b)))))

(define (show-terms forms original erased focus)
  (define trace (and (macro-view? original) original))
  (define-values (read-at visible?) (index-forms forms trace focus))
  (printf "\nWritten forms~a\n" (if focus " around this location" ""))
  (for ([form (in-list forms)] #:when (visible? (location form)))
    (displayln (where (location form)))
    (block (syntax->datum form)))
  (when trace (show-expansions trace read-at visible?))
  (show-erased (if trace (macro-view-source trace) original) erased read-at visible?))
