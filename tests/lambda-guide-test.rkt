#lang racket/base

(require rackunit racket/file racket/runtime-path racket/string
         "helpers/fresh-language.rkt")

(define-runtime-path guide "../distribution/GETTING_STARTED.md.in")
(define-runtime-path examples "../examples")
(define-runtime-path launcher "../runner/attalambda.rkt")

(define lesson
  (cadr (regexp-match #px"\n## Explore a lambda calculus\n(.*?)\n## " (file->string guide))))
(define names '("lambda-terms.attl" "lambda-interpreter.attl" "lambda-demo.attl"
                "lambda-line.attl" "lambda-check.attl"))
(define (listings text)
  (regexp-match* #px"```lisp\n(.*?)```" text #:match-select cadr))
(define blocks (listings lesson))
(define-values (demo-output lines replies transcript shell-output)
  (apply values (map string->bytes/utf-8
                     (regexp-match* #px"```text\n(.*?)```" lesson #:match-select cadr))))

(test-case "each guide module has the right filename and the exact example bytes"
  (check-equal? (regexp-match* #px"\n### `([^\n`]+[.]attl)`\n" lesson #:match-select cadr) names)
  (check-equal? (length blocks) (length names))
  ;; A misplaced heading can leave both the filename order and the code order intact.
  (define sections (string-split lesson "\n### "))
  (for ([name names])
    (define heading (format "`~a`\n" name))
    (define section (findf (lambda (text) (string-prefix? text heading)) sections))
    (check-equal? (map string->bytes/utf-8 (listings section))
                  (list (file->bytes (build-path examples name))) name)))

(test-case "the guide alone supplies everything the source command needs"
  (define dir (make-temporary-file "attalambda-lesson-~a" 'directory))
  (define (run arguments [input #""])
    (run-command (current-environment-variables) racket-executable
                 (cons (path->string launcher) arguments) 90
                 #:input input #:current-directory dir))
  (dynamic-wind
   void
   (lambda ()
     (for ([name names] [block blocks])
       (display-to-file block (build-path dir name)))
     ;; Read the argument lists from the guide, without invoking a shell.
     (define commands
       (map string-split (regexp-match* #px"\n@EXECUTABLE@ ([^\n]+)" lesson #:match-select cadr)))
     (define demo '("--program" "lambda-demo.attl" "lambda-interpreter.attl" "lambda-terms.attl"))
     (define utility '("--program" "lambda-check.attl" "lambda-line.attl" "lambda-terms.attl"))
     (check-equal? commands
                   (list demo utility '("--repl" "--no-history")
                         (cons "--check=hm" demo) (cons "--check=system-f" utility)))
     (check-command-success (run demo) demo-output)
     (check-command-success (run utility lines) replies)
     (define shell (run (caddr commands) transcript))
     (check-equal? (command-result-status shell) 0 (result-diagnostic shell))
     (check-equal? (command-result-stdout shell) shell-output)
     (check-equal? (command-result-stderr shell) #"Loaded program.\nUser definitions:\n  run-term\n")
     (for ([args (cdddr commands)] [status '(1 2)] [verdict '(#"FAIL" #"PARTIAL")])
       (define report (run args lines))
       (check-equal? (command-result-status report) status (result-diagnostic report))
       (check-equal? (command-result-stderr report) #"")
       (check-equal? (car (regexp-split #rx#"\n" (command-result-stdout report)))
                     (bytes-append #"Static type check: " verdict))))
   (lambda () (delete-directory/files dir))))
