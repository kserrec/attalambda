#lang racket/base
(require rackunit racket/string "helpers/program.rkt"
         "../runner/static/command.rkt" "../runner/static/systems.rkt")

(define systems (list simple-system hm-system system-f system-f-omega))
(define (report files system expected)
  (define input (open-input-string "untouched\n"))
  (define out (open-output-string))
  (define err (open-output-string))
  (define status
    (parameterize ([current-input-port input] [current-output-port out] [current-error-port err])
      (with-files files (lambda () (run-check (map car files) system)))))
  (define messages (get-output-string err))
  (define text (get-output-string out))
  (check-equal? status expected (string-append (type-system-name system) messages text))
  (check-equal? (read-line input) "untouched")
  (check-false (string-contains? text "must-not-run"))
  (if (< expected 3)
      (begin (check-equal? messages "") text)
      (begin (check-equal? text "") messages)))

(define (clients variant reversed?)
  (define explicit? (eq? variant 'explicit))
  (define separate? (eq? variant 'separate))
  (list
   (list "main.attl"
         (format "(module main (import ~a) (export) (print (if left right 0)))"
                 (if reversed? "(b right) (a left)" "(a left) (b right)")))
   (list "a.attl" (format "(module a (import (lib id)) (export left) (def left = (~a TRUE)))"
                          (if explicit? "(type-apply id Bool)" "id")))
   (list "b.attl" (format "(module b (import (lib ~a)) (export right) (def right = (~a 7)))"
                          (if separate? "copy" "id")
                          (cond [separate? "copy"] [explicit? "(type-apply id Rat)"] [else "id"])))
   (list "lib.attl" (format "(module lib (import) (export id ~a) ~a ~a)"
                            (if separate? "copy" "")
                            (if explicit? "(def id = (type-lambda (a) (lambda ((: x a)) x)))"
                                "(def id x = x)")
                            (if separate? "(def copy x = x)" "")))))

(test-case "one constraint environment for both clients in either import order"
  (for* ([row '((shared 1 0 2 2) (separate 0 0 2 2) (explicit 1 0 0 0))] [reverse? '(#t #f)])
    (for ([system (in-list systems)] [status (in-list (cdr row))])
      (define text (report (clients (car row) reverse?) system status))
      (check-regexp-match (if (eq? (car row) 'separate) #rx"Definitions: [0-4]/4 " #rx"Definitions: [0-3]/3 ")
                          text)
      (when (= status 1) (check-regexp-match #rx"[ab].attl:2:[0-9]+ .TYPE_CONFLICT" text)))))

(test-case "definition, rule and caller locations survive renaming and colliding names"
  (for ([system (in-list systems)])
    (define text (report example-files system 0))
    (for ([detail '("numbers (numbers.attl)" "left (left.attl) -> numbers"
                    "right (right.attl) -> numbers" "main (main.attl) -> left, right"
                    "Definitions: 5/5" "Expressions: 23/23"
                    "numbers.attl:zero?" "right.attl:zero?" "Expansions: 2"
                    "at right.attl:3:64, definition numbers.attl:4:38, rule 1 at numbers.attl:6:27")])
      (check-true (string-contains? text detail) detail))
    (define renamed
      (report '(("main.attl" "(module main (import (lib (rename marker m) (rename test check))) (export)
                              (define-syntax test (syntax-rules () ((_) 0)))
                              (print (check m)) (print (test)))")
                ("lib.attl" "(module lib (import) (export marker test) (def marker = 0)
                              (define-syntax test (syntax-rules (marker) ((_ marker) 1))))"))
              system 0))
    (check-regexp-match #rx"Macro declarations: 2\nExpansions: 2" renamed)))

(test-case "checking includes private unused code and never demands program input or output"
  (for ([system (in-list systems)])
    (for ([flags '((#t #f) (#t #t) (#f #f))])
      (check-regexp-match #rx"Definitions: 3/3" (report (apply read-files flags) system 0)))
    (define (unused expr status)
      (report (list (list "main.attl" "(module main (import (lib x)) (export) (stdout \"must-not-run\"))")
                    (list "lib.attl" (format "(module lib (import) (export x) (def x = 1)
(def private = ~a))" expr))) system status))
    (check-regexp-match #rx"lib.attl:3:[0-9]+ .TYPE_CONFLICT. in lib.attl:private"
                        (unused "(add 1 TRUE)" 1))
    (check-regexp-match #rx"lib.attl:3:15:" (unused "unknown" 65))))

(test-case "cross-module syntax errors name every call, definition and selected rule"
  (define (failure rule [prefix ""])
    (report (macro-error-files rule prefix) hm-system 65))
  (define invalid-rule "((_ x) (unknown x))")
  (define invalid (failure invalid-rule))
  ;; At normal directory depths the six locations exceed the single-file limit.
  (define prefix (make-string 54 #\x))
  (define long (failure invalid-rule prefix))
  (check-equal? (string-replace long prefix "") invalid)
  ;; A very long name must still have bounded, visibly truncated output.
  (define huge (failure (format "((_ x) (~a x))" (make-string 5000 #\z)) prefix))
  (check-true (< (string-length huge) 1800))
  (check-true (string-suffix? huge "...\n"))
  (define mismatch (failure "((_) 1)"))
  (for ([text (list invalid mismatch)])
    (check-regexp-match #rx"call main.attl:2:50, definition lib.attl:3:[0-9]+, rule lib.attl:3:" text)
    (check-regexp-match #rx"call lib.attl:3:[0-9]+, definition other.attl:3:" text))
  (check-regexp-match #rx"other.attl:3:[0-9]+: unknown .*rule other.attl:3:" invalid)
  (check-regexp-match #rx"lib.attl:3:[0-9]+: no matching macro rule" mismatch))

(test-case "matching offsets in a different file cannot supply an enclosing lambda"
  ;; The TRUE in main lies inside the numeric span of lib's lambda.
  (define files
    '(("main.attl" "(module main (import (lib f)) (export) (def bad = (add 1 TRUE)))")
      ("lib.attl" "(module lib (import) (export f) (def f = (lambda ((: x Rat)) (add x 1))))")))
  (for ([system (in-list systems)])
    (define outside (report files system 1))
    (check-regexp-match #rx"main.attl:2:57 .TYPE_CONFLICT" outside)
    (check-false (string-contains? outside "anonymous lambda"))
    (define inside
      (report (list (car files)
                    '("lib.attl" "(module lib (import) (export f) (def f = (lambda ((: x Rat)) (add x TRUE))))"))
              system 1))
    (check-regexp-match #rx"anonymous lambda at lib.attl:2:41 " inside)))

(test-case "a shared constructor abstraction counts once and blames only the failing client"
  (for ([macro? '(#f #t)])
    (define good (transform-files macro?))
    (define bad (transform-files macro? "list"))
    (define wrong-kind (transform-files macro? "some" "(Option Rat)"))
    (define checked (report good system-f-omega 0))
    (define conflict (report bad system-f-omega 1))
    (define kind (report wrong-kind system-f-omega 1))
    (define (contains text fragment)
      (check-true (string-contains? text fragment) (string-append fragment "\n" text)))
    (contains checked (if macro? "Definitions: 4/4" "Definitions: 5/5"))
    (contains checked (if macro? "Expressions: 24/24" "Expressions: 33/33"))
    (contains checked "right.attl:result : (Option Bool)")
    (contains conflict (if macro? "Definitions: 3/4" "Definitions: 4/5"))
    (contains conflict (if macro? "Expressions: 19/23" "Expressions: 28/32"))
    (contains conflict "expects (-> (Option Rat) (Option Bool))")
    (contains conflict "has type (-> (Option Rat) (List Bool))")
    (contains kind "Expected kind (-> * *), got *.")
    (for ([text (list conflict kind)] [column (if macro? '(28 21) '(41 33))])
      (contains text "left.attl:result : (List Bool)")
      (contains text (format "right.attl:4:~a [TYPE_CONFLICT] in right.attl:result" column))
      (check-false (string-contains? text "right.attl:result : "))
      (when macro?
        (contains text "Macro declarations: 1\nExpansions: 2")
        (contains text "#2 transform at right.attl:4:16, definition shared.attl:3:17, rule 1 at shared.attl:5:6")
        (contains text "expansion #2, occurrence ")))
    ;; Erased simple checking shares a monomorphic definition, but
    ;; separate macro expansions each give it an independent lambda.
    (for ([system (list simple-system hm-system system-f)] [status (list (if macro? 0 1) 0 1)])
      (report good system status)
      (report bad system status))))
