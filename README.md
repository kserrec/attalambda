# AttaLambda

AttaLambda is a programming language for learning type theory by writing
and running programs. You can [compare type systems](#compare-two-programs)
on the same source, then change how you write a function and see which
rules explain a different result. The 0.12.0 download offers `simple`,
`hm`, [System F](#try-system-f-from-source) and [System Fω](#try-system-fω-from-source).
This branch adds [occurrence typing](#what-does-a-guard-prove).
The [guided lessons](https://attalambda.com/learn) start with one function call.
From this checkout, [compare all five checks](#inspect-a-program-without-running-it)
and follow a macro call into its expansion.

Our goal is to grow AttaLambda into a **full-fledged, general-purpose Lisp**.
[All source syntax will always be Lisp-style](docs/specifications/01-greenfield-core-language.md#permanent-lisp-syntax-amendment-2026-12-22),
including future ways to write types. Lisp uses S-expressions, where names
and literals combine in nested lists. For example, `(add 1 (mult 2 3))`
puts each function before its arguments.

Every program runs on the same foundation of **pure untyped lambda calculus**.
Ordinary computation expands to variables, one-argument lambdas, and function
application. Racket supplies lazy evaluation and module machinery. Effects
cross one explicit `host` boundary. Static checking is optional. Choosing a
checker never changes how a program runs. As we add type systems, existing
programs must keep working [without edits](ARCHITECTURE.md#one-runtime-multiple-type-systems).

We also want AttaLambda to be useful for [everyday programming](#examples).
Longer-term interests include program verification, security, and finding
specific tasks where limited use of AI helps. Learning to reason about
programs comes first.

This is a complete AttaLambda program:

```racket
#lang attalambda

(stdout "Hello from AttaLambda.\n")
```

You can [inspect a call as data](#treat-a-program-as-data),
[define a new expression form](#define-a-new-form) and
[share it across files](#share-a-form-across-files).
Try [an interpreter and a scope checker written in AttaLambda](#run-a-lambda-calculus-in-attalambda).
The [System Fω examples](docs/design/system-f-omega.md#one-difference-one-rule)
show why a function can accept `List` as a type argument and reject
`(List Rat)` while both calls still print `7` when run.

## Try it on Linux

The AttaLambda 0.12.0 archive for Linux x86-64
includes its own runtime, so you do not need to install Racket.

Release page: <https://github.com/kserrec/attalambda/releases/tag/v0.12.0>

The [release notes](docs/releases/0.12.0.md) introduce symbols, quotation,
hygienic macros, modules and System Fω. The [public API reference](docs/API.md) covers
the language, interactive shell and file checker.

Download, verify, extract, and run it:

```sh
curl -LO https://github.com/kserrec/attalambda/releases/download/v0.12.0/attalambda-0.12.0-linux-x86_64.tar.gz
curl -LO https://github.com/kserrec/attalambda/releases/download/v0.12.0/SHA256SUMS
sha256sum -c SHA256SUMS
tar -xzf attalambda-0.12.0-linux-x86_64.tar.gz
cd attalambda-0.12.0-linux-x86_64
./bin/attalambda --version
./bin/attalambda examples/hello.attl
```

You should see:

```text
AttaLambda 0.12.0
Hello from AttaLambda.
```

Run `./bin/attalambda` in a terminal to start the shell; enter `:help` for its
commands and `:quit` to leave. See the tested
[terminal input example](docs/API.md#terminal-line-input) and
[interactive guide](docs/API.md#interactive-shell).

Linux x86-64 is the only supported binary target. Users should not have to
bypass operating-system security protections to try the language, so macOS
builds without Apple signing and notarization and Windows builds without
Authenticode signing are not distributed.

## Optional static checking

From the extracted 0.12.0 archive, check a program without running it. The first
command uses the default Hindley–Milner checker (`hm`). The other commands select simple types, System F and System Fω.

```sh
./bin/attalambda --check examples/hello.attl
./bin/attalambda --check=simple examples/hello.attl
./bin/attalambda --check=system-f examples/hello.attl
./bin/attalambda --check=system-f-omega examples/hello.attl
```

The report names the system, shows inferred signatures, and counts checked
definitions and expressions. `FULL PASS` (status 0) means the checker
established every obligation under its built-in contracts. `FAIL` (1) means
it found a type conflict. `PARTIAL` (2) means it found no conflict but could
not establish everything. The two inference systems need no annotations.
Checking performs no program effects. You can run the program separately
after any verdict.
Even a full pass leaves runtime checks in place and gives no guarantee
that the program terminates or that a file or network operation succeeds.

`--check` and `--check=hm` select the same system. Both
[inference systems](docs/API.md#type-systems) infer finite function and container
types and handle `let` and ordinary `rec`. They share built-in contracts and
can leave unwrapping, empty-list access, numeric refinements, and raw
host protocols partial. See the
[checking reference](docs/API.md#optional-static-checking),
[audited contracts](docs/static-checking-contracts.md), and
[measured results for all five examples](docs/static-checking-corpus.md).
The [distribution ledger](docs/design/standalone-distribution.md#public-release-ledger) records published binaries.

### Inspect a program without running it

Use the [source setup](#run-it-from-source) with the
`milestone-occurrence-typing` branch for the five-way
[learning tool](docs/design/learning-tools.md). It reads the file once.

```sh
racket tooling/learn.rkt --at 3 0 examples/hello.attl
```

All five checkers report a full pass. The tool shows the type of the
call on line 3, column 0. The greeting appears in the displayed code.
The call never writes it. Leave out `--at 3 0` to inspect the full file.
Try [the same computation with two different type arguments](docs/design/learning-tools.md#one-function-applied-to-itself)
or [trace an error through a macro](docs/design/learning-tools.md#one-call-two-bindings-with-the-same-spelling).

### What does a guard prove?

Save this as `sum.attl`. Could `head` ever receive an empty List here?

```lisp
#lang attalambda
(rec sum xs =
  (if (is-nil xs)
      0
      (add (head xs) (sum (tail xs)))))
(print (sum (list 1 2 3)))
```

On the occurrence typing branch, run these commands separately.

```sh
racket tooling/learn.rkt --at 5 12 sum.attl
racket runner/attalambda.rkt --check=occurrence sum.attl
racket runner/attalambda.rkt sum.attl
```

The program prints `6`. Simple and HM leave both accesses unproved.
System F and Fω also need explicit types. The fifth checker sees that
the only way to reach line 5 is for `(is-nil xs)` to return false.
That proves **this** `xs` is nonempty. The recursive call tests its
own input again. The whole file passes.

Try `(head (tail xs))` in place of `(head xs)`. The tail of a
one-element List is empty. The new `head` stays unproved, and this
run produces an Error. [Compare the five judgments](docs/static-checking-corpus.md#occurrence-typing-from-source)
for this sum, division that can fail, and a function accepting either
a List or a number. All five checks are optional.

### Compare two programs

Both programs print `1`. Predict what each checker will say before looking
at the results. First, call `identity` directly at two different types.

```racket
#lang attalambda

(def identity x = x)
(print (if (identity TRUE) (identity 1) 0))
```

Now pass the same function to `use-both`, which calls it through a parameter.

```racket
#lang attalambda

(def identity x = x)
(def use-both f = (if (f TRUE) (f 1) 0))
(print (use-both identity))
```

| How the function is used | `--check=simple` | `--check=hm` |
| --- | --- | --- |
| Directly by name | `FAIL` | `FULL PASS` |
| Through parameter `f` | `FAIL` | `FAIL` |

`simple` requires one type for the user definition `identity`. Using it on
`TRUE` fixes its input to `Bool`, which conflicts with the number `1` of type
`Rat`. Under `hm`, the definition gets the type `forall a. a -> a`. It
takes a value of any type and returns a value of that same type. Each
direct call can choose its own `a`. In the second program, both checkers
require every call to `f` inside `use-both` to agree on one input type.

<a id="try-system-f-from-source"></a>

### Try System F

What would it take to say that `f` itself works for every type? Give it
the type `(forall (a) (-> a a))`. Then choose the type of each call.
Save this as `use-both.attl`.

```lisp
#lang attalambda
(def identity =
  (type-lambda (a)
    (lambda ((: x a)) x)))
(def use-both (: f (forall (a) (-> a a))) =
  (if ((type-apply f Bool) TRUE)
      ((type-apply f Rat) 1)
      0))
(print (use-both identity))
```

From the extracted archive, run each command separately. From a
[registered checkout](#run-it-from-source), replace `./bin/attalambda`
with `racket runner/attalambda.rkt`.

```sh
./bin/attalambda --check=system-f use-both.attl
./bin/attalambda --check=hm use-both.attl
./bin/attalambda --check=simple use-both.attl
./bin/attalambda use-both.attl
```

System F checks all 19 expressions. It derives
`(-> (forall (a) (-> a a)) Rat)` for `use-both`. The other two reports
say `Input: erased`. They check the 16 expressions left after removing
the types and reject the second call through `f`. Running the program
prints `1` regardless of those verdicts.

For the opposite result, try `(print (identity 7))` after just the
`identity` definition. Both inference systems accept it. System F
requires `(print ((type-apply identity Rat) 7))`. Both versions print
`7`. See the [five forms](docs/design/system-f.md#five-forms) and
[comparison examples](docs/design/system-f.md#acceptance-examples).

## Run it from source

The checkout includes the five files for the
[interpreter and scope checker](#run-a-lambda-calculus-in-attalambda).
The archive includes these files as complete listings in its offline guide.
[PLAN.md](PLAN.md#current-work) records current development.

Use an isolated installation of **full Racket CS 9.3** with Expeditor
already installed. You need write access to its sources and compiled
caches. The [preparation step](tooling/patches/README.md) changes the
promise and editor sources in that installation. It preserves shared
lazy values after Ctrl+C and corrects source display, history and redraw.
Never apply it to a personal or system runtime. The install command
registers the checkout in the isolated environment's package registry.

These commands reproduce the release. For the fifth checker and learning
tool, replace `v0.12.0` with `milestone-occurrence-typing` in the clone command.

```sh
git clone --branch v0.12.0 https://github.com/kserrec/attalambda.git
cd attalambda
racket tooling/prepare-racket-runtime.rkt --apply
racket tooling/prepare-racket-runtime.rkt --check
raco pkg install --auto --name attalambda "$PWD"
racket runner/attalambda.rkt examples/hello.attl
```

The source suite uses corrected Racket CS 9.3 and Linux Python 3 for terminal
acceptance. Runtime dependencies are `base`, `lazy`, `expeditor-lib`, and
`syntax-color-lib`; tests also use `rackunit-lib` and `net-lib`. The maintained
Expeditor and lexer packages supply terminal editing and S-expression handling.
Their transitive Parser Tools and Option Contract packages are included in
the distribution notices. Python is test tooling only and is absent from the
standalone archive.

Start the source shell in a terminal with `racket runner/attalambda.rkt`.
Type expressions without `#lang attalambda`; use `:help` to list commands.
Definitions stay lazy, and expression results print as `=> 5`, `=> TRUE`, or
other canonical value displays. Use `:echo off` before evaluating raw functions:
their printing behavior is unspecified. `--repl` explicitly permits redirected
transcripts; `--no-history` disables persistent source history.

To run the complete test and structural-purity suite:

```sh
./run-all-tests.sh
```

## Try System Fω from source

Use the [source setup](#run-it-from-source) or replace
`racket runner/attalambda.rkt` with `./bin/attalambda` in the Linux archive.

### Choose a result type

Suppose you want to turn `7` into a one-element List or an Option.
System F can do this already. Save the following as `at-seven.attl`.

```lisp
#lang attalambda
(def at-seven =
  (type-lambda (b)
    (lambda ((: inject (-> Rat b))) (inject 7))))
(def singleton (: n Rat) = (list n))
(def present (: n Rat) = (some n))
(print ((type-apply at-seven (List Rat)) singleton))
(print ((type-apply at-seven (Option Rat)) present))
```

`at-seven` takes a function called `inject` and calls it on `7`.
The first caller chooses `(List Rat)` for `b` and supplies `singleton`.
The second chooses `(Option Rat)` and supplies `present`.

```sh
racket runner/attalambda.rkt --check=system-f at-seven.attl
racket runner/attalambda.rkt at-seven.attl
```

The check passes. Running prints `[7]SOME(7)`.

### Keep the same container

Now change the element type from `Rat` to `Bool`. Can we require the
callback to keep the *same* container, whichever one the caller chooses?
Save this as `transform.attl`.

```lisp
#lang attalambda
(def transform =
  (type-lambda ((: F (-> * *)))
    (lambda ((: change (-> (F Rat) (F Bool))) (: xs (F Rat)))
      (change xs))))
(def change (: xs (List Rat)) = (list (is-nil xs)))
(print ((type-apply transform List) change (list 7)))
```

A **kind** tells us how to use a type expression. A complete type like
`Rat` has kind `*`. The constructor `List` takes one complete type and
produces another, so its kind is `(-> * *)`. The binder `(: F (-> * *))`
lets us choose such a constructor once. Choosing `List` makes the
required callback type `(-> (List Rat) (List Bool))`.

```sh
racket runner/attalambda.rkt --check=system-f-omega transform.attl
racket runner/attalambda.rkt transform.attl
```

The check passes and the program prints `[FALSE]`. Now replace
`(list (is-nil xs))` with `(some (is-nil xs))` and try both commands
again. The checker points to `change` because it returns `(Option Bool)`.
Running the edited file prints `SOME(FALSE)`.

To try any column below, put its name after `--check=` in the checking
command. For example, `--check=simple` selects the first column.
The last column requires the occurrence typing branch.

| Program | `simple` | `hm` | `system-f` | `system-f-omega` | `occurrence` |
| --- | --- | --- | --- | --- | --- |
| `at-seven.attl` | Fail | Pass | Pass | Pass | Pass |
| `transform.attl` | Pass | Pass | Fail | Pass | Pass |
| Edited `transform.attl` | Pass | Pass | Fail | Fail | Pass |

After erasure, `simple` needs one result type for both uses of
`at-seven`. HM and occurrence can generalize it. All three inference systems accept the
edited callback because the erased code lets the input and output
types vary independently. System F rejects the constructor binder in
both versions. It can [check a fixed List version](docs/design/system-f-omega.md#where-the-extra-power-matters).
Fω lets one definition enforce the relationship for any such constructor.
See the [syntax and checking rules](docs/API.md#system-f-omega).

## Treat a program as data

Use the [source setup](#run-it-from-source).
At the shell, `(add 1 2)` computes 3. Put an apostrophe in front of the
call and `'(add 1 2)` gives `[SYMBOL("add"), 1, 2]`. Now you can inspect
the name and the arguments without adding anything.

A backquote lets you choose which pieces to compute. A comma inserts
one value and `,@` inserts the elements of a List.

```lisp
#lang attalambda
(def n = 2)
(print `(1 ,n ,@(list 3 4)))
```

This prints `[1, 2, 3, 4]` and passes every check. Putting the name
`add` into the same List would mix a Symbol with numbers. That List still
runs, but each checker requires a single element type. Try the
[recursive expression walker](docs/design/lisp-data.md#walking-a-mixed-tree)
to see how to replace a name in a nested call, then compare it with
a version every checker accepts. The [reference](docs/API.md#symbols-and-quotation)
covers quoting, templates and the six new operations on data.

## Define a new form

Use the [source setup](#run-it-from-source).
A macro is a rule for rewriting a call before the program runs. For
example, suppose you want to give one value a local name.

```lisp
#lang attalambda
(define-syntax bind-one
  (syntax-rules () ((_ (x value) body) (let ((x value)) body))))
(print (let ((x 20)) (bind-one (x (add x 1)) (add x 2))))
```

The pattern `(_ (x value) body)` takes a name, an expression and a body
from the call. The template puts them in a `let`. The first addition
uses the outer `x`, giving 21. The second uses the new `x`, giving 23.
Every checker accepts it. At the prompt, enter the same two forms without
the `#lang` line, then try `(bind-one (y 3) (mult y y))` to get `=> 9`.

What if the macro needs a temporary name of its own? Try the
[example with two names that coincide](docs/design/lisp.md#2-give-a-call-a-meaning)
or see the [macro reference](docs/API.md#hygienic-macros).

## Share a form across files

Use the [source setup](#run-it-from-source).
Save this library as `bindings.attl`.

```lisp
#lang attalambda
(module bindings
  (import)
  (export bind-one)
  (define-syntax bind-one
    (syntax-rules () ((_ (x value) body) (let ((x value)) body)))))
```

Save this entry as `main.attl`.

```lisp
#lang attalambda
(module main
  (import (bindings bind-one))
  (export answer)
  (def answer = (bind-one (y 3) (mult y y)))
  (print answer))
```

```sh
racket runner/attalambda.rkt --program main.attl bindings.attl
racket runner/attalambda.rkt --check=system-f --program main.attl bindings.attl
```

The first command prints `9`. The second checks both files and gives a
full pass. At the prompt, `:load-program "main.attl" "bindings.attl"`
runs the program and makes `answer` available. The import stays local
to the entry. Try [two clients of one library](docs/design/modules.md#four-files)
or [compare three checkers on a shared identity function](docs/design/lisp.md#sharing-during-checking).

## Run a lambda calculus in AttaLambda

Which argument does a function remember? The first term below returns
the outer `x`. The second uses a new binding for `x`.

```lisp
(((lambda (x) (lambda (y) x)) 42) 7)
(((lambda (x) (lambda (x) x)) 42) 7)
```

From the [source checkout](#run-it-from-source), run the interpreter
demo. Then send five lines to the scope checker.

```sh
racket runner/attalambda.rkt --program examples/lambda-demo.attl examples/lambda-interpreter.attl examples/lambda-terms.attl
printf '%s\n' '(lambda (x) x)' '(lambda (x) (x y))' '()' '7x' 'closed' | racket runner/attalambda.rkt --program examples/lambda-check.attl examples/lambda-line.attl examples/lambda-terms.attl
```

For the Linux archive, copy the five modules from
[Explore a lambda calculus](distribution/GETTING_STARTED.md.in#explore-a-lambda-calculus)
in the included guide into the extracted archive root. Run these
commands there.

```sh
./bin/attalambda --program lambda-demo.attl lambda-interpreter.attl lambda-terms.attl
printf '%s\n' '(lambda (x) x)' '(lambda (x) (x y))' '()' '7x' 'closed' | ./bin/attalambda --program lambda-check.attl lambda-line.attl lambda-terms.attl
```

The demo prints the first two lines. The scope checker prints the rest.

```text
42
7
closed
free y
invalid
invalid
free closed
```

The checker reads one [small S-expression](docs/design/practical-lisp.md#reading-a-line)
per line. It looks for the first unbound name without evaluating the
term. An empty List has the wrong shape and `7x` is a malformed token.
Even `closed` is a variable when supplied as input.

The interpreter checks the entire term before evaluating it on demand.
A closed term can still loop. Try [other terms at the prompt](docs/design/practical-lisp.md#run-the-interpreter)
and [compare the four released type reports](docs/design/practical-lisp.md#checking-the-interpreter).
Adding `--check` before `--program` checks the AttaLambda files and
leaves input unread. The type checkers see the quoted terms as data.
All five reject the mixed Lists in the demo, which still runs without
a checker. Occurrence agrees with HM on the scope checker too.

## What makes AttaLambda unusual?

- Every ordinary function is built from nested one-argument lambdas. Partial
  application follows naturally from that representation.
- Bool, List, Rat, Unit, Byte, Option, Map, Error, Result, Char, and String
  are all lambda-encoded values. Operations check their type tags at
  runtime.
- The one public number type is Rat: exact rationals stored as a reduced
  signed numerator over a positive denominator, with normalized binary digit
  Lists underneath instead of Church numerals. Arithmetic is exact, never
  grows with a unary encoding, and fractions like `-7/3` are ordinary
  literals.
- Errors are ordinary structured values. Expected computational failures use
  `Result`; contract and representation failures use `Error`.
- Output, standard-input lines, files, blocking TCP, and explicit
  process exit are available through one host boundary. Pure HTTP framing,
  parsing, response rendering, and routing sit above that boundary as ordinary
  language computation.
- Automated structural checks reject host computation, hidden privileged
  imports, non-unary lambdas, and unknown source locations in production
  paths.

`(exit 0)` reports successful completion and `(exit 1)` reports
unsuccessful completion. Only Rat 0 or 1 is accepted: another type returns
TypeMismatch Error; another Rat returns InvalidCount Error, without calling
the host. Pure AttaLambda chooses and validates the status; only the host
terminates the process. Exit prints nothing automatically and prevents later
effects. Without an exit call, normal completion remains status 0, even when
the program produces an Error or Result Err. Launcher failures keep their
separate statuses.

## Examples

The five standalone programs below use only public `#lang attalambda`
operations. The [two programs above](#run-a-lambda-calculus-in-attalambda)
use [five additional modules](docs/design/practical-lisp.md#five-modules).

| Example | What it does |
| --- | --- |
| [`hello.attl`](examples/hello.attl) | Prints a greeting. |
| [`stdout.attl`](examples/stdout.attl) | Exercises explicit standard output. |
| [`foundations.attl`](examples/foundations.attl) | Exercises exact rational arithmetic, Unit, Byte, Option, and Map end to end. |
| [`file-round-trip.attl`](examples/file-round-trip.attl) | Writes and reads back a file. |
| [`http-server.attl`](examples/http-server.attl) | Serves one request on an ephemeral loopback port, then exits. |

Run any example from a registered source checkout with:

```sh
racket runner/attalambda.rkt examples/hello.attl
```

AttaLambda does not sandbox programs. A program can use the same relevant
standard-output, filesystem, and network permissions as the Racket or
AttaLambda process that launched it, and can terminate its own process with
status 0 or 1. Inspect unfamiliar `.attl` files before running them. In
particular, `file-round-trip.attl` creates or replaces
`attalambda-round-trip.txt` in its current directory.

## Project status

Version 0.12.0 adds Lisp data, macros, modules and
[higher kinds](#try-system-fω-from-source).
[Occurrence typing](docs/design/occurrence-typing.md) is available
from source on `milestone-occurrence-typing` and is unreleased.
The default checker, runtime tags and pure lambda calculus remain in place.
The language also supports `list-case`, interactive use, file execution,
pure value renderers and generic `print` through the stdout boundary. See
[Value Rendering and Printing](docs/API.md#value-rendering-and-printing).
The purity rule against recursive module bindings continues to apply. Rat
remains the only public number type; Unit, Byte, Option, Map, and byte-based
file/TCP payloads retain their existing representations.
[`PLAN.md`](PLAN.md) records current work and
[indexes the completed plans](PLAN.md#historical-plans).
[`PLAN-ARCHIVE.md`](PLAN-ARCHIVE.md) covers the foundations through 0.3.0.

## Repository guide

| Path | Purpose |
| --- | --- |
| [`core/`](core) | Pure representations, raw algorithms, and strict typed operations. |
| [`effects/`](effects) | Pure requests and wrappers for output, line input, files, TCP, exit, and HTTP. |
| [`runtime/codec.rkt`](runtime/codec.rkt) | Deterministic conversion between lambda values and private host data. |
| [`runtime/host.rkt`](runtime/host.rkt) | The sole privileged `host`; start at `dispatch-request`. |
| [`lang/expander.rkt`](lang/expander.rkt) | Public exports, literal expansion, currying, and one-time host injection. |
| [`runner/attalambda.rkt`](runner/attalambda.rkt) | File/shell selection and sanitized launcher diagnostics. |
| [`runner/static/`](runner/static) | Private non-evaluating type inference, audited contracts, coverage, reports, and the optional checking command. |
| [`runner/repl.rkt`](runner/repl.rkt) | Commands, original-input handoff, echo, and history lifecycle. |
| [`runner/program.rkt`](runner/program.rkt) | Validates an explicit set of modules and resolves imports before expansion. |
| [`runner/session.rkt`](runner/session.rkt) | Checked entry modules, binding snapshots, loads, and resource ownership. |
| [`macros/`](macros) | The two trusted mechanical-expansion modules every production file compiles through. |
| [`readers/`](readers) | One-way human-readable observation used outside production computation. |
| [`tests/`](tests) | Behavioral, representation, error, laziness, and boundary tests. |
| [`tooling/`](tooling) | Purity, boundary, and distribution checks. |

For more detail:

- [`docs/API.md`](docs/API.md) describes the implemented public source API.
- [`ARCHITECTURE.md`](ARCHITECTURE.md) explains the layers and dependency
  direction.
- [`docs/specifications/`](docs/specifications/README.md) contains the three
  documents that define the language.
- [`docs/ACCEPTANCE.md`](docs/ACCEPTANCE.md) maps requirements to executable
  and structural evidence.
- [`docs/design/host-boundary.md`](docs/design/host-boundary.md) records the
  approved host protocol and its exact authority.
- [`AGENTS.md`](AGENTS.md) contains the implementation rules for contributors
  and coding agents.

## License

Copyright 2026 Kyle Serrecchia.

AttaLambda is available under the [Apache License 2.0](LICENSE). Self-contained
release archives include the applicable Racket runtime notices and license
texts.
