#lang racket/base

;; Private frontend only. A unit owns the rules and accounting for one
;; snapshot. The frontend, never the source, decides which children are live.
(require (only-in syntax/id-table make-immutable-bound-id-table
                  bound-id-table-set bound-id-table-ref)
         "macro-rules.rkt")
(provide empty-scope bind-name binding-of
         prepare-macros macro-unit-scope expand-macros save-macros)

;; Binding identities are opaque. Names, including introduced names, stay
;; syntax objects throughout. A separate instance can hold type bindings.
(define empty-scope (make-immutable-bound-id-table))
(define (bind-name scope id [identity (gensym 'binding)])
  (bound-id-table-set scope id identity))
(define (binding-of scope id)
  (and (identifier? id) (bound-id-table-ref scope id #f)))

(struct macro-unit (scope rules program? [work #:mutable] [output #:mutable]))
;; Entries expand in distinct phase instances. Prefabs carry only the
;; checked pattern, template and lexical links between those instances.
(struct rule (source pattern template pattern-size template-size) #:prefab)
(struct saved (definition bindings program?) #:prefab)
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
(define (prepare-macros forms [base empty-scope] [link #f])
  (define names (map header forms))
  (define seen empty-scope)
  (define scope
    (for/fold ([env base]) ([name (in-list names)])
      (when (binding-of seen name)
        (macro-error "duplicate macro name" name))
      (set! seen (bind-name seen name #t))
      (bind-name env name)))
  (define unit
    (macro-unit (if link (link scope) scope) (make-hasheq) (and link #t) work-limit output-limit))
  (for ([name (in-list names)] [form (in-list forms)])
    (hash-set! (macro-unit-rules unit) (binding-of scope name)
               (cons name (compile-declaration unit form name))))
  unit)

;; Build the whole group before linking it, including forward and mutual
;; references. Retain only names mentioned in the declaration, never
;; another entry's budget or the session's visible-name table.
(define (save-macros unit forms saved-link visible?)
  (define scope (macro-unit-scope unit))
  (define group (make-hasheq))
  (define entries
    (for/list ([form (in-list forms)])
      (define name (header form))
      (define key (binding-of scope name))
      (define macro (saved (hash-ref (macro-unit-rules unit) key) (make-hasheq) (macro-unit-program? unit)))
      (hash-set! group key macro)
      (list (syntax-e name) #f macro)))
  (for ([form (in-list forms)] [entry (in-list entries)])
    (define bindings (saved-bindings (caddr entry)))
    (define (link stx)
      (define key (binding-of scope stx))
      (cond [key
             (hash-set! bindings (syntax-e stx) (cons stx (saved-link stx (hash-ref group key key))))]
            [(syntax->list stx) => (lambda (items) (for-each link items))]))
    (link (caddr (syntax->list form))))
  (for/list ([form (in-list forms)] [entry (in-list entries)] #:when (visible? (header form)))
    entry))

(define (substitute unit definition saved-bindings call scope fail selected)
  (define (home id)
    (cond [saved-bindings
           (define link (hash-ref saved-bindings (syntax-e id) #f))
           (and link (bound-identifier=? (car link) id) (cdr link))]
          [else (binding-of (macro-unit-scope unit) id)]))
  (define (same-binding? literal argument)
    (define expected (home literal))
    (define actual (binding-of scope argument))
    ;; A saved term link is (local module export). Only the last two
    ;; fields identify it. Each importing module can choose a local name.
    (cond [(not expected) (and (not actual) (eq? (syntax-e literal) (syntax-e argument)))]
          [(and (pair? expected) (pair? actual)) (equal? (cdr expected) (cdr actual))]
          [else (eq? expected actual)]))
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
         (define binding (home id))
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
  (define (walk stx scope depth parents parent visitor in-program?)
    (define parts (syntax-e stx))
    (define head (if (pair? parts) (car parts) stx))
    (define key (binding-of scope head))
    (define definition
      (if (saved? key) (saved-definition key) (hash-ref (macro-unit-rules unit) key #f)))
    (cond
      [definition
       ;; A saved template can come from a different file or entry.
       ;; Keep a location in the submitting entry for the shell's source
       ;; check, even through nested calls into still older definitions.
       (define caller (or (syntax-property stx 'attalambda-macro-call)
                          (and (saved? key) (datum->syntax #f 'call stx))))
       ;; Keep file names throughout a linked expansion, even when the
       ;; template invokes a keyword supplied by a later shell entry.
       (define program? (or in-program? (and (saved? key) (saved-program? key))))
       (define (origin piece)
         (if (or program? (saved? key))
             (format "~a:~a" (syntax-source piece) (point piece))
             (point piece)))
       (define (where source)
         (string-append (or (syntax-property stx 'attalambda-macro-context) "")
                        (format " (call ~a, definition ~a~a)"
                                (if program? (origin stx) (point stx)) (origin (car definition))
                                (if source (format ", rule ~a" (origin source)) ""))))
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
                      (define marked (mark original output copied?))
                      (syntax-property
                       (if caller (syntax-property marked 'attalambda-macro-call caller) marked)
                       'attalambda-macro-context context))))
       (define-values (result extended source id)
         (substitute unit definition (and (saved? key) (saved-bindings key)) stx scope fail selected))
       (walk result extended (add1 depth) (list* stx (car definition) source parents)
             id visitor program?)]
      [else
       (visitor stx scope
                (lambda (child [inner scope] [next visitor])
                  (walk child inner depth parents parent next in-program?)))]))
  (walk expression initial 0 '() #f visit (macro-unit-program? unit)))
