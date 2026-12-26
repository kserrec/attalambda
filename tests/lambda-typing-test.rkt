#lang racket/base

(require rackunit racket/runtime-path racket/string
         "helpers/data-program.rkt" "helpers/expanded.rkt" "helpers/omega-source.rkt"
         "helpers/program.rkt" "../runner/program.rkt" "../runner/session.rkt"
         "../runner/static/command.rkt" "../runner/static/systems.rkt")

(define self "((lambda (x) (x x)) (lambda (y) y))")
(define applied (format "(~a 42)" self))
(define plain (format "(print ~a)" applied))
(define polymorphic
  #<<ATT
(print
  ((type-apply
     ((lambda ((: x (forall (a) (-> a a))))
        ((type-apply x (forall (b) (-> b b))) x))
      (type-lambda (c) (lambda ((: y c)) y)))
     Rat)
   42))
ATT
  )
(define wrong
  (string-replace polymorphic "(type-apply x (forall (b) (-> b b)))" "(type-apply x Rat)"))

(test-case "the same computation can be partial, fully checked or conflicting"
  (define erased (alpha-datum (expand-omega plain)))
  (for ([text (list plain polymorphic wrong)] [explicit '(partial full fail)])
    (check-equal? (alpha-datum (expand-omega text)) erased text)
    (check-verdicts text 'partial 'partial explicit)
    (check-run text #"42")))

(test-case "the checkers see the element types of quoted Lists"
  (define quoted (format "(print '~a)" applied))
  (check-verdicts quoted 'fail)
  (check-run quoted
             (bytes-append #"[[[SYMBOL(\"lambda\"), [SYMBOL(\"x\")], [SYMBOL(\"x\"), SYMBOL(\"x\")]], "
                           #"[SYMBOL(\"lambda\"), [SYMBOL(\"y\")], SYMBOL(\"y\")]], 42]"))
  (check-verdicts "(print '(x y z))" 'full)
  (check-run "(print '(x y z))" #"[SYMBOL(\"x\"), SYMBOL(\"y\"), SYMBOL(\"z\")]"))

(define-runtime-path examples "../examples")
(define libraries
  (for/list ([name '("lambda-interpreter.attl" "lambda-terms.attl")])
    (path->string (build-path examples name))))

(test-case "interpret gives the quotation meaning, including the intermediate function"
  (define entry
    (format "(module client (import (lambda-interpreter interpret)) (export)
               (print (interpret '~a)) (print (interpret '~a)))" applied self))
  (with-files
   (list (list "client.attl" entry))
   (lambda ()
     (define out (open-output-string))
     (parameterize ([current-output-port out])
       (check-equal? (run-program (read-program (cons "client.attl" libraries))) 0))
     (check-equal? (get-output-string out) "42SYMBOL(\"function\")"))))

(define (check-program entry status . systems)
  (define in (open-input-string "untouched"))
  (define out (open-output-string))
  (define err (open-output-string))
  (parameterize ([current-input-port in] [current-output-port out] [current-error-port err])
    (check-equal? (apply run-check (cons entry libraries) systems) status))
  (check-equal? (read-line in) "untouched")
  (check-equal? (get-output-string err) "")
  (get-output-string out))

(test-case "all four demo reports locate both mixed binders without running the program"
  (define demo (path->string (build-path examples "lambda-demo.attl")))
  (define (report . systems)
    (define text (apply check-program demo 1 systems))
    (check-true (string-prefix? text "Static type check: FAIL\n"))
    (check-false (string-contains? text "42\n7\n"))
    (for ([line '(14 15)])
      (check-true (string-contains? text (format "lambda-demo.attl:~a:29 [TYPE_CONFLICT]" line))))
    text)
  (check-equal? (report) (report hm-system))
  (for ([system (list simple-system system-f system-f-omega)]) (report system)))

(test-case "a literal isolates the library obligations from the client's quotation"
  (with-files
   '(("literal.attl" "(module client (import (lambda-interpreter interpret)) (export)
                        (print (interpret 42)))"))
   (lambda ()
     (for ([system (list simple-system hm-system)])
       (define text (check-program "literal.attl" 1 system))
       (check-true (string-contains? text "lambda-terms.attl:82:8 [TYPE_CONFLICT]"))
       (check-true (string-contains? text "lambda-interpreter.attl:23:7 [TYPE_CONFLICT]")))
     (for ([system (list system-f system-f-omega)])
       (define text (check-program "literal.attl" 2 system))
       (check-true (string-contains? text "[MISSING_ANNOTATION]"))
       (check-false (string-contains? text "[TYPE_CONFLICT]"))))))
