#lang racket/base

;; This index belongs to one validated, erased view. Node identity distinguishes
;; copies at the same location. Only stable addresses leave the traversal.
(require "../../lang/static-data.rkt" "proof.rkt")
(provide (struct-out generated-site) (struct-out branch-fact) (struct-out guarded-proof)
         (struct-out case-function) case-function-at site
         index-branches tested-binding enable-guard! enter-arm
         record-reference! confirmed-facts branches-refine? assumed-binding access-proof)

(struct generated-site (root path) #:transparent)
(struct branch-fact (conditional test predicate binding positive? kind assumption) #:transparent)
;; This proof belongs to one operator occurrence. It carries no arrow
;; type that could be generalized or applied to a different argument.
(struct guarded-proof proof (name operator application operand fact) #:transparent)
(struct guard (conditional test predicate binding yes no assumption) #:transparent)
(struct case-function (binding conditional test yes no) #:transparent)
(struct branches (sites guards arms uses assumptions functions refine?))

(define (site index node)
  (or (source-node-id node)
      (let ([address (hash-ref (branches-sites index) node)])
        (generated-site (car address) (reverse (cdr address))))))

(define (application? node) (eq? (source-node-kind node) 'application))
(define (left node) (car (source-node-children node)))
(define (right node) (cadr (source-node-children node)))
(define (builtin node)
  (and (eq? (source-node-kind node) 'builtin) (source-node-data node)))

;; Match (((if (predicate variable)) yes) no) regardless of where the
;; author wrote the parentheses. Partial or aliased operators do not match.
(define (conditional-test node)
  (define second (and (application? node) (left node)))
  (define first (and second (application? second) (left second)))
  (and first (application? first) (eq? 'if (builtin (left first))) (right first)))

(define (index-conditional! index node assumptions)
  (define test (conditional-test node))
  (when (and test (application? test)
             (memq (builtin (left test)) '(is-nil is-ok is-err is-list))
             (eq? 'reference (source-node-kind (right test))))
    (define binding (source-node-data (right test)))
    (hash-set! (branches-guards index) test
               (guard (site index node) (site index test) (builtin (left test))
                      binding (right (left node)) (right node)
                      (hash-ref assumptions binding #f)))))

;; Only the immediate initializer of a nonrecursive binding qualifies.
;; A cond group owns the written occurrence of its generated conditional.
(define (index-function! index id node)
  (when (eq? 'lambda (source-node-kind node))
    (define body (left node))
    (define conditional
      (if (and (eq? 'group (source-node-kind body)) (eq? 'cond (source-node-data body)))
          (left body) body))
    (define test (conditional-test conditional))
    (define g (and test (hash-ref (branches-guards index) test #f)))
    (when (and g (eq? 'is-list (guard-predicate g)) (= (guard-binding g) (source-node-data node)))
      (hash-set! (branches-functions index) node
                 (case-function id conditional test (guard-yes g) (guard-no g))))))

(define (case-function-at index node)
  (hash-ref (branches-functions index) node #f))

(define (index-branches view [refine? #f])
  ;; The only provisional declaration in scope is the local recursive
  ;; self. A let initializer can carry that assumption into a later guard.
  ;; Binding IDs are unique across this view, including shadowed names.
  (define assumptions (make-hasheqv))
  (define index (branches (make-hasheq) (make-hasheq) (make-hasheq) (make-hash)
                          assumptions (make-hasheq) refine?))
  (define (visit node root path)
    (define id (source-node-id node))
    (define data (source-node-data node))
    ;; Share path tails along a generated spine. Only materialize a
    ;; forward path for a guard or use that needs an address.
    (unless id (hash-set! (branches-sites index) node (cons root path)))
    (define (child item i)
      (visit item (or id root) (cons i (if id '() path))))
    (define dependency
      (case (source-node-kind node)
        [(reference) (hash-ref assumptions data #f)]
        [(let)
         (define init (child (left node) 0))
         (index-function! index data (left node))
         (when init (hash-set! assumptions data init))
         (define body (child (right node) 1))
         (or init body)]
        [else
         (for/fold ([dep #f]) ([item (in-list (source-node-children node))]
                               [i (in-naturals)])
           (or (child item i) dep))]))
    (index-conditional! index node assumptions)
    dependency)
  (for ([entry (in-list (source-view-bindings view))])
    (define id (source-binding-id entry))
    (when (source-binding-recursive? entry) (hash-set! assumptions id id))
    (visit (source-binding-value entry) (list 'definition id) '())
    (unless (source-binding-recursive? entry)
      (index-function! index id (source-binding-value entry)))
    (hash-remove! assumptions id))
  (for ([node (in-list (source-view-expressions view))])
    (visit node (source-node-id node) '()))
  index)

(define (assumed-binding index id)
  (hash-ref (branches-assumptions index) id #f))

(define (tested-binding index node)
  (define test (hash-ref (branches-guards index) node #f))
  (and test (guard-binding test)))

;; The solver enables both arms only after proving the test. It checks the
;; two operands in order, so a gap in the first arm cannot taint the test.
(define (enable-guard! index node)
  (define g (hash-ref (branches-guards index) node))
  (define-values (positive negative)
    (case (guard-predicate g)
      [(is-nil) (values 'empty 'nonempty)]
      [(is-ok) (values 'ok 'err)]
      [(is-err) (values 'err 'ok)]
      [(is-list) (values 'list 'not-list)]))
  (define (arm branch positive? kind)
    (hash-set! (branches-arms index) branch
               (branch-fact (guard-conditional g) (guard-test g)
                            (guard-predicate g) (guard-binding g)
                            positive? kind (guard-assumption g))))
  (arm (guard-yes g) #t positive)
  (arm (guard-no g) #f negative))

;; At most one outer-tag fact and one variant fact per binding. Repeating
;; a test keeps its nearest justification. A contradictory path has no
;; refinement evidence, even for other bindings or later nested tests.
(define (tag? kind) (memq kind '(list not-list)))
(define (compatible? a b)
  (or (eq? a b)
      (if (tag? a)
          (case a
            [(list) (memq b '(empty nonempty))]
            [(not-list) (memq b '(ok err))])
          (and (tag? b) (compatible? b a)))))

(define (enter-arm index node facts)
  (define fact (hash-ref (branches-arms index) node #f))
  (cond
    [(not fact) facts]
    [else
     (define binding (branch-fact-binding fact))
     (define kind (branch-fact-kind fact))
     (define previous (hash-ref facts binding '()))
     (and (andmap (lambda (old) (compatible? kind (branch-fact-kind old))) previous)
          (hash-set facts binding
                    (cons fact (filter (lambda (old) (not (eq? kind (branch-fact-kind old))))
                                       previous))))]))

(define (record-reference! index node facts)
  (define local (hash-ref facts (source-node-data node) #f))
  (when local (hash-set! (branches-uses index) (site index node) local)))

;; Direct calls, operators and variables survive erasure with their own
;; IDs. A generated enclosing conditional can instead have a path.
(define (access-proof node facts)
  (define name (and facts (application? node) (builtin (left node))))
  (define predicates
    (case name
      [(head tail) '(is-nil)]
      [(unwrap-ok) '(is-ok is-err)]
      [else #f]))
  (and predicates
       (eq? 'reference (source-node-kind (right node)))
       (source-node-id node) (source-node-id (left node)) (source-node-id (right node))
       (for/first ([fact (in-list (hash-ref facts (source-node-data (right node)) '()))]
                   #:when (memq (branch-fact-predicate fact) predicates))
         (guarded-proof '() '() name (source-node-id (left node))
                        (source-node-id node) (source-node-id (right node)) fact))))

;; A guard may be in a sibling subtree of its use. Check its assumption
;; after solving the recursive equation, independently of syntax ancestry.
(define (confirmed-facts index failed)
  (for/hash ([(address facts) (in-hash (branches-uses index))]
             #:unless (hash-has-key? failed (branch-fact-assumption (car facts))))
    (values address facts)))
