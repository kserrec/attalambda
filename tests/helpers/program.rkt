#lang racket/base

(require racket/file "../../runner/program.rkt" "../../runner/source-reader.rkt")
(provide with-files write-module load-program example-files read-files macro-error-files)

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
