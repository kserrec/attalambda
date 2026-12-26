#lang racket/base
(require rackunit racket/runtime-path racket/string "helpers/program.rkt" "../runner/repl.rkt")

(define (transcript lines expected status)
  (define out (open-output-string))
  (define err (open-output-string))
  (define result
    (parameterize ([current-input-port (open-input-string (string-join lines "\n" #:after-last "\n"))]
                   [current-output-port out] [current-error-port err])
      (run-repl "test" #f)))
  (define messages (get-output-string err))
  (check-equal? result status messages)
  (check-equal? (get-output-string out) expected messages)
  messages)

(define-runtime-path examples "../examples")

(test-case "the lambda demo publishes only run-term and works after reloading in either order"
  (parameterize ([current-directory examples])
    (define messages
      (transcript
       '(":load-program \"lambda-demo.attl\" \"lambda-terms.attl\" \"lambda-interpreter.attl\""
         ":names"
         "(run-term '((lambda (x) x) \"hello\"))"
         "(run-term '(lambda (x) x))"
         "(run-term '(print \"quiet\"))"
         "(run-term '(u ()))"
         "(run-term '((1 2) 3))"
         ":load-program \"lambda-demo.attl\" \"lambda-interpreter.attl\" \"lambda-terms.attl\""
         ":names"
         "(run-term '((lambda (x) x) -7/3))"
         ":reset" ":names" ":quit")
       (string-append "42\n7\n=> \"hello\"\n=> SYMBOL(\"function\")\n"
                      "=> [SYMBOL(\"free\"), SYMBOL(\"print\")]\n"
                      "=> [SYMBOL(\"invalid\"), [2]]\n"
                      "=> [SYMBOL(\"stuck\")]\n42\n7\n=> -7/3\n")
       0))
    (define loaded "Loaded program.\nUser definitions:\n  run-term\n")
    (check-equal? messages (string-append loaded loaded "Session reset.\nNo user definitions.\n"))))

(define command ":load-program \"entry file.attl\" \"shared.attl\"")
(define (files offset)
  (list
   (list "entry file.attl"
         (format "(module main (import (lib (rename plus apply-plus))) (export result bump)
                    (def private = ~a) (def result = (apply-plus private))
                    (define-syntax bump (syntax-rules () ((_ n) (apply-plus (add private n))))))"
                 offset))
   (list "shared.attl"
         "(module lib (import) (export plus) (def private = 1)
            (define-syntax helper (syntax-rules () ((_ x) (add private x))))
            (define-syntax plus (syntax-rules () ((_ x) (helper x)))))")))

(test-case "loads preserve exported closures and macro links, hide private terms, and reset"
  (with-files
   (files 4)
   (lambda ()
     (write-module "again.attl" (cadar (files 10)))
     (write-module "ordinary.attl" "(def prior = 6)")
     (define messages
       (transcript
        (list ":load \"ordinary.attl\"" command ":names" "result" "(bump 2)"
              "(def old x = (bump x)) (define-syntax saved (syntax-rules () ((_ x) (bump x))))"
              "(def private = 99) (def helper x = 0)"
              ":load-program \"again.attl\" \"shared.attl\""
              "(list prior result (old 2) (saved 2) (bump 2) private)"
              ":reset" ":names" ":quit")
        "=> 5\n=> 7\n=> [6, 11, 7, 7, 13, 99]\n" 0))
     (check-equal? messages
                   (string-append "Loaded source file.\nLoaded program.\n"
                                  "User definitions:\n  bump\n  prior\n  result\n"
                                  "Loaded program.\nSession reset.\nNo user definitions.\n")))))

(test-case "the public language is the only starting scope, failures preserve previous exports"
  (with-files
   (files 4)
   (lambda ()
     (write-module "bad.attl"
                   "(module bad (import) (export bump result)
                       (def result = 0) (def bump x = 0) (stdout \"skip\") prior)")
     (define messages
       (transcript (list "(def prior = 3)" command ":load-program \"bad.attl\""
                         ":load-program \"entry file.attl\"" ":load-program \"missing.attl\""
                         "private" "(list result (bump 1) prior)" ":quit")
                   "=> [5, 6, 3]\n" 1))
     (for ([pattern '(#rx"bad.attl:3:.*prior" #rx"entry file.attl:2:.*missing module"
                      #rx"missing.attl" #rx"unknown AttaLambda name: private")])
       (check-regexp-match pattern messages)))))

(test-case "a shared lazy input remains shared after publication"
  (with-files
   (read-files #t #f)
   (lambda ()
     (write-module "main.attl" "(module main (import (a left) (b right)) (export both)
                                   (def both = (list left right)) (print left))")
     (check-equal?
      (transcript (list ":load-program \"main.attl\" \"a.attl\" \"lib.attl\" \"b.attl\""
                        "first" "both" "(read-line UNIT)" "second" ":quit")
                  (string-append "OK(SOME(\"first\"))\n=> [OK(SOME(\"first\")), OK(SOME(\"first\"))]\n"
                                 "=> OK(SOME(\"second\"))\n") 0)
      "Loaded program.\n"))))

(test-case "two independent clients in fresh directories each need only their own imports"
  (for ([client '("left" "right")] [name '("first" "second")] [answer '("7" "8")]
        [file (in-list (cdr example-files))])
    (with-files
     (list file (list-ref example-files 3))
     (lambda ()
       (write-module "main.attl" (format "(module main (import (~a ~a)) (export) (print ~a))"
                                        client name name))
       (check-equal?
        (transcript (list (format ":load-program \"main.attl\" \"~a.attl\" \"numbers.attl\"" client)
                          ":names" ":quit")
                    answer 0)
        "Loaded program.\nNo user definitions.\n")))))

(test-case "saved literal matching compares the defining binding across import aliases"
  (with-files
   '(("main.attl" "(module main (import (lib (rename marker here) different) (rules pick))
                     (export choose)
                     (define-syntax choose
                       (syntax-rules () ((_) (list (pick here) (pick different)
                                                  (let ((here 3)) (pick here))))))
                     (print (choose)))")
     ("rules.attl" "(module rules (import (lib (rename marker there))) (export pick)
                      (define-syntax pick (syntax-rules (there) ((_ there) 1) ((_ _) 2))))")
     ("lib.attl" "(module lib (import) (export marker different)
                    (def marker = 3) (def different = 3))"))
   (lambda ()
     (check-equal?
      (transcript '(":load-program \"main.attl\" \"rules.attl\" \"lib.attl\""
                    "(def here = 3) (def there = 3)" "(choose)" ":quit")
                  "[1, 2, 2]\n=> [1, 2, 2]\n" 0)
      "Loaded program.\n"))))

(test-case "a failed program load retains the innermost rule after long file names"
  (define files (macro-error-files))
  (define command
    (string-join (cons ":load-program" (map (lambda (file) (format "~s" (car file))) files))))
  (with-files files
    (lambda ()
      (define messages (transcript (list command ":quit") "" 1))
      (check-regexp-match #rx"rule x+other[.]attl:3:" messages))))

(test-case "a saved macro reports the location of a nested call in another file"
  (with-files
   '(("main.attl" "(module a (import (lib inner)) (export outer)
                     (define-syntax outer (syntax-rules () ((_) (inner)))))")
     ("lib.attl" "(module lib (import) (export inner)
                    (define-syntax inner (syntax-rules () ((_ x) x))))"))
   (lambda ()
     (define messages
       (transcript '(":load-program \"main.attl\" \"lib.attl\"" "(outer)" ":quit") "" 1))
     (check-regexp-match #rx"repl:2:1:0: .*no matching macro rule" messages)
     (check-regexp-match #rx"call main.attl:3:[0-9]+, definition lib.attl:3:" messages))))

(test-case "program context follows a template calling a macro supplied at the prompt"
  (with-files
   '(("main.attl" "(module m (import) (export outer)
                     (define-syntax outer (syntax-rules () ((_ f) (list (f))))))"))
   (lambda ()
     (define inner "(define-syntax inner (syntax-rules () ((_ x) x)))")
     (for ([lines (list (list inner "(outer inner)")
                        (list (string-append inner " (outer inner)")))])
       (define messages
         (transcript (cons ":load-program \"main.attl\"" lines) "" 1))
       (check-regexp-match #rx"call main.attl:3:[0-9]+, definition repl:2:1:15" messages)))))

(test-case "constructor arguments erase in the shell, loaded files and linked programs"
  (define (run mode typed?)
    (define (poly expr)
      (if typed? (format "(type-lambda ((: F (-> * *))) ~a)" expr) expr))
    (define (use f type)
      (if typed? (format "(type-apply ~a ~a)" f type) f))
    (define (entry name forms)
      (define file (string-append name ".attl"))
      (case mode
        [(shell) forms]
        [(load) (write-module file forms) (format ":load ~s" file)]
        [(program)
         (write-module file (format "(module entry (import (lib make)) (export saved) ~a)" forms))
         (format ":load-program ~s \"lib.attl\"" file)]))
    (define read-once (poly "(read-line UNIT)"))
    (write-module "lib.attl" (format "(module lib (import) (export make) (def make = ~a))" read-once))
    (define messages
      (transcript
       (list (entry "original" (format "(def saved = ~a)" (if (eq? mode 'program) "make" read-once)))
             ;; A bad binder must prevent output and leave the previous definition live.
             (entry "broken" "(stdout \"NEVER\") (def saved = (type-lambda ((: F (-> *))) 0))")
             (use "saved" "List") "first" (use "saved" "(List Rat)")
             "(read-line UNIT)" "second" "(def keep = saved)"
             (entry "new" (format "(def saved = ~a)" (poly "9")))
             (use "saved" "(lambda (a) (List a))") (use "keep" "Option")
             "(let type-apply = (lambda (x y) (add x y)) (type-apply 4 6))"
             ":reset" ":names" ":quit")
       (string-append "=> OK(SOME(\"first\"))\n=> OK(SOME(\"first\"))\n=> OK(SOME(\"second\"))\n"
                      "=> 9\n=> OK(SOME(\"first\"))\n=> 10\n")
       1))
    (check-regexp-match #rx"invalid syntax" messages)
    (check-regexp-match #rx"Session reset.\nNo user definitions.\n$" messages)
    messages)
  (with-files '()
    (lambda ()
      (for ([mode '(shell load program)])
        (check-equal? (run mode #t) (run mode #f) (symbol->string mode))))))
