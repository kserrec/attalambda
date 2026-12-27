#lang racket/base

(require rackunit racket/port racket/string racket/runtime-path racket/system
         "../tooling/learn.rkt" "helpers/program.rkt"
         "../runner/static/command.rkt" "../runner/static/systems.rkt")

(define (capture args [expected 0])
  (define out (open-output-string))
  (define err (open-output-string))
  (define in (open-input-string "untouched\n"))
  (parameterize ([current-input-port in] [current-output-port out] [current-error-port err])
    (check-equal? (run-lesson args) expected))
  (check-equal? (read-line in) "untouched")
  (define success? (zero? expected))
  (check-equal? (get-output-string (if success? err out)) "")
  (get-output-string (if success? out err)))

(define (report file [focus '()])
  (capture (append focus (if (list? file) (cons "--program" file) (list file)))))

(define (compare-verdicts input output)
  (for ([system (in-list (list simple-system hm-system system-f system-f-omega))])
    (define status
      (parameterize ([current-output-port (open-output-nowhere)])
        (run-check input system)))
    (define verdict (case status [(0) "FULL PASS"] [(1) "FAIL"] [(2) "PARTIAL"]))
    (check-regexp-match
     (pregexp (format "(?m:^~a +~a )" (type-system-name system) verdict)) output)))

(define (erasure text)
  (define marker "\nAfter expansion and type erasure\n")
  (define pieces (string-split text marker))
  (check-equal? (length pieces) 2)
  (cadr pieces))

(define (identity type)
  (format "(print
  ((type-apply
     ((lambda ((: x (forall (a) (-> a a))))
        ((type-apply x ~a) x))
      (type-lambda (c) (lambda ((: y c)) y)))
     Rat)
   42))" type))

(test-case "different explicit evidence for exactly the same self-application"
  (with-files
   (list (list "right.attl" (identity "(forall (b) (-> b b))"))
         (list "wrong.attl" (identity "Rat"))
         (list "plain.attl" "(print (((lambda (x) (x x)) (lambda (y) y)) 42))"))
   (lambda ()
     (define right (report "right.attl" '("--at" "5" "9")))
     (define wrong (report "wrong.attl" '("--at" "5" "28")))
     (compare-verdicts "right.attl" right)
     (compare-verdicts "wrong.attl" wrong)
     (check-equal? (erasure right) (erasure wrong))
     (check-equal? (erasure right) (erasure (report "plain.attl")))
     (check-true (string-contains? (erasure right) "(lambda (x·0) (x·0 x·0))"))
     (check-regexp-match #rx"simple +erased" right)
     (check-regexp-match #rx"system-f-omega +FULL PASS" right)
     (check-regexp-match #rx"wrong.attl:5:28  TYPE_CONFLICT" wrong)
     (check-regexp-match #rx"Expected Rat, found .forall" wrong)
     (check-regexp-match #rx"RECURSIVE_TYPE_REQUIRED" wrong)
     (check-regexp-match #rx"MISSING_TYPE_ARGUMENT" wrong))))

(define rules
  "(module rules (import) (export total)
  (define-syntax total
    (syntax-rules ()
      ((_ item ...)
       (let ((start 0)) (reduce add start (list item ...)))))))")
(define client
  "(module client (import (rules total)) (export)
  (def start = 7)
  (def add x y = x)
  (print (list (total) (total start TRUE 5))))")
(test-case "one source argument, two conflict locations, two uses of one rule"
  (with-files
   (list (list "rules.attl" rules) (list "client.attl" client))
   (lambda ()
     (define files '("client.attl" "rules.attl"))
     (define result (report files '("--at" "5" "36")))
     (compare-verdicts files result)
     (for ([piece (in-list '("Expansion #2 at client.attl:5:23"
                             "(total start TRUE 5)"
                             "(let ((start 0)) (reduce add start (list start TRUE 5)))"
                             "client.attl:5:36 [expansion #2]  TYPE_CONFLICT"
                             "rules.attl:6:42 [expansion #2]  TYPE_CONFLICT"
                             "rules.attl:6:42 [expansion #1]  MISSING_TYPE_ARGUMENT"
                             "start·0 is defined at client.attl:3:7"
                             "((reduce add) start·5)" "(cons start·0)"))])
       (check-true (string-contains? result piece) piece))
     (define call (report files '("--at" "5" "23")))
     (check-true (string-contains? call "let at rules.attl:6:7 [expansion #2]"))
     (check-false (string-contains? call "let at rules.attl:6:7 [expansion #1]"))
     (define rule (report files '("--at" "6" "42" "--in" "rules.attl")))
     (check-equal? (length (regexp-match* #rx"list at rules.attl:6:42" rule)) 2)
     (check-regexp-match #rx"simple +List.Rat." rule)
     (check-regexp-match #rx"simple +conflict" rule))))

(test-case "forwarded, duplicated, inert and discarded syntax"
  (with-files
   '(("uses.attl" "(define-syntax keep (syntax-rules () ((_ x y) x)))
(define-syntax twice (syntax-rules () ((_ x) (list x (keep x mystery)))))
(twice 8)
(keep 1 absent)
(print '(type-apply id Missing))
(print (quasiquote (1 (unquote-splicing (list 2 3)))))"))
   (lambda ()
     (define output (report "uses.attl"))
     (check-true (string-contains? output "(list 8 (keep 8 mystery))"))
     (check-true (string-contains? output "(keep 8 mystery)"))
     (define selected (report "uses.attl" '("--at" "4" "7")))
     (check-equal? (length (regexp-match* #rx"literal at uses.attl:4:7" selected)) 2)
     (check-regexp-match #rx"No separate expression judgment"
                         (report "uses.attl" '("--at" "5" "8")))
     (check-false (string-contains? (erasure output) "absent"))
     (check-true (string-contains? (erasure output) "(make-symbol \"type-apply\")"))
     (check-true (string-contains? (erasure output) "(append ")))))

(test-case "aliases, renamed helpers and a private binding retain their identities"
  (with-files example-files
    (lambda ()
      (define paths (map car example-files))
      (define result (report paths))
      (check-regexp-match #rx"choose 1 4 8" result)
      (check-equal? (length (regexp-match* #rx"Definition at numbers.attl" result)) 2)
      (compare-verdicts paths result))))

(test-case "snapshot reuse never executes code or reads later edits"
  (with-files
   '(("lazy.attl" "(rec forever x = (forever x))
(def seven = (type-lambda ((: F (-> * *))) 7))
(print (type-apply seven List))
(stdout \"never\")
(read-line UNIT)
(forever UNIT)"))
   (lambda ()
     (define saved (study "lazy.attl"))
     (define output (with-output-to-string (lambda () (show saved))))
     (check-equal? output (report "lazy.attl"))
     (check-true (string-contains? (erasure output) "(raw-fix (lambda"))
     (check-false (string-contains? (erasure output) "type-apply"))
     (write-module "lazy.attl" "(print changed)")
     (check-equal? output (with-output-to-string (lambda () (show saved))))
     (check-regexp-match #rx"lazy.attl" (capture '("lazy.attl") 65)))))

(test-case "CLI validation and safe output"
  (with-files '(("plain.attl" "(print 7)") ("bad.attl" "(print 8"))
    (lambda ()
      (check-regexp-match #rx"--program" (capture '("--help")))
      (for ([args '(() ("--at" "0" "1" "plain.attl") ("--program")
                     ("--at" "2" "1" "--in" "missing.attl" "plain.attl")
                     ("--at" "42" "1" "plain.attl") ("--run" "plain.attl")
                     ("--program" "--unknown" "plain.attl"))])
        (check-not-equal? (capture args 64) ""))
      (check-regexp-match #rx"bad.attl" (capture '("bad.attl") 65))
      (check-regexp-match #rx"missing.attl" (capture '("missing.attl") 66))
      (check-regexp-match #rx"plain.attl" (capture '("--program" "plain.attl") 65))
      (check-false (string-contains? (capture '("oops\u001b.attl") 66) "\u001b")))))

(define-runtime-path tool "../tooling/learn.rkt")

(test-case "the terminal entry point explains a kind mismatch without performing the write"
  (with-files
   '(("kind.attl" "(def seven = (type-lambda ((: F (-> * *))) 7))
(print (type-apply seven (List Rat)))
(stdout \"not executed\")"))
   (lambda ()
     (define output (report "kind.attl"))
     (compare-verdicts "kind.attl" output)
     (check-regexp-match #rx"system-f-omega +FAIL" output)
     (check-true (string-contains? (erasure output) "(print seven·0)"))
     (define launched
       (with-output-to-string
         (lambda ()
           (check-equal? (system*/exit-code (find-executable-path "racket") tool "kind.attl") 0))))
     (check-equal? launched output)
     (check-true (string-prefix? launched "Whole program"))
     (define closed (open-output-string))
     (close-output-port closed)
     (parameterize ([current-output-port closed] [current-error-port (open-output-nowhere)])
       (check-equal? (run-lesson '("kind.attl")) 70)))))
