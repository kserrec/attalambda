#lang racket/base

;; Pure string construction over a validated whole-file summary. Source text is
;; never evaluated or rendered by an object-language operation.
(require racket/list racket/string "../../lang/static-data.rkt" "../../lang/macro-data.rkt"
         "analysis.rkt"
         "coverage.rkt" "inference.rkt" "proof.rkt" "type-display.rkt" "systems.rkt"
         "system-f-types.rkt" "system-f-omega.rkt" "two-inputs.rkt" "evidence.rkt")
(provide render-report occurrence-notes)
(define (safe text)
  (apply string-append
         (for/list ([character (in-string text)])
           (if (memq (char-general-category character) '(cc cf zl zp))
               (string-append "\\u{" (number->string (char->integer character) 16) "}")
               (string character)))))
(define (name-text name) (safe (format "~s" name)))
(define (location-text location)
  (format "~a:~a:~a" (safe (or (source-location-source location) "source"))
          (or (source-location-line location) "?") (or (source-location-column location) "?")))

(define (expansion-label uses at)
  (define (chain id)
    (define parent (macro-use-parent (vector-ref uses id)))
    (string-append (if parent (string-append (chain parent) " -> ") "")
                   (format "#~a" (add1 id))))
  (format "expansion ~a, occurrence ~a" (chain (expansion-site-use at))
          (add1 (expansion-site-serial at))))

(define (occurrence-notes result)
  (define trace (analysis-macros result))
  (define uses (and trace (list->vector (macro-view-uses trace))))
  (define (where at)
    (if (and uses (expansion-site? at))
        (format "~a [~a]" (location-text at) (expansion-label uses at))
        (location-text at)))
  (build-notes result where name-text))
;; Follow forwarded copies backwards. A live use wins over an inert use
;; of the same copy. An intermediate output may disappear altogether.
(define (macro-report trace view)
  (define declarations (macro-view-declarations trace))
  (define uses (macro-view-uses trace))
  (define rules
    (for/hash ([decl (in-list declarations)])
      (values (macro-declaration-location decl) (macro-declaration-rules decl))))
  (define roles (make-hasheqv))
  (define (live! at)
    (when (expansion-site? at) (hash-set! roles (expansion-site-serial at) 'live)))
  (for ([serial (in-list (macro-view-retained trace))]) (hash-set! roles serial 'other))
  (for ([entry (in-list (source-view-registry view))]) (live! (caddr entry)))
  ;; A nested call consumes its keyword, structural lists and literals
  ;; to select a rule. Only the matched captures can be discarded.
  (define sites (list->vector (macro-view-emitted trace)))
  (for ([use (in-list uses)] #:when (macro-use-parent use))
    (define captures
      (for/hasheqv ([piece (in-list (macro-use-captures use))])
        (values (expansion-site-serial (macro-capture-location piece)) #t)))
    (define (selected! at)
      (for ([id (in-list (or (expansion-site-children at) '()))]
            #:unless (hash-has-key? captures id))
        (hash-set! roles id 'other)
        (selected! (vector-ref sites id))))
    (live! (macro-use-call use))
    (selected! (macro-use-call use)))
  (for ([site (in-list (reverse (macro-view-emitted trace)))])
    (define previous (expansion-site-previous site))
    (define role (hash-ref roles (expansion-site-serial site) #f))
    (when (and role (exact-nonnegative-integer? previous)
               (not (eq? (hash-ref roles previous #f) 'live)))
      (hash-set! roles previous role)))
  (define (capture-text piece)
    (define at (macro-capture-location piece))
    (define copies (macro-capture-copies piece))
    (define (number kind)
      (count (lambda (id) (eq? kind (hash-ref roles id 'discarded))) copies))
    (format "    ~a at ~a (span ~a), copies ~a~a\n"
            (name-text (macro-capture-name piece)) (location-text at)
            (source-location-span at) (length copies)
            (if (null? copies) " (discarded)"
                (format " (live terms ~a, other roles ~a, later discarded ~a)"
                        (number 'live) (number 'other) (number 'discarded)))))
  (define (use-text use)
    (define name (macro-use-name use))
    (define parent (macro-use-parent use))
    (string-append
     (format "  #~a ~a~a at ~a, definition ~a, rule ~a at ~a\n"
             (add1 (macro-use-id use)) (name-text name)
             (if parent (format " (parent #~a)" (add1 parent)) "")
             (location-text (macro-use-call use)) (location-text (macro-use-definition use))
             (add1 (index-of (hash-ref rules (macro-use-definition use)) (macro-use-rule use)))
             (location-text (macro-use-rule use)))
     (apply string-append (map capture-text (macro-use-captures use)))))
  (string-append
   (format "Macro declarations: ~a\nExpansions: ~a\n" (length declarations) (length uses))
   (if (null? uses) "No expansion was checked.\n" (apply string-append (map use-text uses)))))

(define (render-report summary source-name [system hm-system] [modules '()])
  (define result (check-summary-analysis summary))
  (unless (and (eq? (occurrence-analysis? result) (equal? system occurrence-system))
               (eq? (system-f-analysis? result) (equal? system system-f))
               (eq? (omega-analysis? result) (equal? system system-f-omega)))
    (error 'static-report "inconsistent checking system"))
  (define evidence (and (occurrence-analysis? result) (occurrence-notes result)))
  (define display-types
    (cond [(omega-analysis? result) omega-types->strings]
          [(system-f-analysis? result) f-types->strings]
          [else types->strings]))
  (define (signature-text signature)
    (if (or (system-f-analysis? result) (omega-analysis? result))
        (car (display-types (list signature))) (scheme->string signature)))
  (define view (analysis-view result))
  (define trace (analysis-macros result))
  (define uses (and trace (list->vector (macro-view-uses trace))))
  (define (expansion-text at)
    (if (and trace (expansion-site? at))
        (format "  ~a\n" (expansion-label uses at)) ""))
  (define definitions (analysis-definitions result))
  (define by-id
    (for/hasheqv ([item (in-list definitions)])
      (values (source-binding-id (definition-result-binding item)) item)))
  (define (binding-name id)
    (define binding (definition-result-binding (hash-ref by-id id)))
    (define name (name-text (source-binding-name binding)))
    (if (null? modules) name
        (format "~a:~a" (safe (source-location-source (source-binding-location binding))) name)))
  (define (path-text path) (string-join (map binding-name path) " -> "))
  (define (definition-text item)
    (define name (binding-name (source-binding-id (definition-result-binding item))))
    (define signature (definition-result-signature item))
    (if (case-signature? signature)
        (format "  ~a ~a\n" name (case-description signature))
        (format "  ~a : ~a\n" name (signature-text signature))))
  (define (problem-text issue)
    (define prefix (safe (problem-detail issue)))
    (case (problem-code issue)
      [(TYPE_CONFLICT)
       (define expected (problem-expected issue))
       (define actual (problem-actual issue))
       (define types (display-types (filter values (list expected actual))))
       (cond [(and expected actual)
              (format "~a expects ~a; this expression has type ~a." prefix (car types) (cadr types))]
             [actual (format "~a This expression has type ~a." prefix (car types))]
             [expected (format "~a Expected ~a." prefix (car types))]
             [else prefix])]
      [(RECURSIVE_TYPE_REQUIRED)
       "The constraints require a type to contain itself. V1 does not support recursive types; ordinary AttaLambda is unchanged."]
      [(UNSUPPORTED_DATA_DOMAIN)
       (string-append prefix ": this use is outside the supported canonical non-Error data domain.")]
      [else prefix]))
  (define lambdas (filter (lambda (entry) (eq? (cadr entry) 'lambda)) (source-view-registry view)))
  (define (enclosing-lambda location)
    (define position (source-location-position location))
    (define candidates
      (filter (lambda (entry)
                (define origin (caddr entry))
                (define start (source-location-position origin))
                (define span (source-location-span origin))
                (and position start span (<= start position) (< position (+ start span))
                     (equal? (source-location-source origin) (source-location-source location)))) lambdas))
    (and (pair? candidates)
         (caddr (argmin (lambda (entry) (source-location-span (caddr entry))) candidates))))
  (define (diagnostic issue)
    (define location (problem-location issue))
    (define nested (enclosing-lambda location))
    (string-append
     (format "~a [~a]~a\n" (location-text location) (problem-code issue)
             (if (problem-owner issue) (string-append " in " (binding-name (problem-owner issue))) ""))
     (expansion-text location)
     (if nested
         (format "  anonymous lambda at ~a (source span ~a characters)\n"
                 (location-text nested) (source-location-span nested)) "")
     "  " (or (and evidence ((notes-explain evidence) issue)) (problem-text issue)) "\n"))
  (define (count-line label checked total)
    (format "~a: ~a/~a fully checked (~a)\n" label checked total (coverage-percentage checked total)))
  (define problems (check-summary-problems summary))
  (define incomplete
    (filter (lambda (item) (not (eq? (proof-status (definition-result-proof item)) 'established))) definitions))
  (define inferred (filter definition-result-signature definitions))
  (define (primary path)
    (car (proof-problems (definition-result-proof (hash-ref by-id (last path))))))
  (define (explanation path)
    (define issue (primary path))
    (format "~a: [~a] at ~a" (path-text path) (problem-code issue) (location-text (problem-location issue))))
  (define top-level-dependencies
    (for/list ([node (in-list (source-view-expressions view))]
               [item (in-list (analysis-expressions result))]
               #:when (pair? (proof-dependencies (judgment-proof item))))
      (define id (car (sort (proof-dependencies (judgment-proof item)) <)))
      (format "  ~a depends on ~a\n" (location-text (source-node-location node))
              (explanation (hash-ref (check-summary-paths summary) id)))))
  (string-append
   "Static type check: " (case (check-summary-verdict summary) [(full) "FULL PASS"] [(fail) "FAIL"] [(partial) "PARTIAL"]
                          [else (error 'static-report "invalid verdict")]) "\n"
   "Scope: " (safe source-name)
   (if trace "; surviving expanded program\n" "; all source definitions and expressions\n")
   (if (null? modules) ""
       (string-append
        "Modules:\n"
        (apply string-append
               (for/list ([item (in-list modules)])
                 (define imports (caddr item))
                 (format "  ~a (~a)~a\n" (name-text (cadr item)) (safe (car item))
                         (if (null? imports) ""
                             (string-append " -> " (string-join (map name-text imports) ", "))))))))
   "System: " (type-system-name system) "\n"
   (if (erased-view? view) "Input: erased\n" "")
   (count-line "Definitions" (check-summary-definitions-checked summary) (check-summary-definitions-total summary))
   (count-line "Expressions" (check-summary-expressions-checked summary) (check-summary-expressions-total summary))
   (if trace (macro-report trace view) "")
   (format "Unproved regions: ~a\nType conflicts: ~a\n"
           (count (lambda (item) (not (eq? (problem-code item) 'TYPE_CONFLICT))) problems)
           (count (lambda (item) (eq? (problem-code item) 'TYPE_CONFLICT)) problems))
   (if (and (zero? (check-summary-definitions-total summary)) (zero? (check-summary-expressions-total summary)))
       (if trace "No term definitions or expressions. The pass is vacuous.\n"
           "This source contains no definitions or expressions; the pass is vacuous.\n") "")
   (if (null? inferred) ""
       (string-append "\nInferred definitions:\n"
                      (apply string-append (map definition-text inferred))))
   (if (and evidence (pair? (notes-lines evidence)))
       (string-append "\nEvidence:\n  " (string-join (notes-lines evidence) "\n  ") "\n") "")
   (if (null? problems) "" (string-append "\nDiagnostics:\n"
                                          (apply string-append (map diagnostic problems))))
   (if (null? incomplete) ""
       (string-append "\nIncomplete definitions (one reason path each):\n"
                      (apply string-append
                             (map (lambda (item)
                                    (string-append "  "
                                                   (explanation (hash-ref (check-summary-paths summary)
                                                                          (source-binding-id (definition-result-binding item))))
                                                   "\n")) incomplete))))
   (if (null? top-level-dependencies) ""
       (string-append "\nDependent top-level expressions:\n" (apply string-append top-level-dependencies)))))
