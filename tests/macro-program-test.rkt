#lang racket/base

(require rackunit racket/file racket/port racket/string
         "helpers/data-program.rkt" "helpers/fresh-language.rkt"
         "../runner/static/command.rkt" "../runner/static/systems.rkt"
         "../runner/source-file.rkt")

(define (compare text hand output [simple 'full] [hm simple] [f hm])
  (for ([program (in-list (list text hand))])
    (check-verdicts program simple hm f)
    (check-run program output)))

(test-case "caller and definition scopes both matter even when all four checkers agree"
  (define text
    "(def zero? (: n Rat) = (eq n 0))
     (define-syntax if-zero
       (syntax-rules () ((_ test yes no) (let ((tmp test)) (if (zero? tmp) yes no)))))
     (def client =
       (let ((tmp 7) (zero? (lambda ((: n Rat)) FALSE)))
         (if-zero 0 tmp 9)))
     (print client)")
  (define hand
    "(def library-zero? (: n Rat) = (eq n 0))
     (def client =
       (let ((tmp 7) (zero? (lambda ((: n Rat)) FALSE)))
         (let ((fresh 0)) (if (library-zero? fresh) tmp 9))))
     (print client)")
  (compare text hand #"7")
  (for ([captured (list (string-replace hand "fresh" "tmp")
                        (string-replace hand "(library-zero? fresh)" "(zero? fresh)"))]
        [output '(#"0" #"9")])
    (check-verdicts captured 'full)
    (check-run captured output))
  (compare
   "(define-syntax bind-one (syntax-rules () ((_ (x v) body) (let ((x v)) body))))
    (print (let ((x 20)) (bind-one (x (add x 1)) (add x 2))))"
   "(print (let ((x 20)) (let ((x (add x 1))) (add x 2))))"
   #"23"))

(test-case "only System F distinguishes accidental capture by type-lambda and forall"
  (define (hygiene macro hand client)
    (define intended (string-append hand client))
    (compare (string-append macro client) intended #"7")
    (define captured (string-replace intended "(b)" "(a)"))
    (check-verdicts captured 'full 'full 'fail)
    (check-run captured #"7"))
  (hygiene
   "(define-syntax wrap (syntax-rules () ((_ body) (type-lambda (a) body))))
    (def choose = (type-lambda (a) (wrap (lambda ((: x a)) x))))"
   "(def choose = (type-lambda (a) (type-lambda (b) (lambda ((: x a)) x))))"
   "(print ((type-apply (type-apply choose Rat) Bool) 7))")
  (hygiene
   "(define-syntax apply-rigid
      (syntax-rules () ((_ t) (lambda ((: k (forall (a) (-> t t))) (: x t))
                                ((type-apply k Bool) x)))))
    (def choose = (type-lambda (a) (apply-rigid a)))"
   "(def choose = (type-lambda (a)
       (lambda ((: k (forall (b) (-> a a))) (: x a)) ((type-apply k Bool) x))))"
   "(print ((type-apply choose Rat) (type-lambda (t) (lambda ((: n Rat)) n)) 7))"))

(test-case "matching and repeated templates generate the ordinary List obligations"
  (define columns
    "(define-syntax columns
       (syntax-rules () ((_ (x ...) (y ...)) (list (list x y) ...))))")
  (compare (string-append columns "(print (columns (1 2) (3 4)))")
           "(print (list (list 1 3) (list 2 4)))" #"[[1, 3], [2, 4]]")
  (compare (string-append columns "(print (columns () ()))")
           "(print (list))" #"[]" 'full 'full 'partial)
  (compare
   "(define-syntax pick (syntax-rules (otherwise) ((_ otherwise x _) x) ((_ _ _ y) y)))
    (print (pick otherwise 7 9))
    (print (let ((otherwise 0)) (pick otherwise 7 9)))"
   "(print 7) (print (let ((otherwise 0)) 9))" #"79"))

(test-case "expansion preserves lazy demand, runtime Error frames and checking gaps"
  (define loop "(rec (: loop (-> Rat Rat)) (: n Rat) = (loop n))")
  (compare (string-append loop "(define-syntax keep (syntax-rules () ((_ x _) x)))
                                (print (keep 7 (loop 0)))")
           (string-append loop "(print 7)") #"7")
  (compare "(define-syntax empty (syntax-rules () ((_) (head (type-apply NIL Rat)))))
            (print (empty))"
           "(print (head (type-apply NIL Rat)))"
           #"ERROR(EMPTY-LIST\n  -> head(result))" 'partial))

;; Use the real file command, including the diagnostic adapter. Opening the
;; program's ports here lets us observe even one unexpected read or byte.
(define input #"first\nsecond\nthird\n")
(define (check-file text expected-status pattern)
  (define path (make-temporary-file "macro-~a.attl"))
  (dynamic-wind
    void
    (lambda ()
      (write-source path (string-append "#lang attalambda\n" text "\n"))
      (for ([system (in-list (list simple-system hm-system system-f system-f-omega))])
        (define in (open-input-bytes input))
        (define out (open-output-string))
        (define err (open-output-string))
        (define status
          (parameterize ([current-input-port in] [current-output-port out] [current-error-port err])
            (run-check (path->string path) system)))
        (check-equal? (port->bytes in) input)
        (define report (get-output-string out))
        (define diagnostic (get-output-string err))
        (check-equal? status expected-status (string-append diagnostic report))
        (check-regexp-match pattern (if (= status 65) diagnostic report))
        (check-equal? (if (= status 65) report diagnostic) "")
        (check-false (string-contains? report "OK(SOME("))))
    (lambda () (delete-file path))))

(test-case "sharing, duplication, discarding and skipping have exactly the handwritten effects"
  (define (demand rule call expansion output)
    (define (program head value)
      (string-append head "\n(print " value ")\n(print (read-line UNIT))"))
    (define text (program rule call))
    (check-file text 0 #rx"FULL PASS")
    (check-run text output input)
    (define hand (program "" expansion))
    (check-verdicts hand 'full)
    (check-run hand output input))
  (demand "(define-syntax share (syntax-rules () ((_ x) (let ((t x)) (list t t)))))"
          "(share (read-line UNIT))" "(let ((t (read-line UNIT))) (list t t))"
          #"[OK(SOME(\"first\")), OK(SOME(\"first\"))]OK(SOME(\"second\"))")
  (demand "(define-syntax twice (syntax-rules () ((_ x) (list x x))))"
          "(twice (read-line UNIT))" "(list (read-line UNIT) (read-line UNIT))"
          #"[OK(SOME(\"first\")), OK(SOME(\"second\"))]OK(SOME(\"third\"))")
  (demand "(define-syntax keep (syntax-rules () ((_ x _) x)))"
          "(keep 7 (read-line UNIT))" "7" #"7OK(SOME(\"first\"))")
  (demand "(define-syntax guard (syntax-rules () ((_ x y) (if TRUE x y))))"
          "(guard 7 (if (is-ok (read-line UNIT)) 9 8))"
          "(if TRUE 7 (if (is-ok (read-line UNIT)) 9 8))" #"7OK(SOME(\"first\"))"))

(test-case "expansion failures stop the entire file before any output or report"
  (for ([text (list "(define-syntax m (syntax-rules () ((_ x) x))) (m)"
                    "(define-syntax m (syntax-rules () ((_ (x ...) (y ...)) (list (add x y) ...))))
                     (m (1) ())"
                    "(define-syntax m (syntax-rules () ((_ x) (m x)))) (m 7)"
                    "(define-syntax m (syntax-rules () ((_ x) (add x unknown)))) (m 7)"
                    "(define-syntax m (syntax-rules () ((_ x) x))) (def x = (m x))")]
        [pattern (list #rx"no matching macro rule .*call .*definition"
                       #rx"unequal repetition lengths .*call .*rule"
                       #rx"macro depth limit .64."
                       #rx"unknown AttaLambda name: unknown .*call .*rule"
                       #rx"recursive def")])
    (check-invalid text)
    (check-file (string-append "(print (read-line UNIT))\n" text) 65 pattern)))
