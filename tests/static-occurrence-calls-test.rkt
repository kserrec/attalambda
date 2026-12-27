#lang racket/base
(require rackunit racket/list "helpers/data-program.rkt" "helpers/program.rkt"
         "../runner/static/frontend.rkt"
         "../lang/static-data.rkt" "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/inference.rkt" "../runner/static/proof.rkt" "../runner/static/types.rkt"
         "../runner/static/two-inputs.rkt" "../runner/static/type-display.rkt")

(define process "(def process x = (if (is-list x) (len x) (mult x 2)))\n")
(define twice
  "(def twice x = (if (is-list x) (if (is-nil x) 0 (mult (head x) 2)) (mult x 2)))\n")
(define rat (base-type 'Rat))
(define bool (base-type 'Bool))

(define (analyze text)
  (analyze-source (source-view-for text)))
(define (analyze-source view)
  (define-values (result facts) (analyze-occurrence-view view))
  (define summary (summarize-analysis result))
  (check-equal? (check-summary-expressions-total summary)
                (check-summary-expressions-total (summarize-analysis (analyze-view view))))
  result)
(define (calls text) (analyze (string-append process text)))
(define (verdict result) (check-summary-verdict (summarize-analysis result)))
(define (issues result) (check-summary-problems (summarize-analysis result)))
(define (codes result) (map problem-code (issues result)))
(define (node result id) (hash-ref (analysis-nodes result) id))
(define (selections result)
  (for/list ([id (in-list (sort (hash-keys (analysis-nodes result)) <))]
             #:do [(define evidence (judgment-proof (node result id)))]
             #:when (case-use? evidence))
    evidence))

(test-case "the operator's proof belongs to one call and agrees with its actual argument"
  (define result (calls "(process 5) (process (list TRUE FALSE))"))
  (check-eq? (verdict result) 'full)
  (check-equal? (map case-use-positive? (selections result)) '(#f #t))
  (for ([use (in-list (selections result))])
    (check-false (judgment-type (node result (case-use-operator use))))
    (check-equal? (judgment-type (node result (case-use-application use))) rat)
    (check-equal? (judgment-type (node result (case-use-argument use)))
                  (if (case-use-positive? use) (list-type bool) rat))))

(test-case "one fresh substitution per call preserves shared input and output types"
  (define result
    (analyze "(def copy x = (if (is-list x) (let ((n (len x))) x) (if x NIL NIL)))
              (copy (list TRUE)) (copy (list 2)) (copy FALSE) (copy TRUE)"))
  (check-eq? (verdict result) 'full)
  (define outputs (map judgment-type (analysis-expressions result)))
  (check-equal? (take outputs 2) (list (list-type bool) (list-type rat)))
  (check-not-equal? (third outputs) (fourth outputs)))

(test-case "disjoint tags and nested component conflicts point at the caller argument"
  (define wrong (calls "(process TRUE)"))
  (check-equal? (codes wrong) '(TYPE_CONFLICT))
  (define issue (car (issues wrong)))
  (check-equal? (source-location-column (problem-location issue)) 9)
  (check-equal? (problem-actual issue) bool)
  (check-equal? (type-form-name (problem-expected issue)) 'List)
  (check-equal? (input-conflict-other issue) rat)
  (define nested (analyze (string-append twice "(twice (list TRUE FALSE))")))
  (check-equal? (codes nested) '(TYPE_CONFLICT))
  (define component (car (issues nested)))
  (check-equal? (source-location-column (problem-location component)) 7)
  (check-equal? (problem-expected component) rat)
  (check-equal? (problem-actual component) bool)
  (for ([result (list wrong nested)])
    (check-equal? (selections result) '())
    (check-false (judgment-type (car (analysis-expressions result))))))

(test-case "unsupported and unproved inputs never provide a successful output"
  (for ([text '("(process (lambda (x) x))" "(process (unwrap-err (div 1 0)))"
                "(process (head (list 1)))")]
        [code '(UNSUPPORTED_DATA_DOMAIN UNSUPPORTED_DATA_DOMAIN UNREPRESENTED_ERROR_ALTERNATIVE)])
    (define result (calls text))
    (check-eq? (verdict result) 'partial)
    (check-equal? (codes result) (list code))
    (check-equal? (selections result) '())
    (check-false (judgment-type (car (analysis-expressions result))))))

(test-case "coverage rejects evidence belonging to another call, binding, arm or instance"
  (define result (calls "(process (list TRUE)) (process 3)"))
  (define use (car (selections result)))
  (define (bad evidence)
    (define nodes (hash-set (analysis-nodes result) (case-use-operator use)
                            (judgment #f evidence #f)))
    (check-exn #rx"invalid final analysis"
               (lambda () (summarize-analysis
                           (struct-copy occurrence-analysis result [nodes #:parent analysis nodes])))))
  (for-each bad (list (second (selections result))
                      (struct-copy case-use use [binding 99])
                      (struct-copy case-use use [positive? #f])
                      (struct-copy case-use use [argument 99])
                      (struct-copy case-use use [replacements (hasheqv)]))))

(test-case "independent equations settle calls in either order before generalization"
  (for ([body '("(add (process x) (mult x 1))" "(add (mult x 1) (process x))"
                "(add (process x) x)" "(add x (process x))")])
    (define result (calls (format "(def triple x = ~a) (triple 2)" body)))
    (check-eq? (verdict result) 'full body)
    (check-equal? (map case-use-positive? (selections result)) '(#f))
    (check-equal? (scheme->string (definition-result-signature (second (analysis-definitions result))))
                  "Rat -> Rat")))

(test-case "resolve dependencies to a fixed point without guessing"
  (for ([body '("(add (process (process x)) (mult x 1))"
                "(add (process y) (add (if TRUE (process x) y) (mult x 1)))"
                "(list (process x) (process x) (mult x 2))")])
    (define result (calls (format "(def f x y = ~a)" body)))
    (check-eq? (verdict result) 'full body)
    (check-equal? (map case-use-positive? (selections result)) '(#f #f)))
  (define split (calls "(def f x = (if (is-list x) (add (process x) (len x)) (mult x 2)))"))
  (check-eq? (verdict split) 'full)
  (check-equal? (map case-use-positive? (selections split)) '(#t)))

(test-case "neither an expected result nor a later caller can choose an input tag"
  (for ([text '("(def again x = (process x)) (again 2)"
                "(def again x = (add (process x) 1)) (again 2)"
                "(def again x = (if TRUE (process x) x))"
                "(def again x = (process (process x)))"
                "(let ((again (lambda (y) (process y)))) (again 1))"
                "(let ((alias process)) (alias 1))" "(def p = process) (p 1)"
                "((lambda (g) (g 1)) process)" "(list process)")])
    (define result (calls text))
    (check-eq? (verdict result) 'partial text)
    (check-equal? (codes result) '(UNSUPPORTED_CONTRACT) text)
    (check-equal? (selections result) '() text)))

(test-case "delayed selections retain unrelated failures and reject the wrong tag"
  (define result (calls "(def f x = (add (process x) (add TRUE 1)))"))
  (check-eq? (verdict result) 'fail)
  (check-equal? (sort (codes result) symbol<?) '(TYPE_CONFLICT UNSUPPORTED_CONTRACT))
  (define wrong (calls "(def f x = (add (process x) (if x 1 0)))"))
  (check-equal? (codes wrong) '(TYPE_CONFLICT))
  (check-equal? (problem-actual (car (issues wrong))) bool)
  (check-equal? (selections wrong) '()))

(test-case "ordinary polymorphism and monomorphic recursion survive deferred calls"
  (define result
    (calls "(def id z = z) (id TRUE) (id 1)
            (rec f x = (add (process x) (f (mult x 1))))"))
  (check-eq? (verdict result) 'full)
  (check-equal? (map judgment-type (analysis-expressions result)) (list bool rat))
  (check-equal? (length (selections result)) 1)
  (define linked (calls "(rec f x = (add (process x) (f 1)))"))
  (check-eq? (verdict linked) 'full)
  (check-equal? (map case-use-assumption (selections linked)) '(1))
  (check-eq? (verdict (calls "(rec f x = (add (process x) (f x)))")) 'partial)
  (define inconsistent (calls "(rec f x = (if (f 1) (process x) 0))"))
  (check-eq? (verdict inconsistent) 'fail)
  (check-equal? (selections inconsistent) '())
  (for ([call '("(process (f x))" "(process (f x) 1)" "((process (f x)) 1)")])
    (define failed (calls (format "(rec f x = (if TRUE ~a (len (f x))))" call)))
    (check-eq? (verdict failed) 'fail)
    (check-equal? (selections failed) '())))

(test-case "accept empty and numeric Lists in either order, specialize only the numeric variant"
  (for ([name '("process" "twice")])
    (define (try inputs)
      (analyze (string-append process twice
                             (apply string-append
                                    (for/list ([arg (in-list inputs)]) (format "(~a ~a)\n" name arg))))))
    (define inputs '("(list)" "(list 3)" "5" "NIL"))
    (for ([order (list inputs (reverse inputs))])
      (define result (try order))
      (check-eq? (verdict result) 'full)
      (check-equal? (length (selections result)) 4))
    (check-eq? (verdict (try '("(list TRUE FALSE)"))) (if (equal? name "process") 'full 'fail))
    (for ([arg '("\"hi\"" "(list 1 TRUE)")])
      (define failed (try (list arg)))
      (check-equal? (codes failed) '(TYPE_CONFLICT))
      (check-equal? (selections failed) '()))))

(test-case "a failed call leaves the next instantiation independent"
  (for ([text '("(twice (list 1)) (twice (list TRUE))" "(twice (list TRUE)) (twice (list 1))")])
    (define result (analyze (string-append twice text)))
    (check-equal? (codes result) '(TYPE_CONFLICT))
    (check-equal? (map case-use-positive? (selections result)) '(#t))))

(test-case "forward references, local shadowing and macros use resolved binding identity"
  (define result
    (analyze (string-append "(def triple x = (add (process x) x))\n" process
                            "(triple 3) (let ((process (lambda (x) x))) (process TRUE))")))
  (check-eq? (verdict result) 'full)
  (check-equal? (length (selections result)) 1)
  (check-equal? (map judgment-type (analysis-expressions result)) (list rat bool))
  (define expanded
    (analyze (string-append "(define-syntax both (syntax-rules () ((_ e) (add e e))))\n"
                            process "(both (process 1))")))
  (check-eq? (verdict expanded) 'full)
  (check-equal? (length (remove-duplicates (map case-use-operator (selections expanded)))) 2))

(test-case "a library rename preserves the declaration and its two inputs"
  (define source
    (load-program
     `(("client.attl" "(module client (import (choices (rename process use))) (export)
                          (print (use (list TRUE FALSE))) (print (use 5)))")
       ("choices.attl" ,(string-append "(module choices (import) (export process) " process ")")))))
  (define result (analyze-source (prepare-source source #:analysis? #t)))
  (define binding (car (source-view-bindings (analysis-view result))))
  (check-eq? (verdict result) 'full)
  (check-equal? (map case-use-positive? (selections result)) '(#t #f))
  (check-equal? (map case-use-binding (selections result)) (make-list 2 (source-binding-id binding))))

(define (nested n)
  (for/fold ([inner "0"]) ([i (in-range n)])
    (format "(let ((f (lambda (x) (if (is-list x) (add (len x) ~a) (mult x 2))))) (f 1))" inner)))
(define (repeated n)
  (string-append process
                 (apply string-append
                        (for/list ([i (in-range n)])
                          (if (even? i) "(process 3)\n" "(process (list TRUE))\n")))))

(test-case "one two-input signature per binder and one selection per expanded call"
  (for ([build (list nested repeated)] [size '(8 32)])
    (define result (analyze (build size)))
    (check-eq? (verdict result) 'full)
    (check-equal? (length (selections result)) size)
    (define signatures
      (append (map definition-result-signature (analysis-definitions result))
              (filter case-signature? (map judgment-type (hash-values (analysis-nodes result))))))
    (check-equal? (length signatures) (if (eq? build nested) size 1))
    (for ([sig (in-list signatures)])
      (define domain (case-signature-domain sig))
      (check-eq? (type-form-name (input-case-type (case-domain-yes domain))) 'List)
      (check-equal? (input-case-type (case-domain-no domain)) rat))))
