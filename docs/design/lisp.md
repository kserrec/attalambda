# Designing AttaLambda as a Lisp

The [Lisp roadmap](../../PLAN.md#lisp-roadmap) starts with
[symbols and quotation](lisp-data.md). The [specifications](../specifications/README.md)
cover this first milestone and the [macro design](hygienic-macros.md).
The [API](../API.md) distinguishes the released 0.11.0 command from
Lisp data on `main`. [Macro expansion](../../ARCHITECTURE.md#private-macro-expansion)
works in files, at the prompt and in `:load` on `main`.
The [module design](modules.md) is implemented on `milestone-lisp-modules`.

A useful test of the design is whether a person can read a small program,
treat its structure as data, introduce a new form and share it with someone
else. At each step they should be able to explain what disappears before
execution and what a checker still has to establish.

## One program across three milestones

### 1. Look at an expression without running it

**Available on `main`.** Imagine that `if-zero` chooses its second argument when the
first is zero. We can talk about that call before anyone defines it.

```lisp
#lang attalambda
(def call = (quote (if-zero 0 tmp 9)))
(print (len call))
```

The program must print `4`. Both `if-zero` and `tmp` are names stored as
data. Neither needs a binding. The first element is a symbol distinct
from the String `"if-zero"`. The list contains both names and numbers.
All three checkers must reject it because they require every List element
to have the same type.

**Templates.** Insert a value for `tmp` and the elements of a List
for the last slot.

```lisp
#lang attalambda
(def tmp = 7)
(def call =
  (quasiquote
    (if-zero 0 (unquote tmp) (unquote-splicing (list 9)))))
(print (len call))
```

The resulting List has four elements again, this time the symbol
`if-zero` and the numbers `0`, `7` and `9`. Test the actual elements as well
as the length. A nested List containing `9` would give the same length but
the wrong last element. Rebuild the tree with ordinary List operations
and compare. No step evaluates the tree as a program.

### 2. Give a call a meaning

**[Available on `main`](../API.md#hygienic-macros).** Use a small, declarative subset of [`syntax-rules`](hygienic-macros.md#patterns-and-templates).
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

**[Available on the module branch](modules.md#four-files).** Use four files. The library exports `if-zero` and keeps
`zero?` private. Each client imports the library and exports a result.
The entry file imports both clients and prints the results. Only the
entry file contains top-level program expressions.

| Client | Local bindings | Call | Expected result |
| --- | --- | --- | --- |
| Left | `tmp` is `7` and a local `zero?` always returns `FALSE` | `(if-zero 0 tmp 9)` | `7` |
| Right | A local `zero?` always returns `TRUE` | `(choose 1 4 8)` | `8` |

Run each client with its own entry file too. Remove the local `zero?`
and try calling the private helper directly. That reference must fail
even though the macro can still use the helper. Repeat with a shared
[input value](#sharing-at-runtime) and [identity function](#sharing-during-checking).
See [module decisions](#module-decisions) for source selection.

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

### Compatibility across versions

On 2026-12-23 the installed Linux x86-64 command and the source launcher
at `5a3feeb` agreed on the table above and the cases below. Each file
uses `#lang attalambda` on line 1, one space between forms on line 2 and
a final newline. Use the names `q01.attl` through `q09.attl` in row
order. The commands had identical output, diagnostics and exit status.
Plain `--check` matched `--check=hm` byte for byte.

**Preserve ordinary calls.** A user binding wins, even for punctuation.
The following are separate programs. The last three columns are statuses.

| Forms | Run | Simple | HM | System F |
| --- | --- | ---: | ---: | ---: |
| `(print (let ((quote (lambda ((: x Rat)) (add x 1)))) '4))` | `5` | 0 | 0 | 0 |
| `(def out = '4) (def quote x = (add x 1)) (print out)` | `5` | 0 | 0 | 2 |
| `(def quote x = (add x 1)) (def λx = 4) (print 'λx)` | `5` | 0 | 0 | 2 |
| `(def quote a b = (add a b)) (print (quote 1 2))` | `3` | 0 | 0 | 2 |
| `(def quote (: x Rat) = (add x 1)) (print (quote 4))` | `5` | 0 | 0 | 0 |
| `(def quote (: x Rat) = (add x 1)) (print (quote TRUE))` | `ERROR(add(arg1 expected RAT got BOOL))` | 1 | 1 | 1 |
| `(def quote x = x) (print (quote))` | 65, invalid syntax at 2:25 | 65 | 65 | 65 |
| `(def x = (quote x)) (def quote a = a) (print x)` | 65, recursive definition at 2:5 | 65 | 65 | 65 |

The first row also works with `(quote 4)`. Replacing both occurrences of
`λx` with `|a b|`, `||` or `|09|` gave the same results. Defining
`quasiquote`, `unquote` and `unquote-splicing` like the unannotated
`quote` above and printing `` (list `4 ,4 ,@4) `` gave `[5, 5, 5]` with
statuses 0, 0, 2. Defining each of the [six new function names](lisp-data.md#symbol-operations)
as a single-argument increment with a Rat annotation and calling each
on 4 gave six 5s. Every checker passed.

**Preserve the reports.** Entries give fully checked definitions and
expressions, then the number of gaps and conflicts. A source rejection
prints a diagnostic in place of a report. Both inference reports show
`Input: erased` on the last four rows only.

| Case | Simple and HM | System F | Key evidence |
| --- | --- | --- | --- |
| q02 and q03, user `quote` | 1/1, 9/9, 0, 0 | 0/1, 3/9, 2, 0 | Inferred `Rat -> Rat`. System F lacks the parameter annotation at 2:11 and a type argument for `print` at 2:27. |
| q06, bound `Symbol` | 1/1, 7/7, 0, 0 | 1/1, 9/9, 0, 0 | Simple gives `Rat -> Rat`, HM gives `forall a. a -> a`, System F gives `(forall (a) (-> a a))`. |
| q07, free `Symbol` | 1/1, 6/6, 0, 0 | 0/1, 1/6, 1, 1 | Same inference signatures as q06. System F reports `Unbound type variable Symbol.` at 2:12 and a gap at 2:26. |
| Annotated `quote`, input 4 | 1/1, 9/9, 0, 0 | 1/1, 9/9, 0, 0 | System F establishes `(-> Rat Rat)`. |
| Annotated `quote`, input TRUE | 1/1, 7/9, 0, 1 | 1/1, 6/9, 1, 1 | Rat required at 2:48. System F also lacks the type argument for `print` at 2:35. |

To compare the full text, name the last two files `rescoped.attl` and
`wrong.attl`. In table order, concatenate each file's run output and
the reports for `simple`, `hm`, `system-f` and plain `--check`, keeping
all bytes and adding no separators. The SHA-256 is
`98d83a3ac66d2b858e39a1dfa10e522bb81f5903933d41890364605dafc33740`.
All six files have empty stderr.

**Interactive bindings.** With `--repl --no-history`, enter the annotated
increment, then `(quote 4)`, then `'4`, then `:quit` on separate lines.
Both calls display `=> 5` and the session exits 0. In another session
define `out` as `'4` after the increment, redefine `quote` to add 2,
then enter `out` and `'4`. Expect `=> 5` then `=> 6`. The earlier entry
retains its binding. With the three other punctuation names defined as
annotated increments, backquote, comma and comma-at applied to 4 each
display `=> 5`. Both sessions also exit 0.

**Intentional changes.** The [data amendments](../specifications/README.md#lisp-data-amendments-2026-12-23)
admit previously rejected source.

- In q01, `(print (quote x))` prints `SYMBOL("x")` and passes all
  three checks. A fresh shell displays `=> SYMBOL("x")` for `'x`.
  In 0.11.0 that entry reports an unknown `quote`.
- In q08, `(Symbol)` at 2:12 is a valid type. Execution prints
  `4` and both inference systems pass on the erasure. System F
  rejects the Rat argument.

Keep the old rejection for unsupported shapes. Never reinterpret an
existing conflict or a missing annotation as new syntax.

At the start of each milestone, keep the 0.11.0 cases and add the
previous milestone's new programs and rejection cases. Compare the same
source bytes at the same paths. Record each expected change against its
specific amendment so a new test expectation cannot mask a regression.

## Data decisions

The [L1 design](lisp-data.md) specifies one new type, six functions and
four forms. Follow the [name and display rules](lisp-data.md#names-and-display),
[hand expansions](lisp-data.md#templates-by-hand) and
[checker examples](lisp-data.md#what-the-checkers-see) through L2–L5.
Use the [tree walker](lisp-data.md#walking-a-mixed-tree) first with
explicit constructors and then with quotation. The [List decisions](../../PLAN.md#deferred-list-cases)
and [printing limits](../raw-function-printing-contract.md) still apply.

## Macro decisions

[M1](../../PLAN.md#phase-m1--specify-a-small-macro-language) settles
these cases in the [macro design](hygienic-macros.md). The checklist
below applies to implementation and verification.

1. **Surface.** Test the [pattern and template rules](hygienic-macros.md#patterns-and-templates)
   for top-level macros that produce expressions. Cover pattern variables,
   literal identifiers, wildcards, repetition and nested lists. Test rule
   order, matching failure, repeated lengths, empty matches, duplicate
   binders and unsupported shapes. Keep declarations and imports explicit.
2. **Scope.** Preserve the caller's identifiers when substituting matched
   syntax. Resolve names introduced by a template in its definition
   context. Give new local binders fresh identities on every expansion.
   Cover a macro shadowed by a local value, two invocations in one scope,
   nested macros and a forward reference. Test private library helpers across modules.
   An ordinary runtime symbol carries no authority to create a binding.
3. **Expansion.** Resolve declarations and scopes, expand active uses,
   check the resulting dependencies, then derive typed and erased views
   from the same validated syntax. Inert data cannot invoke a macro.
   A call generated by a macro can introduce a real dependency or a
   forbidden cycle. Check malformed arguments, generated forms and the
   interaction with `cond`, `rec` and contextual type syntax.
4. **Accounting.** Verify [source coverage](hygienic-macros.md#what-gets-checked)
   for generated code, repeated uses and discarded arguments. Show the expansion
   trace at the call and definition. An unexpanded template cannot count
   as a proved expression. A generated conflict cannot disappear from
   coverage. Compare a rule that discards `(add TRUE 1)` during expansion
   with one that places it in an unselected `if` branch. Both can print
   `7`. Only the second expansion contains the bad call. Check the
   counts and explanation for each outcome. Test missing or
   forged metadata and preserve reports for programs without macros.
5. **Limits.** Verify the [depth, work and output bounds](hygienic-macros.md#limits-and-failures)
   and the diagnostic for each. Test self-expansion, mutual expansion,
   duplication, large failed matches and interruption. No partial module,
   shell definition or success report may survive failure. Only trusted
   mechanical matching and substitution run during expansion. No user
   transformer code, arbitrary Racket syntax, source imports or effects.

### Binding a caller's name

The `if-zero` example protects a private temporary. Also test a macro
that deliberately binds a name supplied by the caller. For example, let
`(bind-one (x (add x 1)) (add x 2))` introduce `x` only in its body.
With an outer `x` of `20`, its hand expansion is runnable in 0.11.0.

```lisp
#lang attalambda
(print (let ((x 20)) (let ((x (add x 1))) (add x 2))))
```

The initializer uses the outer `x`. The body uses the new `x`, which is
`21`. The result is `23` and all three checks pass. A macro that leaves
both references pointing at the outer name would print `22`.

### Protecting type variables

Suppose a macro wraps a supplied expression in a type abstraction.
The caller supplies `(lambda ((: x a)) x)` inside an outer
`(type-lambda (a) ...)`. The macro's own type parameter must stay
distinct even if the template also calls it `a`. Here is the intended
expansion with that inner parameter printed as `b`.

```lisp
#lang attalambda
(def choose =
  (type-lambda (a)
    (type-lambda (b)
      (lambda ((: x a)) x))))
(print ((type-apply (type-apply choose Rat) Bool) 7))
```

In 0.11.0 this prints `7` and passes all three checks. Change just the
inner binder from `(b)` to `(a)`. Now `x` takes its type from the inner
binder. System F expects a Boolean and rejects `7`. The other two
checkers still pass and the output is still `7`, because erasure removes
the evidence of capture.

The [source view](../../lang/static-source.rkt) records the spelling of
each written type. [System F](../../runner/static/system-f.rkt) resolves
the name in the current type context. Preserve the [original type
scope](hygienic-macros.md#scope-through-expansion) through expansion
for both `type-lambda` and `forall`.
Test the generated code against the intended expansion. The deliberately
shadowed hand-written variant must keep failing for the same reason.

## Module decisions

The [P1 specification](modules.md) resolves the design questions below.
The [single-file checker boundary](../specifications/02-type-tags-and-absolute-lambda-purity.md#optional-static-checking-amendment-2026-09-17)
forbids following a source-supplied import path. The
[interactive shell](../API.md#interactive-shell) already has a different
operation, `:load`, which evaluates a file and publishes its definitions.
Calling it to resolve imports would execute code during checking.

- **Source selection.** Start with an explicit caller-selected set of
  files and one entry point. Source imports refer to logical names in
  that set. See [the commands and declarations](modules.md#choosing-sources).
  A name cannot request an arbitrary path, search a directory, fetch a
  package or select a Racket module. Keep existing one-file commands intact.
- **Validation.** Retain [source-file restrictions](../../runner/source-file.rkt)
  for every file, including the declaration, encoding, file kind, symlink
  and dotenv protections. Refuse excluded paths before opening them.
  Reject repeated filesystem identities, including aliases. Read each source into
  one validated snapshot. Resolve the complete reachable graph before any
  effects. Reject extra, unreachable inputs.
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
  shell reload, old closures and failed loads. Publish the entry’s exports
  together on success. An already performed external effect cannot be undone
  by discarding the new bindings.

### Sharing at runtime

Use the four-file arrangement above, with `shared` in the library,
`left` and `right` in their respective clients and the three prints in
the entry file. First run the single-file equivalent on 0.11.0.

```lisp
#lang attalambda
(def shared = (read-line UNIT))
(def left = shared)
(def right = shared)
(print left)
(print right)
(print (read-line UNIT))
```

Supply three lines containing `first`, `second` and `third` in order.
The measured output has no trailing newline.

```text
OK(SOME("first"))OK(SOME("first"))OK(SOME("second"))
```

If each client gets an independent read, the three results contain
`first`, `second`, `third` in order. Both single-file variants pass every
checker. Test a third variant with only the final print. It must still
read `first` because nothing demanded the shared value. Checking must
leave the input stream untouched in all three cases.

### Sharing during checking

Put `id` in the library. Keep the client definitions and the final
expression in their respective files. Use the following 0.11.0 program
as the reference for the whole graph.

```lisp
#lang attalambda
(def id x = x)
(def left = (id TRUE))
(def right = (id 7))
(print (if left right 0))
```

All three versions below print `7`. These are measured single-file
verdicts. Require the same distinctions after splitting the program.

| Version | Simple | Hindley–Milner | System F |
| --- | --- | --- | --- |
| One shared definition as above | FAIL | FULL PASS | PARTIAL |
| A separate `(def copy x = x)` used only by `right` | FULL PASS | FULL PASS | PARTIAL |
| One explicitly polymorphic `id`, specialized at each call | FAIL | FULL PASS | FULL PASS |

For the last row use `(def id = (type-lambda (a) (lambda ((: x a)) x)))`,
`((type-apply id Bool) TRUE)` and `((type-apply id Rat) 7)`.
Under `simple` both clients must constrain one shared type. Checking
them independently could produce the second row for the first program.
Require the same verdict after reversing the order of the imports.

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
| Imports and sharing | [Graph](../../runner/program.rkt), [linker](../../lang/macro-source.rkt), [shared demand](../../tests/program-runtime-test.rkt) |
| One snapshot and optional checking | [Frontend](../../runner/static/frontend.rkt), [contracts](../../runner/static/contracts.rkt), [coverage](../../runner/static/coverage.rkt), [reporting](../../runner/static/report.rkt) |
| Values and observations | [Tags](../../core/tags.rkt), [shared runtime checker](../../core/typecheck.rkt), [renderer](../../core/render-value.rkt), [printing](../../core/to-string.rkt) |
| Session behavior | [Session](../../runner/session.rkt), [interactive modules](../../tests/interactive-modules-test.rkt), [session tests](../../tests/interactive-session-test.rkt) |
| Independent checks | [Fresh installation](../../tests/runner-test.rkt), [frontend tests](../../tests/static-frontend-test.rkt), [coverage tests](../../tests/static-coverage-test.rkt), [structural checks](../../ARCHITECTURE.md#verification-boundary) |
