#lang racket/base

;; Private syntax-rules machinery. No Racket transformer is created. The
;; caller validates the syntax alphabet and supplies binding and limit checks.
(require (only-in racket/list drop last split-at-right))
(provide compile-rule match-rule substitute-rule macro-error)

;; Only fixed frontend reasons and source coordinates may reach the launcher.
(define (macro-error message form [piece #f] [related '()])
  (define blamed (syntax-property (or piece form) 'attalambda-macro-error message))
  (raise-syntax-error #f message (if piece form blamed) (and piece blamed) related))

;; In a pattern, each repeated list owns an independent column of rows.
;; A template repetition selects one row from each of its driving columns.
;; Each column has a distinct key. Nested columns live in their parent row.
(struct column (parent) #:prefab)
(struct variable (name owner) #:prefab)
(struct group (source fixed repeated columns) #:prefab)

(define (owner path) (and (pair? path) (car path)))

(define (compile-rule name literals pattern template)
  (define variables (make-hasheq))
  (define (parse-piece stx pattern? path depth [root? #f])
    (define atom (syntax-e stx))
    (define pieces (syntax->list stx))
    (cond
      [pieces
       (define items (if root? (cdr pieces) pieces))
       (define repeat? (and (pair? items) (eq? (syntax-e (last items)) '...)))
       (when (and repeat? (null? (cdr items)))
         (macro-error "ellipsis needs a preceding piece" stx))
       (define-values (prefix suffix)
         (if repeat? (split-at-right items 2) (values items '())))
       (define fixed
         (for/list ([item (in-list prefix)])
           (parse-piece item pattern? path depth)))
       (define axis (and repeat? (if pattern? (column (owner path)) (make-hasheq))))
       (define repeated
         (and repeat?
              (parse-piece (car suffix) pattern? (cons axis path) (add1 depth))))
       (when (and repeat? (not pattern?) (hash-empty? axis))
         (macro-error "template repetition needs a repeated variable" stx))
       (group stx fixed repeated (cond [(not repeat?) '()]
                                       [pattern? (list axis)]
                                       [else (hash-keys axis)]))]
      [(eq? atom '...) (macro-error "misplaced ellipsis" stx)]
      [(not (identifier? stx)) stx]
      [pattern?
       (cond [(eq? atom '_) '_]
             [(hash-has-key? literals atom) stx]
             [(hash-has-key? variables atom)
              (macro-error "duplicate pattern variable" stx)]
             [else
              (hash-set! variables atom (cons depth path))
              (variable atom (owner path))])]
      [(hash-ref variables atom #f)
       => (lambda (binding)
            (define extra (- depth (car binding)))
            (when (negative? extra)
              (macro-error "missing template ellipsis" stx))
            ;; Align outermost levels. Extra inner levels reuse the selection.
            (define keys (cdr binding))
            (when (pair? keys)
              (for ([key (in-list keys)] [drivers (in-list (drop path extra))]
                    #:break (hash-has-key? drivers key))
                (hash-set! drivers key #t)))
            (variable atom (owner keys)))]
      [else stx]))
  (define parts (syntax->list pattern))
  (unless (and (pair? parts) (identifier? (car parts))
               (memq (syntax-e (car parts)) (list '_ (syntax-e name))))
    (macro-error "expected a pattern starting with _ or the macro name" pattern))
  (values (parse-piece pattern #t '() 0 #t) (parse-piece template #f '() 0)))

;; Each attempt builds its own immutable captures. An empty repetition
;; still binds its column, even when a nested piece contains no variables.
;; The metadata validator can walk the same pattern over inert locations
;; using the recorded children and the original reader atoms.
(define (match-rule pattern call same-binding? [capture void]
                    #:children [children syntax->list] #:original [original values])
  (let/ec mismatch
    (define (match piece input captures)
      (cond
        [(group? piece)
         (define items (children input))
         (unless items (mismatch #f))
         (define fixed (group-fixed piece))
         (define repeated (group-repeated piece))
         (define args (if (eq? piece pattern) (cdr items) items))
         (unless ((if repeated >= =) (length args) (length fixed)) (mismatch #f))
         (define next
           (for/fold ([env captures]) ([part (in-list fixed)] [arg (in-list args)])
             (match part arg env)))
         (if repeated
             (hash-set next (car (group-columns piece))
                       (for/vector ([arg (in-list (drop args (length fixed)))])
                         (match repeated arg (hasheq))))
             next)]
        [(eq? piece '_) (capture '_ input) captures]
        [(variable? piece)
         (capture (variable-name piece) input)
         (hash-set captures (variable-name piece) input)]
        [(if (identifier? piece)
             (and (identifier? (original input)) (same-binding? piece (original input)))
             (equal? (syntax-e piece) (syntax-e (original input))))
         captures]
        [else (mismatch #f)]))
    (match pattern call (hasheq))))

;; The original syntax object supplies context and source coordinates.
;; Allocate a distinct occurrence for every copy, including nested data.
(define (substitute-rule template captures introduce emit! unequal!
                         [mark (lambda (original result copied?) result)])
  (define (copy stx)
    (emit!)
    (define parts (syntax->list stx))
    (mark stx (datum->syntax stx (if parts (map copy parts) (syntax-e stx)) stx) #t))
  (define (build piece env)
    (cond
      [(group? piece)
       (emit!)
       (define origin (group-source piece))
       (define fixed (for/list ([part (in-list (group-fixed piece))]) (build part env)))
       ;; Select whole rows by reference. Repeating one variable must not
       ;; copy a wide row of unrelated bindings on each use.
       (define keys (group-columns piece))
       (define columns
         (for/list ([key (in-list keys)])
           (hash-ref (hash-ref env (column-parent key)) key)))
       (define count (if (null? columns) 0 (vector-length (car columns))))
       (unless (andmap (lambda (rows) (= count (vector-length rows))) columns)
         (unequal!))
       (define suffix
         (for/list ([index (in-range count)])
           (define selected
             (for/fold ([rows env]) ([key (in-list keys)] [items (in-list columns)])
               (hash-set rows key (vector-ref items index))))
           (build (group-repeated piece) selected)))
       (mark origin (datum->syntax origin (append fixed suffix) origin) #f)]
      [(variable? piece)
       (copy (hash-ref (hash-ref env (variable-owner piece)) (variable-name piece)))]
      [else
       (emit!)
       (mark piece (if (identifier? piece) (introduce piece)
                       (datum->syntax piece (syntax-e piece) piece)) #f)]))
  (build template (hasheq #f captures)))
