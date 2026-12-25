#lang racket/base

;; The caller alone supplies filenames. A module name can only select
;; an already captured member of this program.
(require "source-file.rkt" "source-reader.rkt")
(provide read-program program? program-entry program-modules program-links program-exports
         program-body program-problem? program-problem-path program-syntax-problem)

(struct program source-buffer (entry modules links exports) #:transparent)
(struct program-problem source-problem (path) #:transparent)
;; Preserve declaration order for metadata and index each export once
;; for the clients that select it.
(struct unit (name path imports exports export-index body))
(struct dependency (name items))
(struct selection (remote local))

;; These are source spellings. Keep Racket module and transformer
;; declarations out of the loader's permitted host vocabulary.
(define macro-keyword (string->symbol "define-syntax"))
(define declaration-heads (list 'def 'rec macro-keyword))

(define (reject at message)
  (raise (program-problem 'invalid message (syntax-line at) (syntax-column at)
                          (syntax-source at))))

(define (identifier at)
  (unless (identifier? at) (reject at "expected an identifier"))
  (syntax-e at))

(define (claim! table id)
  (define name (identifier id))
  (when (hash-has-key? table name) (reject id (format "duplicate name: ~s" name)))
  (hash-set! table name #t))

(define (read-unit path duplicate? entry?)
  (define source (inspect-source-file path duplicate?))
  (when (source-problem? source)
    (raise (program-problem (source-problem-kind source) (source-problem-reason source)
                            (source-problem-line source) (source-problem-column source) path)))
  (define parsed
    (parse-source-buffer path (validated-source-text source)
                         #:line (validated-source-line source)
                         #:column (validated-source-column source)
                         #:position (validated-source-position source)))
  (define forms (source-buffer-forms parsed))
  (unless (eq? (source-buffer-status parsed) 'complete)
    (raise (program-problem 'invalid (or (source-buffer-message parsed) "expected one module")
                            (source-buffer-line parsed) (source-buffer-column parsed) path)))
  (when (pair? (cdr forms)) (reject (cadr forms) "expected one module per file"))
  (define root (car forms))
  (define parts (syntax->list root))
  (unless (and parts (>= (length parts) 4) (eq? (syntax-e (car parts)) (string->symbol "module")))
    (reject root "expected (module name (import ...) (export ...) body ...)"))
  (define name (cadr parts))
  (identifier name)
  (define (clause stx head)
    (define items (syntax->list stx))
    (unless (and (pair? items) (eq? (syntax-e (car items)) head))
      (reject stx (format "expected (~a ...)" head)))
    (cdr items))
  (define local (make-hasheq))
  (define (bind! id)
    (when (or (memq (identifier id) declaration-heads)
              (memq (syntax-e id) '(#%module-begin #%app #%datum #%top)))
      (reject id "reserved module binding"))
    (claim! local id))
  (define dependencies (make-hasheq))
  (define imports
    (for/list ([group (in-list (clause (caddr parts) 'import))])
      (define items (syntax->list group))
      (unless (and (pair? items) (pair? (cdr items)))
        (reject group "expected a module and one or more imported names"))
      (claim! dependencies (car items))
      (define selected (make-hasheq))
      (dependency
       (car items)
       (for/list ([item (in-list (cdr items))])
         (define names (if (identifier? item) (list item item) (clause item 'rename)))
         (unless (= 2 (length names)) (reject item "expected (rename original local)"))
         (claim! selected (car names))
         (bind! (cadr names))
         (selection (car names) (cadr names))))))
  ;; Only classify declaration slots here. The language validates each
  ;; complete definition, its annotations and its body during expansion.
  (define body (cddddr parts))
  (define defined (make-hasheq))
  (for ([form (in-list body)])
    (define terms (syntax->list form))
    (define head (and (pair? terms) (syntax-e (car terms))))
    (cond
      [(memq head declaration-heads)
       (unless (pair? (cdr terms)) (reject form "missing definition name"))
       (define raw (cadr terms))
       (define typed (and (eq? head 'rec) (syntax->list raw)))
       (define id (if (and typed (= (length typed) 3) (eq? (syntax-e (car typed)) ':))
                      (cadr typed) raw))
       (bind! id)
       (hash-set! defined (syntax-e id) #t)]
      [(not entry?) (reject form "only the entry module may contain expressions")]))
  (define export-index (make-hasheq))
  (define exports (clause (cadddr parts) 'export))
  (for ([id (in-list exports)])
    (claim! export-index id)
    (unless (hash-has-key? defined (syntax-e id))
      (reject id "export requires a local definition")))
  (unit name path imports (map syntax-e exports) export-index body))

(define (read-program paths)
  (define files (make-hasheqv))
  (define (duplicate? id)
    (cond [(hash-has-key? files id) #t]
          [else (hash-set! files id #t) #f]))
  (define units
    (for/list ([path (in-list paths)] [index (in-naturals)])
      (read-unit path duplicate? (zero? index))))
  (define by-name (make-hasheq))
  (for ([item (in-list units)])
    (define id (unit-name item))
    (when (hash-has-key? by-name (syntax-e id)) (reject id "duplicate module"))
    (hash-set! by-name (syntax-e id) item))
  (define state (make-hasheq))
  (define ordered '())
  (define links (hash))
  (define (visit item)
    (hash-set! state item 'visiting)
    (for ([edge (in-list (unit-imports item))])
      (define name (dependency-name edge))
      (define target (hash-ref by-name (syntax-e name) #f))
      (unless target (reject name (format "missing module: ~s" (syntax-e name))))
      (case (hash-ref state target #f)
        [(visiting) (reject name (format "import cycle through ~s" (syntax-e name)))]
        [(done) (void)]
        [else (visit target)])
      (for ([binding (in-list (dependency-items edge))])
        (define id (selection-remote binding))
        (unless (hash-has-key? (unit-export-index target) (syntax-e id))
          (reject id (format "~s does not export ~s" (syntax-e name) (syntax-e id))))
        (set! links (hash-set links
                              (cons (unit-path item) (syntax-e (selection-local binding)))
                              (cons (unit-path target) (syntax-e id))))))
    (hash-set! state item 'done)
    (set! ordered (cons item ordered)))
  (define entry (car units))
  (visit entry)
  (for ([item (in-list units)] #:unless (hash-has-key? state item))
    (reject (unit-name item) "unreachable module"))
  (define sorted (reverse ordered))
  (define forms
    (apply append
           (for/list ([item (in-list sorted)])
             (define scope (make-syntax-introducer))
             (map (lambda (form) (scope form 'add)) (unit-body item)))))
  (define modules
    (for/list ([item (in-list sorted)])
      (list (unit-path item) (syntax-e (unit-name item))
            (map (lambda (edge) (syntax-e (dependency-name edge))) (unit-imports item))
            (unit-exports item))))
  (program 'complete "" forms #f #f #f (unit-path entry) modules links
           (for/hasheq ([name (in-list (unit-exports entry))]) (values name #t))))

;; Only inert data crosses into the expander. Never supply a Racket
;; require path, a session binding or an evaluator through this property.
(define (program-body parsed body)
  (if (program? parsed)
      (syntax-property body 'attalambda-program
                       (list (program-entry parsed) (program-exports parsed)
                             (program-links parsed)))
      body))

(define (program-syntax-problem parsed failure)
  (define exprs (exn:fail:syntax-exprs failure))
  (define first (syntax-failure-expression failure))
  (define (known? stx)
    (and stx (assoc (syntax-source stx) (program-modules parsed))))
  (define at
    (or (and (known? first) first)
        (for/or ([item (in-list (program-modules parsed))]) (source-syntax exprs (car item)))))
  (unless at (raise failure))
  (program-problem 'invalid (syntax-failure-reason (and (known? first) first))
                   (syntax-line at) (syntax-column at) (syntax-source at)))
