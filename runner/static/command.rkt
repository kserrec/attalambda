#lang racket/base

;; The only checking adapter that reads the requested source or emits output.
;; Private parameters support controlled tests, not CLI flags or environment
;; backdoors. Their defaults never evaluate or instantiate the user's module.
(require "../source-file.rkt" "../diagnostics.rkt"
         (only-in "../program.rkt" read-program program? program-modules program-problem? program-problem-path)
         "frontend.rkt"
         "analysis.rkt" "coverage.rkt" "report.rkt" "systems.rkt")
(provide run-check current-check-prepare current-check-analyze)
(define current-check-prepare
  (make-parameter (lambda (source) (prepare-source source #:analysis? #t))))
(define current-check-analyze
  (make-parameter (lambda (view system) (analyze-view view #:system system))))
(define (run-check input [system hm-system])
  (define source-name (if (list? input) (car input) input))
  (define (diagnose status issue)
    ;; A failed diagnostic sink must not change a failure into process success.
    (with-handlers ([(lambda (failure) #t) (lambda (failure) (void))])
      (define path (if (program-problem? issue) (program-problem-path issue) source-name))
      (display (format-source-problem path issue #:program? (program-problem? issue))
               (current-error-port))
      (flush-output (current-error-port)))
    status)
  (with-handlers
      ([exn:break? (lambda (failure)
                     (diagnose 130 (source-problem 'interrupted "static checking interrupted" #f #f)))]
       [(lambda (failure) #t)
        (lambda (failure)
          (diagnose 70 (source-problem 'internal "unexpected static checking or report-delivery failure" #f #f)))])
    (define owner (make-custodian))
    (dynamic-wind
     void
     (lambda ()
       (parameterize ([current-custodian owner])
         (define source
           (if (list? input)
               (with-handlers ([program-problem? values]) (read-program input))
               (inspect-source-file source-name)))
         (cond
           [(source-problem? source)
            (diagnose (if (eq? (source-problem-kind source) 'invalid) 65 66) source)]
           [else
            (define view ((current-check-prepare) source))
            (cond
              [(source-problem? view)
               (unless (eq? (source-problem-kind view) 'invalid)
                 (error 'static-command "unexpected frontend failure classification"))
               (diagnose 65 view)]
              [else
               (define summary (summarize-analysis ((current-check-analyze) view system)))
               (define report
                 (render-report summary source-name system
                                (if (program? source) (program-modules source) '())))
               (display report (current-output-port))
               (flush-output (current-output-port))
               ;; Custom output callbacks temporarily disable breaks. Deliver a
               ;; break queued during the final flush before returning success.
               (break-enabled #t)
               (case (check-summary-verdict summary) [(full) 0] [(fail) 1] [(partial) 2]
                 [else (error 'static-command "invalid completed verdict")])])])))
     (lambda () (custodian-shutdown-all owner)))))
