# Designing AttaLambda as a Lisp

These are proposals and test cases for the [Lisp roadmap](../../PLAN.md#lisp-roadmap).
The [specifications](../specifications/README.md) govern the language.
The [API](../API.md) describes what 0.11.0 actually supports.

A useful test of the design is whether a person can read a small program,
treat its structure as data, introduce a new form and share it with someone
else. At each step they should be able to explain what disappears before
execution and what a checker still has to establish.

## One program across three milestones

### 1. Look at an expression without running it

**Proposed.** Imagine that `if-zero` chooses its second argument when the
first is zero. We can talk about that call before anyone defines it.

```lisp
#lang attalambda
(def call = (quote (if-zero 0 tmp 9)))
(print (len call))
```

The goal is to print `4`. Both `if-zero` and `tmp` are names stored as
data. Neither needs a binding. The first element is a symbol distinct
from the String `"if-zero"`. The list contains both names and numbers.
A checker that knows only homogeneous Lists cannot simply claim that all
four elements have one of those types.

Now insert a value for `tmp` and the elements of a List for the last slot.

```lisp
#lang attalambda
(def tmp = 7)
(def call =
  (quasiquote
    (if-zero 0 (unquote tmp) (unquote-splicing (list 9)))))
(print (len call))
```

The intended data has four elements again, this time the symbol
`if-zero` and the numbers `0`, `7` and `9`. Test the actual elements as well
as the length. A nested List containing `9` would give the same length but
the wrong last element. Rebuild the tree with ordinary List operations
and compare. No step evaluates the tree as a program.

### 2. Give a call a meaning

**Proposed.** Start with a small, declarative subset of `syntax-rules`.
Here the pattern gives names to three pieces of the call. The template
says where each piece belongs. The helper and the temporary variable are
deliberate tests of how names are resolved.

```lisp
#lang attalambda
(def zero? (: n Rat) = (eq n 0))
(define-syntax if-zero
  (syntax-rules ()
    ((_ test yes no)
     (let ((tmp test))
       (if (zero? tmp) yes no)))))
(def client =
  (let ((tmp 7)
        (zero? (lambda ((: n Rat)) FALSE)))
    (if-zero 0 tmp 9)))
(print client)
```

The caller's `tmp` still means `7`. The macro's own `tmp` holds `0`.
The generated call to `zero?` uses the helper where the macro was defined.
Keeping these bindings distinct is **hygiene**.

**Runnable in 0.11.0.** Here is the same program expanded by hand, with
distinct names to make the scopes visible. Use binding identities in the
implementation. A caller can always choose the same spelling as a generated
name.

```lisp
#lang attalambda
(def library-zero? (: n Rat) = (eq n 0))
(def client =
  (let ((tmp 7)
        (zero? (lambda ((: n Rat)) FALSE)))
    (let ((fresh 0))
      (if (library-zero? fresh) tmp 9))))
(print client)
```

The following results were measured on the released Linux x86-64 command.
Each change starts again from the hand expansion above.

| Change | Output | Simple | Hindley–Milner | System F |
| --- | --- | --- | --- | --- |
| None | `7` | FULL PASS | FULL PASS | FULL PASS |
| Rename both occurrences of `fresh` to `tmp`, capturing the caller's variable | `0` | FULL PASS | FULL PASS | FULL PASS |
| Change only the call from `library-zero?` to the caller's `zero?` | `9` | FULL PASS | FULL PASS | FULL PASS |
| Replace `9` with `(add TRUE 1)` | `7` | FAIL | FAIL | FAIL |

The first three programs agree on types but disagree on values. The last
program contains a type conflict in a branch that execution skips. A working
macro must preserve both distinctions. Repeat the last test with the bad
call written in the template and then supplied by the caller. Diagnostics
must lead to the right piece of source in each case.

### 3. Share the form

**Proposed.** Move `if-zero` and its helper into a library. Export the macro
and keep `zero?` private. Let one client run the example above. Give a second
client a nonzero test and a different local definition of `zero?`. It must
select its own final argument. A direct client reference to the private
helper with no local definition must fail.

A third file imports both clients. When both demand the same exported
value from one shared library, its computation should happen once. Test
with a single read from a controlled input stream and verify that the next
line is still available. Importing alone and checking the graph must leave
the entire stream untouched. The [module decisions](#module-decisions)
come before choosing syntax or accepting any new source path.

## What 0.11.0 already accepts

Observed with the [published executable](../releases/0.11.0.md). For each
row, put `#lang attalambda` on the first line and the forms below it in
order. A successful run has status 0. Checker statuses are 0 for full pass,
1 for conflict and 2 for partial. Status 65 means invalid source.

| Forms | Run | Simple | Hindley–Milner | System F |
| --- | --- | ---: | ---: | ---: |
| `(print (quote x))` with no definition | 65, unknown `quote` | 65 | 65 | 65 |
| `(def quote x = (add x 1)) (print (quote 4))` | `5` | 0 | 0 | 2 |
| `(def quote x = (add x 1)) (print '4)` | `5` | 0 | 0 | 2 |
| `(def out = (quote 4)) (def quote x = (add x 1)) (print out)` | `5` | 0 | 0 | 2 |
| `(def import x = (add x 1)) (print (import 4))` | `5` | 0 | 0 | 2 |
| `(def id = (type-lambda (Symbol) (lambda ((: x Symbol)) x))) (print ((type-apply id Rat) 7))` | `7` | 0 | 0 | 0 |
| `(def f (: x Symbol) = x) (print (f 4))` | `4` | 0 | 0 | 1 |
| `(def f (: x (Symbol)) = x) (print (f 4))` | 65, invalid type syntax | 65 | 65 | 65 |
| `(print (list "add" 1 2))` | `["add", 1, 2]` | 1 | 1 | 1 |

The same function-name test printed `5` for `quasiquote`, `define-syntax`
and `syntax-rules`. Resolve forms by their bindings. The reader can already
turn an apostrophe into a call to a user's `quote`. Reserving the word or
rewriting punctuation before scope resolution would change old programs.

The `Symbol` rows test two different obligations. A bound type variable
must still work, and a previously free name must still produce its System F
diagnostic. A distinct form such as `(Symbol)` occupies a source position
that 0.11.0 rejects. Evaluate that option against the consistency of the
existing type notation before adopting any spelling.

## Data decisions

Settle each row in Phase L1. For every choice write down a valid example,
a near miss, what the runner does and what each checker can establish.

| Question | Starting proposal and decisive cases |
| --- | --- |
| What is a symbol? | A name as a value. Give equal names equal values regardless of where they were read. Keep syntax scopes separate. Test a same-spelling String, case, escaped names, empty names and names that look like numbers. |
| How is it stored? | Consider a distinct tag with a pure name payload. Specify valid constructors, equality, accessors, checking, rendering and error text. The [public type set](../specifications/01-greenfield-core-language.md#m41-final-public-type-set) must be amended first. [Tag 3 stays retired](../specifications/02-type-tags-and-absolute-lambda-purity.md#q-canonical-tag-table-after-milestone-4). Never delegate equality to Racket. |
| Which names round-trip? | The reader accepts identifiers such as `λx` while Char values have only 256 possibilities. Specify byte encoding and reversible escaping. Test spaces, separators, controls, quotes, backslashes and non-ASCII names. Reject unsupported input with its position. Never silently truncate or normalize names. |
| What does quotation preserve? | Start with identifier names, supported literal values and finite proper Lists. `(quote ())` denotes the empty List. Decide explicitly how `(quote NIL)`, `(quote TRUE)`, nested quotes and reader abbreviations behave. Keep dotted pairs, host objects, reader directives and cyclic input outside the data grammar. |
| What can be checked? | Compare `(quote (1 2))`, `(quote (x y))`, `(quote ())` and `(quote (add 1 2))` with their explicit constructions. Preserve the [homogeneous List contracts](../static-checking-contracts.md). Specify exactly when mixed data creates a conflict, when evidence is incomplete and how a tree walker inspects it. Do not assume a universal data type or silently widen `List`. |
| How can a program inspect the tree? | The public `list-case` distinguishes an empty List from a populated one. Its input must already be a List. Specify how to distinguish a supported atom from a List before taking it apart. Compare small predicates with a data eliminator that calls a supplied function for each case. Require a pure implementation and honest types for every branch. |
| What is live inside a template? | Track nesting depth. Only a matching escape exposes a term to evaluation, scope analysis, erasure and checking. Splicing contributes elements in a List position. Specify empty splices, invalid positions, malformed arities, a non-List and an Error. Preserve the demand of the equivalent pure construction. |
| Can a name create a dependency? | In `(def tree = (quote tree))` the inner name should be inert. An active insertion of `tree` in its own definition must still trigger the cycle rule. A shadowing function named `quote` makes its argument a live expression. Test the same contrast with type syntax, including the report's `Input: erased` marker. |

**Test the walker on a real transformation.** Replace every occurrence
of the symbol `x` in `(quote (add x (mult x 2) "x" ()))` with `y`.
The result should have the same data as `(quote (add y (mult y 2) "x" ()))`.
Keep the String, number, nesting, empty List and original tree intact.
Use the same traversal on a single atom and on a tree with no matches.
Checking a mixed tree may expose a real limitation of a type system.
Keep that result visible and give a homogeneous comparison that checks.

Preserve the [existing List decisions](../../PLAN.md#deferred-list-cases).
A quoted lambda expression is data. Inserting a live, untagged function
into a container remains outside the supported data contract. Do not try
to recognize arbitrary functions at runtime. Keep the existing propagation
of an Error supplied to `cons` and the [printing limits](../raw-function-printing-contract.md).

The ordinary value printer displays Lists with brackets. Specify separately
whether and how to write a readable Lisp datum. Test any promised round trip
by reading the result as **data**, including nested values and escapes.
Preserve existing display output. A readable datum alone grants no
permission to execute it.

## Macro decisions

1. **Surface.** Start with top-level, named rules that produce expressions.
   Specify the positions of pattern variables, literal identifiers, the
   wildcard, repetition and nested lists. Define rule order, matching
   failure, repeated lengths, empty matches and duplicate binders. Include
   tests for unsupported shapes. Keep declarations and imports explicit.
2. **Scope.** Preserve the caller's identifiers when substituting matched
   syntax. Resolve names introduced by a template in its definition
   context. Give new local binders fresh identities on every expansion.
   Cover a macro shadowed by a local value, two invocations in one scope,
   nested macros, a forward reference and a private library helper.
   An ordinary runtime symbol carries no authority to create a binding.
3. **Expansion.** Resolve declarations and scopes, expand active uses,
   check the resulting dependencies, then derive typed and erased views
   from the same validated syntax. Inert data cannot invoke a macro.
   A call generated by a macro can introduce a real dependency or a
   forbidden cycle. Check malformed arguments, generated forms and the
   interaction with `cond`, `rec` and contextual type syntax.
4. **Accounting.** Decide which source locations own generated code,
   repeated uses and an argument discarded by a rule. Show the expansion
   trace at the call and definition. An unexpanded template cannot count
   as a proved expression. A generated conflict cannot disappear from
   coverage. Test missing or forged metadata, and preserve diagnostics
   and reports for programs without macros.
5. **Limits.** Agree on reproducible depth, work and output bounds and
   how to report an exhausted bound. Test self-expansion, mutual expansion,
   duplication, large failed matches and interruption. No partial module,
   shell definition or success report may survive failure. Only trusted
   mechanical matching and substitution run during expansion. No user
   transformer code, arbitrary Racket syntax, source imports or effects.

## Module decisions

The [current checker boundary](../specifications/02-type-tags-and-absolute-lambda-purity.md#optional-static-checking-amendment-2026-09-17)
forbids following a source-supplied import path. The
[interactive shell](../API.md#interactive-shell) already has a different
operation, `:load`, which evaluates a file and publishes its definitions.
Calling it to resolve imports would execute code during checking.

- **Source selection.** Start with an explicit caller-selected set of
  files and one entry point. Source imports refer to logical names in
  that set. Decide the exact invocation and module declarations in P1.
  A name cannot request an arbitrary path, search a directory, fetch a
  package or select a Racket module. Keep existing one-file commands intact.
- **Validation.** Retain [source-file restrictions](../../runner/source-file.rkt)
  for every file, including the declaration, encoding, file kind, symlink
  and dotenv protections. Refuse excluded paths before opening them.
  Define duplicate-file identity and alias handling. Read each source into
  one validated snapshot. Resolve the complete reachable graph before any
  effects. Specify the treatment of extra, unreachable inputs.
- **Linking.** Start with definitions and explicit exports in libraries,
  with program expressions in the entry file. Test two libraries with
  the same private name, ambiguous imports, missing exports, renaming,
  value versus macro visibility, re-exports and dependency cycles.
  Preserve definition-site references to private helpers without making
  them available to the client.
- **Checking.** Use a single identity for each imported definition.
  Two clients using one imported identity function at different types
  must expose the distinction between `simple` and `hm`. Include a client
  with explicit System F specialization. Count each shared definition
  once. Report both the failing source location and how the importing
  program depends on it. Check unused definitions in reachable modules.
- **Lifetime.** Test lazy sharing during one run, isolation across runs,
  shell reload, old closures and failed loads. Specify which changes become
  visible together. An already performed external effect cannot be undone
  by discarding the new bindings.

## Acceptance matrix

Use these checks for every public addition. Preserve the original fixtures
and expected results independently of the candidate implementation.

| Path | Evidence required |
| --- | --- |
| Files and installed command | Compare stdout, stderr, status, Error frames and effects with explicit expansions. Exercise normal results, skipped branches, a shared computation and a bounded probe of divergence. |
| Interactive shell | Compare single-line, multiline and redirected input, `:load`, completion, redefinition, reset and recovery. A failed expansion must leave the previous environment usable. |
| Static checking | Run `--check`, `--check=hm`, `--check=simple` and `--check=system-f`. Check plain and explicit HM reports byte for byte. Retain all 20 old reports on the [five files](../static-checking-corpus.md) at identical paths. Check signatures, counts, spans, conflict precedence and process status. |
| Typed source | Compare typed and erased execution. Compare inference on the erased terms. Check System F on the written types. Type syntax inside data creates neither a type obligation nor an erasure marker. |
| Invalid input | Distinguish reader and binding errors, type conflicts, incomplete evidence, denied source access, internal failures and interrupts using the [existing statuses](../API.md#optional-static-checking). Check that invalid source cannot cause an earlier expression to run. |
| Isolation | Prove checking and expansion cannot demand a user module, consume input, write history, perform program I/O or enlarge host access. Test both source and packaged paths. |

### Implementation map

| Responsibility | Start here |
| --- | --- |
| Reading, completeness and restrictions | [Language reader](../../lang/reader.rkt), [runner reader](../../runner/source-reader.rkt), [source validation](../../runner/source-file.rkt) |
| Scope, dependencies, unary expansion and erasure | [Expander](../../lang/expander.rkt), [source view](../../lang/static-source.rkt), [metadata validation](../../lang/static-data.rkt) |
| One snapshot and optional checking | [Frontend](../../runner/static/frontend.rkt), [contracts](../../runner/static/contracts.rkt), [coverage](../../runner/static/coverage.rkt), [reporting](../../runner/static/report.rkt) |
| Values and observations | [Tags](../../core/tags.rkt), [shared runtime checker](../../core/typecheck.rkt), [renderer](../../core/render-value.rkt), [printing](../../core/to-string.rkt) |
| Session behavior | [Session](../../runner/session.rkt), [interactive modules](../../tests/interactive-modules-test.rkt), [session tests](../../tests/interactive-session-test.rkt) |
| Independent checks | [Fresh installation](../../tests/runner-test.rkt), [frontend tests](../../tests/static-frontend-test.rkt), [coverage tests](../../tests/static-coverage-test.rkt), [structural checks](../../ARCHITECTURE.md#verification-boundary) |
