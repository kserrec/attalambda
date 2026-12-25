#lang racket/base

(require rackunit "helpers/data-program.rkt"
         "../lang/static-data.rkt" "../runner/static/analysis.rkt"
         "../runner/static/coverage.rkt" "../runner/static/report.rkt"
         "../runner/static/systems.rkt")

(define (compare-run template construction output [input #""])
  (for ([body (in-list (list template construction))])
    (check-run (string-append "(print " body ")") output input)))

(test-case "root insertion, proper lists and splices use ordinary pure constructors"
  (for ([row '(("`,(add 1 2)" "(add 1 2)" #"3")
               ("`(1 ,(add 1 1) 3)" "(list 1 (add 1 1) 3)" #"[1, 2, 3]")
               ("`(1 ,@(list 2) 3)" "(cons 1 (append (list 2) (list 3)))" #"[1, 2, 3]")
               ("(quasiquote ((unquote-splicing (list 1)) (unquote-splicing (list 2))))"
                "(append (list 1) (append (list 2) (type-apply NIL Rat)))" #"[1, 2]")
               ("`(,@(type-apply NIL Rat) 2)" "(append (type-apply NIL Rat) (list 2))" #"[2]"))])
    (apply compare-run row)
    (check-verdicts (car row) 'full)
    (check-verdicts (cadr row) 'full))
  (check-verdicts "`()" 'full 'full 'partial)
  (check-verdicts "(print `(,@NIL 2))" 'full 'full 'partial)
  (check-verdicts "`(,@(list 'x 'y) ,(make-symbol \"z\"))" 'full)
  (check-verdicts "(print `(1 ,@(list \"x\")))" 'fail)
  (check-verdicts "`(1 ,(head NIL) x)" 'fail)
  (check-verdicts "`(,(head NIL) ,@1)" 'fail))

(test-case "wide lists preserve source order, scopes, and the final checked splice"
  (define forms
    "(define-syntax gather (syntax-rules () ((_ x ...) (list x ...))))
     (def rest = 17)
     (print (gather rest 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 rest))
     (print `(,rest 2 3 4 5 6 7 8 ,@(list 9 10) 11 12 13 14 15 16 ,rest ,@(list 18 19)))")
  (check-verdicts forms 'full)
  (check-run forms
             (bytes-append #"[17, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]"
                           #"[17, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19]"))
  (check-invalid "(list rest 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17)")
  (check-run "(print '(abcdefghijklmnopq 65537))" #"[SYMBOL(\"abcdefghijklmnopq\"), 65537]")
  (check-run "(print `(,@1 a b c d e f g h i j k l m n o ,(stdout \"skip\")))"
             #"ERROR(append(arg1 expected LIST got RAT))")
  (check-run "(print `(,@NIL ,@NIL ,@NIL ,@NIL ,@NIL ,@NIL ,@NIL ,@NIL
                       ,@NIL ,@NIL ,@NIL ,@NIL ,@NIL ,@NIL ,@NIL ,@NIL ,@1))"
             (apply bytes-append #"ERROR(append(arg1 expected LIST got RAT)"
                    (append (for/list ([i (in-range 16)]) #"\n  -> append(arg2 expected LIST)")
                            (list #")")))))

(test-case "depth counts template markers only"
  (check-run "(print ``,x) (print ``,,7) (print `(quote ,7))"
             (bytes-append
              #"[SYMBOL(\"quasiquote\"), [SYMBOL(\"unquote\"), SYMBOL(\"x\")]]"
              #"[SYMBOL(\"quasiquote\"), [SYMBOL(\"unquote\"), 7]]"
              #"[SYMBOL(\"quote\"), 7]"))
  (check-verdicts "``,x" 'fail)
  (check-run "(print ``(,@x))"
             #"[SYMBOL(\"quasiquote\"), [[SYMBOL(\"unquote-splicing\"), SYMBOL(\"x\")]]]")
  (check-run "(def x = `(x)) (print x)" #"[SYMBOL(\"x\")]")
  (check-run "(def x = ``,x) (print x)"
             #"[SYMBOL(\"quasiquote\"), [SYMBOL(\"unquote\"), SYMBOL(\"x\")]]")
  (check-invalid "(def x = ``,,x)"))

(test-case "local, module and shell bindings precede template syntax"
  (define local "(print (let ((x 4) (xs (list 5))) `(,x ,@xs)))")
  (check-run local #"[4, 5]")
  (check-verdicts local 'full)
  (define shadow "(print (let ((unquote 0)) `((unquote x))))")
  (check-run shadow #"[[SYMBOL(\"unquote\"), SYMBOL(\"x\")]]")
  (check-verdicts shadow 'full)
  (check-run "(def x = `(,@x)) (def unquote-splicing a = a) (print x)"
             #"[[SYMBOL(\"unquote-splicing\"), SYMBOL(\"x\")]]")
  (define forward "(def x = `4) (def quasiquote (: n Rat) = (add n 1)) (print x)")
  (check-run forward #"5")
  (check-verdicts forward 'full)
  (check-run "(def append a b = 0) (def cons x y = 1) (def NIL = 2)
              (print `(3 ,@(list 4)))" #"[3, 4]")
  (check-shell #"(def x = 4)\n`(,x\n ,@(list 5))\n(def unquote x = (add x 1))\n,4\n`(,x)\n:quit\n"
               #"=> [4, 5]\n=> 5\n=> [[SYMBOL(\"unquote\"), SYMBOL(\"x\")]]\n"))

(test-case "only live terms carry type syntax or count as source"
  (define text "(print `(,(type-apply (type-lambda (a) 1) Rat)))")
  (define view (source-view-for text))
  (check-verdicts text 'full)
  (check-run text #"[1]")
  (check-equal? (length (source-view-registry view)) 6)
  (check-equal? (length (source-view-registry (erase-source-view view))) 4)
  (check-verdicts "(print `(type-apply id Missing))" 'full)
  (for ([system (in-list (list simple-system hm-system system-f system-f-omega))])
    (define (report v)
      (render-report (summarize-analysis (analyze-view v #:system system)) "data.attl" system))
    (check-regexp-match (if (or (eq? system system-f) (eq? system system-f-omega)) #rx"Expressions: 6/6" #rx"Expressions: 4/4")
                        (report view))
    (check-regexp-match #rx"data.attl:2:11 \\[TYPE_CONFLICT\\]"
                        (report (source-view-for "(print `(,@1 2))")))))

(test-case "no malformed escape, live unbound name or cycle reaches execution"
  (for ([text '("quasiquote" "unquote" "unquote-splicing" ",x" ",@1" "(quasiquote)"
                "(quasiquote 1 2)" "`((unquote))" "`((unquote-splicing x y))"
                "``(unquote x y)" "`(quasiquote)" "`,@(list 1)" "``,,@(list 1)"
                "`(,unknown)" "`(,(type-apply id (List)))" "`,(def x = 1)" "`#reader bogus"
                "(def x = `(,x))" "(def x = `(,@x))" "(def x = `(,(type-apply x Rat)))"
                "(def x = `x) (def quasiquote a = a)")])
    (check-invalid text)))

(test-case "an insertion preserves the Error trace, skipped suffix and Result Err"
  (compare-run "`(,@1 2)" "(append 1 (list 2))" #"ERROR(append(arg1 expected LIST got RAT))")
  (compare-run "`(0 ,@1)" "(cons 0 (append 1 NIL))"
               #"ERROR(append(arg1 expected LIST got RAT)\n  -> cons(arg2 expected LIST))")
  (define error-splice "`(,@(head (type-apply NIL (List Rat))) 2)")
  (compare-run error-splice "(append (head (type-apply NIL (List Rat))) (list 2))"
               #"ERROR(EMPTY-LIST\n  -> head(result)\n  -> append(arg1 expected LIST))")
  (check-verdicts error-splice 'partial)
  (compare-run "`(,(head NIL) ,(stdout \"skip\"))" "(cons (head NIL) (list (stdout \"skip\")))"
               #"ERROR(EMPTY-LIST\n  -> head(result))")
  (compare-run "`(,@1 ,(stdout \"skip\"))" "(append 1 (list (stdout \"skip\")))"
               #"ERROR(append(arg1 expected LIST got RAT))")
  (compare-run "`(,(make-err (head NIL)))" "(list (make-err (head NIL)))"
               #"[ERR(ERROR(EMPTY-LIST\n  -> head(result)))]"))

(test-case "demand and sharing agree with hand-written List construction"
  (define input #"first\nsecond\nthird\n")
  (define (trace body expected)
    (define text (string-append body " (print (read-line UNIT))"))
    (check-verdicts text 'full)
    (check-run text expected input))
  (for ([body '("(def unused = `(,(read-line UNIT)))"
                "(def unused = (list (read-line UNIT)))"
                "(if FALSE (print `(,(read-line UNIT))) (make-ok UNIT))"
                "(if FALSE (print (list (read-line UNIT))) (make-ok UNIT))")])
    (trace body #"OK(SOME(\"first\"))"))
  (for ([body '("`(,x ,x)" "(list x x)")])
    (trace (string-append "(def x = (read-line UNIT)) (print " body ")")
           #"[OK(SOME(\"first\")), OK(SOME(\"first\"))]OK(SOME(\"second\"))"))
  (for ([body '("`(,(read-line UNIT) ,(read-line UNIT))" "(list (read-line UNIT) (read-line UNIT))"
                "`(,(read-line UNIT) ,@(list (read-line UNIT)))")])
    (trace (string-append "(print " body ")")
           #"[OK(SOME(\"first\")), OK(SOME(\"second\"))]OK(SOME(\"third\"))")))
