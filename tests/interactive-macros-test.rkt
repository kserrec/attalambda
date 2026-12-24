#lang racket/base

(require rackunit racket/file racket/list
         "../runner/source-reader.rkt" "../runner/session.rkt" "../runner/diagnostics.rkt")

(define (with-shell action)
  (define input (open-input-bytes #"first\nsecond\n"))
  (define output (open-output-bytes))
  (define current (open-session #:input input #:output output))
  (define (enter text [source 'repl:use])
    (define shown '())
    (evaluate-entry current (parse-source-buffer source text)
                    (lambda (value) (set! shown (cons (render-result current value) shown))))
    (reverse shown))
  (dynamic-wind
    void
    (lambda () (action enter current input output))
    (lambda () (close-session current) (close-input-port input) (close-output-port output))))

(test-case "redefinition preserves old closures, macro references and hidden helper versions"
  (with-shell
   (lambda (enter current input output)
     (enter "(def helper n = (add n 1))")
     (enter "(define-syntax bump (syntax-rules () ((_ x) (helper x))))")
     (enter "(def saved = (lambda (x) (bump x)))")
     (enter "(define-syntax old (syntax-rules () ((_ x) (bump x))))")
     (enter "(def helper n = (add n 10))")
     (check-equal? (enter "(bump 4)") '("5"))
     (enter "(define-syntax bump (syntax-rules () ((_ x) (add x 2))))")
     (check-equal? (enter "(saved 4) (bump 4) (old 4)") '("5" "6" "5"))
     (enter "(define-syntax newer (syntax-rules () ((_ x) (helper x))))")
     (enter "(def helper n = (add n 100))")
     (check-equal? (enter "(list (old 4) (newer 4) (helper 4))") '("[5, 14, 104]"))
     (check-equal? (enter "(def bump x = (mult 3 x)) (bump 4)") '("12"))
     (check-equal? (enter "(bump 4) (saved 4)") '("12" "5"))
     (enter "(define-syntax bump (syntax-rules () ((_ x) (old x))))")
     (check-equal? (enter "(bump 4) (let ((bump sub)) (bump 9 2))") '("5" "7"))
     (check-equal? (session-names current) '(bump helper newer old saved)))))

(test-case "forward rules, recursive patterns, literals and supplied binders survive the entry boundary"
  (with-shell
   (lambda (enter current input output)
     (check-equal?
      (enter "(f 2) (define-syntax f (syntax-rules () ((_ x) (g (g x)))))
              (def n = 1) (define-syntax g (syntax-rules () ((_ x) (add n x)))) (g 4)")
      '("4" "5"))
     (enter "(define-syntax pick (syntax-rules (n g) ((_ n) 1) ((_ g) 2) ((_ _) 3)))")
     (check-equal? (enter "(pick n) (pick g) (let ((n 4)) (pick n))") '("1" "2" "3"))
     (enter "(def n = 10) (def g x = 11) (def add x y = (sub x y))")
     (check-equal? (enter "(pick n) (pick g) (f 5)") '("3" "3" "7"))
     (enter "(define-syntax bind-one (syntax-rules () ((_ (x v) body) (let ((x v)) body))))")
     (check-equal? (enter "(let ((x 20)) (bind-one (x (sub x 1)) (sub x 2)))") '("17"))
     (enter "(define-syntax rows (syntax-rules () ((_ ((x ...) ...)) (list (list x ...) ...))))")
     (check-equal? (enter "(rows ((1 2) () (3)))") '("[[1, 2], [], [3]]"))
     (enter "(define-syntax shrink (syntax-rules () ((_) 7) ((_ x xs ...) (shrink xs ...))))")
     (check-equal? (enter "(shrink 1 2 3)") '("7")))))

(test-case "a saved rule keeps a free name unbound and errors point to the current call"
  (with-shell
   (lambda (enter current input output)
     (enter "(define-syntax missing (syntax-rules () ((_) absent)))" 'repl:1)
     (enter "(def absent = 77)" 'repl:2)
     (define failure
       (with-handlers ([exn:fail:syntax? values]) (enter "  (missing)" 'repl:3)))
     (check-true (exn:fail:syntax? failure))
     (define problem (failure->source-problem failure 'expand 'repl:3))
     (check-regexp-match #rx"repl:3:1:2: .*unknown AttaLambda name: absent .*rule repl:1:"
                         (format-source-problem 'repl:3 problem))
     (check-false (regexp-match? #rx"absent|repl:1"
                                 (format-source-problem
                                  'repl:4 (failure->source-problem failure 'expand 'repl:4)))))))

(test-case "failed entries never publish either kind of binding or run an earlier effect"
  (with-shell
   (lambda (enter current input output)
     (enter "(def n = 7) (define-syntax m (syntax-rules () ((_) n)))")
     (define before (session-bindings current))
     (for ([bad '("(define-syntax m (syntax-rules () ((_ x x) 1)))"
                  "(define-syntax m (syntax-rules () ((_ x) x))) (m)"
                  "(define-syntax m (syntax-rules () ((_) (m)))) (m)"
                  "(define-syntax m (syntax-rules () ((_) 4))) (def m = 3)"
                  "(define-syntax m (syntax-rules () ((_) n))) (def n = (m))"
                  "(def m = unknown)")])
       (check-exn exn:fail:syntax?
                  (lambda () (enter (string-append "(stdout \"skip\") (def hidden = 1) " bad))))
       (check-eq? (session-bindings current) before))
     (check-equal? (get-output-bytes output) #"")
     (check-equal? (enter "(m) n") '("7" "7")))))

(test-case "completion lists committed names once without reading a line or exposing temporaries"
  (with-shell
   (lambda (enter current input output)
     (define initial (session-completion-names current))
     (for ([word '(define-syntax syntax-rules)]) (check-not-false (memq word initial)))
     (enter "(define-syntax share (syntax-rules () ((_ x) (let ((temp x)) (list temp temp)))))
             (def later = (share (read-line UNIT)))")
     (check-equal? (session-names current) '(later share))
     (check-equal? (session-completion-names current) (sort (append initial '(share later)) symbol<?))
     (check-equal? (file-position input) 0)
     (check-equal? (enter "later (read-line UNIT)")
                   '("[OK(SOME(\"first\")), OK(SOME(\"first\"))]" "OK(SOME(\"second\"))"))
     (reset-session! current)
     (check-equal? (session-names current) '())
     (check-equal? (session-completion-names current) initial)
     (check-exn exn:fail:syntax? (lambda () (enter "(share 9)"))))))

(test-case "ordinary calls keep declaration spellings across entries"
  (for ([head '(def rec define-syntax syntax-rules)])
    (with-shell
     (lambda (enter current input output)
       (enter "(define-syntax id (syntax-rules () ((_ x) x)))")
       (enter (format "(def ~a x = (add x 1))" head))
       (check-equal? (enter (format "(~a 4) (id (~a 5))" head head)) '("5" "6"))
       (check-equal? (count (lambda (name) (eq? name head)) (session-completion-names current)) 1)))))

(test-case "loads use only file bindings and publish fresh snapshots as one transaction"
  (with-shell
   (lambda (enter current input output)
     (define path (make-temporary-file "macro load ~a.attl"))
     (define (load-text body)
       (call-with-output-file path #:exists 'truncate
         (lambda (out) (display "#lang attalambda\n" out) (display body out)))
       (load-source-file current (path->string path)))
     (define (version n)
       (load-text (format "(def offset = ~a)
                           (define-syntax inc (syntax-rules () ((_ x) (add offset x))))
                           (print (inc 0))" n)))
     (dynamic-wind
       void
       (lambda ()
         (enter "(define-syntax shell (syntax-rules () ((_) 7))) (def local = 8)")
         (version 1)
         (enter "(define-syntax prior (syntax-rules () ((_ x) (inc x))))
                 (def saved x = (inc x))")
         (version 11)
         (check-equal? (enter "(saved 2) (prior 2) (inc 2) offset") '("3" "3" "13" "11"))
         (define committed (session-bindings current))
         (for ([bad '("(shell)" "local" "(inc 1 2)")])
           (check-exn exn:fail:syntax?
                      (lambda () (load-text (string-append
                                              "(stdout \"skip\") (def offset = 90)
                                               (define-syntax inc (syntax-rules () ((_ x) 4))) " bad))))
           (check-eq? (session-bindings current) committed))
         (check-equal? (get-output-bytes output) #"111")
         (check-equal? (enter "(inc 2)") '("13"))
         (reset-session! current)
         (check-exn exn:fail:syntax? (lambda () (enter "(inc 1)"))))
       (lambda () (delete-file path))))))
