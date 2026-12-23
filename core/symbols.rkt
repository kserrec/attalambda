#lang s-exp "../macros/lazy-with-macros.rkt"

(require "../macros/macros.rkt"
         "function-names.rkt" "lists.rkt" "strings.rkt" "tags.rkt" "typecheck.rkt")

(provide typed-make-symbol typed-symbol-name typed-symbol-eq)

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
