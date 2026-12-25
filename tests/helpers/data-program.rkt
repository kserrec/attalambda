#lang racket/base

;; Compare the same source through the public launcher and all four
;; optional analyses. A verdict never decides whether to run a fixture.
(require rackunit racket/file racket/runtime-path "fresh-language.rkt"
         "../../runner/source-file.rkt" "../../runner/static/frontend.rkt"
         "../../runner/static/analysis.rkt" "../../runner/static/coverage.rkt"
         "../../runner/static/report.rkt" "../../runner/static/systems.rkt")

(provide source-view-for check-verdicts check-run check-invalid check-shell)
(define-runtime-path launcher "../../runner/attalambda.rkt")
(define-runtime-path project-root "../..")

(define (source-view-for text)
  (prepare-source (validated-source 'data.attl text 2 0 17) #:analysis? #t))

(define (check-verdicts text simple [hm simple] [f hm] [omega f])
  (define view (source-view-for text))
  (for ([system (in-list (list simple-system hm-system system-f system-f-omega))]
        [verdict (in-list (list simple hm f omega))])
    (define summary (summarize-analysis (analyze-view view #:system system)))
    (check-eq? (check-summary-verdict summary) verdict
               (string-append text "\n" (render-report summary "data.attl" system)))))

(define (command arguments input)
  ;; Resolve #lang against this checkout even when no package is installed.
  (define root (make-temporary-file "data-collection-~a" 'directory))
  (define link (build-path root "attalambda"))
  (dynamic-wind
    void
    (lambda ()
      (make-file-or-directory-link project-root link)
      (run-command (current-environment-variables) racket-executable
                   (list* "-S" (path->string root) (path->string launcher) arguments)
                   30 #:input input))
    (lambda ()
      (when (link-exists? link) (delete-file link))
      (delete-directory root))))

(define (run-file text input)
  (define path (make-temporary-file "data-~a.attl"))
  (dynamic-wind
    void
    (lambda ()
      (write-source path (string-append "#lang attalambda\n" text "\n"))
      (command (list (path->string path)) input))
    (lambda () (delete-file path))))

(define (check-run text output [input #""])
  (check-command-success (run-file text input) output))

(define (check-invalid text)
  (check-true (source-problem? (source-view-for text)) text)
  (define result (run-file (string-append "(stdout \"unreachable\")\n" text) #""))
  (check-equal? (command-result-status result) 65 (result-diagnostic result))
  (check-equal? (command-result-stdout result) #""))

(define (check-shell input output)
  (check-command-success (command '("--repl" "--no-history") input) output))
