#lang racket/base

;; Display the same validated uses in whole-program reports and at a
;; selected source location. A spelling is never used to identify a proof.
(require racket/list racket/string "../../lang/static-data.rkt"
         "analysis.rkt" "inference.rkt" "occurrence.rkt" "proof.rkt"
         "two-inputs.rkt" "types.rkt" "type-display.rkt")
(provide (struct-out notes) build-notes case-description occurrence-type)
(struct notes (lines local explain) #:transparent)

(define (inputs domain)
  (list (input-case-type (case-domain-yes domain)) (input-case-type (case-domain-no domain))))
(define (case-description signature)
  (define variables (case-signature-variables signature))
  (define types
    (lisp-types->strings
     (append (inputs (case-signature-domain signature))
             (list (case-signature-result signature)) (map type-variable variables))))
  (define quantifiers
    (for/list ([id (in-list variables)] [name (in-list (cdddr types))])
      (format "~atype ~a" (if (memv id (case-signature-restricted signature)) "data " "") name)))
  (format "accepts ~a or ~a and returns ~a~a."
          (car types) (cadr types) (caddr types)
          (if (null? quantifiers) ""
              (string-append " for every " (string-join quantifiers " and every ")))))
(define (occurrence-type type)
  (cond [(case-signature? type) (case-description type)]
        [(case-domain? type) (string-join (lisp-types->strings (inputs type)) " or ")]
        [else (type->string type)]))

(define (build-notes result location name)
  (define view (analysis-view result))
  (define judgments (analysis-nodes result))
  (define nodes (make-hasheqv))
  (define declarations (make-hasheqv))
  (define signatures (make-hasheqv))
  (define (remember signature)
    (when (case-signature? signature)
      (hash-set! signatures (case-domain-binding (case-signature-domain signature)) signature)))
  (define (visit node)
    (define id (source-node-id node))
    (when id
      (hash-set! nodes id node)
      (remember (judgment-type (hash-ref judgments id))))
    (for-each visit (source-node-children node)))
  (for ([entry (in-list (analysis-definitions result))])
    (define binding (definition-result-binding entry))
    (hash-set! declarations (source-binding-id binding) binding)
    (remember (definition-result-signature entry))
    (visit (source-binding-value binding)))
  (for-each visit (source-view-expressions view))
  (define (at id)
    (cond [(generated-site? id)
           (define root (generated-site-root id))
           (format "~a (child path ~s)"
                   (if (pair? root)
                       (location (source-binding-location (hash-ref declarations (cadr root))))
                       (at root))
                   (generated-site-path id))]
          [else (location (source-node-location (hash-ref nodes id)))]))
  (define (spelling id)
    (name (reference-node-spelling (hash-ref nodes id))))
  (define (predicate test)
    (source-node-id (car (source-node-children (hash-ref nodes test)))))
  (define (side positive?) (if positive? "true" "false"))
  (define (branch domain positive?)
    (if positive? (case-domain-yes domain) (case-domain-no domain)))
  (define (origin domain positive?)
    (format "is-list ~a at ~a, required at ~a" (side positive?)
            (at (predicate (case-domain-test domain)))
            (at (car (input-case-uses (branch domain positive?))))))
  (define local (make-hasheqv))
  (define (note! addresses text)
    (for ([id (in-list (remove-duplicates addresses))])
      (define key (if (generated-site? id) (generated-site-root id) id))
      (when (exact-nonnegative-integer? key)
        (hash-update! local key (lambda (lines) (cons text lines)) '())))
    text)
  (define (access-line use)
    (define fact (guarded-proof-fact use))
    (define test (branch-fact-test fact))
    (define operator (guarded-proof-operator use))
    (define operand (guarded-proof-operand use))
    (define kind (case (branch-fact-kind fact) [(ok) "Ok"] [(err) "Err"] [else (branch-fact-kind fact)]))
    (note! (list operator (guarded-proof-application use) operand test (predicate test))
           (format "~a ~a uses ~a ~a from ~a ~a at ~a."
                   (at operator) (name (guarded-proof-name use)) kind (spelling operand)
                   (name (branch-fact-predicate fact)) (side (branch-fact-positive? fact))
                   (at (predicate test)))))
  (define (selection-line use)
    (define signature (hash-ref signatures (case-use-binding use)))
    (define domain (case-signature-domain signature))
    (define test (case-domain-test domain))
    (define positive? (case-use-positive? use))
    (define operator (case-use-operator use))
    (define argument (case-use-argument use))
    (define application (case-use-application use))
    (define input (branch domain positive?))
    (define-values (yes no output) (case-types signature (case-use-replacements use)))
    (define selected (car (lisp-types->strings (list (if positive? yes no)))))
    (note! (append (list operator application argument test (predicate test))
                   (input-case-uses input) (input-case-nested input))
           (format "~a ~a accepts ~a from ~a~a." (at argument) (spelling operator)
                   selected (origin domain positive?)
                   (if (generated-site? application) (format " in the call at ~a" (at application)) ""))))
  (define lines
    (filter values
            (for/list ([entry (in-list (source-view-registry view))])
              (define evidence (judgment-proof (hash-ref judgments (car entry))))
              (cond [(guarded-proof? evidence) (access-line evidence)]
                    [(case-use? evidence) (selection-line evidence)]
                    [else #f]))))
  (define (explain issue)
    (cond
      [(reversed-conflict? issue)
       (format "is-list at ~a excludes ~a in the ~a arm."
               (at (predicate (reversed-conflict-test issue)))
               (car (lisp-types->strings (list (problem-actual issue))))
               (reversed-conflict-arm issue))]
      [(input-conflict? issue)
       (define domain (input-conflict-domain issue))
       (define other (input-conflict-other issue))
       (define function (spelling (input-conflict-operator issue)))
       (define types
         (lisp-types->strings (filter values (list (problem-expected issue) other (problem-actual issue)))))
       (cond
         [other
          (format "~a accepts ~a or ~a. This argument has type ~a. The inputs come from ~a and ~a."
                  function (car types) (cadr types) (caddr types) (origin domain #t) (origin domain #f))]
         [else
          (define positive? (input-conflict-positive? issue))
          (define input (branch domain positive?))
          (define nested (input-case-nested input))
          (format "~a selects its ~a input from ~a. Expected ~a, found ~a~a."
                  function (type-form-name (input-case-type input)) (origin domain positive?)
                  (car types) (cadr types)
                  (if (null? nested) ""
                      (string-append " for the component constrained at " (string-join (map at nested) ", "))))])]
      [else #f]))
  (notes lines (for/hasheqv ([(key texts) (in-hash local)]) (values key (reverse texts))) explain))
