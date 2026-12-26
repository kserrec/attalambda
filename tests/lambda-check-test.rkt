#lang racket/base

(require rackunit racket/port racket/runtime-path racket/string
         "helpers/fresh-language.rkt" "../runner/program.rkt" "../runner/session.rkt"
         "../runner/static/command.rkt" "../runner/static/systems.rkt")

(define-runtime-path examples "../examples")
(define-runtime-path launcher "../runner/attalambda.rkt")
(define files
  (for/list ([name '("lambda-check.attl" "lambda-line.attl" "lambda-terms.attl")])
    (path->string (build-path examples name))))

(test-case "one response per complete line while the input pipe stays open"
  (define owner (make-custodian))
  (dynamic-wind
   void
   (lambda ()
     (parameterize ([current-custodian owner] [current-subprocess-custodian-mode 'kill])
       (define-values (child out in err)
         (apply subprocess #f #f #f racket-executable (path->string launcher) "--program" files))
       (for ([input '(#"(f x)\n" #"(lambda(z)z)\n" #"7x\n" #"\377\n" #"\t\nA-b\n")]
             [expected '(#"free f\n" #"closed\n" #"invalid\n" #"invalid\n" #"free A-b\n")])
         (write-bytes input in)
         (flush-output in)
         (check-equal? (sync/timeout 45 (read-bytes-evt (bytes-length expected) out)) expected)
         (check-equal? (subprocess-status child) 'running))
       (close-output-port in)
       (check-not-false (sync/timeout 10 child))
       (check-equal? (subprocess-status child) 0)
       (check-equal? (port->bytes out) #"")
       (check-equal? (port->bytes err) #"")))
   (lambda () (custodian-shutdown-all owner))))

(define program (read-program files))

(test-case "a failed read stops immediately without a response"
  (define reads 0)
  (define input
    (make-input-port 'failed-read
                     (lambda (buffer)
                       (set! reads (add1 reads))
                       (if (= reads 1) (error 'read "failed") eof))
                     #f void))
  (define output (open-output-bytes))
  (dynamic-wind
   void
   (lambda ()
     (parameterize ([current-input-port input] [current-output-port output])
       (check-equal? (run-program program) 1))
     (check-equal? reads 1)
     (check-equal? (get-output-bytes output) #""))
   (lambda () (close-input-port input))))

(test-case "a failed write leaves the following line unread"
  (for ([fail-at '(1 2)] [remaining '(#"x\nuntouched\n" #"untouched\n")])
    (define input (open-input-bytes #"\t\n7x\nx\nuntouched\n"))
    (define writes 0)
    (define output
      (make-output-port 'failed-write always-evt
                        (lambda (bytes start end nonblocking? breakable?)
                          (unless (= start end)
                            (set! writes (add1 writes))
                            (when (= writes fail-at) (error 'write "failed")))
                          (- end start))
                        void))
    (dynamic-wind
     void
     (lambda ()
       (parameterize ([current-input-port input] [current-output-port output])
         (check-equal? (run-program program) 1))
       (check-equal? writes fail-at)
       (check-equal? (port->bytes input) remaining))
     (lambda () (close-output-port output)))))

(test-case "optional checking never starts the utility"
  (define (report status . systems)
    (define input (open-input-bytes #"x\n7\n"))
    (define output (open-output-string))
    (define errors (open-output-string))
    (parameterize ([current-input-port input] [current-output-port output] [current-error-port errors])
      (check-equal? (apply run-check files systems) status))
    (check-equal? (port->bytes input) #"x\n7\n")
    (check-equal? (get-output-string errors) "")
    (define text (get-output-string output))
    (check-true (string-prefix? text (if (= status 1) "Static type check: FAIL\n"
                                       "Static type check: PARTIAL\n")))
    (check-false (regexp-match? #px"(?m:^(free x|closed)$)" text))
    text)
  (check-equal? (report 1) (report 1 hm-system))
  (report 1 simple-system)
  (report 2 system-f)
  (report 2 system-f-omega)
  (void))
