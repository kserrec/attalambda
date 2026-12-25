#lang racket/base

(require rackunit racket/list
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../lang/macro-data.rkt" "../lang/macro-source.rkt" "../lang/static-data.rkt"
         (only-in "../lang/static-source.rkt" location)
         "../runner/static/frontend.rkt" "../runner/source-file.rkt" "../runner/source-reader.rkt")

(define source
  "(define-syntax outer (syntax-rules () ((_ x) (inner x))))
   (define-syntax inner (syntax-rules () ((_ x) (add x 1))))
   (outer 7)")
(define (preview text)
  (prepare-source (validated-source 'test text 2 0 18) #:analysis? #t))
(define (parse text)
  (source-buffer-forms (parse-source-buffer 'test text #:line 2 #:position 18)))
(define forms (parse source))
(define result (preview source))
(define declarations (macro-view-declarations result))
(define uses (macro-view-uses result))
(define a (first uses))
(define b (second uses))

(test-case "a complete trace is checked against the reader's original snapshot"
  (check-equal? (validate-macro-view result forms) result)
  (check-equal? (map macro-use-id uses) '(0 1))
  (check-equal? (map macro-use-name uses) '(outer inner))
  (check-equal? (map macro-use-parent uses) '(#f 0))
  (check-equal? (map macro-use-definition uses) (map macro-declaration-location declarations))
  (check-equal? (map macro-use-rule uses) (map (lambda (d) (first (macro-declaration-rules d))) declarations))
  (check-equal? (map (lambda (use) (source-location-line (macro-use-call use))) uses) '(4 2)))

(test-case "missing, duplicated, reordered and forged declaration and use records fail closed"
  (define (trace first second) (struct-copy macro-view result [uses (list first second)]))
  (for ([bad (list #f 'attalambda-macro-preview
                   (struct-copy macro-view result [source #f])
                   (struct-copy macro-view result [declarations (reverse declarations)])
                   (struct-copy macro-view result [declarations (cdr declarations)])
                   (struct-copy macro-view result [declarations (list (first declarations) (first declarations))])
                   (struct-copy macro-view result [uses (list a)])
                   (trace a a) (trace b a)
                   (trace (struct-copy macro-use a [parent 1]) b)
                   (trace a (struct-copy macro-use b [parent 1]))
                   (trace a (struct-copy macro-use b [name 'unknown]))
                   (trace a (struct-copy macro-use b [definition (macro-use-definition a)]))
                   (trace a (struct-copy macro-use b [rule (macro-use-rule a)]))
                   (trace (struct-copy macro-use a [call (macro-use-call b)]) b)
                   (trace a (struct-copy macro-use b [call (macro-use-definition a)])))])
    (check-exn #rx"invalid .*metadata" (lambda () (validate-macro-view bad forms)))))

(test-case "binding names and locations must come from the written definition"
  (define text "(define-syntax m (syntax-rules () ((_) 7))) (def x = (m))")
  (define parsed
    (source-buffer-forms (parse-source-buffer 'test text #:line 2 #:position 18)))
  (define valid (preview text))
  (define view (macro-view-source valid))
  (define original (car (source-view-bindings view)))
  (for ([fake (list (struct-copy source-binding original [name 'forged])
                    (struct-copy source-binding original [recursive? #t])
                    (struct-copy source-binding original [location (macro-use-definition a)]))])
    (check-exn #rx"invalid macro expansion metadata"
               (lambda ()
                 (validate-macro-view
                  (struct-copy macro-view valid
                               [source (struct-copy source-view view [bindings (list fake)])])
                  parsed)))))

(test-case "every copied occurrence belongs to one capture and a valid causal path"
  (define emitted (macro-view-emitted result))
  (define retained (macro-view-retained result))
  (define first-copy (first (macro-use-captures a)))
  (define (alter piece)
    (struct-copy macro-view result
                 [uses (list (struct-copy macro-use a [captures (list piece)]) b)]))
  (define (replace-site site)
    (struct-copy macro-view result [emitted (cons site (cdr emitted))]))
  (for ([bad (list (alter (struct-copy macro-capture first-copy [copies '()]))
                   (alter (struct-copy macro-capture first-copy [name '_]))
                   (alter (struct-copy macro-capture first-copy [copies '(0 0)]))
                   (alter (struct-copy macro-capture first-copy [copies '(65536)]))
                   (alter (struct-copy macro-capture first-copy [location (macro-use-call a)]))
                   (replace-site (struct-copy expansion-site (car emitted) [serial 1]))
                   (replace-site (struct-copy expansion-site (car emitted) [use 2]))
                   (replace-site (struct-copy expansion-site (car emitted) [previous 0]))
                   (struct-copy macro-view result [emitted (reverse emitted)])
                   (struct-copy macro-view result [retained (cons (car retained) retained)])
                   (struct-copy macro-view result [retained '()]))])
    (check-exn #rx"invalid macro expansion metadata" (lambda () (validate-macro-view bad forms))))
  (define view (macro-view-source result))
  (check-exn #rx"invalid macro expansion metadata"
             (lambda ()
               (validate-projection result
                                    (struct-copy source-view view
                                                 [registry (cdr (source-view-registry view))])))))

(test-case "matching locations cannot substitute different bindings through erasure"
  ;; Each pair has the same written spans, registry and expansion IDs.
  ;; The first adds a Bool to a Rat. The second adds two Rats.
  (for ([program '("(def bad = TRUE) (def num = 7) ~a"
                   "(let ((bad TRUE) (num 7)) ~a)")])
    (define (input name)
      ;; A concrete annotation exercises erasure without creating fresh type identities.
      (define call (format "((lambda ((: x Rat)) (bump ~a)) 1)" name))
      (string-append "(define-syntax bump (syntax-rules () ((_ x) (add x 1))))"
                     (format program call)))
    (define actual (preview (input "bad")))
    (define other (preview (input "num")))
    (check-equal? actual (preview (input "bad")))
    (check-true (erased-view? (erase-source-view (macro-view-source actual))))
    (define swapped (struct-copy macro-view actual [source (macro-view-source other)]))
    (for ([wrong (in-list (list swapped other))])
      (check-exn #rx"invalid macro expansion metadata"
                 (lambda () (validate-macro-view wrong (parse (input "bad"))))))
    (for ([project (in-list (list values erase-source-view))])
      (define original (project (macro-view-source actual)))
      (define changed (project (macro-view-source other)))
      (check-equal? (source-view-registry original) (source-view-registry changed))
      (check-not-equal? original changed)
      (check-not-exn (lambda () (validate-projection actual original)))
      (check-exn #rx"invalid macro expansion metadata"
                 (lambda () (validate-projection actual changed))))))

(test-case "a complete trace belongs to the original program, even at identical spans"
  (define (program body)
    (string-append "(define-syntax bump (syntax-rules () ((_ x) (add x 1))))" body))
  (define text (program "(let ((bad TRUE) (num 7)) (bump bad))"))
  (define actual (preview text))
  (for ([body '("(let ((num TRUE) (bad 7)) (bump bad))"
                "(let ((bad UNIT) (num 7)) (bump bad))"
                "(let ((bad TRUE) (num 8)) (bump bad))")])
    (define other (preview (program body)))
    (check-equal? (source-view-registry (macro-view-source actual))
                  (source-view-registry (macro-view-source other)))
    (check-exn #rx"invalid macro expansion metadata"
               (lambda () (validate-macro-view other (parse text))))))

(test-case "an all-capture expansion cannot claim a later matching rule"
  (define text "(define-syntax m (syntax-rules () ((_ x) x) ((_ x) (add TRUE x)))) (m 7)")
  (define actual (preview text))
  (define rules (macro-declaration-rules (first (macro-view-declarations actual))))
  (define use (first (macro-view-uses actual)))
  (check-equal? (macro-use-rule use) (first rules))
  (define changed (struct-copy macro-use use [rule (second rules)]))
  (check-exn #rx"invalid macro expansion metadata"
             (lambda () (validate-macro-view (struct-copy macro-view actual [uses (list changed)])
                                             (parse text)))))

(test-case "source names shared by the snapshot cannot change underneath it"
  (for ([name (list 'test (string->path "test") (string-copy "test"))])
    (define stx (datum->syntax #f 'x (list name 1 0 1 1)))
    (define saved (source-location-source (location stx)))
    (check-equal? saved "test")
    (check-true (immutable? saved))))

(test-case "moving only the annotation cannot move a diagnostic to a stale column"
  (define (program annotation)
    (format "(define-syntax id (syntax-rules () ((_ x) x))) (lambda ((: arg ~a)) (id arg))"
            annotation))
  (define text (program "Foo "))
  (define moved (program " Foo"))
  (check-equal? (map syntax->datum (parse text)) (map syntax->datum (parse moved)))
  (check-exn #rx"invalid macro expansion metadata"
             (lambda () (validate-macro-view (preview moved) (parse text)))))

(test-case "a replacement type annotation cannot switch its type binder"
  (define text "(define-syntax id (syntax-rules () ((_ x) x)))
                ((type-apply (type-apply
                  (type-lambda (a) (type-lambda (b) (id (lambda ((: arg a)) arg))))
                  Bool) Rat) 7)")
  (define actual (preview text))
  (define view (macro-view-source actual))
  ;; Keep both original type identities. Change only which one arg uses.
  (define annotations (source-view-annotations view))
  (define (switch node [inner #f])
    (define binder
      (if (eq? (source-node-kind node) 'type-lambda)
          (written-type-name (source-node-data node))
          inner))
    (if (parameter-node? node)
        (let ([annotation (struct-copy written-type (parameter-node-annotation node)
                                       [name binder])]
              [owner (list 'lambda (source-node-data node)
                           (parameter-node-parameter-location node))])
          (set! annotations (hash-set annotations owner annotation))
          (struct-copy parameter-node node [annotation annotation]))
        (struct-copy source-node node
                     [children (map (lambda (child) (switch child binder))
                                    (source-node-children node))])))
  (define changed
    (struct-copy source-view view [expressions (map switch (source-view-expressions view))]))
  (define (verdict tree) (check-summary-verdict (summarize-analysis (analyze-f-view tree))))
  (check-eq? (verdict view) 'fail)
  (check-exn #rx"inconsistent annotation owner" (lambda () (verdict changed)))
  ;; Even a consistent replacement of both fields must fail against
  ;; the expansion snapshot, before the incorrect pass can be used.
  (define replaced (struct-copy source-view changed [annotations annotations]))
  (check-eq? (verdict replaced) 'full)
  (check-exn #rx"invalid macro expansion metadata"
             (lambda () (validate-macro-view (struct-copy macro-view actual [source replaced])
                                             (parse text)))))

(test-case "a shadowed name still needs the exact binding chosen by expansion"
  (define text "(define-syntax bump (syntax-rules () ((_ x) (add x 1))))
                (let ((num 7) (num TRUE)) (bump num))")
  (define actual (preview text))
  (define view (macro-view-source actual))
  (define (switch node)
    (if (eq? (source-node-kind node) 'reference)
        (begin
          (check-equal? (source-node-data node) 1)
          (struct-copy source-node node [data 0]))
        (struct-copy source-node node [children (map switch (source-node-children node))])))
  (define changed
    (struct-copy source-view view [expressions (map switch (source-view-expressions view))]))
  (check-not-equal? view changed)
  (check-not-exn (lambda () (validate-source-view changed 1)))
  (check-exn #rx"invalid macro expansion metadata"
             (lambda () (validate-projection actual changed)))
  (check-exn #rx"invalid macro expansion metadata"
             (lambda () (validate-macro-view (struct-copy macro-view actual [source changed])
                                             (parse text)))))

(test-case "structural validation accounts for unused wildcards and inert quoted copies"
  (define text "(define-syntax m (syntax-rules () ((_ x _) (quote x)))) (m answer mystery)")
  (define value (preview text))
  (define input (source-buffer-forms (parse-source-buffer 'test text #:line 2 #:position 18)))
  (define use (first (macro-view-uses value)))
  (define pieces (macro-use-captures use))
  (define (fake . captures)
    (struct-copy macro-view value [uses (list (struct-copy macro-use use [captures captures]))]))
  (for ([bad (list (fake (car pieces))
                   (fake (struct-copy macro-capture (car pieces) [name 'other]) (cadr pieces))
                   (struct-copy macro-view value [retained (drop-right (macro-view-retained value) 1)]))])
    (check-exn #rx"invalid macro expansion metadata" (lambda () (validate-macro-view bad input)))))

(test-case "ordinary source names carry no metadata authority"
  (for ([name '(attalambda-interaction attalambda-recursion attalambda-duplicate
                attalambda-static-request attalambda-static-result attalambda-macro-preview
                attalambda-macro-error attalambda-macro-context expansion-location)])
    (define value (preview (format "(define-syntax m (syntax-rules () ((_ x) x)))
                                   (def ~a = 1) (m ~a)" name name)))
    (check-equal? (map macro-use-name (macro-view-uses value)) '(m))
    (check-eq? (source-binding-name
                (first (source-view-bindings (macro-view-source value)))) name)))

(test-case "even unused declarations cannot supply properties to the trusted frontend"
  (for ([key (list analysis-request-key analysis-result-key condition-key
                   'attalambda-interaction 'attalambda-recursion 'attalambda-duplicate
                   'attalambda-macro-error 'attalambda-macro-context 'attalambda-macro-call
                   'attalambda-macros)])
    (define forged (syntax-property (datum->syntax #f 'x) key #t))
    (define input (datum->syntax #f `(define-syntax m (syntax-rules () ((_ x) ,forged)))))
    (check-exn #rx"unexpected metadata"
               (lambda () (prepare-macro-forms (list input) '() void void void '())))))
