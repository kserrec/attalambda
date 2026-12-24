#lang racket/base

(require rackunit racket/list
         "../lang/macro-data.rkt" "../lang/macro-source.rkt" "../lang/static-data.rkt"
         "../runner/static/frontend.rkt" "../runner/source-file.rkt" "../runner/source-reader.rkt")

(define source
  "(define-syntax outer (syntax-rules () ((_ x) (inner x))))
   (define-syntax inner (syntax-rules () ((_ x) (add x 1))))
   (outer 7)")
(define (preview text)
  (prepare-source (validated-source 'test text 2 0 18) #:analysis? #t))
(define forms
  (source-buffer-forms (parse-source-buffer 'test source #:line 2 #:position 18)))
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
