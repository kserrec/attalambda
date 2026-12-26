#lang racket/base

(require rackunit racket/runtime-path
         "helpers/program.rkt" "../runner/program.rkt" "../runner/session.rkt")

(define-runtime-path examples "../examples")
(define (example name) (path->string (build-path examples name)))
(define libraries (map example '("lambda-interpreter.attl" "lambda-terms.attl")))

(define (check-client body expected)
  (define entry
    (format "(module client (import (lambda-interpreter interpret)) (export)\n~a)" body))
  (define input (open-input-string "untouched\n"))
  (define output (open-output-string))
  (with-files
   (list (list "client.attl" entry))
   (lambda ()
     (parameterize ([current-input-port input] [current-output-port output])
       (check-equal? (run-program (read-program (cons "client.attl" libraries))) 0))))
  (check-equal? (read-line input) "untouched")
  (check-equal? (get-output-string output) expected))

(test-case "only a closed term runs, and quoted names have no ambient bindings"
  (check-client
   #<<ATT
(def missing = 9)
(print (interpret '((lambda (x) 42) missing)))
(print (interpret '((lambda (x) 42) ())))
(print (interpret '(read-line UNIT)))
(print (interpret '((lambda (read-line) read-line) 7)))
ATT
   (string-append "[SYMBOL(\"free\"), SYMBOL(\"missing\")]"
                  "[SYMBOL(\"invalid\"), [2]]"
                  "[SYMBOL(\"free\"), SYMBOL(\"read-line\")]7")))

(test-case "the operand sees the caller, the body sees the defining environment"
  (check-client
   #<<ATT
(print (interpret '(((lambda (x) (lambda (f) (f x))) 42) (lambda (x) x))))
(print (interpret '((lambda (f) ((lambda (x) (f 0)) 7)) ((lambda (x) (lambda (y) x)) 42))))
(print (interpret '(((lambda (f) f) (lambda (x) x)) "kept")))
(print (interpret '((lambda (f) (f (f 7))) (lambda (z) z))))
(print (interpret '((lambda (λ) λ) #\x)))
ATT
   "4242\"kept\"7#\\x"))

(test-case "the demo stops with status 1 on either failed line"
  (define demo (read-program (cons (example "lambda-demo.attl") libraries)))
  (for ([fail-at '(1 2)])
    (define writes 0)
    (define output
      (make-output-port
       'demo always-evt
       (lambda (bytes start end nonblocking? breakable?)
         (unless (= start end)
           (set! writes (add1 writes))
           (when (= writes fail-at) (error 'demo "write failed")))
         (- end start))
       void))
    (dynamic-wind
     void
     (lambda ()
       (parameterize ([current-output-port output])
         (check-equal? (run-program demo) 1))
       (check-equal? writes fail-at))
     (lambda () (close-output-port output)))))
