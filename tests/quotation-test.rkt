#lang racket/base

(require rackunit "helpers/data-program.rkt"
         "../lang/static-data.rkt" "../runner/static/analysis.rkt"
         "../runner/static/coverage.rkt" "../runner/static/report.rkt"
         "../runner/static/systems.rkt")

(test-case "read symbols by spelling and retain literal values"
  (check-run
   "(print '(x |09| || |a b| λx TRUE NIL \"x\" 09 3/2 #\\A ())) (print ''x)"
   (bytes-append
    #"[SYMBOL(\"x\"), SYMBOL(\"09\"), SYMBOL(\"\"), SYMBOL(\"a b\"), SYMBOL(\"\\xCE\\xBBx\"), "
    #"SYMBOL(\"TRUE\"), SYMBOL(\"NIL\"), \"x\", 9, 3/2, #\\A, []]"
    #"[SYMBOL(\"quote\"), SYMBOL(\"x\")]"))
  (check-run "(print (symbol-eq 'λx (make-symbol \"λx\"))) (print (symbol-eq '|X| 'x))"
             #"TRUEFALSE")
  (check-shell #"'a\n(quote\n (b c))\n:quit\n"
               #"=> SYMBOL(\"a\")\n=> [SYMBOL(\"b\"), SYMBOL(\"c\")]\n"))

(test-case "only a live reference contributes a dependency or demands computation"
  (define program
    "(def tree = 'tree) (rec loop n = (loop n))
     (print tree) (print 'unknown) (print '(stdout \"quiet\")) (print '(loop 0))")
  (check-run program
             #"SYMBOL(\"tree\")SYMBOL(\"unknown\")[SYMBOL(\"stdout\"), \"quiet\"][SYMBOL(\"loop\"), 0]")
  (check-verdicts "(def tree = (quote tree)) (print tree)" 'full)
  (check-invalid "unknown")
  (check-invalid "(def tree = tree)")
  (check-run "(stdout \"live\")" #"live")
  (check-run "(def make-symbol x = 0) (def cons x y = 1) (def list a = 2) (def NIL = 3)
              (print '(word ()))"
             #"[SYMBOL(\"word\"), []]"))

(test-case "local, forward and interactive quote bindings take precedence"
  (define forward "(def out = '4) (def quote x = (add x 1)) (print out)")
  (check-run forward #"5")
  (check-verdicts forward 'full 'full 'partial)
  (define local "(print (let ((quote (lambda ((: x Rat)) (add x 1)))) '4))")
  (check-run local #"5")
  (check-verdicts local 'full)
  (check-invalid "(def x = (quote x)) (def quote a = a) (print x)")
  (check-invalid "(def quote a = a) (print (quote))")
  (check-shell #"'x\n(def quote (: n Rat) = (add n 1))\n'4\n(quote 4)\n:quit\n"
               #"=> SYMBOL(\"x\")\n=> 5\n=> 5\n"))

(test-case "quoted type syntax is inert and generated elements do not count as source"
  (for ([text '("'(x y)" "'(1 2)" "'((1) (2))" "''x" "'(unquote)"
                "'(type-apply id Missing)" "'(type-lambda)" "'(lambda : ->)")])
    (check-verdicts text 'full))
  (check-verdicts "(print '())" 'full 'full 'partial)
  (check-verdicts "(print '(add 1 2))" 'fail)
  (define view (source-view-for "(print '(type-apply id Missing))"))
  (check-false (erased-view? (erase-source-view view)))
  (check-equal? (length (source-view-registry view)) 3)
  (for ([system (in-list (list simple-system hm-system system-f system-f-omega))])
    (define (report v)
      (render-report (summarize-analysis (analyze-view v #:system system)) "data.attl" system))
    (check-regexp-match #rx"Expressions: 3/3" (report view))
    (check-false (regexp-match? #rx"Input: erased" (report view)))
    (check-regexp-match #rx"data.attl:2:13 \\[TYPE_CONFLICT\\]"
                        (report (source-view-for "(print '(add 1 2))")))))

(test-case "malformed and forbidden data reject the whole file"
  (for ([text '("quote" "(quote)" "(quote x y)" "'(a . b)" "'#t" "'1.25" "'#\\λ"
                "'#(x)" "'#0=(x . #0#)" "'#reader bogus" "'#lang bogus")])
    (check-invalid text)))
