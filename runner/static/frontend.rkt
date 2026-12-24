#lang racket/base

;; Private expansion of already validated snapshots. Never declare, evaluate,
;; instantiate, or demand the resulting user module. No session is imported.
(require racket/runtime-path "../source-file.rkt" "../source-reader.rkt"
         (only-in "../program.rkt" program? program-body program-links program-syntax-problem)
         "../../lang/static-data.rkt"
         (only-in "../../lang/macro-data.rkt" macro-view? validate-macro-view))
(provide prepare-source)

(define-runtime-module-path-index language-index "../../lang/expander.rkt")
(define language-origin (variable-reference->namespace (#%variable-reference)))
(define language-name
  (resolved-module-path-name (module-path-index-resolve language-index)))
(define language-reference
  (if (path? language-name)
      `(file ,(path->string language-name))
      `(quote ,language-name)))

;; Embedded declarations need their fixed cross-phase-persistent dependencies.
;; This bootstraps only the trusted language graph, never an input module.
(when (symbol? language-name)
  (parameterize ([current-namespace language-origin])
    (dynamic-require language-reference #f)))

(define (prepare-source source #:analysis? [analysis? #f])
  (unless (or (program? source) (validated-source? source))
    (raise-argument-error 'prepare-source "validated source or program" source))
  (define parsed
    (if (program? source) source
        (parse-source-buffer (validated-source-path source)
                             (validated-source-text source)
                             #:line (validated-source-line source)
                             #:column (validated-source-column source)
                             #:position (validated-source-position source))))
  (cond
    [(not (memq (source-buffer-status parsed) '(empty complete)))
     (source-problem 'invalid (source-buffer-message parsed)
                     (source-buffer-line parsed) (source-buffer-column parsed))]
    [else
     (define owner (make-custodian))
     (dynamic-wind
      void
      (lambda ()
        (parameterize ([current-custodian owner])
          (define namespace (make-base-namespace))
          (parameterize ([current-namespace namespace])
            (when (symbol? language-name)
              (namespace-attach-module-declaration language-origin language-reference)
              (namespace-attach-module-declaration language-origin 'racket/runtime-config))
            (define body
              (let ([body (program-body parsed
                                        (datum->syntax #f (cons '#%module-begin (source-buffer-forms parsed))))])
                (if analysis? (syntax-property body analysis-request-key analysis-request) body)))
            (define module-source
              (datum->syntax #f `(module ,(gensym 'static-source) ,language-reference ,body)))
            (define expanded
              (with-handlers
                ([(lambda (failure) (and (program? parsed) (exn:fail:syntax? failure)))
                  (lambda (failure) (program-syntax-problem parsed failure))]
                 [exn:fail:syntax?
                  (lambda (failure)
                    ;; A trusted failure with no user provenance must escape to
                    ;; the command's safe internal error.
                    (define expression (syntax-failure-expression failure))
                    (define attributed
                      (source-syntax (exn:fail:syntax-exprs failure) (validated-source-path source)))
                    (unless attributed (raise failure))
                    (source-problem
                     'invalid
                     (syntax-failure-reason
                      (and expression
                           (equal? (syntax-source expression) (validated-source-path source)) expression))
                     (syntax-line attributed) (syntax-column attributed)))])
                (expand module-source)))
            (cond [(source-problem? expanded) expanded]
                  [analysis?
                   (define result (syntax-property (cadddr (syntax->list expanded)) analysis-result-key))
                   (if (macro-view? result)
                       (validate-macro-view result (source-buffer-forms parsed)
                                            (if (program? parsed) (program-links parsed) (hash)))
                       (validate-source-view result (length (source-buffer-forms parsed))))]
                  [else expanded]))))
      (lambda () (custodian-shutdown-all owner)))]))
