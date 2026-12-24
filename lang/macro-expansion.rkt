#lang racket/base

;; Private frontend only. A unit owns the rules and accounting for one
;; snapshot. The frontend, never the source, decides which children are live.
(require (only-in syntax/id-table make-immutable-bound-id-table
                  bound-id-table-set bound-id-table-ref)
         "macro-rules.rkt")
(provide empty-scope bind-name binding-of
         prepare-macros macro-unit-scope expand-macros)

;; Binding identities are opaque. Names, including introduced names, stay
;; syntax objects throughout. A separate instance can hold type bindings.
(define empty-scope (make-immutable-bound-id-table))
(define (bind-name scope id [identity (gensym 'binding)])
  (bound-id-table-set scope id identity))
(define (binding-of scope id)
  (and (identifier? id) (bound-id-table-ref scope id #f)))

(struct macro-unit (scope rules [work #:mutable] [output #:mutable]))
(struct rule (source pattern template pattern-size template-size))
(define depth-limit 64)
(define work-limit 1048576)
(define output-limit 65536)

(define (charge! unit cost fail)
  (when (> cost (macro-unit-work unit)) (fail "macro work limit (1048576) exceeded"))
  (set-macro-unit-work! unit (- (macro-unit-work unit) cost)))

;; Count the reader's tree, including empty lists. Validate even discarded
;; syntax. Stop at the work limit without measuring the rest of the tree.
(define (measure stx remaining fail)
  (define size 0)
  (define (walk part)
    (when (= size remaining) (fail "macro work limit (1048576) exceeded"))
    (set! size (add1 size))
    (define atom (syntax-e part))
    (cond [(or (identifier? part) (string? atom) (and (rational? atom) (exact? atom))
               (and (char? atom) (<= (char->integer atom) 127))) (void)]
          [(syntax->list part) => (lambda (items) (for-each walk items))]
          [else (fail "unsupported macro syntax" #:piece part)]))
  (walk stx)
  size)

;; These contextual spellings are data. Keep the corresponding host
;; transformer forms out of this module's identifier allowlist.
(define (spelling id) (and (identifier? id) (symbol->string (syntax-e id))))
(define (header form)
  (define parts (syntax->list form))
  (unless (and parts (= (length parts) 3) (equal? (spelling (car parts)) "define-syntax"))
    (macro-error "expected (define-syntax name (syntax-rules ...))" form))
  (define name (cadr parts))
  (unless (and (identifier? name)
               (not (member (spelling name)
                            '("def" "rec" "define-syntax" "syntax-rules" "_" "..."
                              "#%app" "#%datum" "#%top" "#%module-begin"))))
    (macro-error "invalid macro name" name))
  name)

(define (compile-declaration unit form name)
  (define (fail message #:piece [piece #f]) (macro-error message form piece))
  (define size (measure form (macro-unit-work unit) fail))
  (charge! unit size fail)
  (define parts (syntax->list (caddr (syntax->list form))))
  (unless (and parts (>= (length parts) 3) (equal? (spelling (car parts)) "syntax-rules"))
    (fail "expected syntax-rules with a literal list and at least one rule"))
  (define ids (syntax->list (cadr parts)))
  (unless ids (fail "expected a list of literal identifiers"))
  (define literals (make-hasheq))
  (for ([id (in-list ids)])
    (define key (syntax-e id))
    (unless (and (identifier? id) (not (memq key '(_ ...))) (not (hash-has-key? literals key)))
      (macro-error "invalid or duplicate literal identifier" id))
    (hash-set! literals key #t))
  (for/list ([source (in-list (cddr parts))])
    (define pair (syntax->list source))
    (unless (and pair (= (length pair) 2))
      (macro-error "expected (pattern template)" source))
    (define pattern (car pair))
    (define template (cadr pair))
    (define-values (compiled replacement) (compile-rule name literals pattern template))
    (rule source compiled replacement (measure pattern size fail) (measure template size fail))))

;; The caller supplies the unit's ordinary bindings and classified declarations.
;; Collect all keywords first so forward and recursive references resolve.
(define (prepare-macros forms [base empty-scope])
  (define names (map header forms))
  (define seen (make-hasheq))
  (define scope
    (for/fold ([env base]) ([name (in-list names)])
      (when (hash-has-key? seen (syntax-e name))
        (macro-error "duplicate macro name" name))
      (hash-set! seen (syntax-e name) #t)
      (bind-name env name)))
  (define unit (macro-unit scope (make-hasheq) work-limit output-limit))
  (for ([name (in-list names)] [form (in-list forms)])
    (hash-set! (macro-unit-rules unit) (binding-of scope name)
               (cons name (compile-declaration unit form name))))
  unit)

(define (substitute unit definition call scope fail selected)
  (define home (macro-unit-scope unit))
  (define (same-binding? literal argument)
    (define expected (binding-of home literal))
    (define actual (binding-of scope argument))
    (if expected (eq? expected actual)
        (and (not actual) (eq? (syntax-e literal) (syntax-e argument)))))
  (define size (measure call (macro-unit-work unit) fail))
  (let try ([rules (cdr definition)])
    (when (null? rules) (fail "no matching macro rule"))
    (define candidate (car rules))
    (define (rule-fail message) (fail message (rule-source candidate)))
    (charge! unit (+ size (rule-pattern-size candidate)) rule-fail)
    ;; Never publish captures from a rule which failed partway through.
    (define pieces '())
    (define (capture name item) (set! pieces (cons (cons name item) pieces)))
    (define captures (match-rule (rule-pattern candidate) call same-binding? capture))
    (cond
      [(not captures) (try (cdr rules))]
      [else
       (charge! unit (rule-template-size candidate) rule-fail)
       ;; One introduction scope per invocation. Bind only introduced
       ;; references to their original identities. Captures keep their own
       ;; scopes, so a supplied binder can still bind a supplied body.
       (define fresh (make-syntax-introducer))
       (define extended scope)
       (define (introduce id)
         (define introduced (fresh id 'add))
         (define binding (binding-of home id))
         (when binding (set! extended (bind-name extended introduced binding)))
         introduced)
       (define (emit!)
         (when (zero? (macro-unit-output unit))
           (rule-fail "macro output limit (65536) exceeded"))
         (set-macro-unit-output! unit (sub1 (macro-unit-output unit))))
       (define-values (id mark) (selected (rule-source candidate) (reverse pieces)))
       (define result
         (substitute-rule (rule-template candidate) captures introduce emit!
                          (lambda () (rule-fail "unequal repetition lengths")) mark))
       (values result extended (rule-source candidate) id)])))

;; Visit the whole replacement before releasing its depth. A trusted
;; visitor receives a descent procedure for the live children of an ordinary
;; expression. It may extend the lexical scope at each binding boundary.
(define (expand-macros unit expression visit [initial (macro-unit-scope unit)]
                       #:on-use [on-use #f])
  (define (point stx) (format "~a:~a" (syntax-line stx) (syntax-column stx)))
  (define (walk stx scope depth parents parent visitor)
    (define parts (syntax-e stx))
    (define head (if (pair? parts) (car parts) stx))
    (define definition (hash-ref (macro-unit-rules unit) (binding-of scope head) #f))
    (cond
      [definition
       (define (where source)
         (string-append (or (syntax-property stx 'attalambda-macro-context) "")
                        (format " (call ~a, definition ~a~a)" (point stx) (point (car definition))
                                (if source (format ", rule ~a" (point source)) ""))))
       (define (fail message [source #f] #:piece [piece #f])
         (define context (if source (cons source parents) parents))
         (macro-error (string-append message (where source)) stx piece
                      (cons (car definition) (if piece (cons stx context) context))))
       (unless (and (pair? parts) (syntax->list stx)) (fail "expected a proper macro call"))
       (when (= depth depth-limit) (fail "macro depth limit (64) exceeded"))
       (define (selected source pieces)
         (define context (where source))
         (define-values (id mark)
           (if on-use (on-use stx (car definition) source parent pieces)
               (values #f (lambda (original output copied?) output))))
         (values id (lambda (original output copied?)
                      (syntax-property (mark original output copied?)
                                       'attalambda-macro-context context))))
       (define-values (result extended source id)
         (substitute unit definition stx scope fail selected))
       (walk result extended (add1 depth) (list* stx (car definition) source parents)
             id visitor)]
      [else
       (visitor stx scope
                (lambda (child [inner scope] [next visitor])
                  (walk child inner depth parents parent next)))]))
  (walk expression initial 0 '() #f visit))
