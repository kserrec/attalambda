#lang racket/base

;; A checkout tool for saved sources. No execution, live session or REPL input.
(require racket/match racket/port
         "../runner/source-file.rkt" "../runner/source-reader.rkt"
         "../runner/program.rkt" "../runner/diagnostics.rkt"
         "../runner/static/frontend.rkt" "../runner/static/analysis.rkt"
         "../runner/static/coverage.rkt"
         "learn/terms.rkt" "learn/judgments.rkt")
(provide study show run-lesson)

(struct lesson (file forms view summaries))
(module+ test-support (provide lesson-view lesson-summaries))
(define help
  (string-append
   "racket tooling/learn.rkt [--at LINE COLUMN [--in FILE]] FILE.attl\n"
   "racket tooling/learn.rkt [--at LINE COLUMN [--in FILE]] --program ENTRY.attl [LIB.attl ...]\n"
   "Lines begin at 1 and columns at 0. Use a start location in the first file or name another supplied file.\n"
   "A completed comparison exits 0 even when a checker rejects the program. Use --check to require a pass.\n"))

(define (study input)
  (unless (or (string? input) (and (pair? input) (list? input) (andmap string? input)))
    (raise-argument-error 'study "source path or nonempty list of program paths" input))
  (define source (if (list? input) (read-program input) (inspect-source-file input)))
  (when (source-problem? source) (raise source))
  (define original (prepare-source source #:analysis? #t))
  (when (source-problem? original) (raise original))
  ;; Program input already holds reader forms. For a single file recover
  ;; them from the same immutable snapshot, never by reopening its path.
  (define parsed
    (if (program? source) source
        (parse-source-buffer (validated-source-path source) (validated-source-text source)
                             #:line (validated-source-line source)
                             #:column (validated-source-column source)
                             #:position (validated-source-position source))))
  (lesson (if (list? input) (car input) input) (source-buffer-forms parsed) original
          (for/list ([system (in-list systems)])
            (summarize-analysis (analyze-view original #:system system)))))

(define show
  (case-lambda
    [(result) (explain result #f)]
    [(result line column) (show result line column (lesson-file result))]
    [(result line column file) (explain result (list file line column))]))

(define (explain result focus)
  (define summaries (lesson-summaries result))
  (define original (lesson-view result))
  (display
   (with-output-to-string
     (lambda ()
       (show-judgments summaries original focus)
       (show-terms (lesson-forms result) original
                   (analysis-view (check-summary-analysis (car summaries))) focus))))
  (flush-output))

(define (run-lesson args)
  (define (diagnose code message)
    (with-handlers ([(lambda (_) #t) (lambda (_) 70)])
      (display message (current-error-port))
      (flush-output (current-error-port))
      code))
  (define (compare input line column file)
    (define first (if (list? input) (car input) input))
    (with-handlers
        ([source-problem?
          (lambda (issue)
            (diagnose (if (eq? 'invalid (source-problem-kind issue)) 65 66)
                      (format-source-problem
                       (if (program-problem? issue) (program-problem-path issue) first)
                       issue #:program? (program-problem? issue))))])
      (define result (study input))
      (if line (show result line column (or file first)) (show result))
      0))
  (with-handlers ([exn:break? (lambda (_) (diagnose 130 "Comparison interrupted.\n"))]
                  [(lambda (failure) (eq? failure 'unknown-location))
                   (lambda (_) (diagnose 64 "No form starts at that location in the supplied files.\n"))]
                  [exn:fail? (lambda (_) (diagnose 70 "Could not complete the comparison.\n"))])
    (define (path-argument? text) (not (regexp-match? #rx"^--" text)))
    (define (run operands line column file)
      (match operands
        [(list (? path-argument? path)) (compare path line column file)]
        [(list "--program" (? path-argument? paths) ..1) (compare paths line column file)]
        [_ (diagnose 64 help)]))
    (match args
      [(list "--help") (display help) (flush-output) 0]
      [(list "--at" (regexp #px"^[1-9][0-9]*$" (list row))
             (regexp #px"^[0-9]+$" (list col)) rest ...)
       (match rest
         [(list "--in" file operands ...)
          (run operands (string->number row) (string->number col) file)]
         [_ (run rest (string->number row) (string->number col) #f)])]
      [_ (run args #f #f #f)])))

(module+ main (exit (run-lesson (vector->list (current-command-line-arguments)))))
