#lang s-exp "../macros/lazy-with-macros.rkt"

(require "../macros/macros.rkt"
         "function-names.rkt" "lists.rkt" "logic.rkt" "objects.rkt"
         "strings.rkt" "tags.rkt" "typecheck.rkt")

(provide typed-make-symbol typed-symbol-name typed-symbol-eq
         typed-is-symbol typed-is-list)

;; String and Symbol share the same Char List. The checker removes the
;; input tag and the return policy supplies the new one without copying.
(def raw-name-chars chars = chars)

(def symbol-unary-signature = ((raw-cons symbol-type) NIL))

(def typed-make-symbol =
  ((((make-typed-function raw-name-chars) make-symbol-function-name)
    ((raw-cons string-type) NIL))
   (raw-wrap-return symbol-type)))

(def typed-symbol-name =
  ((((make-typed-function raw-name-chars) symbol-name-function-name)
    symbol-unary-signature)
   (raw-wrap-return string-type)))

(def typed-symbol-eq =
  ((((make-typed-function raw-string-equal) symbol-eq-function-name)
    ((raw-cons symbol-type) symbol-unary-signature))
   (raw-wrap-return bool-type)))

;; Observe only the outer tag. Like the head of cons, an incoming Error
;; passes through intact. Untagged functions are outside the data domain.
(def typed-has-tag type value =
  (((raw-if ((raw-is-type error-type) value))
    value)
   ((raw-make-object bool-type) ((raw-is-type type) value))))

(def typed-is-symbol = (typed-has-tag symbol-type))
(def typed-is-list = (typed-has-tag list-type))
