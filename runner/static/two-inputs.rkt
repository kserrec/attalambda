#lang racket/base

;; A successful input equation is evidence even when the operation has
;; no proved output. Keep the actual argument sites until both arms finish.
(require racket/list "../../lang/static-data.rkt" "types.rkt" "substitution.rkt"
         "unification.rkt" "proof.rkt" "occurrence.rkt")
(provide (struct-out arm) collect-arm input-order reversed-inputs
         (struct-out input-case) (struct-out case-domain) (struct-out case-signature)
         close-cases environment-schemes apply-inferred-type valid-signature?
         (struct-out case-use) (struct-out input-conflict) (struct-out reversed-conflict)
         instantiate-cases case-types solve-use valid-use?)
(struct arm (variable uses nested) #:transparent)

(define (collect-arm parameter variable visit outer)
  (define uses '())
  (define nested '())
  (define links '())
  (define (observe before after expected actual node)
    ;; A nested function may constrain the outer parameter it captures.
    (when outer (outer before after expected actual node))
    (define previous (apply-type before variable))
    (define current (apply-type after variable))
    (define direct? (and (eq? 'reference (source-node-kind node))
                         (= parameter (source-node-data node))))
    (cond
      [(and (type-form? current)
            (or (type-variable? previous)
                (and direct? (type-form? expected))))
       (set! uses (cons node uses))]
      [(and (type-form? previous) (not (equal? previous current)))
       (set! nested (cons node nested))]
      ;; An equation with a capture can settle in the other arm. Binding
      ;; the capture to an alias of this variable leaves the variable intact.
      [(or direct? (not (equal? previous current))
           (and (type-variable? previous)
                (memv (type-variable-id previous) (type-variables (apply-type before actual)))))
       (set! links (cons node links))]))
  (define result (visit observe))
  ;; Registered occurrences are numbered in expanded source order.
  (define (ordered nodes)
    (sort (remove-duplicates (reverse nodes) eq?) <
          #:key (lambda (node) (or (source-node-id node) +inf.0))))
  ;; Pending calls may still add constraints when the other arm has run.
  (values result (lambda () (arm variable (ordered (if (null? uses) links uses)) (ordered nested)))))

(define (input-order yes no)
  (and (type-form? yes) (type-form? no)
       (solution? (restrict-data yes)) (solution? (restrict-data no))
       (cond [(eq? 'List (type-form-name yes))
              (and (not (eq? 'List (type-form-name no))) 'ordered)]
             [(eq? 'List (type-form-name no)) 'reversed]
             [else #f])))

(define (reversed-inputs owner test left right solved)
  (define location (source-node-location test))
  (define (conflicts input condition)
    (for/list ([node (in-list (arm-uses input))])
      (reversed-conflict 'TYPE_CONFLICT (source-node-location node) owner
                         (format "is-list at ~a:~a excludes this input in the ~a arm"
                                 (source-location-line location) (source-location-column location) condition)
                         #f (solved (arm-variable input)) (source-node-id test) condition)))
  (proof (append (conflicts left "true") (conflicts right "false")) '()))

;; These are private judgments at the tested occurrence and its defining
;; function. Neither can be unified, passed around or used as an HM type.
(struct input-case (type uses nested) #:transparent)
(struct case-domain (binding parameter test yes no) #:transparent)
(struct case-signature (variables domain result restricted) #:transparent)

;; Only the operator of this particular call gets this proof. Keep one
;; substitution for both inputs and the result, including shared variables.
(struct case-use proof (binding operator application argument positive? replacements assumption) #:transparent)
(struct input-conflict problem (other operator domain positive?) #:transparent)
(struct reversed-conflict problem (test arm) #:transparent)

(define (instantiate-cases signature fresh state)
  (define replacements
    (for/hasheqv ([id (in-list (case-signature-variables signature))]) (values id (fresh))))
  ;; Captures already share the surrounding solution. Only newly allocated
  ;; variables need their data restrictions installed.
  (define restricted
    (for/list ([id (in-list (case-signature-restricted signature))]
               #:when (hash-has-key? replacements id))
      (type-variable-id (hash-ref replacements id))))
  (values replacements
          (solution (solution-bindings state) (append restricted (solution-restricted state)))))

(define (case-types signature replacements)
  (define domain (case-signature-domain signature))
  (define (rename type) (substitute-type replacements type))
  (values (rename (input-case-type (case-domain-yes domain)))
          (rename (input-case-type (case-domain-no domain)))
          (rename (case-signature-result signature))))

(define (solve-use state evidence)
  (if (case-use? evidence)
      (struct-copy case-use evidence
        [replacements (for/hasheqv ([(id type) (in-hash (case-use-replacements evidence))])
                        (values id (apply-type state type)))])
      evidence))

(define (valid-use? signature evidence input output)
  (define replacements (case-use-replacements evidence))
  (and (case-signature? signature) (boolean? (case-use-positive? evidence))
       (hash? replacements) (immutable? replacements)
       (= (hash-count replacements) (length (case-signature-variables signature)))
       (for/and ([id (in-list (case-signature-variables signature))])
         (define type (hash-ref replacements id #f))
         (and (monotype? type)
              (or (not (memv id (case-signature-restricted signature)))
                  (solution? (restrict-data type)))))
       (let-values ([(yes no result) (case-types signature replacements)])
         (and (equal? (if (case-use-positive? evidence) yes no) input)
              (solution? (restrict-data input))
              (or (not output) (equal? result output))))))

(define (components domain result)
  (list (input-case-type (case-domain-yes domain))
        (input-case-type (case-domain-no domain)) result))
(define (case-variables domain result)
  (remove-duplicates (append-map type-variables (components domain result))))

(define (valid-signature? signature global?)
  (define domain (case-signature-domain signature))
  (define result (case-signature-result signature))
  (define variables (case-signature-variables signature))
  (define restricted (case-signature-restricted signature))
  (define (valid-input? input)
    (and (input-case? input) (monotype? (input-case-type input))
         (pair? (input-case-uses input)) (list? (input-case-uses input))
         (list? (input-case-nested input))
         (not (check-duplicates (append (input-case-uses input) (input-case-nested input))))
         (andmap (lambda (id) (memv id restricted)) (type-variables (input-case-type input)))))
  (and (case-domain? domain) (monotype? result) (list? variables) (list? restricted)
       (valid-input? (case-domain-yes domain)) (valid-input? (case-domain-no domain))
       (eq? 'ordered (input-order (input-case-type (case-domain-yes domain))
                                  (input-case-type (case-domain-no domain))))
       (let ([all (case-variables domain result)])
         (define (ordered-subset? ids)
           (equal? ids (filter (lambda (id) (memv id ids)) all)))
         (and (if global? (equal? variables all) (ordered-subset? variables))
              (ordered-subset? restricted)))))

(define (close-cases state environment index split parameter left right output)
  (define (addresses nodes) (map (lambda (node) (site index node)) nodes))
  (define (input entry)
    (input-case (apply-type state (arm-variable entry))
                (addresses (arm-uses entry)) (addresses (arm-nested entry))))
  (define domain
    (case-domain (case-function-binding split) parameter (site index (case-function-test split))
                 (input left) (input right)))
  (define result (apply-type state output))
  (define-values (variables restricted)
    (generalize-variables state environment (case-variables domain result)))
  (define (origins entry)
    (list (addresses (arm-uses entry)) (addresses (arm-nested entry))))
  (values (case-signature variables domain result restricted)
          (input-proof '() '() (case-function-binding split) (origins left) (origins right))))

;; Only for computing the free variables of a surrounding environment.
(define (environment-schemes signature)
  (cond [(case-signature? signature)
         (for/list ([type (in-list (components (case-signature-domain signature)
                                              (case-signature-result signature)))])
           (scheme (case-signature-variables signature) type (case-signature-restricted signature)))]
        [signature (list signature)]
        [else '()]))

;; Later equations can still constrain a captured monomorphic variable.
(define (apply-inferred-type state type)
  (define (solve input)
    (struct-copy input-case input [type (apply-type state (input-case-type input))]))
  (define (solve-domain domain)
    (struct-copy case-domain domain [yes (solve (case-domain-yes domain))]
                 [no (solve (case-domain-no domain))]))
  (cond
    [(case-signature? type)
     (define domain (solve-domain (case-signature-domain type)))
     (define result (apply-type state (case-signature-result type)))
     (define-values (_ restricted) (generalize-variables state '() (case-variables domain result)))
     (case-signature (case-signature-variables type) domain result restricted)]
    [(case-domain? type) (solve-domain type)]
    [else (and type (apply-type state type))]))
