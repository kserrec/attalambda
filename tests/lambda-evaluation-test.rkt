#lang racket/base

(require rackunit racket/list racket/match racket/runtime-path racket/string
         "helpers/expanded.rkt" "helpers/fresh-language.rkt" "helpers/program.rkt"
         "../runner/program.rkt" "../runner/static/frontend.rkt")

(define-runtime-path launcher "../runner/attalambda.rkt")
(define-runtime-path interpreter "../examples/lambda-interpreter.attl")
(define-runtime-path terms "../examples/lambda-terms.attl")

;; Run a batch in one bounded process. A regression in demand could force
;; even a loop that should have remained under a lambda.
(define (observations expressions [library interpreter] [inspector terms])
  (define entry
    (string-append
     "(module client (import (lambda-interpreter interpret)) (export)\n"
     (string-join
      (for/list ([expression expressions])
        (format "(print ~s)" expression))
      "\n(stdout \"\\n\")\n")
     ")"))
  (with-files
   (list (list "client.attl" entry))
   (lambda ()
     (define result
       (run-command (current-environment-variables) racket-executable
                    (list (path->string launcher) "--program" "client.attl"
                          (path->string library) (path->string inspector))
                    150))
     (check-equal? (command-result-status result) 0 (result-diagnostic result))
     (check-equal? (command-result-stderr result) #"")
     (string-split (bytes->string/utf-8 (command-result-stdout result)) "\n" #:trim? #f))))

(define (guest term) `(interpret (quote ,term)))
(define loop '((lambda (x) (x x)) (lambda (x) (x x))))
(define first '(lambda (x) (lambda (y) x)))
(define second '(lambda (x) (lambda (x) x)))
(define caller '((lambda (x) ((lambda (f) ((lambda (x) (f x)) 7)) (lambda (y) y))) 42))
(define captured '((lambda (x) ((lambda (f) ((lambda (x) (f 7)) 9)) (lambda (y) x))) 42))
(define choose-first `((,first ,first) ,second))
(define choose-second `((,second ,first) ,second))
(define operand '((lambda (g) g) (lambda (z) z)))
(define shared `((lambda (f) (f (f 42))) ,operand))

(test-case "inspect the whole term but evaluate only what the answer needs"
  (define rows
    (list
     (list `((,first 42) 7) "42")
     (list `((,second 42) 7) "7")
     (list '((lambda (x) x) 42) "42")
     (list '((lambda (x) x) (lambda (y) y)) "SYMBOL(\"function\")")
     (list caller "7")
     (list captured "42")
     (list '((lambda (x) 42) (1 2)) "42")
     (list '((lambda (x) x) (1 2)) "[SYMBOL(\"stuck\")]")
     (list `((lambda (x) 42) ,loop) "42")
     (list `(lambda (x) ,loop) "SYMBOL(\"function\")")
     (list `((1 ,loop) ,loop) "[SYMBOL(\"stuck\")]")
     (list '((lambda (id) ((id (lambda (z) z)) (id 7))) (lambda (x) x)) "7")
     (list '((lambda (x) 42) missing) "[SYMBOL(\"free\"), SYMBOL(\"missing\")]")
     (list '((lambda (x) 42) ()) "[SYMBOL(\"invalid\"), [2]]")
     (list '(print "quiet") "[SYMBOL(\"free\"), SYMBOL(\"print\")]")))
  (define outputs (observations (map (lambda (row) (guest (car row))) rows)))
  (check-equal? (length outputs) (length rows))
  (for ([row rows] [output outputs])
    (check-equal? output (cadr row) (format "~s" (car row)))))

;; Exhaust all three-binder sequences over two names, returning each
;; in-scope name in turn. Every application has a distinct literal argument.
(define triples
  (for*/list ([a '(x y)] [b '(x y)] [c '(x y)]
              [result (remove-duplicates (list a b c))])
    `((((lambda (,a) (lambda (,b) (lambda (,c) ,result))) 42) 7) 9)))

(test-case "direct and interpreted terms agree on renaming, capture and higher-order calls"
  ;; Observe the literal-free results only after applying them inside
  ;; each language. Never print an untagged AttaLambda function.
  (define controls
    (list (list `((,first 42) 7) "42")
          (list `((,second 42) 7) "7")
          (list '(((lambda (a) (lambda (b) a)) 42) 7) "42")
          (list '(((lambda (a) (lambda (b) b)) 42) 7) "7")
          (list `((,choose-first 42) 7) "42")
          (list `((,choose-second 42) 7) "7")
          (list caller "7")
          (list captured "42")
          (list shared "42")
          (list '((lambda (id) ((id (lambda (z) z)) (id 7))) (lambda (x) x)) "7")
          (list `((lambda (x) 42) ,loop) "42")))
  (define examples (append (map car controls) triples))
  (define outputs
    (observations (append (list (guest choose-first) (guest choose-second))
                          examples (map guest examples))))
  (check-equal? (length outputs) (+ 2 (* 2 (length examples))))
  (check-equal? (take outputs 2) '("SYMBOL(\"function\")" "SYMBOL(\"function\")"))
  (define-values (direct interpreted) (split-at (drop outputs 2) (length examples)))
  (check-equal? (take direct (length controls)) (map cadr controls))
  (for ([term examples] [expected direct] [actual interpreted])
    (check-equal? actual expected (format "~s" term))))

;; Change only temporary copies of the library. Match the S-expressions
;; so that comments and indentation are immaterial.
(define (read-library path)
  (call-with-input-file path
    (lambda (in) (read-line in) (read in))))
(define library-form (read-library interpreter))

(define (replace-once form target replacement)
  (define hits 0)
  (define (walk part)
    (cond [(equal? part target) (set! hits (add1 hits)) replacement]
          [(list? part) (map walk part)]
          [else part]))
  (define changed (walk form))
  (check-equal? hits 1 (format "~s" target))
  changed)

(test-case "finite witnesses distinguish scope, demand and inspection mistakes"
  ;; Each modified library must still load and run. A timeout or an
  ;; expansion failure cannot count as distinguishing the two programs.
  (define dynamic
    (replace-once
     (replace-once library-form
                   '(lambda (argument) (evaluate body (extend env name argument)))
                   '(lambda (argument caller) (evaluate body (extend caller name argument))))
     '(call argument) '(call argument env)))
  ;; Force a guest operand to a value before entering the body. A stuck
  ;; operand exposes that mistake without having to wait for a loop.
  (define eager
    (replace-once library-form '(call argument)
                  '(argument (lambda (data) (call argument))
                             (lambda (function) (call argument))
                             stuck)))
  (define unchecked
    (replace-once (read-library terms) '(syntax-problem x (cons 2 path)) 'NONE))
  (define cases
    (map guest (list captured '((lambda (x) 42) (1 2)) '((lambda (x) 42) ()))))
  (define invalid "[SYMBOL(\"invalid\"), [2]]")
  (check-equal? (observations cases) (list "42" "42" invalid))
  (with-files
   (list (list "dynamic.attl" (format "~s" dynamic))
         (list "eager.attl" (format "~s" eager))
         (list "unchecked.attl" (format "~s" unchecked)))
   (lambda ()
     (check-equal? (observations cases (path->complete-path "dynamic.attl"))
                   (list "9" "42" invalid))
     (check-equal? (observations cases (path->complete-path "eager.attl"))
                   (list "42" "[SYMBOL(\"stuck\")]" invalid))
     (check-equal? (observations cases interpreter (path->complete-path "unchecked.attl"))
                   '("42" "42" "42")))))

(test-case "the operand let expands to one unary application"
  (define explicit
    (replace-once library-form
                  '(let ((argument (evaluate operand env))) (call argument))
                  '((lambda (argument) (call argument)) (evaluate operand env))))
  (define (expanded path)
    (define result
      (prepare-source (read-program (list "entry.attl" (path->string path) (path->string terms)))))
    (check-true (syntax? result))
    (alpha-datum result))
  (with-files
   (list (list "entry.attl" "(module entry (import (lambda-interpreter interpret)) (export))")
         (list "explicit.attl" (format "~s" explicit)))
   (lambda ()
     (check-true (equal? (expanded interpreter) (expanded (build-path "explicit.attl")))))))

(test-case "a compound operand starts exactly once per demanded binding"
  ;; The marker is inside evaluate, before dispatch on the exact guest
  ;; expression. Only the finite input syntax is rendered, never a closure.
  (define (trace form)
    (match form
      [`(rec evaluate term env = ,body)
       `(rec evaluate term env =
          (if (if (string-eq (value-to-string term) (value-to-string (quote ,operand)))
                  (is-ok (stdout "!"))
                  TRUE)
              ,body
              (exit 1)))]
      [_ form]))
  (define traced (map trace library-form))
  ;; The negative control stores a thunk and invokes it afresh on every lookup.
  (define recomputing
    (replace-once
     (replace-once traced '(evaluate operand env) '(lambda (ignored) (evaluate operand env)))
     '(if (symbol-eq name query) argument (outer query))
     '(if (symbol-eq name query) (argument UNIT) (outer query))))
  (define cases
    (map guest (list `((lambda (f) 42) ,operand)
                     shared
                     `((lambda (f) (f ((lambda (h) (h 42)) ,operand))) ,operand))))
  (define (run form)
    (with-files
     (list (list "traced.attl" (format "~s" form)))
     (lambda () (observations cases (path->complete-path "traced.attl")))))
  (check-equal? (run traced) '("42" "!42" "!!42"))
  (check-equal? (run recomputing) '("42" "!!42" "!!42")))
