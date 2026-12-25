#lang racket/base

(require racket/file racket/path racket/runtime-path racket/string
         "../../runner/source-reader.rkt" "../../runner/program.rkt"
         "../../lang/static-data.rkt" "../../lang/macro-data.rkt")
(provide with-omega-syntax expand-omega omega-view)

;; Until O5, load the trusted reader with one constant enabled in
;; isolated test namespaces. No source files change on disk. A module
;; being expanded gets its own phase instance of the reader.
(define-runtime-path reader "../../lang/static-source.rkt")
(define (with-omega-syntax run)
  (define load-module (current-load/use-compiled))
  (define (load-private path name)
    (cond
      [(equal? (simplify-path path) (simplify-path reader))
       (define enabled
         (string-replace (file->string reader)
                         "(define omega-syntax? #f)" "(define omega-syntax? #t)"))
       (parameterize ([read-accept-reader #t] [current-load-relative-directory (path-only path)])
         (eval (read-syntax path (open-input-string enabled))))]
      [else (load-module path name)]))
  (parameterize ([current-load/use-compiled load-private]) (run)))

(define space (make-base-namespace))
(define (expand-omega input [analysis? #f])
  (define parsed (if (program? input) input (parse-source-buffer 'types.attl input)))
  (define forms (source-buffer-forms parsed))
  (define body (program-body parsed (datum->syntax #f (cons '#%module-begin forms))))
  (define request
    (if analysis? (syntax-property body analysis-request-key analysis-request) body))
  (parameterize ([current-namespace space])
    (with-omega-syntax
     (lambda ()
       (define expanded (expand (datum->syntax #f `(module test attalambda/lang/expander ,request))))
       (cond
         [analysis?
          (define result (syntax-property (cadddr (syntax->list expanded)) analysis-result-key))
          ;; Validating a recursive declaration also reads its annotation.
          (define validate
            (dynamic-require 'attalambda/lang/macro-data 'validate-macro-view))
          (if (macro-view? result)
              (validate result forms (if (program? input) (program-links input) (hash)))
              (validate-source-view result (length forms)))]
         [else expanded])))))

(define (omega-view input) (expand-omega input #t))
