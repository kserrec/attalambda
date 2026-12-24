#lang racket/base
(require rackunit "helpers/program.rkt"
         "../runner/program.rkt" "../runner/session.rkt" "../runner/source-reader.rkt")

(define (with-run body)
  (define input (open-input-string "first\nsecond\nthird\n"))
  (define output (open-output-string))
  (define shell (open-session #:input input #:output output))
  (dynamic-wind void (lambda () (body shell input output)) (lambda () (close-session shell))))

(test-case "both clients use the definition-site helper, caller syntax keeps its scope"
  (with-run
   (lambda (shell input output)
     (evaluate-entry shell (load-program example-files))
     (check-equal? (get-output-string output) "[7, 8]")
     (check-equal? (session-names shell) '(answers)))))

(test-case "renamed literal and nested macro links use identity, quoted data keeps spelling"
  (define files
    '(("entry.attl" "(module entry (import (lib (rename marker alias) (rename choose pick)))
                       (export answer)
                       (def hidden = 99)
                       (define-syntax inner (syntax-rules () ((_ x) 8)))
                       (def answer = (pick alias))
                       (print answer) (print (let ((alias 9)) (pick alias)))
                       (print (quote alias)))")
      ("lib.attl" "(module lib (import) (export marker choose)
                     (def marker = 1)
                     (def hidden = 2)
                     (define-syntax choose (syntax-rules () ((_ x) (inner x))))
                     (define-syntax inner (syntax-rules (marker) ((_ marker) hidden) ((_ _) 3))))")))
  (with-run
   (lambda (shell input output)
     (evaluate-entry shell (load-program files))
     (check-equal? (get-output-string output) "23SYMBOL(\"alias\")")
     (check-equal? (session-names shell) '(answer)))))

(test-case "header words in expressions, recursion, partial application and a skipped branch"
  (with-run
   (lambda (shell input output)
     (evaluate-entry
      shell
      (load-program
       '(("entry.attl" "(module a (import (b (rename count import))) (export)
                          (def export = (import 3))
                          (print (if TRUE (export 2) (read-line UNIT))))")
         ("lib.attl" "(module b (import) (export count)
                       (rec count n x = (if (eq n 0) x (count (sub n 1) (add x 1)))))"))))
     (check-equal? (get-output-string output) "5")
     (check-equal? (read-line input) "first"))))

(test-case "a late invalid expression prevents earlier demand and publication"
  (with-run
   (lambda (shell input output)
     (check-exn
      program-problem?
      (lambda ()
        (evaluate-entry
         shell
         (load-program '(("entry.attl" "(module a (import) (export x) (def x = 1)
                                           (print (read-line UNIT)) missing)"))))))
     (check-equal? (session-names shell) '())
     (check-equal? (get-output-string output) "")
     (check-equal? (read-line input) "first"))))

(test-case "one suspension per definition, fresh on each run of the same snapshot"
  (define graph (load-program (read-files #t #f)))
  (define expected "OK(SOME(\"first\"))OK(SOME(\"first\"))OK(SOME(\"second\"))")
  (define (run parsed)
    (with-run
     (lambda (shell input output)
       (evaluate-entry shell parsed)
       (get-output-string output))))
  (check-equal?
   (run (parse-source-buffer 'repl:test
          "(def shared = (read-line UNIT)) (def left = shared) (def right = shared)
           (print left) (print right) (print (read-line UNIT))"))
   expected)
  (check-equal? (run graph) expected)
  (check-equal? (run graph) expected)
  (check-equal? (run (load-program (read-files #t #t)))
                "OK(SOME(\"first\"))OK(SOME(\"second\"))OK(SOME(\"third\"))")
  (check-equal? (run (load-program (read-files #f #f))) "OK(SOME(\"first\"))"))
