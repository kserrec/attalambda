#lang racket/base

(require rackunit "helpers/data-program.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/report.rkt" "../runner/static/systems.rkt")

(test-case "concrete (Symbol), bound Symbol and free Symbol are distinct"
  (define keep
    "(def keep = (type-lambda (Symbol) (lambda ((: x Symbol) (: y (Symbol))) x)))
     (print ((type-apply keep Rat) 7 (make-symbol \"x\")))")
  (check-run keep #"7")
  (check-verdicts keep 'full)
  (define view (source-view-for (string-append "(def s = (make-symbol \"x\")) " keep)))
  (for ([system (in-list (list simple-system hm-system system-f system-f-omega))])
    (define report (render-report (summarize-analysis (analyze-view view #:system system))
                                  "data.attl" system))
    (check-regexp-match #rx"\\(Symbol\\)" report))
  (check-verdicts "(def f (: x Symbol) = x) (print (f 4))" 'full 'full 'fail)
  (check-verdicts "(def f (: x (Symbol)) = x) (print (f 4))" 'full 'full 'fail)
  (check-verdicts "(type-apply NIL (Symbol))" 'full)
  (check-verdicts "(lambda ((: xs (List (Symbol)))) (map symbol-name xs))" 'full)
  ;; In an application the bare identifier is still a variable. Only
  ;; the nullary (Symbol) denotes the base type.
  (check-verdicts "(lambda ((: x (Symbol Rat))) x)" 'full 'full 'fail 'fail)
  (check-verdicts "(type-lambda ((: Symbol (-> * *))) (lambda ((: x (Symbol Rat))) x))"
                  'full 'full 'fail 'full)
  (check-invalid "(lambda ((: x (Symbol Rat Rat))) x)")
  (check-invalid "(type-lambda ((Symbol)) 4)"))

(test-case "aliases, higher-order operations and data restrictions"
  (for ([s '("(map make-symbol (list \"x\" \"y\"))"
             "(def name = symbol-name) (name (make-symbol \"\"))"
             "(def same = (symbol-eq (make-symbol \"x\"))) (same (make-symbol \"y\"))"
             "(symbol-to-string (make-symbol \"x\"))"
             "(is-symbol (list (make-symbol \"x\")))"
             "(is-list \"x\")" "(is-list (list 1))"
             "(let ((make-symbol (lambda ((: n Rat)) n))) (make-symbol 7))")])
    (check-verdicts s 'full))
  (for ([s '("(make-symbol 1)" "(symbol-name \"x\")" "(symbol-to-string 1)"
             "(symbol-eq (make-symbol \"x\") \"x\")"
             "(list (make-symbol \"x\") \"x\")"
             "(if (is-symbol 1) (symbol-name 1) \"no\")")])
    (check-verdicts s 'fail))
  (check-verdicts "(is-symbol (lambda ((: x Rat)) x))" 'partial)
  (check-verdicts "(type-lambda (a) (lambda ((: x a)) (is-list x)))" 'full 'full 'partial)
  (check-run "(print (symbol-eq (make-symbol \"x\") \"x\"))"
             #"ERROR(symbol-eq(arg2 expected SYMBOL got STRING))")
  (check-shell #"(def s = (make-symbol \"x\"))\n(symbol-name s)\n(is-symbol s)\n:quit\n"
               #"=> \"x\"\n=> TRUE\n"))

(test-case "mixed data can be traversed at runtime despite a homogeneous List conflict"
  (define program
    #<<SOURCE
(def x = (make-symbol "x"))
(def y = (make-symbol "y"))
(rec replace node =
  (if (is-list node)
      (map replace node)
      (if (is-symbol node)
          (if (symbol-eq node x) y node)
          node)))
(def tree = (list (make-symbol "add") x (list (make-symbol "mult") x 2) "x" (list)))
(print (replace tree))
(print tree)
SOURCE
    )
  (check-verdicts program 'fail)
  (check-run program
             (bytes-append #"[SYMBOL(\"add\"), SYMBOL(\"y\"), [SYMBOL(\"mult\"), SYMBOL(\"y\"), 2], \"x\", []]"
                           #"[SYMBOL(\"add\"), SYMBOL(\"x\"), [SYMBOL(\"mult\"), SYMBOL(\"x\"), 2], \"x\", []]")))
