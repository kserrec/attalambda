# Hygienic macros

[Phase M1](../../PLAN.md#phase-m1--specify-a-small-macro-language)
specifies this extension in the [three amendments](../specifications/README.md#hygienic-macros-amendments-2026-12-24).
[M4](../../PLAN.md#phase-m4--check-and-run-user-defined-macros) uses
the [same expander](../../ARCHITECTURE.md#private-macro-expansion)
for file execution and all three checkers on `milestone-lisp-macros`.
[Interactive use](../../PLAN.md#phase-m5--use-macros-interactively-and-prepare-the-candidate)
is planned for M5. The released command remains 0.11.0.

## Read a rule

A macro lets you define how to write an expression. The expander matches
the shape of a call and builds the expression that will take its place.

```lisp
#lang attalambda
(define-syntax if-zero
  (syntax-rules ()
    ((_ test yes no)
     (let ((tmp test))
       (if (zero? tmp) yes no)))))
(def zero? (: n Rat) = (eq n 0))
(print (let ((tmp 7)) (if-zero 0 tmp 9)))
```

The first `_` stands for the macro name. The three words after it
stand for pieces of the call. Substitute `0`, `tmp` and `9` into the second
part of the rule. Here is the result with the private name made visible.

```lisp
#lang attalambda
(def zero? (: n Rat) = (eq n 0))
(print (let ((tmp 7)) (let ((fresh 0)) (if (zero? fresh) tmp 9))))
```

The result is `7`. The caller's `tmp` keeps its binding. The generated
`zero?` still uses the helper in the macro's file, even if the caller
binds a different `zero?`. This preservation of bindings is **hygiene**.
The [two capture tests](lisp.md#2-give-a-call-a-meaning) distinguish
`7` from `0` and `9` even though all three programs pass all three checks.

## Declarations and visibility

1. Use the existing reader and restrictions. In each file or complete
   shell entry, recognize ordinary `def` and `rec` declarations first,
   with their existing source-order rule for shadowing those heads.
   Collect their names before classifying the remaining top-level forms.
   A visible value called `define-syntax`, even a later definition in
   the file, makes that head an ordinary call. A previous shell binding
   has the same effect. Preserve the ordinary arity and arguments.
2. Recognize exactly
   `(define-syntax name (syntax-rules (literal ...) rule ...))`
   at top level. Require an identifier, a proper list of distinct
   literal identifiers and one or more two-element rules. In this
   description `...` means repetition. In a rule it is an actual
   marker. `syntax-rules` is contextual in the declaration. Elsewhere
   a value named `syntax-rules` works as before. No transformer
   expressions, local declarations, alternate markers or procedural
   macro facilities.
3. A macro can introduce a new expression head. Exclude `def`, `rec`,
   `define-syntax`, `syntax-rules`, `_`, `...` and the reader
   and module hooks `#%app`, `#%datum`, `#%top`, `#%module-begin` as
   **macro names**. This restriction introduces no reserved value or
   type names. Keep one namespace for terms and macro keywords. Reject
   a duplicate declaration in this unit, including a value and macro
   of the same name, at the second name. Reusing a name in a later
   shell entry is a separate case.
4. All declarations in the unit are visible throughout it, including
   forward calls, other rules and helpers defined later. Recognize a
   use only in expression position with its bound macro identifier
   as the direct head. A local value overrides the macro in its scope.
   A bare macro name in a live expression is invalid. A macro is never
   a value to pass, partially apply, return or invoke by symbol lookup.
   A rule can expand to an ordinary function, including a partial
   application. Resolve the resulting expression in its actual context.

For example, move the `if-zero` declaration below its use. The result
must stay `7`. In the same file, `(let ((if-zero add)) (if-zero 2 3))`
must call `add` and give `5`. Both pass all three checks. The latter
call creates no macro expansion record. A value called `import`
continues to work. Source modules remain a
[separate milestone](lisp.md#module-decisions).

## Patterns and templates

Read each rule as `(pattern template)`. Validate **every** rule's
structure when processing its declaration, even if an earlier rule
would always win. A pattern is a nonempty proper list starting with
`_` or the declared macro name. This head occurs once, never repeats
and binds nothing. Match the remaining pieces against the unexpanded
arguments. A call with no arguments can match `(_)`.

| Part of a pattern | What matches |
| --- | --- |
| `_` | One piece, discarded. Each occurrence is independent. |
| An identifier in the literal list | One identifier with the same binding. Two unbound names match only if spelled identically. A bound and an unbound name differ. |
| Any other identifier except `...` | One piece saved under this pattern variable. A variable can be declared only once per pattern, even inside another list. |
| An exact Rat, String or ASCII Char | The same literal kind and value after reading. Compare syntax, without evaluating the argument. |
| A proper list, including `()` | A list matching its pieces in order. Without repetition the lengths must agree exactly. |
| A final piece followed by `...` | Zero or more occurrences of that piece, consuming the whole remaining suffix. |

The literal list cannot contain `_` or `...`. Compare literal bindings
in the definition and invocation term environments, including syntax
bindings. Even if a piece resembles a binder or a type, matching does
not enter its scope or parse it as a term. A pattern variable can
capture an entire list, an empty list, a name or a literal. Accept
only this finite syntax in rules and arguments, recursively. Reject
improper tails, vectors and unsupported atoms. Reader failures apply
even to pieces a macro would discard.

Try rules in order, matching left to right. The first complete match
wins. An unmatched call is invalid. Never retry a later rule after
template substitution or validation fails. A single trailing repetition
per list avoids choosing a split or backtracking. Different nested lists
may each have their own repetition.

```lisp
#lang attalambda
(define-syntax pick
  (syntax-rules (otherwise)
    ((_ otherwise x _) x)
    ((_ _ _ y) y)))
(print (pick otherwise 7 9))
(print (let ((otherwise 0)) (pick otherwise 7 9)))
```

The unbound literal matches in the first call. The local value in the
second call is a different binding. The result is `79`, with a full
pass in each system. Repeat with an outer definition of `otherwise`.
The first literal and first argument then resolve to that same definition.

### Substitution and repetition

A template is a single syntax tree. Replace pattern variables wherever
they occur, including in binding positions, annotations and quoted
pieces. Copy all other syntax with the definition's lexical context.
`_` in a template is an ordinary identifier, never a reference to a
wildcard. Quotation prevents subsequent **term expansion** of its data.
It does not prevent rule substitution. For instance, the rule
`((_ x) (quote x))` applied to `unknown` produces the symbol named
`unknown`. The variable has no binding obligation there.

- A variable has one repetition dimension for each enclosing repeated
  pattern piece. Retain the lengths at every level, including zero.
  A variable must occur under at least that many template repetitions.
  Extra levels reuse the already selected piece.
- Each template list may repeat one final piece. At a given repetition,
  the variables inside it that still have an unselected dimension
  determine its length. Require at least one such variable. At the
  selected outer indices all these next lengths must agree, including
  empty lengths. Visit indices in order. Recurse independently for each
  row, so different rows can have different lengths.
- Check placement, dimension use and presence of a length source at
  declaration time. Check actual lengths when substituting. An isolated
  or consecutive `...`, or a marker before the final position, is
  invalid. No escape for a literal ellipsis in a rule in this version.
  A caller can supply that name as a captured piece. Never reinterpret
  captured syntax as a new repetition marker.

```lisp
#lang attalambda
(define-syntax columns
  (syntax-rules ()
    ((_ (x ...) (y ...)) (list (list x y) ...))))
(print (columns (1 2) (3 4)))
```

This builds `(list (list 1 3) (list 2 4))`. Its output is
`[[1, 3], [2, 4]]` and all three checks pass.

| Case | Required outcome |
| --- | --- |
| `(columns () ())` | Expands to `(list)`. Prints `[]` inside `print`. Simple and HM pass. System F is partial because bare `NIL` needs an element type. |
| `(columns () (1))` | Invalid at the call. The lengths differ. |
| `((_ a (b ...)) (list (list a b) ...))` with arguments `0` and `(1 2)` | Repeat the same `0` in both rows. All systems pass. |
| `((_ ((x ...) ...)) (list (list x ...) ...))` with `((1) (2 3))` | Produces `[[1], [2, 3]]` when printed. All systems pass. |
| `((_ x (x)) x)` | Invalid duplicate variable. |
| `((_ x ... y ...) x)` | Invalid ambiguous pattern. |
| `((_ x ...) x)` or `((_ x) (list x ...))` | Invalid dimension or missing length source. |
| `((_ (x)) x)` called with `1` | No match unless another rule accepts it. |

## Scope through expansion

Give each expansion its own introduction scope. Captured syntax
retains its original scopes. Resolve references by lexical identity.
Do not generate a supposedly unused spelling, compare a binding by
printed name or erase scopes by converting to and from text.

- An introduced binder scopes over matching introduced references,
  following the language's existing rules for `lambda`, sequential
  `let` and annotations. It cannot capture a caller reference. Distinct
  binder occurrences have distinct identities, including in repeated
  output and nested invocations. A free template name resolves at the
  definition. If unbound there, it stays unbound. Only a surviving live
  reference needs a binding.
- A binder supplied by the caller **can** bind matching caller syntax
  in its body. For example,
  `(define-syntax bind-one (syntax-rules () ((_ (x v) body) (let ((x v)) body))))`
  makes `(let ((x 20)) (bind-one (x (add x 1)) (add x 2)))` give
  `23`. Its [initializer sees the old binding](lisp.md#binding-a-callers-name).
  The binder must be an identifier after substitution. A supplied name
  cannot capture a helper in the template.
- Pattern variables must be unique in one rule. Generated term binders
  obey the existing term rules. In particular, two successive `let`
  bindings named `x` or two curried parameters named `x` shadow in
  order. The last one supplies the value of `x` in the final body.
- A type binder has its own identity in the separate type environment.
  Apply the same hygiene to `type-lambda` and `forall`, including inside
  annotations and type applications. Preserve scoped references through
  the typed view and diagnostics. A caller's free variable remains free.
  Keep `Symbol` as a possible variable and `(Symbol)` as a constructor.
  Erasure removes the types only after this distinction is settled.

```lisp
#lang attalambda
(define-syntax wrap
  (syntax-rules () ((_ body) (type-lambda (a) body))))
(def choose =
  (type-lambda (a)
    (wrap (lambda ((: x a)) x))))
(print ((type-apply (type-apply choose Rat) Bool) 7))
```

The [hand expansion](lisp.md#protecting-type-variables) calls the
inner type variable `b`. All three checks pass. Accidentally capturing
the outer `a` still prints `7`, but System F then rejects the number.

Test `forall` separately. The template below introduces a type binder
in the type of `k` and takes the type of `x` from the caller.

```lisp
#lang attalambda
(define-syntax apply-rigid
  (syntax-rules ()
    ((_ t) (lambda ((: k (forall (a) (-> t t))) (: x t))
             ((type-apply k Bool) x)))))
(def choose = (type-lambda (a) (apply-rigid a)))
(print ((type-apply choose Rat) (type-lambda (t) (lambda ((: n Rat)) n)) 7))
```

In the expansion, the annotation on `k` means `(forall (b) (-> a a))`
under the outer `a`. The captured `t` in the rule is a type fragment.
It remains in its caller's scope at both occurrences inside `forall`.
This prints `7` and passes all three checks. Change only the hand
expansion's `(forall (b) (-> a a))` to `(forall (a) (-> a a))`.
The term still prints `7`. Only System F fails, since `(type-apply k Bool)`
now needs a Boolean. A macro cannot itself be called as a type constructor.

## Expansion order

1. Read one restricted snapshot. Preserve existing file, encoding,
   reader, shell and command failures. A later reader error precedes
   any matching. Collect declarations as above. Reject invalid headers
   and duplicates before expanding uses. Validate the rule structures
   in source order. Never evaluate a rule, type-check its template in
   isolation or execute a helper during expansion.
2. Visit ordinary definitions' bodies and top-level expressions in source
   order. At a macro call match the raw syntax **before** visiting its
   arguments. Substitute into the winning template and resume expansion
   at its root. Otherwise visit live children left to right under the
   scopes of the resolved form. This includes unused initializers,
   function bodies and both branches of a conditional. Finish each
   expansion before the next sibling. A captured piece may disappear,
   be duplicated, become a binder, supply a type or remain data.
3. Require one expression at every use. Recognize special forms by
   binding. Respect parameter and self scope in `rec`, sequential `let`
   initializers and the final contextual `else` in `cond`. Never search
   a binder, a type position, a clause header or an inert datum for a
   macro call. In a template visit only [active insertions](lisp-data.md#reading-and-expansion).
   A macro can emit a whole `cond`, but expanding a condition cannot
   turn it into the clause marker. A generated `def`, `rec` or
   `define-syntax` declaration is invalid in expression position, even
   behind type erasure. Data that looks like one is harmless.
4. Check the resulting term dependency graph, including generated
   references. Retain the existing self-recursion rule for `rec`.
   Only then lower for execution or construct the requested source
   view from the same binding-resolved expansion. Use the typed tree
   for System F and its erasure for simple and HM. Erasure never triggers
   another expansion. Equivalent hand expansions have the same demand,
   diagnostics about types, signatures, gaps, conflicts and verdict.
   Preserve call grouping, particularly for library type arguments.

A malformed **rule** is always invalid. A well-formed template such
as `(add TRUE 1)` with no call has no term judgment. A template
`(lambda () 1)` has valid rule structure but produces invalid syntax if
used. Similarly a discarded piece `(lambda () 1)` never becomes an
expression. A retained piece in a dead branch must still expand and
validate. `#reader` fails before matching, even in a discarded argument.
A declaration that contains a syntax tree of an unsupported kind is
invalid even unused. A free type variable or incompatible annotation
in an otherwise well-shaped live expression remains a checking issue
under the existing rules. It never makes an expansion invalid.

For dependencies, use the following independent tests. A rule in the
first column belongs to a macro named `m`. Put each expression inside
`print` unless it is a definition.

| Rule | Use | Expansion and observations |
| --- | --- | --- |
| `((_ x) (add x 1))` | `'(m 4)` | Inert List with a Symbol and 4. Prints `[SYMBOL("m"), 4]`. All fail the homogeneous List check. |
| Same | `(quasiquote ((unquote (m 4)) (unquote-splicing (list 6 7))))` | Prints `[5, 6, 7]`. All pass. |
| Same | `(def x = (m x))` | Reject the cycle through `(add x 1)` in every mode before any output. |
| `((_ x) (quote x))` | `(def x = (m x))` | No edge. Printing `x` gives `SYMBOL("x")`. All pass. |
| `((_ x) (def y = x))` | `(m 1)` | Reject the attempted declaration even as a top-level use. |
| `((_ x) (type-apply (type-lambda (a) x) Rat))` | `(m 7)` | Prints `7`. All pass. The inference reports show erasure. |
| `((_ n) (cond ((eq n 0) 7) (else 9)))` | `(m 0)` | Prints `7`. All pass. |
| `((_ f x) (f (sub x 1)))` | `(rec (: down (-> Rat Rat)) (: n Rat) = (if (is-zero n) n (m down n)))` | The caller supplies the self reference. Printing `(down 2)` gives `0`. All pass. |

Test nested expansion with `((_ x) (m (m x)))` in a second macro
defined **before** the incrementing `m`. Calling it on 5 produces
`(add (add 5 1) 1)` and gives 7. A local value named `m` at the
outer call cannot change the result. Also put two separate calls
to `bind-one` in one List with the same supplied name. Each binds
only its own body.

### Limits and failures

Use the following inclusive limits per file, shell entry or loaded
file. They bound mechanical expansion. They do not bound evaluation
of the resulting program. A unit without macro declarations or uses
incurs no charges. Previously committed shell rules cost nothing to
retain, but using them costs the same as in a file.

A syntax tree's **size** is one per atom and one per proper list,
including the empty list, plus the sizes of its elements. Use the
reader result. Count repeated occurrences separately even if the
implementation shares storage.

| Limit | Exact charge |
| --- | --- |
| 64 active calls | Enter before matching. Leave after expanding the entire replacement, including surviving arguments. Siblings release their depth. |
| 1,048,576 work units | Charge the size of each macro declaration once on validation. For each attempted rule charge the size of the whole call and its pattern, even for early mismatch. Charge the selected template's size once before substitution. |
| 65,536 emitted nodes | Charge the size of every replacement as built, including copied subtrees, quoted data, intermediate calls and later discarded output. Exclude the macro declaration itself, unchanged surrounding source and ordinary language lowering. |

Check depth, match work, template work and output in that order at
each invocation. The first charge exceeding a bound fails. Never
refund work or output. Check before allocating a copy. Use bounded
counts or stop counting as soon as the remainder is exceeded. Avoid
constructing a proposed large expansion to measure it. Preserve
interruptibility during matching, copying and validation.

- For `((_ x) x)`, 64 nested identity calls on `7` succeed. The 65th
  active call fails. A rule emitting itself, two rules calling each
  other forever and a rule growing by one atom every time all stop.
  Do not reject a name merely because it occurs again. A recursive
  rule that drops one argument each time can finish.
- For `((_ x ...) (list x ...))`, 65,534 atomic arguments emit 65,536
  nodes. One more exceeds the limit. Test this boundary on the
  transformer alone.
- For a small file that exhausts output before depth, define `tree`
  with the rules `((_) 7)` and
  `((_ x xs ...) (list (tree xs ...) (tree xs ...)))`.
  With 12 atomic arguments expansion emits 36,832 nodes in total.
  With 13 it would need 73,694. Stop before emitting node 65,537.
- For failed matches, take 512 identical rules `((_ 0) 7)`, no
  literals and a 2,048-node call with first argument 1. The declaration
  costs 2,566 units. Each attempted match costs 2,051. The first 510
  attempts exactly exhaust the budget. Report the work limit on
  attempt 511, before reaching a no-match result.

Follow the [launcher statuses](../API.md#optional-static-checking).
For validly read input process declaration errors first, then expansion
and contextual shape errors in traversal order, then dependency errors,
then optional judgments. A malformed form, no match, length mismatch,
unbound live reference, cycle or exhausted expansion limit is invalid
source (65 in file mode). Give the relevant reason, call and rule
location where one exists. For limits include the bound and its name.
Never emit a partial success report or start evaluating the unit.
Interrupts keep their existing status and shell recovery. Internal
metadata failures are 70. Within a valid check a conflict (1) still
takes precedence over a gap (2), then full pass (0).

## What gets checked

Keep two kinds of identity separate. Each occurrence in the expansion
has its own judgment. Each surviving **written expression** owns one
place in source coverage, however many times it was copied. Never
reuse one copy's inferred type for a second copy.

1. Keep the existing definition denominator for `def` and `rec`.
   Account for each `define-syntax` separately as a rule declaration.
   A macro gets no term signature. If a file contains only valid macro
   declarations it passes vacuously with 0/0 definitions and 0/0
   expressions. Say explicitly that no expansion was checked.
2. A written macro call in a live term position contributes one
   expression. Its keyword contributes none. The call is established
   only when its whole replacement is established. Every generated
   obligation belongs to this check, including obligations from
   nested generated calls. Generated syntax adds no source counts.
   Preserve the replacement's ordinary type and application structure.
3. Count surviving original subexpressions in their resulting roles.
   Identify each by its original syntax occurrence, including the
   enclosing list for a call. Count it once if used as a term at least
   once. Require **all** such uses to be established to give it credit.
   A copy used only as data, a binder, a type or a structural marker
   adds no term judgment. A discarded argument adds none. Never
   describe a discarded piece as successfully checked.
4. Apply the existing quotation and System F counting rules to each
   view. Inference counts surviving erased terms. A written macro call
   still owns its surviving replacement when that replacement's outer
   type wrapper disappears. Only live type syntax in a retained
   expansion or ordinary source triggers `Input: erased`. A macro
   definition alone does not.
5. Keep conflict precedence across all occurrences, even when an
   unrelated argument lacks a type. An unsupported branch stays a gap.
   No proof, conflict, gap or dependency can disappear by combining
   source counts. Do not add grouping applications to implement
   accounting.

### Discarding, copying and skipping

Use these two complete programs for the locations below.

```lisp
#lang attalambda
(define-syntax guard
  (syntax-rules () ((_ x y) (if TRUE x y))))
(print (guard 7 (add TRUE 1)))
```

```lisp
#lang attalambda
(define-syntax broken
  (syntax-rules () ((_ x) (if TRUE x (add TRUE 1)))))
(print (broken 7))
```

The programs print `7`. Both expand to `(print (if TRUE 7 (add TRUE 1)))`.
In `guard` the caller supplied the bad argument. In `broken` the
template supplied it. In both cases the checker must visit it.

For two more tests define `keep` with `((_ x _) x)` and `twice` with
`((_ x) (list x x))`. Use just the indicated declaration and one
expression per file. The expected fractions are checked expressions
over written expressions in the corresponding view.

| Expression | Output | Simple and HM | System F |
| --- | --- | --- | --- |
| `(print (keep 7 (add TRUE 1)))` | `7` | Pass 4/4 | Pass 4/4 |
| `(print (guard 7 (add TRUE 1)))` | `7` | Fail 5/8 | Fail 4/8 |
| `(print (broken 7))` | `7` | Fail 2/4 | Fail 1/4 |
| `(print (twice (add 1 2)))` | `[3, 3]` | Pass 7/7 | Pass 7/7 |
| `(print (guard 7 (head NIL)))` | `7` | Partial 3/7 | Partial 1/7 |

For `keep`, count the print call, the reference to `print`, the macro
use and `7`. For `guard` with `add`, the retained call, operator and
two arguments add four. The bad call, macro use and outer application
fail. System F also lacks the type argument for `print`. For `broken`,
the generated failure counts against the macro use even though its
template adds no expressions. For `twice`, each written part of
`(add 1 2)` counts once and has two judgments.

For a copy with different outcomes use `((_ f) (if (f TRUE) (f 7) 0))`
on `(lambda ((: n Rat)) n)`. Both applications must be checked. Only
the Boolean argument conflicts in System F. Inference must check two
independent unannotated lambdas after erasure. The two calls pass in
both inference systems. A reference to a single `(def id x = x)` instead
of two lambda copies still shares the monomorphic binding in simple.
The [shared definition comparison](lisp.md#sharing-during-checking)
must keep its three distinct verdicts.

### Explaining a result

Keep the existing report for files without macro syntax. In files
with macro declarations, qualify the scope as the surviving expanded
program. After the coverage summary give the number of declarations
and expansions. Give one entry per expansion in traversal order with
the escaped name, call location, definition name location and selected
rule's one-based index and location. Mark parent expansions for nested
uses. Include the originating spans of discarded wildcards and unused
variables. For each captured piece record how many copies were
substituted, including zero. Distinguish copies that reach live terms
from those used in other roles or subsequently discarded. Matching
a literal is syntax selection, never a proved reference.

Locate a caller error at the smallest offending original piece and a
template error at its offending template piece. Provide the expansion
chain from the outermost call to the responsible rule. A failure of
the call as a whole starts at the call. Before selection show the
definition, with no fabricated rule. If copies at the same position
fail independently, distinguish them by expansion and occurrence in
left-to-right order. Use the existing safe path and name escaping,
one-based lines and zero-based columns. For the two examples the
diagnostics include these facts.

| Macro | Conflict on `TRUE` | Call | Definition name | Rule 1 |
| --- | --- | --- | --- | --- |
| `guard` | 4:21 | 4:7 | 2:15 | 3:19 |
| `broken` | 3:42 | 4:7 | 2:15 | 3:19 |

Validate the original top-level form inventory, the declaration and
call records, the expansion tree, binding identities, source spans,
copy counts and mapping to judgments before using them. A supplied
identifier that happens to spell a metadata key is just an identifier.
Missing, shared, dangling, duplicate, cyclic or forged internal records
fail closed. Repeated origins are allowed only through distinct copies
with consistent provenance. Preserve the typed-to-erased mapping and
validate again after projection.

## Demand and the shell

The number of uses of a piece of syntax can affect what gets demanded.
To use a value twice while computing it once, bind it once. Here are
two separate rules for macros named `twice` and `share`.

```lisp
#lang attalambda
(define-syntax twice (syntax-rules () ((_ x) (list x x))))
(define-syntax share (syntax-rules () ((_ x) (let ((t x)) (list t t)))))
(print (share (read-line UNIT)))
(print (read-line UNIT))
```

Supply three lines containing `first`, `second` and `third`. Run each
variant with fresh input. All three systems pass each program. No
checker consumes a line.

| First print | Reads observed, in order, including the last print |
| --- | --- |
| `(print (share (read-line UNIT)))` | first, first, second |
| `(print (twice (read-line UNIT)))` | first, second, third |
| `(print (keep 7 (read-line UNIT)))` with the `keep` declaration above | 7, then first |
| `(print (guard 7 (if (is-ok (read-line UNIT)) 9 8)))` with `guard` above | 7, then first |

Also check that `(keep 7 (loop 0))` discards a diverging call, where
`loop` is an explicitly typed recursive function from Rat to Rat.
Use a bounded external test for the live control. A macro emitting
`(head (type-apply NIL Rat))` retains the ordinary `EMPTY-LIST` Error
and `head(result)` frame. All three checks are partial. Preserve the
same refusal to demand a skipped suffix and the same Result Err behavior
as in [the data tests](lisp-data.md#demand-and-failures).

Each shell entry sees a snapshot of previous term and macro bindings.
Commit both together only after the entire entry succeeds. A later
definition may replace a macro with a value or vice versa for future
entries. Already expanded terms and closures keep their original
bindings. A saved macro keeps its definition-site helper and macro
bindings, including across later redefinitions. No global macro table
or evaluation of a stored transformer is needed.

Enter these lines in a fresh `--repl --no-history` session.

```lisp
(def helper n = (add n 1))
(define-syntax bump (syntax-rules () ((_ x) (helper x))))
(def saved = (lambda (x) (bump x)))
(def helper n = (add n 10))
(bump 4)
(define-syntax bump (syntax-rules () ((_ x) (add x 2))))
(saved 4)
(bump 4)
```

Only the calls produce results, in order `=> 5`, `=> 5`, `=> 6`.
Then try a replacement with the duplicate pattern `(_ x x)`.
It fails. The next `(bump 4)` still gives `=> 6`. A later `:quit`
ends that transcript with status 1. A failed complete entry containing
an earlier `stdout` and a later invalid expansion performs no output.
Retain ordinary history, input, cancellation and recovery rules.

Include declared macro names once in `:names` and completion. Include
`define-syntax` and `syntax-rules` in help and completion. Template
locals never appear. `:load` expands against the public language and
the file's own bindings only. Publish the resulting names together
on success. Reloading creates a new snapshot. `:reset` discards all
user bindings including macros. No new shell command or import path.

## Baseline for implementation

Measured on the source launcher at `2e96ba4` and the [L6 Linux
candidate](../../PLAN.md#phase-l7--verify-the-data-candidate) built
from `846d2ea`. The intervening commit changed only the plan.
The two paths agreed on output, diagnostics and status for 58 fixtures
(282 invocations on each path). Run file fixtures normally, with
`--check=simple`, `--check=hm`, `--check=system-f` and plain `--check`.
The last must match explicit HM byte for byte. Use `--repl --no-history`
for transcripts. These are observations **before** the extension.

| Hand-written control | Output | Simple | HM | System F |
| --- | --- | --- | --- | --- |
| [Worked example](lisp.md#2-give-a-call-a-meaning) with `fresh` and `library-zero?` | `7` | Pass 20/20 | Pass 20/20 | Pass 20/20 |
| Capture the caller's temporary instead | `0` | Pass 20/20 | Pass 20/20 | Pass 20/20 |
| Use the caller's helper instead | `9` | Pass 20/20 | Pass 20/20 | Pass 20/20 |
| Replace the final 9 with `(add TRUE 1)` | `7` | Fail 17/23 | Fail 17/23 | Fail 16/23 |
| [Bind the supplied name](lisp.md#binding-a-callers-name) | `23` | Pass 13/13 | Pass 13/13 | Pass 13/13 |
| Leave the body referring to the outer name | `22` | Pass 13/13 | Pass 13/13 | Pass 13/13 |
| [Distinct type abstraction](lisp.md#protecting-type-variables) | `7` | Pass 7/7 | Pass 7/7 | Pass 11/11 |
| Capture the type in that abstraction | `7` | Pass 7/7 | Pass 7/7 | Fail 8/11 |
| [Distinct quantifier](#scope-through-expansion) in the type of `k` | `7` | Pass 11/11 | Pass 11/11 | Pass 15/15 |
| Capture the type in that quantifier | `7` | Pass 11/11 | Pass 11/11 | Fail 7/15 |
| `(print 7)` | `7` | Pass 3/3 | Pass 3/3 | Pass 3/3 |
| `(print (if TRUE 7 (add TRUE 1)))` | `7` | Fail 7/10 | Fail 7/10 | Fail 6/10 |
| `(print (if TRUE 7 (head NIL)))` | `7` | Partial 5/9 | Partial 5/9 | Partial 3/9 |
| `(print (list (add 1 2) (add 1 2)))` | `[3, 3]` | Pass 11/11 | Pass 11/11 | Pass 11/11 |

Keep the following as compatibility tests. Put each row on line 2
after `#lang attalambda`. All pass in every system. The counts match
in all three modes.

| Existing source | Output | Expressions |
| --- | --- | --- |
| `(def define-syntax (: n Rat) = (add n 1)) (print (define-syntax 4))` | `5` | 9/9 |
| `(def x = (define-syntax 4)) (def define-syntax (: n Rat) = (add n 1)) (print x)` | `5` | 10/10 |
| `(def syntax-rules (: n Rat) = (add n 1)) (print (syntax-rules 4))` | `5` | 9/9 |
| `(print (let ((define-syntax (lambda ((: x Rat)) x))) (define-syntax 7)))` | `7` | 8/8 |
| `(def _ = 1) (def ... = 2) (print (add _ ...))` | `3` | 8/8 |
| `(def import (: n Rat) = (add n 1)) (print (import 4))` | `5` | 9/9 |

In a fresh transcript define the first increment above and enter
`(define-syntax 4)`. Then define `syntax-rules` to add 2 and enter
`(syntax-rules 4)`. The results are `=> 5` and `=> 6`. End with
`:quit` for status 0. Keep these names working after redefinition
and reset.

The original [macro program](lisp.md#2-give-a-call-a-meaning) gave
status 65 at 3:1 in all five file modes because `define-syntax` is
currently unbound. Its acceptance, the new expansion accounting and
the interactive macro behavior above are targets for the following
phases. Keep the [earlier data and checker comparisons](lisp.md#acceptance-matrix)
alongside these controls.
