#lang racket/base

(require rackunit racket/file racket/runtime-path racket/string
         "helpers/data-program.rkt")

;; Run the actual public examples. A documentation edit must not silently
;; change what a learner is asked to execute or the verdicts they see.
(define-runtime-path design "../docs/design/lisp-data.md")
(define-runtime-path guide "../distribution/GETTING_STARTED.md.in")
(define (programs path)
  (regexp-match* #px"```lisp\n#lang attalambda\n(\\((?:rec|def) replace .*?)\n```" (file->string path)
                 #:match-select cadr))
(define examples (programs guide))
(define walker (car examples))
(define flat (cadr examples))
(define changed #"[SYMBOL(\"add\"), SYMBOL(\"y\"), [SYMBOL(\"mult\"), SYMBOL(\"y\"), 2], \"x\", []]")
(define original #"[SYMBOL(\"add\"), SYMBOL(\"x\"), [SYMBOL(\"mult\"), SYMBOL(\"x\"), 2], \"x\", []]")

(test-case "the two documented public programs agree with the distribution guide"
  (check-equal? examples (programs design))
  (check-run walker changed)
  (check-verdicts walker 'fail)
  (check-run flat #"[SYMBOL(\"y\"), SYMBOL(\"z\")]")
  (check-verdicts flat 'full))

(test-case "the same walker sees the same tree by quotation or explicit construction"
  (define hand
    (cadr (regexp-match #px"```lisp\n(\\(list \\(make-symbol \"add\".*?\\))\n```" (file->string design))))
  (define explicit (string-replace walker "'(add x (mult x 2) \"x\" ())" hand))
  (check-not-equal? explicit walker)
  (check-verdicts explicit 'fail)
  (for ([program (in-list (list walker explicit))])
    (check-run (string-append program "\n(print original)") (bytes-append changed original))))

(test-case "nested names change while ordinary values and apparent effects stay inert"
  (check-run
   (string-append walker
                  "\n(print (replace 'x)) (print (replace '(z (y) ())))"
                  "\n(print (replace '(stdout \"quiet\")))"
                  "\n(print '(add y (mult y 2) \"x\" ()))")
   (bytes-append changed #"SYMBOL(\"y\")[SYMBOL(\"z\"), [SYMBOL(\"y\")], []]"
                 #"[SYMBOL(\"stdout\"), \"quiet\"]" changed))
  (check-shell #"'x\n'(stdout \"quiet\")\n`(1 ,(add 1 1) ,@(list 3 4))\n:quit\n"
               #"=> SYMBOL(\"x\")\n=> [SYMBOL(\"stdout\"), \"quiet\"]\n=> [1, 2, 3, 4]\n"))

(test-case "the proposed macro call is still data, with a flat final splice"
  (define comparison
    "(def tmp = 7) (print '(if-zero 0 tmp 9)) (print `(if-zero 0 ,tmp ,@(list 9)))")
  (check-run comparison
             #"[SYMBOL(\"if-zero\"), 0, SYMBOL(\"tmp\"), 9][SYMBOL(\"if-zero\"), 0, 7, 9]")
  (check-verdicts comparison 'fail))
