#lang racket/base

(require "source-file.rkt" racket/runtime-path
         (only-in "diagnostics.rkt" diagnostic-fragment format-source-problem)
         (only-in "program.rkt" read-program program-problem? program-problem-path)
         (only-in "static/systems.rkt" system-ref)
         (for-syntax racket/base
                     (only-in racket/path path-only)))

(define command-misuse-status 64)
(define invalid-source-status 65)
(define unavailable-source-status 66)
(define unexpected-failure-status 70)
(define-runtime-module-path-index repl-index "repl.rkt")
(define-runtime-module-path-index check-index "static/command.rkt")
(define-runtime-module-path-index session-index "session.rkt")

(define help-text
  (string-append
   "Usage:\n"
   "  attalambda [--no-history]\n"
   "  attalambda --repl [--no-history]\n"
   "  attalambda FILE.attl\n"
   "  attalambda --check FILE.attl\n"
   "  attalambda --check=SYSTEM FILE.attl\n"
   "  attalambda --program ENTRY.attl [LIB.attl ...]\n"
   "  attalambda --check[=SYSTEM] --program ENTRY.attl [LIB.attl ...]\n"
   "  attalambda --help\n"
   "  attalambda --version\n\n"
   "SYSTEM is simple, hm (default), system-f, system-f-omega, or occurrence.\n"))

(define-syntax (embedded-product-version stx)
  (define source (syntax-source stx))
  (unless (path? source)
    (raise-syntax-error #f "runner source path is unavailable" stx))
  (define content
    (call-with-input-file (build-path (path-only source) 'up "VERSION")
      (lambda (input)
        (read-bytes 64 input))
      #:mode 'binary))
  (define matched
    (and (bytes? content)
         ;; A full read does not establish EOF; never embed a truncated prefix.
         (not (= (bytes-length content) 64))
         (regexp-match #px#"^((?:0|[1-9][0-9]*)(?:[.](?:0|[1-9][0-9]*)){2}(?:-dev|-rc[.](?:0|[1-9][0-9]*))?)\n$"
                       content)))
  (unless matched
    (raise-syntax-error #f "invalid product version metadata" stx))
  (datum->syntax stx
                 (bytes->string/utf-8 (cadr matched))))

(define (stop status source reason [line #f] [column #f])
  (define text (diagnostic-fragment reason #f))
  (with-handlers ([exn:fail? void])
    (cond
      [(and source line column)
       (eprintf "AttaLambda: ~s:~a:~a: ~a\n"
                source line column text)]
      [source
       (eprintf "AttaLambda: ~s: ~a\n" source text)]
      [else
       (eprintf "AttaLambda: ~a\n" text)]))
  (exit status))

(define (validate-source source-name)
  (define inspected (inspect-source-file source-name))
  (when (source-problem? inspected)
    (stop (if (eq? (source-problem-kind inspected) 'invalid)
              invalid-source-status unavailable-source-status)
          source-name (source-problem-reason inspected)
          (source-problem-line inspected) (source-problem-column inspected)))
  (validated-source-path inspected))

(define (requested-source-missing? failure source-path)
  (define missing-path
    (exn:fail:filesystem:missing-module-path failure))
  (and (path? missing-path)
       (equal?
        (simplify-path (path->complete-path missing-path) #f)
        (simplify-path (path->complete-path source-path) #f))))

(define (run-source source-name)
  (with-handlers ([exn:break? (lambda (_) (stop 130 source-name "interrupted"))])
    (run-validated-source source-name)))

(define (run-validated-source source-name)
  (define source-path (validate-source source-name))
  (define complete-path (simplify-path (path->complete-path source-path)))
  (define load/use-compiled (current-load/use-compiled))
  (with-handlers
      ([exn:fail:read?
        (lambda (failure)
          (define locations
            (exn:fail:read-srclocs failure))
          (define location
            (and (pair? locations) (car locations)))
          (stop invalid-source-status source-name
                "source could not be read; check delimiters and UTF-8 encoding"
                (and location (srcloc-line location))
                (and location (srcloc-column location))))]
       [exn:fail:syntax?
        (lambda (failure)
          (define expression
            (syntax-failure-expression failure))
          (define attributed
            (source-syntax (exn:fail:syntax-exprs failure) complete-path))
          (stop invalid-source-status source-name
                (syntax-failure-reason
                 (and expression (equal? (syntax-source expression) complete-path) expression))
                (and attributed (syntax-line attributed))
                (and attributed (syntax-column attributed))))]
       [exn:fail:filesystem:missing-module?
        (lambda (failure)
          (if (requested-source-missing? failure source-path)
              (stop unavailable-source-status source-name
                    "source file was not found")
              (stop unexpected-failure-status source-name
                    "unexpected launcher failure; verify the AttaLambda installation")))]
       [exn:fail:filesystem?
        (lambda (failure)
          (stop unavailable-source-status source-name
                "source file could not be read"))]
       [exn:fail?
        (lambda (failure)
          (stop unexpected-failure-status source-name
                "unexpected launcher failure; verify the AttaLambda installation"))])
    ;; The source file itself is always compiled from source, never from
    ;; bytecode planted beside it.
    (parameterize ([current-load/use-compiled
                    (lambda (path name)
                      (if (equal? path complete-path)
                          ((current-load) path name)
                          (load/use-compiled path name)))])
      (dynamic-require source-path #f))))

;; `--check` selects the same system as `--check=hm`.
(define (check-system argument)
  (define matched (regexp-match #px"^--check(?:=(.*))?$" argument))
  (and matched (system-ref (or (cadr matched) "hm"))))

(define (main)
  (define arguments
    (vector->list (current-command-line-arguments)))
  (define selected-checker (and (pair? arguments) (check-system (car arguments))))
  (define files (if selected-checker (cdr arguments) arguments))
  (define (source-argument? path) (not (regexp-match? #px"^-" path)))
  (define program-paths
    (and (pair? files) (equal? (car files) "--program")
         (pair? (cdr files)) (andmap source-argument? (cdr files)) (cdr files)))
  (cond
    [(equal? arguments '("--help"))
     (display help-text)]
    [(equal? arguments '("--version"))
     (define product-version (embedded-product-version))
     (display "AttaLambda ")
     (display product-version)
     (newline)]
    [(and selected-checker (or program-paths (and (= (length files) 1) (source-argument? (car files)))))
     (with-handlers ([exn:break? (lambda (_)
                                 (stop 130 #f "static checking interrupted"))]
                     [exn:fail? (lambda (_)
                                 (stop unexpected-failure-status #f
                                       "unexpected static checking failure; verify the AttaLambda installation"))])
       (define run-check (dynamic-require check-index 'run-check))
       (exit (run-check (or program-paths (car files)) selected-checker)))]
    [program-paths
     (with-handlers
         ([exn:break? (lambda (_) (stop 130 #f "interrupted"))]
          [program-problem?
           (lambda (issue)
             (with-handlers ([exn:fail? void])
               (display (format-source-problem (program-problem-path issue) issue #:program? #t)
                        (current-error-port)))
             (exit (if (eq? (source-problem-kind issue) 'invalid)
                       invalid-source-status unavailable-source-status)))]
          [exn:fail? (lambda (_)
                       (stop unexpected-failure-status #f
                             "unexpected launcher failure; verify the AttaLambda installation"))])
       (define parsed (read-program program-paths))
       (define run-program (dynamic-require session-index 'run-program))
       (exit (run-program parsed)))]
    [(and (= (length arguments) 1) (source-argument? (car arguments)))
     (run-source (car arguments))]
    [(member arguments '(() ("--no-history") ("--repl")
                            ("--repl" "--no-history") ("--no-history" "--repl")))
     (define interactive?
       (and (terminal-port? (current-input-port)) (terminal-port? (current-error-port))))
     (unless (or interactive? (member "--repl" arguments))
       (stop command-misuse-status #f
             "a terminal is required; use attalambda --repl for redirected source"))
     (with-handlers ([exn:fail? (lambda (_)
                                (stop unexpected-failure-status #f
                                      "unexpected launcher failure; verify the AttaLambda installation"))])
       (define run-repl (dynamic-require repl-index 'run-repl))
       (exit (run-repl (embedded-product-version) interactive?
                       #:history? (not (member "--no-history" arguments)))))]
    [else
     (stop command-misuse-status #f
           "expected attalambda [--repl] [--no-history], attalambda FILE.attl, attalambda --check FILE.attl, attalambda --check=SYSTEM FILE.attl, attalambda [--check[=SYSTEM]] --program ENTRY.attl [LIB.attl ...], attalambda --help, or attalambda --version")]))

(main)
