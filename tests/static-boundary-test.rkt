#lang racket/base

(require rackunit racket/file racket/runtime-path "../tooling/check-boundaries.rkt")
(define-runtime-path frontend "../runner/static/frontend.rkt")
(define directory (make-temporary-file "attalambda-static-boundary-~a" 'directory))
(define target (build-path directory "frontend.rkt"))
(define original
  (call-with-input-file frontend
    (lambda (input) (parameterize ([read-accept-reader #t]) (read input)))))
(define (replace datum before after)
  (cond [(equal? datum before) after]
        [(pair? datum) (cons (replace (car datum) before after)
                            (replace (cdr datum) before after))]
        [else datum]))
(define (check datum)
  (call-with-output-file target #:exists 'truncate
    (lambda (output) (write datum output)))
  (file-boundary-violations target 'static-frontend directory))
(dynamic-wind
 void
 (lambda ()
   (check-equal? (check original) '())
   (for ([mutation
          '(((expand module-source) (eval module-source))
            ((expand module-source) (dynamic-require module-source #f))
            ((make-base-namespace) (current-namespace))
            ((dynamic-require language-reference #f) (dynamic-require source #f))
            ((namespace-attach-module-declaration language-origin language-reference)
             (namespace-attach-module language-origin language-reference))
            ((datum->syntax #f (cons '#%module-begin (source-buffer-forms parsed)))
             (datum->syntax (quote-syntax here) (cons '#%module-begin (source-buffer-forms parsed))))
            ((prepare-source source #:analysis? (analysis? #f))
             (prepare-source source #:analysis? (analysis? #t)))
            ((if analysis? (syntax-property body analysis-request-key analysis-request) body)
             (syntax-property body analysis-request-key analysis-request))
            ((validate-macro-view result (source-buffer-forms parsed)
                                  (if (program? parsed) (program-links parsed) (hash))) result)
            ((program-links parsed) (hash))
            ((program-body parsed (datum->syntax #f (cons '#%module-begin (source-buffer-forms parsed))))
             (datum->syntax #f (cons '#%module-begin (source-buffer-forms parsed))))
            ((macro-view? result) #f)
            ((only-in "../../lang/macro-data.rkt" macro-view? validate-macro-view)
             "../../lang/macro-data.rkt")
            ((only-in "../../lang/macro-data.rkt" macro-view? validate-macro-view)
             "../session.rkt")
            ((require racket/runtime-path "../source-file.rkt" "../source-reader.rkt"
                      (only-in "../program.rkt" program? program-body program-links program-syntax-problem)
                      "../../lang/static-data.rkt"
                      (only-in "../../lang/macro-data.rkt" macro-view? validate-macro-view))
             (require racket/runtime-path "../source-file.rkt" "../source-reader.rkt"
                      (only-in "../program.rkt" program? program-body program-links program-syntax-problem)
                      "../../lang/static-data.rkt"
                      (only-in "../../lang/macro-data.rkt" macro-view? validate-macro-view)
                      "../session.rkt"))
            ((provide prepare-source) (provide prepare-source eval)))])
     (define mutated (replace original (car mutation) (cadr mutation)))
     (check-not-equal? mutated original)
     (check-not-equal? (check mutated) '())))
 (lambda () (delete-directory/files directory)))
