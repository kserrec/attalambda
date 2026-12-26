#lang racket/base

(require rackunit racket/file racket/runtime-path racket/string
         "helpers/program.rkt" "../runner/session.rkt" "../runner/source-reader.rkt"
         "../runner/static/command.rkt" "../runner/static/systems.rkt")

;; Exercise the documented examples verbatim. Only the explicitly named
;; module files below are written, inside with-files' temporary directory.
(define-runtime-path assessment "../docs/design/practical-lisp-assessment.md")
(define examples
  (regexp-match* #px"(?s:[*][*]`([a-z]+[.]attl)`[*][*]\n\n```lisp\n#lang attalambda\n(.*?)\n```)"
                 (file->string assessment) #:match-select cdr))
(define (example name)
  (or (assoc name examples) (error 'assessment "missing example ~a" name)))

(define client (list (example "client.attl") (example "rules.attl")))
(define hand (list (example "hand.attl")))

(define (expect-output parsed expected)
  (define out (open-output-string))
  (parameterize ([current-output-port out])
    (check-equal? (run-program parsed) 0))
  (check-equal? (get-output-string out) expected))

(test-case "a macro's local start and definition-site add keep their meanings"
  (for ([files (list client hand)])
    (expect-output (load-program files) "[0, 15]")))

(define (check-client files system status)
  (with-files files
    (lambda ()
      (define out (open-output-string))
      (parameterize ([current-output-port out])
        (check-equal? (run-check (map car files) system) status))
      (get-output-string out))))

(test-case "the macro and its hand expansion agree under each checker"
  (for* ([files (list client hand)]
         [system (list simple-system hm-system system-f system-f-omega)])
    (define full? (memq system (list simple-system hm-system)))
    (define report (check-client files system (if full? 0 2)))
    (define verdict (if full? "Static type check: FULL PASS\n" "Static type check: PARTIAL\n"))
    (check-true (string-prefix? report verdict))))

(test-case "a mixed List traces the conflict back to the second call"
  (define bad (string-replace (cadr (example "client.attl")) "start 3 5" "start TRUE 5"))
  (define report (check-client (cons (list "client.attl" bad) (cdr client)) hm-system 1))
  (check-true (string-contains? report "#2 total at client.attl:5:23"))
  (check-true (string-contains? report "item at client.attl:5:36"))
  (check-true (string-contains? report "rules.attl:6:42 [TYPE_CONFLICT]\n  expansion #2,")))

(define (run-example name expected)
  (expect-output (parse-source-buffer name (cadr (example name))) expected))

(test-case "applying a List supports partial application but changes demand"
  (run-example "spread.attl" "[3, 7, 11, 10]")
  (run-example "demand.attl" "42L42"))

(test-case "one recursive function supplies both parity tests"
  (run-example "parity.attl" "[TRUE, FALSE, TRUE]"))
