#lang racket/base

(require rackunit racket/runtime-path racket/string
         "helpers/program.rkt" "../runner/program.rkt" "../runner/session.rkt")

(define-runtime-path terms "../examples/lambda-terms.attl")

;; Give the real library a temporary entry, just as in --program mode.
(define (run-client imports body)
  (define entry
    (format "(module client (import (lambda-terms ~a)) (export)\n~a)" imports body))
  (with-files
   (list (list "client.attl" entry))
   (lambda ()
     (define input (open-input-string "untouched\n"))
     (define output (open-output-string))
     (parameterize ([current-input-port input] [current-output-port output])
       (check-equal? (run-program (read-program (list "client.attl" (path->string terms)))) 0))
     (check-equal? (read-line input) "untouched")
     (get-output-string output))))

(test-case "term-case passes the original children without inspecting them"
  (check-equal?
   (run-client
    "term-case"
    #<<ATT
(def describe d =
  (term-case d
    (lambda (name) (list 'var name))
    (lambda (value) (list 'literal value))
    (lambda (name body) (list 'abs name body))
    (lambda (f x) (list 'app f x))
    (lambda (path) (list 'invalid path))))
(print (describe 'TRUE))
(print (describe '-7/3))
(print (describe '"x"))
(print (describe '#\x))
(print (describe '(lambda (x) ())))
(print (describe '(() (y))))
(print (describe '(lambda (lambda) x)))
ATT
    )
   (string-append "[SYMBOL(\"var\"), SYMBOL(\"TRUE\")]"
                  "[SYMBOL(\"literal\"), -7/3]"
                  "[SYMBOL(\"literal\"), \"x\"]"
                  "[SYMBOL(\"literal\"), #\\x]"
                  "[SYMBOL(\"abs\"), SYMBOL(\"x\"), []]"
                  "[SYMBOL(\"app\"), [], [SYMBOL(\"y\")]]"
                  "[SYMBOL(\"invalid\"), [2, 1]]")))

(test-case "only the selected handler runs and its result passes through"
  (check-equal?
   (run-client
    "term-case"
    #<<ATT
(def unused ignored = (read-line UNIT))
(def dispatch = (term-case '(lambda (x) y) unused unused))
(print (dispatch (lambda (x body) (list body x)) unused unused))
(print (term-case '(lambda () y) unused unused unused unused (lambda (path) path)))
(print ((term-case 'f (lambda (name) (lambda (x) x)) unused unused unused unused) 42))
(print (is-err (term-case 0 unused (lambda (x) (div 1 x)) unused unused unused)))
(def failure = (term-case '() unused unused unused unused (lambda (path) (head path))))
(print (string-prefix? (error-to-string failure) "ERROR(EMPTY-LIST"))
ATT
    )
   "[SYMBOL(\"y\"), SYMBOL(\"x\")][2]42TRUETRUE"))

(define closed "SYMBOL(\"closed\")")
(define (free name)
  (format "[SYMBOL(\"free\"), SYMBOL(\"~a\")]" name))
(define (invalid . positions)
  (format "[SYMBOL(\"invalid\"), [~a]]" (string-join (map number->string positions) ", ")))

;; Run each group in one entry and identify the exact input on a mismatch.
(define (check-inspections rows)
  (define body
    (string-join
     (cons "(def show x = (stdout (string-append (value-to-string (inspect-term x)) \"\\n\")))"
           (for/list ([row (in-list rows)]) (format "(show '~s)" (car row))))
     "\n"))
  (define lines (string-split (run-client "inspect-term" body) "\n"))
  (check-equal? (length lines) (length rows))
  (for ([row (in-list rows)] [line (in-list lines)])
    (check-equal? line (cadr row) (format "~s" (car row)))))

(test-case "first malformed form in source order, with one-based paths"
  (check-inspections
   (list (list 'lambda (invalid))
         (list '() (invalid))
         (list '(x) (invalid))
         (list '(x y z) (invalid))
         (list '(lambda (x)) (invalid))
         (list '(lambda () () extra) (invalid))
         (list '(lambda x x) (invalid 2))
         (list '(lambda () ()) (invalid 2))
         (list '(lambda (x y) x) (invalid 2))
         (list '(lambda (lambda) x) (invalid 2 1))
         (list '(lambda (42) x) (invalid 2 1))
         (list '(lambda (x) ()) (invalid 3))
         (list '(lambda (x) (x ())) (invalid 3 2))
         (list '(lambda (x) ((lambda (()) x) ())) (invalid 3 1 2 1))
         (list '(u ()) (invalid 2))
         (list '((lambda (x) 42) ()) (invalid 2))
         (list '(type-apply id Rat) (invalid)))))

(test-case "lexical scope and first free occurrence, even in unused terms"
  (check-inspections
   (list (list '(u v) (free "u"))
         (list '((lambda (x) x) x) (free "x"))
         (list '(lambda (x) (x (y z))) (free "y"))
         (list '(lambda (x) ((lambda (x) x) x)) closed)
         (list '(lambda (x) (lambda (y) (x x))) closed)
         (list '((lambda (x) 42) missing) (free "missing"))
         (list '((lambda (x) 42) (1 2)) closed)
         (list '((lambda (x) (x x)) (lambda (x) (x x))) closed)
         (list '(print "quiet") (free "print"))
         (list '((lambda (print) print) 42) closed)
         (list 'TRUE (free "TRUE"))
         (list 'NIL (free "NIL"))
         (list '(lambda (x) X) (free "X"))
         (list '(lambda (λ) λ) closed)
         (list '(lambda (λ) Λ) (free "\\xCE\\x9B"))
         (list (list 'lambda '(é) (string->symbol "e\u0301")) (free "e\\xCC\\x81")))))
