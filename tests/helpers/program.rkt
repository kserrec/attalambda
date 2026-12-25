#lang racket/base

(require racket/file "../../runner/program.rkt" "../../runner/source-reader.rkt")
(provide with-files write-module load-program example-files read-files macro-error-files transform-files)

(define (write-module path body)
  (call-with-output-file path #:exists 'truncate
    (lambda (out) (displayln "#lang attalambda" out) (displayln body out))))

(define (with-files files run)
  (define dir (make-temporary-file "attalambda-program-~a" 'directory))
  (dynamic-wind
   void
   (lambda ()
     (parameterize ([current-directory dir])
       (for ([entry (in-list files)]) (write-module (car entry) (cadr entry)))
       (run)))
   (lambda () (delete-directory/files dir))))

(define (load-program files)
  (with-files files (lambda () (read-program (map car files)))))

;; Two clients share a private helper through a macro. Keep a private
;; definition with the same name in a different file.
(define example-files
  '(("main.attl" "(module main (import (left first) (right second)) (export answers)
                    (def answers = (list first second)) (print answers))")
    ("left.attl" "(module left (import (numbers if-zero)) (export first)
                    (def first = (let ((tmp 7) (zero? (lambda ((: n Rat)) FALSE)))
                                   (if-zero 0 tmp 9))))")
    ("right.attl" "(module right (import (numbers (rename if-zero choose))) (export second)
                     (def zero? (: n Rat) = TRUE) (def second = (choose 1 4 8)))")
    ("numbers.attl" "(module numbers (import) (export if-zero)
                       (def zero? (: n Rat) = (eq n 0))
                       (define-syntax if-zero
                         (syntax-rules ()
                           ((_ test yes no) (let ((tmp test)) (if (zero? tmp) yes no))))))")))

;; The nested call fails in a third file. Longer names exercise the space
;; needed for all six locations in a two-rule expansion trace.
(define (macro-error-files [rule "((_ x) (unknown x))"] [prefix (make-string 54 #\x)])
  (list (list (string-append prefix "main.attl")
              "(module main (import (lib outer)) (export) (print (outer 1)))")
        (list (string-append prefix "lib.attl")
              "(module lib (import (other inner)) (export outer)
                 (define-syntax outer (syntax-rules () ((_ x) (inner x)))))")
        (list (string-append prefix "other.attl")
              (format "(module other (import) (export inner)
                         (define-syntax inner (syntax-rules () ~a)))" rule))))

(define (read-files demand? independent?)
  (list
   (list "main.attl" (format "(module main (import (a left) (b right)) (export)
                                ~a (print (read-line UNIT)))"
                             (if demand? "(print left) (print right)" "")))
   (list "a.attl" "(module a (import (lib shared)) (export left) (def left = shared))")
   (list "b.attl" (format "(module b (import (lib shared)) (export right) (def right = ~a))"
                          (if independent? "(read-line UNIT)" "shared")))
   (list "lib.attl" "(module lib (import) (export shared) (def shared = (read-line UNIT)))")))

;; Two clients specialize one definition, or expand the same imported
;; macro. Keep the calls on their own lines for diagnostic location tests.
(define (transform-files macro? [callback "some"] [argument "Option"])
  (define transform
    "(type-lambda ((: F (-> * *)))
      (lambda ((: change (-> (F Rat) (F Bool))) (: xs (F Rat))) (change xs)))")
  (define export
    (if macro?
        (format "(define-syntax transform
    (syntax-rules ()
      ((_ T f x) ((type-apply ~a T) f x))))" transform)
        (format "(def transform = ~a)" transform)))
  (define (call name op xs)
    (if macro?
        (format "(~a ~a change ~a)" name op xs)
        (format "((type-apply ~a ~a) change ~a)" name op xs)))
  (list
   '("main.attl" "(module main (import (left (rename result a)) (right (rename result b))) (export)
  (print a) (print b))")
   (list "left.attl"
         (format "(module left (import (shared transform)) (export result)
  (def change (: xs (List Rat)) = (list (is-nil xs)))
  (def result = ~a))" (call "transform" "List" "(list 7)")))
   (list "right.attl"
         (format "(module right (import (shared (rename transform run))) (export result)
  (def change (: xs (Option Rat)) = (~a (is-some xs)))
  (def result = ~a))" callback (call "run" argument "(some 7)")))
   (list "shared.attl" (format "(module shared (import) (export transform)\n  ~a)" export))))
