#lang racket/base
(require rackunit "../runner/static/systems.rkt")

(test-case "the four type systems are looked up by exact launcher token"
  (check-eq? (system-ref "hm") hm-system)
  (check-eq? (system-ref "simple") simple-system)
  (check-eq? (system-ref "system-f") system-f)
  (check-eq? (system-ref "system-f-omega") system-f-omega)
  (for ([name '("system-fω" "system-f-Ω" "system-f-omega " "f-omega" "system-F-omega"
                "" "HM" "Simple" "system-F" "system-f " "fancy" "hm " #f 1)])
    (check-false (system-ref name) (format "~s" name))))

(test-case "the two inference systems differ only in whether user bindings are generalized"
  (check-equal? (type-system-name hm-system) "hm")
  (check-equal? (type-system-name simple-system) "simple")
  (check-true (type-system-generalize? hm-system))
  (check-false (type-system-generalize? simple-system))
  (check-equal? (struct-copy type-system simple-system [generalize? #t])
                (struct-copy type-system hm-system [name "simple"])))
