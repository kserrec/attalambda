#lang racket/base

(require rackunit racket/promise
         "../core/errors.rkt" "../core/lists.rkt" "../core/objects.rkt" "../core/symbols.rkt"
         "../core/tags.rkt" "../core/to-string.rkt"
         "../readers/bool.rkt" "../readers/error.rkt" "../readers/string.rkt"
         (only-in "../runtime/codec.rkt" bytes->object-string object-string->bytes)
         "helpers/lazy.rkt" "helpers/values.rkt")

(define (make-name bs) (lazy-apply typed-make-symbol (bytes->object-string bs)))
(define (display-name s) (string-value->string (lazy-apply value-to-string s)))
(define (payload v) (lazy-force (lazy-apply raw-object-value v)))
(define (name=? a b)
  (define result (apply2 typed-symbol-eq a b))
  (check-true (typed-value? bool-type result))
  (bool->boolean result))

(for ([bs (in-list (list #"" #"09" #"a b" #"\0\"\\\t\n\r|\377" #"\316\273x"
                        (apply bytes (build-list 256 values))))])
  (define str (bytes->object-string bs))
  (define name (lazy-apply typed-make-symbol str))
  (define restored (lazy-apply typed-symbol-name name))
  (check-equal? (object-tag name) 12)
  (check-false (typed-value? string-type name))
  (check-true (typed-value? string-type restored))
  (check-eq? (payload name) (payload str))
  (check-eq? (payload restored) (payload str))
  (check-equal? (object-string->bytes restored) bs)
  (check-true (name=? name (make-name (bytes-copy bs)))))

(check-equal? (display-name (make-name #"")) "SYMBOL(\"\")")
(check-equal? (display-name (make-name #"\316\273x")) "SYMBOL(\"\\xCE\\xBBx\")")
(for ([other (in-list '(#"" #"X" #"xy" #"x\0" #"\377"))])
  (check-false (name=? (make-name #"x") (make-name other))))
(check-false (name=? (make-name #"\303\251") (make-name #"e\314\201")))

(define x (make-name #"x"))
(define text (bytes->object-string #"x"))
(define same-x (lazy-apply typed-symbol-eq x))
(check-true (bool->boolean (lazy-apply same-x (make-name #"x"))))
(check-false (bool->boolean (lazy-apply same-x (make-name #"y"))))
(define unused (delay (error 'unused)))
(check-equal? (error-value->string (apply2 typed-symbol-eq text unused))
              "symbol-eq(arg1 expected SYMBOL got STRING)")
(check-equal? (error-value->string (lazy-apply same-x text))
              "symbol-eq(arg2 expected SYMBOL got STRING)")
(check-equal? (error-value->string (lazy-apply typed-symbol-name text))
              "symbol-name(arg1 expected SYMBOL got STRING)")
(check-equal? (error-value->string (lazy-apply typed-make-symbol x))
              "make-symbol(arg1 expected STRING got SYMBOL)")
(check-equal? (error-value->string (apply2 typed-symbol-eq empty-list-error unused))
              "EMPTY-LIST\n  -> symbol-eq(arg1 expected SYMBOL)")
(check-equal? (error-value->string (lazy-apply same-x empty-list-error))
              "EMPTY-LIST\n  -> symbol-eq(arg2 expected SYMBOL)")
(check-equal? (error-value->string
               (lazy-apply typed-symbol-name (lazy-apply typed-make-symbol empty-list-error)))
              "EMPTY-LIST\n  -> make-symbol(arg1 expected STRING)\n  -> symbol-name(arg1 expected SYMBOL)")
;; Reading the outer tag never needs the name bytes.
(check-equal? (object-tag (lazy-apply typed-make-symbol
                                      (apply2 raw-make-object string-type unused))) 12)
(check-equal? (object-tag (lazy-apply typed-symbol-name
                                      (apply2 raw-make-object symbol-type unused))) 6)

(for ([value (in-list (list x NIL text (whole-rat-object 1)
                             (apply2 raw-make-object list-type unused)
                             (apply2 raw-make-object symbol-type unused)))])
  (for ([probe (in-list (list typed-is-symbol typed-is-list))]
        [tag (in-list (list symbol-type list-type))])
    (define result (lazy-apply probe value))
    (check-true (typed-value? bool-type result))
    (check-equal? (bool->boolean result) (typed-value? tag value))))
(for ([probe (in-list (list typed-is-symbol typed-is-list))])
  (check-eq? (lazy-force (lazy-apply probe empty-list-error))
             (lazy-force empty-list-error)))
