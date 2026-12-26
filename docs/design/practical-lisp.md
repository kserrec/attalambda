# A lambda calculus in AttaLambda

[Practical Lisp programs](../../PLAN.md#lisp-milestone-5--practical-lisp-programs)
starts with two questions. Does every name have a binding? When do we
need its value? The scope checker answers the first without running
the expression. The interpreter checks scope and then evaluates a
closed expression on demand.

**Available on `milestone-practical-lisp`.** The
[term library](../../examples/lambda-terms.attl),
[interpreter](../../examples/lambda-interpreter.attl),
[demo](../../examples/lambda-demo.attl), [line parser](#try-the-line-parser)
and [command-line utility](#check-terms-from-standard-input)
are written in AttaLambda. The published
0.11.0 command predates quotation and modules. Use the source commands
below or the [offline lesson](#use-the-linux-build).

## Check terms from standard input

From a [prepared checkout](../../README.md#run-it-from-source), run
the utility with its two libraries. Each line is a separate term.

```sh
printf '%s\n' '(lambda (x) x)' '(lambda (x) (x y))' '()' '7x' 'closed' | racket runner/attalambda.rkt --program examples/lambda-check.attl examples/lambda-line.attl examples/lambda-terms.attl
```

```text
closed
free y
invalid
invalid
free closed
```

The first function binds its only variable. The second leaves `y`
free. The next two lines fail for different reasons. An empty List
has the wrong shape for a term, and `7x` is an invalid token. The
last line contains a variable named `closed`. Nothing binds it.

This command checks **scope**. It never evaluates a term. Even
`((lambda (x) (x x)) (lambda (x) (x x)))` produces `closed` and
the utility continues. The [line format](#reading-a-line) accepts
only a subset of the data the interpreter can take. Adding a
[static checker](#checking-the-utility) checks the utility itself
and leaves its input unread.

See the [startup, throughput and memory measurements](practical-lisp-measurements.md)
and [examples for library authors](practical-lisp-assessment.md).
For long streams, the utility releases earlier input Strings but keeps
[one more delayed call per line](practical-lisp-measurements.md#what-stays-live-between-lines)
in the measured runs.

## Run the interpreter

From the root of a [prepared checkout](../../README.md#run-it-from-source)
of `milestone-practical-lisp`, run the demo with its two libraries.

```sh
racket runner/attalambda.rkt --program examples/lambda-demo.attl examples/lambda-interpreter.attl examples/lambda-terms.attl
```

It prints two answers.

```text
42
7
```

All four optional checks report FAIL for this demo. For example,
on line 14 of [the entry](../../examples/lambda-demo.attl#L14), the
quoted `lambda` is a Symbol and its binder `(x)` is a List. The checkers
require a single element type. The [comparison](#checking-the-interpreter)
separates these conflicts from the ones inside the libraries.
An unchecked run can still interpret the data.

To try other terms, start the shell in the same directory.

```sh
racket runner/attalambda.rkt
```

At the prompt, load the program. This runs the demo again and makes
its `run-term` function available.

```text
:load-program "examples/lambda-demo.attl" "examples/lambda-terms.attl" "examples/lambda-interpreter.attl"
```

| Try at the prompt | Result | Reason |
| --- | --- | --- |
| `(run-term '((lambda (x) x) "hello"))` | `"hello"` | The identity function returns its argument. |
| `(run-term '(lambda (x) x))` | `SYMBOL("function")` | The answer is a function. Apply it inside the quotation to use it. |
| `(run-term '(print "quiet"))` | `[SYMBOL("free"), SYMBOL("print")]` | The guest has no built-in `print`. |
| `(run-term '(u ()))` | `[SYMBOL("invalid"), [2]]` | The second element is an empty List. Shape checking comes first. |
| `(run-term '((1 2) 3))` | `[SYMBOL("stuck")]` | The inner application tries to call a number. |

Use `:names` to see the one exported name. Loading the same program
again replaces it. `:reset` clears the session and `:quit` leaves the shell.

## Use the Linux build

Use a build of `milestone-practical-lisp` with the
[offline lesson](../../distribution/GETTING_STARTED.md.in#explore-a-lambda-calculus)
in `GETTING_STARTED.md`. The version string alone cannot distinguish
this candidate from the older release. Check the source revision in
`BUILD-MANIFEST.txt`.

Save the five module blocks from that guide in the extracted archive
root. Keep their filenames and the first line of each block. From that
directory, run these commands.

```sh
./bin/attalambda --program lambda-demo.attl lambda-interpreter.attl lambda-terms.attl
printf '%s\n' '(lambda (x) x)' '(lambda (x) (x y))' '()' '7x' 'closed' | ./bin/attalambda --program lambda-check.attl lambda-line.attl lambda-terms.attl
```

Expect the same two [demo answers](#run-the-interpreter) and five
[scope replies](#check-terms-from-standard-input) shown above. To use
the same shell examples, start `./bin/attalambda --repl --no-history`
and omit the `examples/` prefix from each filename.

```text
:load-program "lambda-demo.attl" "lambda-interpreter.attl" "lambda-terms.attl"
(run-term '((lambda (x) 42) (1 2)))
(run-term '((lambda (x) x) (1 2)))
:quit
```

Loading prints `42` and `7`. The two expressions give `=> 42` and
`=> [SYMBOL("stuck")]`. Both operands have valid syntax. Only the
second function needs the value of `(1 2)`. Compare this with
the [inspection rules](#inspection-precedes-evaluation).

## Try the scope checker

Save this entry as `inspect.attl` in a
[prepared source checkout](../../README.md#run-it-from-source).

```lisp
#lang attalambda
(module inspect
  (import (lambda-terms inspect-term))
  (export)
  (print (inspect-term '(lambda (x) (x y)))))
```

```sh
racket runner/attalambda.rkt --program inspect.attl examples/lambda-terms.attl
```

The result is `[SYMBOL("free"), SYMBOL("y")]`. The lambda binds `x`.
Nothing binds `y`. Replace the whole quotation with `'y` and the
answer stays the same. The optional checks of these programs differ.
Place the checker flag before `--program`.

| Quoted input | `--check=simple` and `--check=hm` | `--check=system-f` and `--check=system-f-omega` |
| --- | --- | --- |
| `'(lambda (x) (x y))` | FAIL | FAIL |
| `'y` | FAIL | PARTIAL |

All four find conflicts in the first quotation. Its List contains a
Symbol and two Lists. With just `'y`, those conflicts disappear.
Inference still finds incompatible uses inside the library. For
example, `term-case` handles both Lists and Symbols, and tag tests
do not narrow static types. The explicit systems report missing
annotations and type arguments. Neither report says whether the
guest has a free name. Both unchecked runs answer that question.

## Try the line parser

The [parser](../../examples/lambda-line.attl) turns a String into
the same kind of data you can write with `quote`. For example, save
this as `line-demo.attl` in a [prepared checkout](../../README.md#run-it-from-source).

```lisp
#lang attalambda
(module line-demo
  (import (lambda-line parse-line))
  (export)
  (def blank u = (stdout "blank"))
  (def malformed u = (stdout "malformed"))
  (parse-line "((lambda(x)x)007)" blank malformed print))
```

```sh
racket runner/attalambda.rkt --program line-demo.attl examples/lambda-line.attl
```

The parser calls exactly one of the three functions after the String.
Here it passes the tree to `print`.

```text
[[SYMBOL("lambda"), [SYMBOL("x")], SYMBOL("x")], 7]
```

This is the tree for `'((lambda (x) x) 7)`. The parentheses separate
adjacent tokens and the digits `007` denote the number `7`. To check
the tree for free names, save this second client as `line-scope.attl`.

```lisp
#lang attalambda
(module line-scope
  (import (lambda-line parse-line) (lambda-terms inspect-term))
  (export)
  (def reject u = (exit 1))
  (print (parse-line "((lambda(x)x)007)" reject reject inspect-term)))
```

```sh
racket runner/attalambda.rkt --program line-scope.attl examples/lambda-line.attl examples/lambda-terms.attl
```

It prints `SYMBOL("closed")`. Changing the input to `"()"` gives
`[SYMBOL("invalid"), []]`. The parser can build an empty List, but
the [guest grammar](#what-counts-as-a-term) has no empty expression.
With `"7x"` the parser rejects the entire token and this client exits
with status 1 before calling `inspect-term`. See the [line examples](#reading-a-line)
and [checker results](#checking-the-line-parser).

## Which x?

The demo's `run-term` wrapper makes these two calls to `interpret`.

```lisp
(interpret (quote (((lambda (x) (lambda (y) x)) 42) 7)))
(interpret (quote (((lambda (x) (lambda (x) x)) 42) 7)))
```

The expression inside `quote` is the **guest term**. AttaLambda builds
a List. The guest's `lambda` and `x` are Symbols. Only `interpret` gives
them meaning as code. Both terms are closed, meaning every variable
occurrence has a binder in scope.

1. In both calls, applying the outer function binds `x` to the delayed
   argument `42`. The inner function remembers this environment. A
   function together with the bindings it remembers is a **closure**.
2. In the first call, applying that closure adds `y` bound to `7`.
   Looking up `x` skips `y` and finds the outer binding. The result is
   `42`. Nothing asks for the value of `y`.
3. In the second call, the new parameter is also named `x`. Looking
   up `x` stops at the new binding. The result is `7`. Nothing asks
   for the outer argument.

Choosing a **fresh name** for a binder and renaming every occurrence
it binds preserves the result. For instance, replacing the inner `y`
with `z` still gives `42`. Replacing it with `x` captures the body's
reference to the outer `x`. That changes which argument the body uses.

## What counts as a term

The pure part has three forms. Names compare by `symbol-eq`, including
case and the exact bytes of non-ASCII names. Start with no bindings.

| Form | Meaning |
| --- | --- |
| `x` | A Symbol other than `lambda`. Look for the nearest enclosing binder of that name. |
| `(lambda (x) body)` | Bind one name in one body. The binder obeys the same name rule. |
| `(f x)` | Apply one term to one argument. Write two applications as `((f x) y)`. |

There are no predeclared guest names. `TRUE`, `NIL`, `quote`, `print`
and `type-apply` are variables. A List beginning with `lambda` always
attempts an abstraction. An empty List or a one-element List is never
a term. The singleton in binder position is part of the syntax.

For demonstrations we also accept the literal leaves of
[quoted data](../API.md#symbols-and-quotation). A Rat, String or ASCII
Char passes through unchanged. Guest code cannot inspect it or do
arithmetic. A demanded attempt to call it gives `(stuck)`. To try the
selectors above with just functions, give each the two selectors
themselves, in order. Both results are closures. Apply each to `42`
and `7` inside the guest to observe which closure it returned.

### Inspection precedes evaluation

1. Check the **whole shape** before resolving any names. Visit each
   parent before its children, left to right. Check an abstraction's
   length, binder and body in that order. Stop at the first bad shape.
   Return `(invalid path)`. A path is a List of one-based positions in
   the original data from the root, counting the `lambda` marker too.
   A wrong length blames the List itself. A bad binder name blames
   the element inside the binder List. The root path is `()`.
2. Walk the valid tree in source order. Extend scope only for the body
   of an abstraction. Both sides of an application see the same incoming
   scope. Return `(free name)` at the first unbound occurrence, otherwise
   the Symbol `closed`. Even unused arguments and function bodies count.
3. Only the interpreter continues, and only on `closed`. It returns an
   inspection diagnosis unchanged. All diagnoses are ordinary data.
   For example, `(free x)` denotes a List of two Symbols. It renders as
   `[SYMBOL("free"), SYMBOL("x")]`. AttaLambda contract Errors and
   I/O failures keep their own meanings.

### Evaluation on demand

* A variable uses its stored binding. A literal is already a value.
  A lambda creates a closure without evaluating its body.
* Evaluate the operator of an application first. A literal or an
  already stuck operator makes the application stuck without touching
  its operand.
* For a closure, bind the operand computation once with a lazy `let`
  in the **caller's** environment. Extend the **closure's** environment
  with that binding and evaluate the body. All uses of this parameter
  in this call share the result. A new call gets a fresh binding.
* Stop when the outer result is known. Return the literal, the Symbol
  `function` or the List `(stuck)`. Do this conversion only at the
  public boundary. A closure needed by another application must still
  be callable. A demanded computation can also run forever.

The interpreter represents an environment as a function of a name. Each extension
answers for its own name and otherwise asks the preceding environment.
Scope checking needs only membership. Evaluation stores delayed values.
An internal value is a function that selects one of three cases.
A literal passes its data to the first handler. A closure passes a
callable function to the second. A stuck value selects the third
alternative. Only `observe` converts the final answer to printable
data. No raw function needs a tag or enters a tagged container.
The public input is finite quoted data, subject to the existing
[function restriction](../API.md#value-rendering-and-printing).

### How often does an argument run?

Try this at the prompt after [loading the demo](#run-the-interpreter).

```lisp
(run-term '((lambda (f) (f (f 42))) ((lambda (g) g) (lambda (z) z))))
```

The argument to the outer function computes the identity function.
The body calls that function twice. Both calls use the same value of
`f`. Getting `42` alone cannot tell us whether the argument ran once
or twice.

The [evaluation tests](../../tests/lambda-evaluation-test.rkt) compare
the expanded `let` with one unary lambda application. A temporary copy
prints `!` when evaluation of the compound argument begins. It checks
the write's Result before continuing. Reading the quotation and looking
up a name produce no markers.

| Use of that argument | Interpreter with tracing | Copy that recomputes on lookup |
| --- | --- | --- |
| Ignored | `42` | `42` |
| One binding used twice | `!42` | `!!42` |
| Two separate bindings, both used | `!!42` | `!!42` |

The same tests compare 25 closed terms directly and through `interpret`.
Eleven examples cover renaming, capture, functions returning functions
and lazy arguments. The remaining 14 use every sequence of three
binders named `x` or `y`, returning each distinct name in scope.
Applying them to `42`, `7` and `9` distinguishes the three bindings.
All 25 pairs agreed.

### How would a mistake show up?

The [same tests](../../tests/lambda-evaluation-test.rkt) run three
deliberately altered copies in temporary directories. Each must load,
run and give the predicted different answer. A timeout cannot pass.

| Change to the copy | Term | Original | Altered |
| --- | --- | --- | --- |
| Resolve the body in the caller's environment | `((lambda (x) ((lambda (f) ((lambda (x) (f 7)) 9)) (lambda (y) x))) 42)` | `42` | `9` |
| Force the operand before entering the body | `((lambda (x) 42) (1 2))` | `42` | `(stuck)` |
| Skip the operand during shape checking | `((lambda (x) 42) ())` | `(invalid (2))` | `42` |

## Five modules

Use the file stem as the module name under `examples/`. Each file
starts with `#lang attalambda`. Supply the entry first and exactly its
reachable libraries, following the [module rules](modules.md#choosing-sources).

| Module | Imports from these examples | Exports |
| --- | --- | --- |
| [`lambda-terms`](../../examples/lambda-terms.attl) | None | `term-case`, `inspect-term` |
| [`lambda-interpreter`](../../examples/lambda-interpreter.attl) | Both exports of `lambda-terms` | `interpret` |
| [`lambda-demo`](../../examples/lambda-demo.attl) | `interpret` | Its own `run-term` wrapper |
| [`lambda-line`](../../examples/lambda-line.attl) | None | `parse-line` |
| [`lambda-check`](../../examples/lambda-check.attl) | `parse-line` and `inspect-term` | None |

`(term-case datum variable literal abstraction application malformed)`
examines one level. Call just one handler with the name, literal,
name and body, operator and operand, or local error path respectively.
Pass children as data. Guard List operations with `is-list` and use
`list-case` before taking elements. Test `is-symbol` before comparing
names. Collect positions in reverse during descent and reverse once
on failure. Keep the syntax, scope and evaluation walks independent.
Each can pass a callback containing its own `rec` reference to
`term-case`. No top-level definitions depend on one another cyclically.

`(inspect-term datum)` performs the two inspection passes. Each walk
returns `NONE` on success or wraps its first problem with `some`.
In either walk, `first-problem` skips the operand if the operator
already gave a diagnosis. Only a successful shape check starts
scope checking.

`(interpret datum)` calls `inspect-term` once before evaluation. Only
the demo prints the two results, exactly `42\n7\n`. It checks each
write and exits with status 1 if either fails. Its local definition
`(def run-term term = (interpret term))` makes one name available
after `:load-program`. No import is re-exported.

`(parse-line line blank malformed parsed)` calls just one handler.
Pass `UNIT` to either of the first two or the constructed datum to the
third. This keeps the Symbols `closed`, `free` and `invalid` available
as input names. Only `lambda-check` reads lines and writes verdicts.
It imports no evaluator.

Both programs use ordinary applications, bindings and existing
[fixed-point recursion](../specifications/02-type-tags-and-absolute-lambda-purity.md#recursive-definitions-amendment-2026-09-07).
The [computational boundary](../../ARCHITECTURE.md#computational-boundary)
stays the same. AttaLambda erases static syntax and expands computation
to variables, unary lambdas and application. Racket still supplies lazy
evaluation. Only the existing host performs effects. No specification
amendment, native evaluator, new syntax or checker change is needed.
The interpreter runs the small guest language. Running AttaLambda
itself remains a separate [self-hosting experiment](../../PLAN.md#what-would-count-as-self-hosting).

## Expected behavior of the clients

The [I2 shape cases](../../PLAN.md#phase-i2--recognize-terms-and-resolve-names)
and [I4 evaluation cases](../../PLAN.md#phase-i4--establish-the-evaluation-and-typing-examples)
are part of this design. Each fixture uses the written datum inside a
single outer `quote`. Expansion preserves every inner name, including
type syntax. No guest operation runs during expansion or checking.

### Where inspection stops

Compare these cases in order. The outer file is valid in all of them.

| Guest datum | `inspect-term` | `interpret` | Why |
| --- | --- | --- | --- |
| `(u ())` | `(invalid (2))` | Same diagnosis | Shape wins even though `u` appears first. |
| `(lambda (x) (x ()))` | `(invalid (3 2))` | Same diagnosis | Paths follow the written Lists. |
| `(lambda (x) y)` | `(free y)` | Same diagnosis | Inspection goes inside a lambda. |
| `((lambda (x) 42) missing)` | `(free missing)` | Same diagnosis | Inspection visits even an ignored operand. |
| `((lambda (x) 42) (1 2))` | `closed` | `42` | A valid but unused call stays unevaluated. |
| `((lambda (x) x) (1 2))` | `closed` | `(stuck)` | Only here does the body demand that call. |
| `(print "quiet")` | `(free print)` | Same diagnosis | No host function is called. |
| `(type-apply id Rat)` | `(invalid ())` | Same diagnosis | It is a three-element guest List. |

The two [opening examples](#which-x) are closed. So is
`((lambda (x) (x x)) (lambda (x) (x x)))`. The latter applies a
function to itself and reproduces the same application. Inspection
finishes. A constant function can ignore it, and a closure can delay
it. Evaluating it directly repeats the same reduction forever.
The [terminal test](../../tests/interactive_pty.py) waits for demand in
an isolated shell, interrupts it with Ctrl+C and then uses the same
`run-term` binding to obtain `42`. The deadline bounds the test.
The reduction explains why the term loops.

### Reading a line

`parse-line` takes one String of bytes in a small S-expression format.
The [line input contract](../API.md#terminal-line-input) removes the
line ending before the call. Every call starts with an empty stack.
The format has no syntax for strings, comments, quotation or escapes.

* Only ASCII space, tab and parentheses delimit tokens. Classify the
  entire token. Accept an ASCII letter followed by letters, digits or
  hyphens, or one or more decimal digits. Use `make-symbol` for names.
  Accumulate a number from left to right with exact Rat arithmetic.
  `007` means `7`. Reject `7x`, `-1`, quotes, comments and non-ASCII bytes.
* Push a new unfinished List at each opening parenthesis. Accumulate
  children in reverse and restore source order on closing. Require one
  complete datum with no unmatched delimiters, unfinished Lists or extra
  tokens. `((lambda(x)x)7)` and `((lambda (x) x) 7)` give the same tree.
  `()` is a complete datum that fails **inspection**.

Here the first column uses AttaLambda String literals. The second
shows which handler receives which value. Only a parsed datum can
go on to `inspect-term`.

| Line | Handler call | Inspection |
| --- | --- | --- |
| `""`, `" \t "` | `(blank UNIT)` | Skipped |
| `" 007 "` | `(parsed 7)` | `closed` |
| `"Ab-09"` | `(parsed 'Ab-09)` | `(free Ab-09)` |
| `"closed"` | `(parsed 'closed)` | `(free closed)` |
| `"((lambda(x)x)7)"` | `(parsed '((lambda (x) x) 7))` | `closed` |
| `"(lambda (x) X)"` | `(parsed '(lambda (x) X))` | `(free X)` |
| `"()"` | `(parsed '())` | `(invalid ())` |
| `"(u ())"` | `(parsed '(u ()))` | `(invalid (2))` |
| `"a b"`, `"()()"`, `"("`, `")"` | `(malformed UNIT)` | Skipped |
| `"7x"`, `"-1"`, `"'x"`, `"x;note"`, `"λ"` | `(malformed UNIT)` | Skipped |

The [parser tests](../../tests/lambda-line-test.rkt) compare both
the tree and its scope report with hand-written quotations. They
also check 64 nested applications. Each `(` saves the current
siblings on a stack. Each `)` restores their parent. An unfinished
List on one line cannot consume a closing parenthesis from the next.

### Checking the line parser

Try the [two clients](#try-the-line-parser) with a checker flag before
`--program`. Both run successfully unchecked. The fractions below
count fully checked expressions across the entry and its libraries.
Plain `--check` gave the same report and exit status as `--check=hm`.

| Entry | Simple | HM | System F and Fω |
| --- | --- | --- | --- |
| `line-demo.attl` | FAIL 200/302 | FAIL 200/302 | PARTIAL 44/302 |
| `line-scope.attl` | FAIL 387/530 | FAIL 389/530 | PARTIAL 61/530 |

* Simple and HM assign one argument type to the `accept` function in
  [`classify`](../../examples/lambda-line.attl#L26). The name branch
  passes a Symbol. The number branch passes a Rat at 34:19, causing
  a conflict. [Closing a List](../../examples/lambda-line.attl#L59)
  adds it as a child to another List. Both systems report a need for
  a recursive type at 59:15 and 59:48. The second client also includes
  the [scope checker's conflicts](#checking-the-interpreter).
* System F and Fω leave obligations open. For instance, the parameter
  of `whitespace?` at 12:19 lacks a type annotation, and `print` in
  each entry lacks a type argument. PARTIAL gives no assurance that
  supplying these types would resolve every obligation.
* All four systems leave the possible Error from `make-byte` unproved,
  starting at 8:26. The constants here are all in range. The second
  client also uses `exit` at 5:19, whose contract allows an Error for
  an unsupported status.

### Line endings and failures

The [utility](../../examples/lambda-check.attl) skips blank lines.
Each other line gets one response ending in LF. A sender keeping a
pipe open can wait for that response after LF or CRLF. A lone CR may
require the next byte or EOF. A final unterminated line gets one
response. An empty stream gets none. See the [exact byte transcript](../../PLAN.md#phase-i6--run-the-utility-and-measure-practical-use).

End of input returns `Ok(NONE)` and the utility exits with status 0,
even if some terms were invalid. It checks the Result of every read
before unwrapping it and of every write before requesting more input.
A failed read or write ends the program with status 1.

### Predictions and results

A check covers the complete linked program, including private helpers.
The utility's input lines are unavailable to every checker. Checking
a client of `interpret` can reveal a type conflict in the data it
constructs. It cannot derive a guest typing judgment.

| Planned check | Prediction for `simple`, `hm`, `system-f` and `system-f-omega` |
| --- | --- |
| Demo with the opening quotations | FAIL. The quoted abstractions mix a Symbol with a List. |
| Utility with a direct choice between `closed` and a diagnosis List | FAIL. A Symbol and a List cannot share one result type in that conditional. |
| Each with plain `--check` | Same report and status as `--check=hm`. |

These I1 predictions concern particular source expressions. The
[I2 library](#try-the-scope-checker) now selects results through
`option-case`. With just a quoted name the explicit systems report
PARTIAL for the client, with no conflict between the two answers.
The [I4 results](#checking-the-interpreter) confirm the demo prediction.
The [utility results](#checking-the-utility) show the effect of using
the shared library and returning text for every diagnosis.

## Experiments on the existing language

On 2026-12-25 UTC we compared the source launcher at `6a5e9d0` on
corrected Racket CS 9.3 with the [reviewed Linux build](../../PLAN.md#review-of-system-f-omega)
from `d3b10b7`. Only `PLAN.md` differs between those revisions.
The temporary clients exercise the building blocks. They contain
no guest evaluator.

We ran each of the 19 cases once unchecked and once under each of
`--check=simple`, `--check=hm`, `--check=system-f`, `--check=system-f-omega`
and `--check`. All 114 invocations per launcher agreed on stdout, stderr
and exit status. Default checking matched HM throughout. The 95 checks
included 33 full passes, 17 failing reports, 35 partial reports and 10
invalid-source rejections.

### Passing functions and inspecting data

Save this library as `helpers.attl`. `extend` adds a binding by returning
a function of the remaining argument `query`. `classify` passes its
own recursive call to `list-case`. `kind` only examines one datum.

```lisp
#lang attalambda
(module helpers
  (import)
  (export extend classify choose)
  (def extend prior name value query =
    (if (symbol-eq name query) value (prior query)))
  (def kind d =
    (if (is-list d)
        (list-case d (lambda (h t) 'nonempty) 'empty)
        (if (is-symbol d) 'name 'literal)))
  (rec classify xs =
    (list-case xs (lambda (h t) (cons (kind h) (classify t))) NIL))
  (def choose xs yes no =
    (list-case xs (lambda (h t) yes) no)))
```

Save this entry as `probe.attl`. The lookup fallback `0` is just a
test value. The guest language rejects free names before evaluation.
The write in `marked` must succeed before the identity function can
be returned. Its letter tells us whether that computation was demanded.

```lisp
#lang attalambda
(module probe
  (import (helpers extend classify choose))
  (export)
  (def show v = (if (is-ok (print v)) UNIT (exit 1)))
  (def outer = (extend (lambda (q) 0) 'x 42))
  (def saved = (extend outer 'get (lambda (z) (outer 'x))))
  (def inner = (extend saved 'x 7))
  (def marked label =
    (if (is-ok (stdout label)) (lambda (x) x) (exit 1)))
  (def twice f = (f (f 42)))
  (show (classify '(TRUE () (x) 1/2 "x" #\x)))
  (show (list ((inner 'get) UNIT) (inner 'x) (inner 'X)))
  (show ((lambda (unused) 7) (marked "X")))
  (show (twice (choose '(x) (marked "A") (marked "X"))))
  (show (twice (choose '() (marked "X") (marked "B"))))
  (show (let ((f (marked "C"))) (f (f 42))))
  (show ((marked "D") ((marked "D") 42))))
```

With the two temporary files in the
[prepared source root](../../README.md#run-it-from-source), run

```sh
racket runner/attalambda.rkt --program probe.attl helpers.attl
```

Both launchers returned status 0 with this output and no final newline.

```text
[SYMBOL("name"), SYMBOL("empty"), SYMBOL("nonempty"), SYMBOL("literal"), SYMBOL("literal"), SYMBOL("literal")][42, 7, 0]7A42B42C42DD42
```

* The first List separates quoted names, empty and nonempty Lists and
  the three literal kinds. The second shows a captured `42`, a local
  `7` and the fallback for uppercase `X`.
* The unused argument and unchosen branches emit no `X`. Each selected
  function is used twice but emits only one `A` or `B`. One lazy `let`
  emits `C` once. Two written applications of `marked` emit `D` twice.
* All four checks fail with status 1 on the deliberately mixed List
  at line 12. Inference also objects at line 7 to extending a numeric
  environment with a function. Keeping functions out of tagged data
  at runtime does not give each lookup a single static type.

### Sharing across lookups

Save this second entry as `lookup.attl` and use it in place of
`probe.attl`. Here the environment stores a delayed function that
passes another function to its caller. Only numbers reach `print`.

```lisp
#lang attalambda
(module lookup
  (import (helpers extend))
  (export)
  (def make-entry label =
    (if (is-ok (stdout label))
        (lambda (use) (use (lambda (x) x)))
        (exit 1)))
  (def observe entry = (entry (lambda (f) f)))
  (def frame label =
    (let ((value (make-entry label)))
      (extend (lambda (name) (make-entry "X")) 'f value)))
  (def shared = (frame "S"))
  (def shadow = (extend shared 'f (make-entry "T")))
  (print ((observe (shared 'f)) ((observe (shared 'f)) 42)))
  (print ((observe (shadow 'f)) 7))
  (print ((observe ((frame "U") 'f)) ((observe ((frame "U") 'f)) 42))))
```

Both runs gave `S42T7UU42` with status 0. The two lookups of a shared
binding emitted one `S`. Shadowing it emitted `T`. Two independent
calls to `frame` emitted two copies of `U`. No fallback ran. This tests
the storage technique. [I4](#how-often-does-an-argument-run) also
measured demand in the interpreter.

All four systems reported PARTIAL for `lookup.attl`. The two inference
systems report `UNREPRESENTED_ERROR_ALTERNATIVE` at line 8, column 9
for `exit`. The explicit systems also lack parameter annotations.
A partial check does not prevent an unchecked run.

### Direct programs and quoted data

The [four comparison files](../../PLAN.md#one-computation-four-checks)
use the exact line breaks shown, with `#lang attalambda` alone on line
one. Use `'` before the argument of `print` in the fourth file.
Here are the source results. Fractions count fully checked source
expressions. The statuses for FULL PASS, FAIL and PARTIAL are 0, 1
and 2, respectively. All four unchecked runs succeeded with status 0.

| File | Output | Simple and HM | System F and Fω |
| --- | --- | --- | --- |
| Plain | `42` | PARTIAL 6/11 | PARTIAL 1/11 |
| Polymorphic | `42` | PARTIAL 6/11 | FULL PASS 14/14 |
| Wrong instantiation | `42` | PARTIAL 6/11 | FAIL 7/14 |
| Quoted | List below | FAIL 1/3 | FAIL 0/3 |

```text
[[[SYMBOL("lambda"), [SYMBOL("x")], [SYMBOL("x"), SYMBOL("x")]], [SYMBOL("lambda"), [SYMBOL("y")], SYMBOL("y")]], 42]
```

Why can the same call `(x x)` get three verdicts?

* **Simple and HM** assign the lambda parameter `x` one type throughout
  its body. Call that type `A`. The argument has type `A`, so the
  function must have type `(-> A B)` for some result type `B`. Both
  occurrences are `x`, so `A` would have to contain itself. These
  checkers erase the annotations before inference. They leave this
  obligation open as `RECURSIVE_TYPE_REQUIRED` in all three files, at
  2:21 in the plain file and 5:8 in both annotated files.
* **System F and Fω** lack the plain lambdas' parameter types at 2:18
  and 2:37. In the second file, `x` has type `(forall (a) (-> a a))`.
  Call this type `I`. Using `I` as the type argument of the first `x`
  gives it type `(-> I I)`. It can now take the second `x` and return
  a value of type `I`. The outer `type-apply` selects `Rat`, so the
  resulting function can take `42`. This works in System F already.
  The example uses no higher-kinded type operators.
* **Changing the inner type argument to `Rat`** gives the first `x`
  type `(-> Rat Rat)`. The second still has type `I`. Both explicit
  systems report `TYPE_CONFLICT` at 5:28. All three programs erase to
  the same computation and still print `42`.

The fourth file conflicts at line 2, columns 18, 22 and 37 because
elements of a List disagree. The explicit systems also report a missing
type argument to `print` at line 2, column 1 in every file except the
polymorphic success. Columns start at zero.

### Controls for reading, checking and running

* Leave the last parenthesis off `(print '(x y z))`. Reading fails at
  line 2, column 0. In `(print (quote x y))` the delimiters are fine
  but the outer `quote` has two operands. Syntax validation fails at
  line 2, column 7. Both cases produce status 65, no program output
  and no completed report, even with a checker selected.
* `(print '(x y z))` prints `[SYMBOL("x"), SYMBOL("y"), SYMBOL("z")]`.
  All four checks pass, 3/3. This valid List would fail the guest's
  binary application rule. `(print '(free x))` also passes all four
  and prints `[SYMBOL("free"), SYMBOL("x")]`.
* Each of the next program's branches alone contains valid data.
  Together they illustrate why the scope result can run
  yet fail checking. It prints `SYMBOL("closed")`. Every checker reports
  a conflict at line 2, column 30. Inference checks 6/10 expressions,
  the explicit systems 4/10.

```lisp
#lang attalambda
(def choose b = (if b 'closed '(free x)))
(print (choose TRUE))
```

Finally, put each **unquoted** term below inside `print` in its own
file. These are direct controls for [I4](../../PLAN.md#phase-i4--establish-the-evaluation-and-typing-examples).
All runs exited 0. The explicit systems lack lambda annotations
throughout. Inference also needs recursive types in the ignored loop.

| Direct term | Output | Simple and HM | System F and Fω | Missing parameter types on line 2, by column |
| --- | --- | --- | --- | --- |
| Both opening terms | `42`, `7` | FULL PASS 9/9 | PARTIAL 2/9 | 18, 30 |
| Each selector given both selectors, then `42` and `7` | `42`, `7` | FULL PASS 17/17 | PARTIAL 2/17 | 20, 32, 48, 60, 77, 89 |
| Caller’s binding | `7` | FULL PASS 15/15 | PARTIAL 2/15 | 17, 30, 43, 66 |
| Closure’s binding | `42` | FULL PASS 15/15 | PARTIAL 3/15 | 17, 30, 43, 66 |
| Shared identity argument | `42` | FULL PASS 14/14 | PARTIAL 1/14 | 17, 42, 57 |
| Constant function applied to the loop | `42` | PARTIAL 7/14 | PARTIAL 1/14 | 17, 34, 53 |

The [terms](../../tests/lambda-evaluation-test.rkt) use one space between
elements. Each file has just `#lang attalambda` and a single line of code.
Both explicit systems also lack the type argument for `print` at 2:1.
The last row makes the difference between checking and running visible.
Simple and HM check both occurrences of `(x x)` at 2:37 and 2:56. Each
needs a recursive type. Running the program never demands either one.

## Checking the interpreter

Compare the [direct programs](#direct-programs-and-quoted-data) with
this client. Save it as `client.attl` alongside the `examples` directory.

```lisp
#lang attalambda
(module client (import (lambda-interpreter interpret)) (export)
  (print (interpret '(((lambda (x) (x x)) (lambda (y) y)) 42))))
```

```sh
racket runner/attalambda.rkt --program client.attl examples/lambda-interpreter.attl examples/lambda-terms.attl
racket runner/attalambda.rkt --check=system-f --program client.attl examples/lambda-interpreter.attl examples/lambda-terms.attl
```

The run prints `42`. The check reports FAIL. It checks the code that
builds and interprets a List. It assigns no type to the guest program.
Replace just the argument of `interpret` to try the next two rows.
The last row uses the [demo](#run-the-interpreter) as the entry file.

| Argument or entry | Unchecked output | Simple | HM | System F and Fω |
| --- | --- | --- | --- | --- |
| Quotation above | `42` | FAIL 245/312 | FAIL 247/312 | FAIL 25/312 |
| `'((lambda (x) (x x)) (lambda (y) y))` | `SYMBOL("function")` | FAIL 245/312 | FAIL 247/312 | FAIL 25/312 |
| `42` | `42` | FAIL 246/312 | FAIL 248/312 | PARTIAL 26/312 |
| `lambda-demo.attl` | `42` then `7` | FAIL 259/338 | FAIL 261/338 | FAIL 31/338 |

The literal row isolates what the libraries contribute. Read the
reports in three parts. Positions are line and zero-based column.

1. **Quoted data.** All four systems report three type conflicts
   on line 3 at columns 31, 35 and 50 in the first client, or 30, 34
   and 49 in the second. Each List needs one element type. A Symbol
   and a nested List disagree. The demo has four such conflicts, at
   columns 29 and 41 on both lines 14 and 15. Passing `42` removes
   these conflicts. The standalone `(print '(x y z))` passes all four
   systems because each element is a Symbol.
2. **Library definitions.** Simple and HM each find 14 further
   conflicts even with the literal. For example, the recursive
   [evaluator](../../examples/lambda-interpreter.attl#L23) at 23:7
   needs to accept both Symbols and Lists. The [scope checker](../../examples/lambda-terms.attl#L82)
   at 82:8 can return the Symbol `closed` or a diagnosis List.
   Simple and HM check 13 of 19 definitions in the clients and 13 of
   21 in the demo. The explicit systems check zero definitions fully.
   They lack 81 parameter annotations and 34 type arguments in the
   libraries, starting with parameters of `singleton` at 8:17 and
   `literal` at 9:15 in their respective files.
3. **Entry code.** Both explicit systems also lack a type argument
   for the client's `print` at 3:3. In the demo they lack parameter
   types at 7:16 and 9:12 and type arguments at 10:32, 11:11 and
   11:38. All four systems leave `exit` at 11:38 unproved. Its
   contract allows an Error for an unsupported status. A successful
   exit never returns.

The [typing tests](../../tests/lambda-typing-test.rkt) compare the
first three direct expansions after erasure, ignoring source locations
and consistent renaming of generated bindings. They are identical.
The fourth program's quotation preserves the tree for `interpret`.

On 2026-12-26 UTC we ran 17 cases on the source launcher at `6eaaca4`
and the [reviewed Linux build](../../PLAN.md#review-of-system-f-omega)
from `d3b10b7`. These included the four direct comparison files, the
homogeneous List, the eight direct controls and the four linked programs
above. Each launcher ran each case unchecked, under each of the four
systems and with plain `--check`. Output, diagnostics and status matched
in all 102 pairs. Plain checking matched HM. All checks left the
program's input unread and produced no program output.

## Checking the utility

Insert the checker flag before `--program` in the [scope command](#check-terms-from-standard-input).
The report covers all three modules. Changing the input lines leaves
the report unchanged. The four checkers never read those lines.

| Flag | Verdict | Status | Definitions checked | Expressions checked | Unproved regions | Conflicts |
| --- | --- | --- | --- | --- | --- | --- |
| `--check=simple` | FAIL | 1 | 12/35 | 428/596 | 19 | 8 |
| `--check=hm` or `--check` | FAIL | 1 | 12/35 | 430/596 | 19 | 10 |
| `--check=system-f` | PARTIAL | 2 | 0/35 | 77/596 | 194 | 0 |
| `--check=system-f-omega` | PARTIAL | 2 | 0/35 | 77/596 | 194 | 0 |

* The [entry](../../examples/lambda-check.attl#L8) converts all three
  diagnoses to Strings. Simple and HM report their conflicts in the
  libraries. Both find the [parser conflict](#checking-the-line-parser)
  at 34:19 and need recursive types at 59:15 and 59:48. The other
  seven and nine conflicts respectively come from `lambda-terms`.
  For instance, [`inspect-term`](../../examples/lambda-terms.attl#L82)
  at 82:8 returns either a Symbol or a List.
* All four leave 17 possible Error results unproved. Eleven come
  from `make-byte`. The others are in `lambda-check`. Its diagnosis
  Lists have two elements, but the checkers cannot establish that
  for `head` and `tail` at 11:19, 12:44 and 12:50. They also cannot
  infer the Result variant for `unwrap-ok` at 24:24 from the preceding
  `is-ok` test or rule out an unsupported exit status at 26:71 and 28:11.
* System F and Fω also report 102 missing annotations and 75 missing
  type arguments. The original prediction assumed a direct conditional
  choosing between a Symbol and a List. The implementation uses
  `option-case` in the library and formats the answer separately.
  The explicit systems lack evidence for those calls, including the
  parameter of `message` at 8:15 and the type argument of `if` at 23:7.
  A partial report leaves the program's type safety unsettled.
