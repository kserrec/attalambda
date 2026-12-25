#lang racket/base

(require rackunit racket/list racket/string "helpers/data-program.rkt"
         "../lang/macro-data.rkt" "../lang/static-data.rkt"
         "../runner/static/analysis.rkt" "../runner/static/coverage.rkt"
         "../runner/static/report.rkt" "../runner/static/systems.rkt")

(define systems (list simple-system hm-system system-f system-f-omega))
(define (reports text check)
  (define source (source-view-for text))
  (check-true (macro-view? source) (format "~s" source))
  (for ([system (in-list systems)])
    (define result (analyze-view source #:system system))
    (define summary (summarize-analysis result))
    (check summary (render-report summary "data.attl" system)
           (or (eq? system system-f) (eq? system system-f-omega)))))

(define guard "(define-syntax guard\n  (syntax-rules () ((_ x y) (if TRUE x y))))\n")
(define broken "(define-syntax broken\n  (syntax-rules () ((_ x) (if TRUE x (add TRUE 1)))))\n")
(define keep "(define-syntax keep (syntax-rules () ((_ x _) x)))\n")
(define twice "(define-syntax twice (syntax-rules () ((_ x) (list x x))))\n")

(test-case "check every occurrence, count surviving written expressions once"
  (define (verify macro call verdict checked explicit total [blame #f])
    (define text (string-append macro "(print " call ")"))
    (reports text
      (lambda (summary report f?)
        (check-eq? (check-summary-verdict summary) verdict report)
        (check-equal? (check-summary-expressions-checked summary) (if f? explicit checked) report)
        (check-equal? (check-summary-expressions-total summary) total report)
        (check-regexp-match #rx"surviving expanded program" report)
        (when blame
          (check-true (string-contains? report (string-append blame " [TYPE_CONFLICT]")) report)
          (check-regexp-match #rx"at data.attl:4:7, definition data.attl:2:15, rule 1 at data.attl:3:19" report)
          (check-regexp-match #rx"expansion #1, occurrence" report))
        (when (eq? macro keep) (check-regexp-match #rx"_ at .*copies 0 .discarded" report))
        (when (eq? macro twice) (check-regexp-match #rx"copies 2 .live terms 2" report)))))
  (verify keep "(keep 7 (add TRUE 1))" 'full 4 4 4)
  (verify guard "(guard 7 (add TRUE 1))" 'fail 5 4 8 "4:21")
  (verify broken "(broken 7)" 'fail 2 1 4 "3:42")
  (verify twice "(twice (add 1 2))" 'full 7 7 7)
  (verify guard "(guard 7 (head NIL))" 'partial 3 1 7))

(test-case "unselected code runs lazily even when checking rejects it"
  (check-run (string-append guard "(print (guard 7 (add TRUE 1)))") #"7")
  (check-run (string-append broken "(print (broken 7))") #"7"))

(test-case "typed wrappers count only where retained and never hide a call"
  (define wrap "(define-syntax wrap (syntax-rules () ((_ x) (type-lambda (a) x))))\n")
  (reports wrap
    (lambda (summary report f?)
      (check-regexp-match #rx"Definitions: 0/0.*Expressions: 0/0.*No expansion was checked" report)
      (check-false (string-contains? report "Input: erased"))))
  (reports (string-append wrap keep "(keep (wrap 7) (type-lambda (a) 8))")
    (lambda (summary report f?)
      (check-eq? (check-summary-verdict summary) 'full)
      (check-equal? (check-summary-expressions-total summary) 3)
      (check-equal? (string-contains? report "Input: erased") (not f?))
      (check-regexp-match #rx"#2 wrap .parent #1" report)))
  (reports (string-append keep "(keep 7 (type-lambda (a) 8))")
    (lambda (summary report f?) (check-false (string-contains? report "Input: erased")))))

(test-case "forwarded copies distinguish terms, data, binders and later discards"
  (reports
    (string-append keep
      "(define-syntax use (syntax-rules () ((_ x unused)
        (let ((x 7)) (list x (keep x x) (quote x))))))
       (use a mystery)")
    (lambda (summary report f?)
      (check-regexp-match #rx"copies 5 .live terms 2, other roles 2, later discarded 1" report)
      (check-regexp-match #rx"unused at .*copies 0 .discarded" report)))
  (reports
    "(define-syntax rows (syntax-rules () ((_ (x ...) ...) (list (list x ...) ...))))
     (rows (1 2) (3 4))"
    (lambda (summary report f?)
      (check-equal? (length (regexp-match* #rx"copies 1 .live terms 1" report)) 4)
      (check-equal? (check-summary-expressions-total summary) 5))))

(test-case "a forwarded keyword and literal select syntax, an unused wildcard discards it"
  (reports
    "(define-syntax use (syntax-rules () ((_ macro x) (macro x))))
     (define-syntax named (syntax-rules (key) ((_ key) 7) ((_ _) 9)))
     (use named key) (use named anything)"
    (lambda (summary report f?)
      (check-eq? (check-summary-verdict summary) 'full)
      (check-equal? (check-summary-expressions-total summary) 2)
      (check-equal? (length (regexp-match* #rx"copies 1 .live terms 0, other roles 1" report)) 3)
      (check-equal? (length (regexp-match* #rx"later discarded 1" report)) 1))))

(test-case "identical conflicting copies get separate judgments and nested diagnostics"
  (reports
    (string-append twice
      "(define-syntax outer (syntax-rules () ((_ 0) 0) ((_ x) (twice x))))
       (outer (add TRUE 1))")
    (lambda (summary report f?)
      (check-eq? (check-summary-verdict summary) 'fail)
      (check-regexp-match #rx"#1 outer .*rule 2 at" report)
      (check-regexp-match #rx"Type conflicts: 2" report)
      (define occurrences (regexp-match* #rx"expansion #1 -> #2, occurrence [0-9]+" report))
      (check-equal? (length (remove-duplicates occurrences)) 2 report))))

(test-case "one successful copy cannot hide an earlier failing copy in a different scope"
  (reports
    "(define-syntax both (syntax-rules ()
       ((_ b expr) (list (let ((b TRUE)) expr) (let ((b 2)) expr)))))
     (both n (add n 1))"
    (lambda (summary report f?)
      (check-eq? (check-summary-verdict summary) 'fail)
      (check-regexp-match #rx"Type conflicts: 1" report)
      (check-regexp-match #rx"Expressions: 3/5" report)
      (check-regexp-match #rx"copies 2 .live terms 2" report))))

(test-case "independent copies and shared definitions keep their different verdicts"
  (define apply-both
    "(define-syntax both (syntax-rules () ((_ f) (if (f TRUE) (f 7) 0))))\n")
  (check-verdicts (string-append apply-both "(both (lambda ((: n Rat)) n))") 'full 'full 'fail)
  (check-verdicts (string-append apply-both "(def id x = x) (both id)") 'fail 'full 'partial))
