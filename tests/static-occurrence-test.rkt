#lang racket/base
(require rackunit racket/list racket/runtime-path "helpers/program.rkt"
         (only-in "../lang/macro-data.rkt" plain-location)
         "../lang/static-data.rkt" "../runner/source-file.rkt" "../runner/static/frontend.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/occurrence.rkt" "../runner/static/proof.rkt"
         "../runner/static/report.rkt" "../runner/static/systems.rkt")

(define-runtime-path examples "../examples")

;; Compare every judgment, problem and dependency, including macro copies.
(define (track source)
  (define view (prepare-source source #:analysis? #t))
  (when (source-problem? view) (error 'track "~s" view))
  (define-values (result facts) (analyze-occurrence-view view #:refine? #f))
  (check-equal? result (analyze-view view))
  (values result facts))

(define (analyze text)
  (track (validated-source 'branches.attl text 2 0 17)))

(test-case "private tracking preserves the five measured HM reports and coverage"
  (check-eq? (system-ref "occurrence") occurrence-system)
  (for ([row '(("file-round-trip.attl" 2 2 24 32)
               ("foundations.attl" 1 1 126 138)
               ("hello.attl" 0 0 3 3)
               ("http-server.attl" 3 5 134 199)
               ("stdout.attl" 0 0 3 3))])
    (define name (car row))
    (define source (inspect-source-file (path->string (build-path examples name))))
    (define view (prepare-source source #:analysis? #t))
    (define-values (result facts) (analyze-occurrence-view view #:refine? #f))
    (define hm (analyze-view view))
    (check-equal? result hm name)
    (define summary (summarize-analysis result))
    (check-equal? (list (check-summary-definitions-checked summary)
                        (check-summary-definitions-total summary)
                        (check-summary-expressions-checked summary)
                        (check-summary-expressions-total summary))
                  (cdr row) name)
    (check-equal? (render-report summary name hm-system)
                  (render-report (summarize-analysis hm) name hm-system) name)))

;; References in these programs are registered in expanded source order.
(define (in-order facts)
  (for/list ([id (in-list (sort (hash-keys facts) <))])
    (hash-ref facts id)))

(define (kinds text)
  (define-values (result facts) (analyze text))
  (map branch-fact-kind (append* (in-order facts))))

(test-case "each predicate records the exact test, binding, branch and use"
  (for ([row '((is-nil empty nonempty) (is-ok ok err) (is-err err ok) (is-list list not-list))])
    (define predicate (car row))
    (define-values (result facts)
      (analyze (format "(def pick x = (if (~a x) x x))" predicate)))
    (define root (source-binding-value (car (source-view-bindings (analysis-view result)))))
    (define whole (car (source-node-children root)))
    (define second (car (source-node-children whole)))
    (define first (car (source-node-children second)))
    (define test (cadr (source-node-children first)))
    (define (arm node positive? kind)
      (define use (cadr (source-node-children node)))
      (check-equal? (hash-ref facts (source-node-id use))
                    (list (branch-fact (source-node-id whole) (source-node-id test)
                                       predicate (source-node-data root) positive? kind #f))))
    (check-equal? (hash-count facts) 2)
    (arm second #t (cadr row))
    (arm whole #f (caddr row))))

(test-case "written intermediate applications and erased annotations retain source accounting"
  (for ([text '("(def f xs = (((if (is-nil xs)) 0) (head xs)))"
                "(def f (: xs Bool) = (if (is-nil xs) 0 (head xs)))")])
    (define-values (result facts) (analyze text))
    (define fact (car (car (in-order facts))))
    (check-eq? (branch-fact-kind fact) 'nonempty)
    (define nodes (analysis-nodes result))
    (check-true (hash-has-key? nodes (branch-fact-conditional fact)))
    (check-true (hash-has-key? nodes (branch-fact-test fact)))
    (check-equal? (hash-count nodes) (length (source-view-registry (analysis-view result))))
    (check-eq? (proof-status (analysis-proof result)) 'unproved)))

(test-case "generated cond branches use distinct paths under the same registered ancestor"
  (define-values (result facts)
    (analyze "(def f xs ys = (cond ((is-nil xs) xs) ((is-nil ys) ys) (else ys)))"))
  (define registry (source-view-registry (analysis-view result)))
  (define root (for/first ([entry (in-list registry)] #:when (eq? 'cond (cadr entry))) (car entry)))
  (define uses (append* (in-order facts)))
  (check-equal? (map branch-fact-kind uses) '(empty empty nonempty))
  (check-equal? (map branch-fact-conditional uses)
                (list (generated-site root '(0)) (generated-site root '(0 1)) (generated-site root '(0 1))))
  (check-equal? (hash-count (analysis-nodes result)) (length registry)))

(test-case "only the guarded macro copy gets evidence at a shared written location"
  (define-values (result facts)
    (analyze "(define-syntax both (syntax-rules () ((_ xs e) (add (if (is-nil xs) 0 e) e))))
              (def double xs = (both xs (head xs)))"))
  (define registry (source-view-registry (analysis-view result)))
  (check-equal? (hash-count facts) 1)
  (define id (car (hash-keys facts)))
  (define at (plain-location (caddr (assoc id registry))))
  (define copies
    (for/list ([entry (in-list registry)] #:when (equal? at (plain-location (caddr entry))))
      (car entry)))
  (check-equal? (length copies) 2)
  (check-equal? id (apply min copies))
  (check-eq? (branch-fact-kind (car (hash-ref facts id))) 'nonempty)
  (check-eq? (check-summary-verdict (summarize-analysis result)) 'partial))

(test-case "the actual conditional and predicate must be direct, resolved built-ins"
  (for ([text '("(def if b x y = y) (def f xs = (if (is-nil xs) 0 (head xs)))"
                "(def empty = is-nil) (def f xs = (if (empty xs) 0 (head xs)))"
                "(def f xs = (let ((choose (if (is-nil xs)))) (choose 0 (head xs))))"
                "(def f xs = (if (is-nil xs) xs))"
                "(def f xs = (if (is-nil (tail xs)) 0 (head xs)))"
                "(def f xs = (if (is-symbol xs) xs xs))")])
    (check-equal? (kinds text) '() text))
  (for ([predicate '(is-nil is-list is-ok is-err)])
    (define text
      (format "(def ~a x = FALSE) (def f x = (if (~a x) x x))" predicate predicate))
    (check-equal? (kinds text) '() text)))

(test-case "a renamed program import keeps the identity of the original value"
  (define-values (result facts)
    (track (load-program
            '(("client.attl" "(module client (import (choices (rename items xs))) (export)
                                (print (if (is-nil xs) 0 (head xs))))")
              ("choices.attl" "(module choices (import) (export items) (def items = (list 7)))")))))
  (define binding (car (source-view-bindings (analysis-view result))))
  (check-equal? (map branch-fact-binding (append* (in-order facts)))
                (list (source-binding-id binding))))

(test-case "a checked test needs one proved input with a shared monotype"
  (for ([text '("(let ((x 3)) (if (is-nil x) x x))"
                "(let ((f (lambda (x) (add 1 x)))) (if (is-list f) f f))"
                "(let ((xs (tail (list)))) (if (is-nil xs) xs xs))"
                "(let ((xs NIL)) (if (is-nil xs) xs xs))")])
    (check-equal? (kinds text) '() text))
  (check-equal? (kinds "(let ((xs (list 3))) (if (is-nil xs) xs xs))") '(empty nonempty)))

(test-case "a captured variable keeps its proof, a different binding gets none"
  (check-equal? (kinds "(def f xs = (if (is-nil xs) 0 ((lambda (y) (head xs)) 1)))")
                '(nonempty))
  (for ([text '("(def f xs = (if (is-nil xs) 0 ((lambda (xs) (head xs)) (list))))"
                "(def f xs = (if (is-nil xs) 0 (let ((xs (list 2))) (head xs))))"
                "(def f xs = (let ((ys xs)) (if (is-nil xs) 0 (head ys))))"
                "(def f xs ys = (if (is-nil xs) 0 (head ys))) (f (list 2) (list 3))"
                "(def f xs = (if (is-nil xs) 0 ((lambda (ys) (head ys)) (list))))")])
    (check-equal? (kinds text) '() text))
  ;; The alias initializer sees xs. Neither ys nor a fresh parameter
  ;; in the called function inherits that proof.
  (check-equal? (kinds "(def f xs = (if (is-nil xs) 0 (let ((ys xs)) (head ys))))") '(nonempty))
  (check-equal? (kinds "(def take ys = (head ys)) (def f xs = (if (is-nil xs) 0 (take xs)))")
                '(nonempty)))

(test-case "one shared read and two separate reads have different evidence"
  (check-equal? (kinds "(let ((r (read-line UNIT))) (if (is-ok r) (unwrap-ok r) NONE))") '(ok))
  (check-equal? (kinds "(if (is-ok (read-line UNIT)) (unwrap-ok (read-line UNIT)) NONE)") '()))

(test-case "nested tests keep consistent facts and restore the incoming facts at joins"
  (define-values (result facts)
    (analyze "(def f xs = (add (if (is-list xs)
                                    (add (if (is-nil xs) (len xs) (len xs)) (len xs))
                                    0)
                                (len xs)))"))
  ;; The inner test sees List. After its join only List remains. The
  ;; final len outside both conditionals has no fact at all.
  (check-equal? (map (lambda (use) (map branch-fact-kind use)) (in-order facts))
                '((list) (empty list) (nonempty list) (list))))

(test-case "contradictions suppress all refinements in descendants and retain errors"
  (define-values (result facts)
    (analyze "(def f xs ys =
                (if (is-nil xs) 0
                    (add (if (is-nil xs)
                             (if (is-nil ys) (add TRUE (len xs)) (len ys))
                             (len xs))
                         (len xs))))"))
  (check-eq? (proof-status (analysis-proof result)) 'conflict)
  (define uses (append* (in-order facts)))
  (check-equal? (map branch-fact-kind uses) '(nonempty nonempty nonempty))
  (define guards (map branch-fact-test uses))
  (check-equal? (first guards) (third guards))
  (check-not-equal? (first guards) (second guards))
  (check-equal? (kinds "(def f r = (if (is-ok r) (if (is-err r) r r) r))") '(ok ok err))
  (check-equal? (kinds "(def f x = (if (is-nil x) (if (is-list x) x x) x))")
                '(empty list empty nonempty)))

(test-case "both arms share outer constraints and must agree even if they never run"
  (for ([text '("(def f xs y = (if (is-nil xs) (add y 1) (len y)))"
                "(def f xs = (if (is-nil xs) 1 TRUE))"
                "(if TRUE 1 (add TRUE 2))")])
    (define-values (result facts) (analyze text))
    (check-eq? (proof-status (analysis-proof result)) 'conflict text))
  (define-values (result facts)
    (analyze "(def f xs = (if (is-nil xs) (add TRUE 1) (head xs)))"))
  (check-equal? (map problem-code (proof-problems (analysis-proof result)))
                '(TYPE_CONFLICT UNREPRESENTED_ERROR_ALTERNATIVE))
  (check-equal? (map branch-fact-kind (append* (in-order facts))) '(nonempty)))

(test-case "the recursive equation decides evidence obtained through sibling initializers"
  (define-values (good confirmed)
    (analyze "(rec good x = (let ((xs (good x)) (ys xs)) (if (is-nil ys) ys ys)))"))
  (check-eq? (proof-status (analysis-proof good)) 'established)
  (define self (source-binding-id (car (source-view-bindings (analysis-view good)))))
  (check-equal? (map branch-fact-assumption (append* (in-order confirmed))) (list self self))
  (define-values (bad surviving)
    (analyze "(rec bad x =
                (let ((xs (bad x)) (ys xs))
                  (add (if (is-nil ys) 0 (len ys))
                       (if (is-nil x) 0 (len x)))))"))
  (check-equal? (map problem-code (proof-problems (analysis-proof bad))) '(TYPE_CONFLICT))
  (define independent (append* (in-order surviving)))
  (check-equal? (map branch-fact-kind independent) '(nonempty))
  (check-false (branch-fact-assumption (car independent)))
  (check-equal? (kinds "(rec bad x = (let ((xs (bad x))) (if (is-nil xs) 0 (head xs))))") '()))
