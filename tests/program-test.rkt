#lang racket/base
(require rackunit racket/file racket/list racket/runtime-path
         "helpers/program.rkt" "../runner/program.rkt"
         "../runner/source-file.rkt" "../runner/source-reader.rkt")

(define-runtime-path expander "../lang/expander.rkt")

;; Expansion alone must reject invalid syntax without instantiation.
(define (expand-only program)
  (define body
    (program-body program (datum->syntax #f (cons '#%module-begin (source-buffer-forms program)))))
  (parameterize ([current-namespace (make-base-namespace)])
    (with-handlers ([exn:fail:syntax?
                     (lambda (failure) (raise (program-syntax-problem program failure)))])
      (expand (datum->syntax #f `(module test (file ,(path->string expander)) ,body))))))

(define (problem? message [kind 'invalid] [path #f])
  (lambda (issue)
    (and (program-problem? issue) (eq? kind (source-problem-kind issue))
         (or (not path) (equal? (program-problem-path issue) path))
         (regexp-match? message (source-problem-reason issue)))))

(test-case "one dependency order and one lexical identity per import"
  (for ([files (list example-files (cons (car example-files) (reverse (cdr example-files))))])
    (define p (load-program files))
    (check-equal? (map cadr (program-modules p)) '(numbers left right main))
    (check-equal? (hash-ref (program-links p) (cons "right.attl" 'choose))
                  (cons "numbers.attl" 'if-zero))
    (check-equal? (length (source-buffer-forms p)) 7)
    (check-not-exn (lambda () (expand-only p)))))

(test-case "paths cannot supply a second snapshot or expand the set"
  (with-files
   example-files
   (lambda ()
     (define paths (map car example-files))
     (define captured (read-program paths))
     (write-module "left.attl" "!")
     (check-not-exn (lambda () (expand-only captured)))
     (check-exn (problem? #rx"expected" 'invalid "left.attl") (lambda () (read-program paths)))
     (make-directory "sub")
     (make-file-or-directory-link "main.attl" "link.attl")
     (make-file-or-directory-link "." "parent")
     (for ([name '("main.attl" "./main.attl" "sub/../main.attl" "parent/main.attl")])
       (check-exn (problem? #rx"duplicate source") (lambda () (read-program (list "main.attl" name)))))
     (for ([name '("absent.attl" "link.attl" "sub.attl" ".env.attl" "opaque.env.attl")])
       (check-exn (problem? (if (regexp-match? #rx"env" name) #rx"dotenv" #rx"source")
                            'unavailable name)
                  (lambda () (read-program (list name)))))
     (check-exn (problem? #rx"lowercase") (lambda () (read-program '("main.ATTL"))))
     (for ([bytes '(#"wrong" #"#lang attalambda\n\377" #"#lang attalambda\n#reader x")])
       (call-with-output-file "bad.attl" #:exists 'truncate
         (lambda (out) (write-bytes bytes out)))
       (check-exn (problem? #rx"." 'invalid "bad.attl")
                  (lambda () (read-program '("bad.attl"))))))))

(define lib "(module lib (import) (export public) (def hidden = 1) (def public = hidden))")
(define (invalid message entry . libraries)
  (check-exn
   (problem? message)
   (lambda ()
     (expand-only
      (load-program
       (for/list ([body (cons entry libraries)] [index (in-naturals)])
         (list (format "input~a.attl" index) body)))))
   entry))

(test-case "headers reject missing, ambiguous, private and extraneous names"
  (invalid #rx"expected one module" "")
  (invalid #rx"one module" "(module a (import) (export)) 1")
  (invalid #rx"expected" "(module a (import))")
  (invalid #rx"identifier" "(module a (import (\"lib.attl\" x)) (export))")
  (invalid #rx"duplicate module" "(module lib (import) (export))" lib)
  (invalid #rx"missing module" "(module a (import (lib public)) (export))")
  (invalid #rx"unreachable" "(module a (import) (export))" lib)
  (invalid #rx"does not export" "(module a (import (lib hidden)) (export))" lib)
  (invalid #rx"export requires" "(module a (import (lib public)) (export public))" lib)
  (invalid #rx"only the entry" "(module a (import (b x)) (export))"
           "(module b (import) (export x) (def x = 0) (print x))")
  (invalid #rx"unknown" "(module a (import (lib public)) (export) (print hidden))" lib)
  (invalid #rx"unknown" "(module a (import (lib (rename public x))) (export) public)" lib)
  (invalid #rx"duplicate" "(module a (import (lib public) (b public)) (export))" lib
           "(module b (import) (export public) (def public = 2))")
  (for ([body '("(import (lib public public)) (export)"
                "(import (lib public) (lib public)) (export)"
                "(import (lib public)) (export) (def public = 5)"
                "(import (lib (rename public x))) (export) (define-syntax x (syntax-rules () ((_) 1)))"
                "(import (lib public)) (export x x) (def x = public)")])
    (invalid #rx"duplicate" (format "(module a ~a)" body) lib))
  (for ([id '(def rec define-syntax #%app #%datum #%top #%module-begin)])
    (invalid #rx"reserved" (format "(module a (import) (export) (def ~a = 1))" id))))

(test-case "cycles, invalid unused definitions and manufactured headers fail before effects"
  (invalid #rx"cycle" "(module a (import (a (rename x back))) (export x) (def x = 1))")
  (invalid #rx"cycle" "(module a (import (b x)) (export y) (def y = 1))"
           "(module b (import (a y)) (export x) (def x = 2))")
  (invalid #rx"unknown" "(module a (import (b x)) (export) (print 1))"
           "(module b (import) (export x) (def x = 1) (def y = unknown))")
  (invalid #rx"recursive" "(module a (import) (export) (def x = x))")
  (invalid #rx"unknown"
           "(module a (import) (export) (print 1)
              (define-syntax m (syntax-rules () ((_) (import (lib x))))) (m))")
  (check-not-exn
   (lambda () (expand-only (load-program
                            '(("ok.attl" "(module a (import) (export)
                                             (def import x = x) (print (import 1)))")))))))
