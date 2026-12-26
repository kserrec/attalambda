#lang racket/base

(require rackunit racket/list racket/port racket/runtime-path racket/sequence racket/string
         "helpers/program.rkt" "../runner/program.rkt" "../runner/session.rkt")

(define-runtime-path parser "../examples/lambda-line.attl")
(define-runtime-path terms "../examples/lambda-terms.attl")

(define (run-client body [input #""] #:inspect? [inspect? #f])
  (define entry
    (format "(module client (import (lambda-line parse-line) ~a) (export)\n~a)"
            (if inspect? "(lambda-terms inspect-term)" "") body))
  (define paths
    (append (list "client.attl" (path->string parser))
            (if inspect? (list (path->string terms)) '())))
  (with-files
   (list (list "client.attl" entry))
   (lambda ()
     (define in (open-input-bytes (bytes-append input #"untouched\n")))
     (define out (open-output-string))
     (parameterize ([current-input-port in] [current-output-port out])
       (check-equal? (run-program (read-program paths)) 0))
     (check-equal? (port->bytes in) #"untouched\n")
     (get-output-string out))))

(test-case "one selected handler receives UNIT or the datum and returns its result unchanged"
  (check-equal?
   (run-client
    #<<ATT
(def unused ignored = (read-line UNIT))
(def partial = (parse-line "7x" unused))
(print (partial (lambda (u) u) unused))
(print (parse-line " \t " (lambda (u) u) unused unused))
(print ((parse-line "123" unused unused (lambda (n) (lambda (m) (add n m)))) 4))
(print (is-err (parse-line "0" unused unused (lambda (n) (div 1 n)))))
(print (error-to-string (parse-line "()" unused unused head)))
(print (string-prefix? (error-to-string (parse-line TRUE unused unused unused))
                       "ERROR(string-to-bytes(arg1 expected STRING got BOOL)"))
(print (string-prefix? (error-to-string (parse-line (head NIL) unused unused unused))
                       "ERROR(EMPTY-LIST"))
ATT
    )
   "UNITUNIT127TRUE\"ERROR(EMPTY-LIST\\n  -> head(result))\"TRUETRUE"))

(test-case "blank, malformed and parsed lines stay distinct across calls"
  ;; Feed raw bytes, including bytes that cannot occur in UTF-8 source.
  ;; Ignore the parsed payload so a valid prefix cannot hide a bad suffix.
  (define malformed
    (list #"(" #")" #"(x" #"x)" #"())" #"(()" #"a b" #"x(y)" #"()()" #"(x)7"
          #"7x" #"1-0" #"-1" #"+7" #"7/2" #"1.0" #"a_b" #"foo?" #"--" #"'x"
          #"\"x\"" #"x;note" #";" #"#t" #"(x . y)" #"(x 7x)" #"x\v" #"\0" #"a\377"
          (string->bytes/utf-8 "λ")))
  (define (cases outcome lines)
    (for/list ([line lines]) (cons line outcome)))
  (define rows
    (append
     (cases #\B '(#"" #" \t" #"\t  \t"))
     (cases #\M malformed)
     ;; Endpoints of 0–9, A–Z and a–z, and the punctuation immediately outside.
     (cases #\P '(#"0" #"9" #"A" #"Z" #"a" #"z" #"x09AZaz-" #"709"))
     (for*/list ([prefix '(#"" #"x" #"7")] [byte '(#"/" #":" #"@" #"[" #"\x60" #"{")])
       (cons (bytes-append prefix byte) #\M))
     (cases #\M '(#"("))
     (cases #\P '(#"x"))
     (cases #\M '(#"(" #")"))
     (cases #\B '(#" "))
     (cases #\P '(#"()" #"007" #"z-0-"))))
  (define input (apply bytes-append (for/list ([row rows]) (bytes-append (car row) #"\n"))))
  (define body
    (string-append
     "(def probe u =
        (option-case (unwrap-ok (read-line u))
          (lambda (line)
            (stdout (parse-line line (lambda (x) \"B\") (lambda (x) \"M\") (lambda (x) \"P\"))))
          (exit 1)))\n"
     (string-join (make-list (length rows) "(probe UNIT)") "\n")))
  (define results (run-client body input))
  (check-equal? (string-length results) (length rows))
  (for ([row rows] [result (in-string results)])
    (check-equal? result (cdr row) (format "line ~s" (car row)))))

(test-case "closing 64 nested Lists restores the parent and sibling order at every depth"
  (define (nest left middle right)
    (for/fold ([text middle]) ([i (in-range 64)]) (string-append left text right)))
  (define line (nest "(f " "x" ")"))
  (define expected (nest "[SYMBOL(\"f\"), " "SYMBOL(\"x\")" "]"))
  (check-equal?
   (run-client
    "(def reject u = (exit 1))
     (def observe tree = (list tree (inspect-term tree)))
     (print (option-case (unwrap-ok (read-line UNIT))
              (lambda (line) (parse-line line reject reject observe)) (exit 1)))"
    (string->bytes/utf-8 (string-append line "\n")) #:inspect? #t)
   (string-append "[" expected ", [SYMBOL(\"free\"), SYMBOL(\"f\")]]")))

(test-case "reading and inspecting match the same hand-quoted trees"
  (define rows
    '((" 007 " 7) ("012345" 12345) ("Ab-09" Ab-09)
      ("closed" closed) ("invalid" invalid) ("free" free) ("lambda" lambda)
      ("()" ()) ("(u ())" (u ())) ("(lambda (x) X)" (lambda (x) X))
      ("((lambda(x)x)7)" ((lambda (x) x) 7))
      (" ((lambda\t(x) x) 007) " ((lambda (x) x) 7))
      ("(f(a b)()c)" (f (a b) () c))
      ("((lambda (x) (x x)) (lambda (x) (x x)))"
       ((lambda (x) (x x)) (lambda (x) (x x))))))
  (define body
    (string-append
     "(def observe tree = (list tree (inspect-term tree)))
      (def show x = (stdout (string-append (value-to-string x) \"\\n\")))
      (def reject u = (exit 1))\n"
     (string-join
      (for/list ([row rows])
        (format "(show (parse-line ~s reject reject observe)) (show (observe '~s))"
                (car row) (cadr row)))
      "\n")))
  (define results (string-split (run-client body #:inspect? #t) "\n"))
  (check-equal? (length results) (* 2 (length rows)))
  (for ([row rows] [pair (in-slice 2 results)])
    (check-equal? (car pair) (cadr pair) (car row))))
