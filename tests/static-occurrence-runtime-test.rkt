#lang racket/base

;; Generate the expected values from plain test data, independently of
;; the guard recognizer. Only the public launcher evaluates the programs.
(require rackunit racket/list racket/string "helpers/data-program.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/inference.rkt" "../runner/static/occurrence.rkt"
         "../runner/static/proof.rkt" "../runner/static/systems.rkt"
         "../runner/static/two-inputs.rkt" "../runner/static/types.rkt")

(define (analyze source [verdict 'full])
  (define view (source-view-for source))
  (define result (analyze-view view #:system occurrence-system))
  (define checked (summarize-analysis result))
  (define hm (summarize-analysis (analyze-view view)))
  (check-equal? (analysis-view result) (analysis-view (check-summary-analysis hm)))
  (check-equal? (check-summary-definitions-total checked) (check-summary-definitions-total hm))
  (check-equal? (check-summary-expressions-total checked) (check-summary-expressions-total hm))
  (check-eq? (check-summary-verdict checked) verdict source)
  result)

(define (access-types result)
  (define nodes (analysis-nodes result))
  (for/list ([id (in-list (sort (hash-keys nodes) <))]
             #:do [(define proof (judgment-proof (hash-ref nodes id)))]
             #:when (guarded-proof? proof))
    (define application (hash-ref nodes (guarded-proof-application proof)))
    (type-form-name (judgment-type application))))

(define (printed numbers)
  (format "[~a]" (string-join (map number->string numbers) ", ")))

(test-case "head, tail and recursive sum on all Lists of 0 and 1 through length three"
  (define inputs
    (for*/list ([size (in-range 4)] [bits (in-range (expt 2 size))])
      (for/list ([index (in-range size)]) (if (bitwise-bit-set? bits index) 1 0))))
  (define source
    (string-append
     "(def first xs = (if (is-nil xs) 9 (head xs)))
      (def rest xs = (if (is-nil xs) xs (tail xs)))
      (rec sum xs = (if (is-nil xs) 0 (add (head xs) (sum (tail xs)))))\n"
     (string-join
      (for/list ([xs inputs])
        (format "(let ((xs ~s)) (print (list (first xs) (len (rest xs)) (sum xs))))"
                (cons 'list xs))) "\n")))
  (check-equal? (access-types (analyze source)) '(Rat List Rat List))
  (check-run source
             (string->bytes/utf-8
              (apply string-append
                     (for/list ([xs inputs])
                       (printed (list (if (null? xs) 9 (car xs))
                                      (if (null? xs) 0 (length (cdr xs)))
                                      (apply + xs))))))))

(test-case "both predicate directions distinguish a successful zero from a failed division"
  (define source
    "(def ok r = (if (is-ok r) (unwrap-ok r) 9))
     (def err r = (if (is-err r) 9 (unwrap-ok r)))
     (def both r = (print (list (ok r) (err r))))
     (both (div 0 1)) (both (div 6 2)) (both (div 6 0))")
  (check-equal? (access-types (analyze source)) '(Rat Rat))
  (check-run source #"[0, 0][3, 3][9, 9]"))

(test-case "each opposite arm predicts Error, including its exact runtime origin"
  (for ([row '(("is-nil" "head" "(list)" "EMPTY-LIST")
               ("is-nil" "tail" "(list)" "EMPTY-LIST")
               ("is-err" "unwrap-ok" "(div 1 0)" "WRONG-RESULT-VARIANT")
               ("is-ok" "unwrap-ok" "(div 1 0)" "WRONG-RESULT-VARIANT"))])
    (define predicate (first row))
    (define operation (second row))
    (define use (format "(~a x)" operation))
    (define arms (if (equal? predicate "is-ok") (string-append "0 " use) (string-append use " 0")))
    (define source (format "(def f x = (if (~a x) ~a)) (print (f ~a))" predicate arms (third row)))
    (check-equal? (access-types (analyze source 'fail)) '(Error))
    (check-run source (string->bytes/utf-8 (format "ERROR(~a\n  -> ~a(result))" (fourth row) operation)))))

;; Each row supplies a tag, one input, a consumer requiring that tag,
;; and its expected result. The List arm always returns the length.
(define alternatives
  '((Rat "7" "(add x 1)" 8)
    (Bool "TRUE" "(if x 9 0)" 9)
    (String "\"abc\"" "(string-length x)" 3)
    (Char "#\\A" "(if (char-eq x #\\A) 4 0)" 4)
    (Byte "byte" "(byte-value x)" 65)
    (Unit "UNIT" "(string-length (unit-to-string x))" 4)
    (Symbol "'hello" "(string-length (symbol-name x))" 5)
    (Option "(some 2)" "(if (is-some x) 6 0)" 6)
    (Result "(div 1 0)" "(if (is-err x) 7 0)" 7)
    (Map "(make-map eq)" "(map-size x)" 0)))

(define (call name row)
  ;; A byte from a constant String avoids the partial make-byte contract.
  (if (eq? (car row) 'Byte)
      (format "(list-case (string-to-bytes \"A\") (lambda (byte rest) (~a byte)) 0)" name)
      (format "(~a ~a)" name (second row))))

(test-case "ten disjoint second inputs, every other supported tag and fresh List element types"
  (for ([row alternatives])
    (define definition (format "(def pick x = (if (is-list x) (len x) ~a))\n" (third row)))
    (define source
      (string-append definition
                     (format "(print (list (pick NIL) (pick (list TRUE)) (pick (list 1 2)) ~a))"
                             (call "pick" row))))
    (define result (analyze source))
    (define signature (definition-result-signature (car (analysis-definitions result))))
    (define domain (case-signature-domain signature))
    (check-equal? (map (lambda (input) (type-form-name (input-case-type input)))
                       (list (case-domain-yes domain) (case-domain-no domain)))
                  (list 'List (first row)))
    (check-equal? (case-signature-result signature) (base-type 'Rat))
    (check-run source (string->bytes/utf-8 (printed (list 0 1 2 (fourth row)))))
    (define others
      (string-join (for/list ([other alternatives] #:unless (eq? row other)) (call "pick" other)) "\n"))
    (define rejected (analyze (string-append definition others) 'fail))
    (for ([item (analysis-expressions rejected)])
      (check-false (judgment-type item))
      (check-equal? (map problem-code (proof-problems (judgment-proof item))) '(TYPE_CONFLICT)))))

(test-case "one shared effect, no demand on the other arm, and a fresh input on the next call"
  (define source
    "(def read-one ignored =
       (let ((r (read-line UNIT)))
         (if (is-ok r) (unwrap-ok r) NONE)))
     (let ((r (stdout \"A\")))
       (print (if (is-ok r) (unwrap-ok r)
                  (let ((other (stdout \"B\"))) (if (is-ok other) (unwrap-ok other) UNIT)))))
     (let ((first (read-one UNIT))) (print (list first first (read-one UNIT))))
     (print (read-one UNIT))")
  (check-equal? (access-types (analyze source)) '(Option Unit Unit))
  (check-run source #"AUNIT[SOME(\"one\"), SOME(\"one\"), SOME(\"two\")]SOME(\"three\")"
             #"one\ntwo\nthree\n"))
