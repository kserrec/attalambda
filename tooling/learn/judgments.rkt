#lang racket/base

(require racket/list racket/string racket/format
         "../../lang/macro-data.rkt"
         "../../runner/static/analysis.rkt" "../../runner/static/coverage.rkt"
         "../../runner/static/proof.rkt" "../../runner/static/inference.rkt"
         "../../runner/static/systems.rkt" "../../runner/static/type-display.rkt"
         "../../runner/static/evidence.rkt"
         (only-in "../../runner/static/report.rkt" occurrence-notes)
         (only-in "../../runner/static/system-f-types.rkt" f-types->strings)
         (only-in "../../runner/static/system-f-omega.rkt" omega-types->strings)
         "terms.rkt")
(provide systems show-judgments local-result)

(define systems (list simple-system hm-system system-f system-f-omega occurrence-system))
(define (types system values)
  (cond [(equal? system system-f) (f-types->strings values)]
        [(equal? system system-f-omega) (omega-types->strings values)]
        [else (types->strings values)]))

;; Use the checker's evidence as a pair so type variables keep the
;; same names on both sides of a mismatch.
(define (reason system issue)
  (define expected (problem-expected issue))
  (define actual (problem-actual issue))
  (define detail (safe (problem-detail issue)))
  (case (problem-code issue)
    [(TYPE_CONFLICT)
     (define text (map safe (types system (filter values (list expected actual)))))
     (cond [(and expected actual)
            (format "~a needs matching types. Expected ~a, found ~a." detail (car text) (cadr text))]
           [expected (format "~a expects ~a" detail (car text))]
           [actual (format "~a has type ~a" detail (car text))]
           [else detail])]
    [(RECURSIVE_TYPE_REQUIRED)
     "A type would have to contain itself. This checker leaves that constraint unproved."]
    [(UNSUPPORTED_DATA_DOMAIN)
     (string-append detail " lies outside the supported data types.")]
    [else detail]))

(define (verdict summary)
  (case (check-summary-verdict summary)
    [(full) "FULL PASS"] [(fail) "FAIL"] [(partial) "PARTIAL"]))

(define (local-result system result id)
  (define item (hash-ref (analysis-nodes result) id #f))
  (cond
    [(not item) "erased"]
    [(and (occurrence-analysis? result) (judgment-type item))
     (safe (occurrence-type (judgment-type item)))]
    [(judgment-type item) (safe (car (types system (list (judgment-type item)))))]
    [(and (occurrence-analysis? result) (eq? (proof-status (judgment-proof item)) 'established))
     "proved here"]
    [(eq? (proof-status (judgment-proof item)) 'conflict) "conflict"]
    [else "unproved"]))

(define (copy-number at)
  (if (expansion-site? at)
      (format " occurrence ~a" (add1 (expansion-site-serial at))) ""))

(define (show-judgments summaries original focus)
  (define evidence
    (for/first ([summary (in-list summaries)]
                #:when (occurrence-analysis? (check-summary-analysis summary)))
      (occurrence-notes (check-summary-analysis summary))))
  (printf "Whole program     Verdict      Definitions   Expressions checked\n")
  (for ([system (in-list systems)] [summary (in-list summaries)])
    (printf "~a ~a ~a ~a/~a\n"
            (~a (type-system-name system) #:min-width 17)
            (~a (verdict summary) #:min-width 12)
            (~a (check-summary-definitions-checked summary) "/"
                (check-summary-definitions-total summary) #:min-width 13)
            (check-summary-expressions-checked summary) (check-summary-expressions-total summary)))
  (when (and (not focus) (pair? (notes-lines evidence)))
    (printf "\nOccurrence evidence\n")
    (for ([line (in-list (notes-lines evidence))]) (printf "  ~a\n" line)))
  (when focus
    (printf "\nAt ~a (local evidence only)\n" (safe (apply format "~a:~a:~a" focus)))
    (define matches (matching-entries original focus))
    (when (null? matches)
      (printf "No separate expression judgment here. See the expansion and diagnostics below.\n"))
    (for ([entry (in-list matches)])
      (define at (caddr entry))
      (printf "~a at ~a~a\n" (cadr entry) (where at) (copy-number at))
      (for ([summary (in-list summaries)] [system (in-list systems)])
        (printf "  ~a ~a\n" (~a (type-system-name system) #:min-width 14)
                (local-result system (check-summary-analysis summary) (car entry)))
        (when (equal? system occurrence-system)
          (for ([line (in-list (hash-ref (notes-local evidence) (car entry) '()))])
            (printf "    ~a\n" line))))))
  (define diagnostics
    (for/list ([system (in-list systems)] [summary (in-list summaries)])
      (define occurrence? (equal? system occurrence-system))
      (cons (type-system-name system)
            (for/list ([issue (in-list (check-summary-problems summary))])
              (define at (problem-location issue))
              (format "  ~a~a  ~a\n    ~a\n" (where at) (if occurrence? (copy-number at) "")
                      (problem-code issue)
                      (or (and occurrence? ((notes-explain evidence) issue))
                          (reason system issue)))))))
  (for ([group (in-list (group-by cdr diagnostics))]
        #:when (pair? (cdar group)))
    (printf "\n~a\n" (string-join (map car group) " and "))
    (for-each display (cdar group))))
