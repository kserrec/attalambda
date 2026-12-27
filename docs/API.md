# Public API

AttaLambda 0.12.0 adds [symbols and quotation](#symbols-and-quotation),
[hygienic macros](#hygienic-macros), [modules](#modules-and-libraries)
and [System Fω](#system-f-omega).
Version 0.10.0 introduced checker selection and `list-case`. Version 0.11.0 added
[explicit System F](#explicit-system-f). Version 0.8.0 predates static checking.
Version 0.7.0 includes neither shell nor line input.
Older 0.6.0 binaries lack
the four small syntax sugars. See the [0.7.0 notes](releases/0.7.0.md) for syntax
and the [0.6.0 release notes](releases/0.6.0.md) for
printing examples and compatibility. Older 0.5.0 binaries include pure recursion
and the complete List library but lack the rendering functions below. The
[0.5.0 migration notes](releases/0.5.0.md) cover recursive `def` changes.
Programs written for 0.3.0 also need the new function spellings and Char literals.
All callable built-ins below are lowercase; their old uppercase aliases are
absent from the language.
Constants keep their names. All 25 specified List operations are implemented.
Verification is recorded in [PLAN.md](../PLAN.md) and the
[acceptance record](ACCEPTANCE.md).

Standalone programs begin with `#lang attalambda`; shell entries omit that line.
Functions with multiple parameters
are curried: supplying one argument returns the function awaiting the next.
Every expanded lambda has one parameter. Wrong tagged arguments return
structured Error values with the public operation's name; an early Error absorbs the remaining
arguments.
Expected computational failures return Result Err. There is no implicit
printing in file mode or conversion from Error to a process exit status.
The shell's optional automatic echo observes expression values.

<a id="optional-static-checking-unreleased"></a>

## Optional static checking

From the extracted 0.12.0 archive, try the default checker.

```sh
./bin/attalambda --check examples/hello.attl
```

From a registered source checkout, the equivalent command is
`racket runner/attalambda.rkt --check examples/hello.attl`.
Single-file checks take exactly one path. Version 0.12.0 accepts five spellings.

```sh
attalambda --check FILE.attl          # same as --check=hm
attalambda --check=hm FILE.attl
attalambda --check=simple FILE.attl
attalambda --check=system-f FILE.attl
attalambda --check=system-f-omega FILE.attl
```

The [fourth checker](#system-f-omega) extends System F with type operators.
The `milestone-occurrence-typing` checkout adds
[`--check=occurrence`](#occurrence-typing) for files and closed programs.
The released 0.12.0 command rejects this selector with status 64.
An unknown system is command misuse (status 64). The `System:` line
follows the scope and any module list. When type syntax is present,
the inference systems add `Input: erased` after that line. All existing
source-path, lowercase-extension, UTF-8, declaration, reader, binding, symlink,
and dotenv restrictions remain in force. Checking reads one validated snapshot,
expands it through the real language frontend, and checks types without
instantiating or evaluating the user module. It does not consume program input,
perform program effects, access history, or start a shell. It never runs the
file after checking it.

| Status | Meaning |
| ---: | --- |
| 0 | `Static type check: FULL PASS`; every source obligation is established and the report was emitted and flushed successfully. |
| 1 | `Static type check: FAIL`; at least one supported typing constraint conflicts. |
| 2 | `Static type check: PARTIAL`; no definite conflict, but at least one obligation is unproved. |
| 64 | Invalid command arguments. |
| 65 | Invalid source, including unknown names or forbidden declaration cycles. |
| 66 | Source unavailable or refused by the existing path policy. |
| 70 | Unexpected analyzer or report-delivery failure. |
| 130 | Checking was interrupted. Interrupted delivery can leave already-written bytes, but cannot return success. |

A conflict takes precedence over gaps, and the report lists both. A static
failure does not mean execution must crash: the runtime may return Error or
leave the expression unselected. Invalid source has no meaningful whole-file
coverage report. Operational diagnostics use stderr; completed reports use
stdout. Internal exception text is not exposed. Source positions use one-based
lines and zero-based columns, including the enclosing definition and anonymous
lambda span where applicable; source-controlled names and paths are escaped.

The default `hm` checker infers reusable types without annotations.

```racket
#lang attalambda
(def identity x = x)
(def apply f x = (f x))
(def double x = (add x x))
(identity 1)
(identity "text")
```

The signatures are `identity : forall a. a -> a`,
`apply : forall a b. (a -> b) -> a -> b`, and `double : Rat -> Rat`.
`forall` in an `hm` report describes independently instantiated variables.
`def` and source `let` generalize variables not captured by
their surrounding environment. Lambda parameters and a recursive definition's
self assumption remain monomorphic. Ordinary finite-typed `rec` works, even
when it diverges; raw self-application can require unsupported recursive types.
HM does not infer higher-rank types, polymorphic recursion, unions or refinements.

Static base types are Rat, Bool, String, Char, Byte, Unit and Error.
The source language also includes `(Symbol)`. Containers
are `List(a)`, `Option(a)`, `Result(a)`, and `Map(k, v)`; Result's Err payload is
always Error. String is distinct from List(Char), and Rat from Byte. List
elements and `if`/`cond` result branches must have a common static type, including
through aliases; heterogeneous finite contradictions fail. Function-valued
branches are supported. A `:data` quantified variable ranges over canonical
non-Error tagged data, recursively through containers, and excludes untagged
functions. This is a static restriction, not a new runtime type or tag.

`div`, `exp`, and `recip` return Result(Rat), so `(div 1 0)` can fully check:
its computational failure is represented. The supported I/O contracts are
`stdout : String -> Result(Unit)`,
`read-line : Unit -> Result(Option(String))`,
`read-file : String -> Result(List(Byte))`, and
`write-file : String -> List(Byte) -> Result(Unit)`. Their effects are never
performed during checking. `unwrap-err` has Error result type; deliberate Error
values are compatible with a full pass where their consumers accept them.

In the four released modes, `unwrap-ok` remains partial even after `is-ok`.
A visibly nonempty List alone leaves `head` partial in every mode.
Range/integrality-dependent operations and raw `host` similarly retain explicit
gaps. A possible Error return cannot become a verified success signature through
an alias, callback, partial application, nested function, or caller. Restricted
generic rendering cannot establish arbitrary function or direct Error overloads;
use the explicit `error-to-string` contract for Error rendering. The complete
[binding inventory](static-checking-contracts.md) records all supported and
partial contracts and their reasons.

Coverage has two exact denominators: every source `def`/`rec` binding, and every
original expression, including unused bodies and unselected branches. Generated
curried lambdas/applications and sugar internals do not inflate the counts.
Quantified variables are solved parametrically, not holes. A bad call need not
invalidate its independently established function declaration. Missing internal
accounting is status 70, never a smaller denominator. Percentages have one
decimal place, zero denominators say `n/a`, and an empty file explicitly passes
vacuously. Rounded 100.0% does not select FULL PASS. Every incomplete definition
has a primary reason or one deterministic path to one; conditional success hints
are omitted from inferred signatures. [The complete example corpus](static-checking-corpus.md)
shows why complete definitions alone do not establish a whole file.

FULL PASS covers this file's definitions, bodies, and top-level expressions
relative to trusted built-in contracts, recursive lowering, and host/codec
contracts. Function types describe input preconditions and normal result shape.
Coverage is neither a probability of correctness nor test coverage; no formal
verification theorem is claimed. Runtime tags and strict checks are retained.

### Occurrence typing

On the occurrence typing branch, select this checker explicitly.
Use the [sum example](../README.md#what-does-a-guard-prove) or the
[two-file example](design/occurrence-examples.md#clientattl).

```sh
racket runner/attalambda.rkt --check=occurrence sum.attl
racket runner/attalambda.rkt --check=occurrence --program client.attl choices.attl
```

The command starts from HM on the expanded program after type erasure.
It keeps the same coverage totals, default selector and exit statuses.
There is no new source syntax or shell command. Two rules matter.

**What did the condition establish?** In a fully applied built-in `if`,
the checker can use a direct, checked test of one binding. The following
results apply to direct calls on that binding within the indicated arm.

| Test | True arm | False arm |
| --- | --- | --- |
| `(is-nil xs)` | `(head xs)` and `(tail xs)` produce Error | The head has the element type and the tail has the List type |
| `(is-ok r)` | `(unwrap-ok r)` has the success type | `(unwrap-ok r)` produces Error |
| `(is-err r)` | `(unwrap-ok r)` produces Error | `(unwrap-ok r)` has the success type |

The proof applies to one call. A closure may retain a tested binding.
A shadowing parameter, alias, independently instantiated variable or
fresh read needs its own proof. Curried applications, `cond` and macros
qualify when they expand to the same structure. Both arms must still
check and agree on a result. A contradictory path loses its refinements.
It still contributes constraints and diagnostics.

**Which arguments may a caller supply?** A nonrecursive `def` or `let`
can bind a unary function whose body starts with `(if (is-list x) … …)`
on its own parameter. The checker can infer two inputs when the true arm
requires a List and the false arm requires a disjoint supported data type.
For [`process`](design/occurrence-examples.md#processattl), `len` needs a
List and `mult` needs a Rat. The false test alone never implies Rat.
An `is-list` test also says nothing about emptiness.

Captures keep one type across both arms. The results must agree. With
no disjoint pair, ordinary HM constraints apply. Reversing the pair
is a conflict. At a direct call, the argument must match an entire
input, including its element types. A known incompatible data type
fails. An unresolved tag, a value outside the data domain or a higher-order
use of the function leaves a gap. A renamed import keeps the same binding.
There are no user-written unions or general subtyping rules.

In a report, `Evidence:` connects each proved use to the test, branch
and, for a two-input call, the expression that imposed the requirement.
Expansion numbers distinguish macro calls. Occurrence numbers distinguish
copies within a call. See the [report examples](design/occurrence-typing.md#running-and-reporting-a-check)
and the [five-way comparison](static-checking-corpus.md#occurrence-typing-from-source).

<a id="system-f-on-the-development-branch"></a>

### Explicit System F

Use `attalambda --check=system-f FILE.attl` in the distribution or
`racket runner/attalambda.rkt --check=system-f FILE.attl` from source.
The report identifies `System: system-f`. The defaults, one-file rule
and status codes are the same as above.

| Form | Use |
| --- | --- |
| `(: x A)` | One parameter of `lambda`, `def` or `rec`, or the complete self type on the name of a `rec`. |
| `(-> A B)` | Function from `A` to `B`. Nest arrows for more parameters. |
| `(forall (a) B)` | Universal type with one bound type variable. |
| `(type-lambda (a) e)` | Abstract over a type in an expression. |
| `(type-apply e A)` | Instantiate one universal with a type, including another universal. |

For example, `(type-lambda (a) (lambda ((: x a)) x))` has type
`(forall (a) (-> a a))`. The outer parentheses in `((: x a))` contain
one parameter. The older `(lambda (x : a) x)` still takes three.
The two type expressions respect ordinary lexical shadowing. Use the
[type grammar and scope rules](design/system-f.md#binding-and-scope) for
base names, containers and bound variables.

System F checks explicit parameter types and requires explicit type
applications on polymorphic user terms. It synthesizes results.
Missing annotations or insufficient evidence for a built-in give
`PARTIAL` unless a conflict takes precedence. Free type variables and
incompatible types give `FAIL`. A supported recursive definition needs
a closed self type without `forall`, for example
`(rec (: loop (-> Rat Rat)) (: n Rat) = (loop n))`. This checks and
diverges if called. The [library rules](design/system-f.md#library-constants)
explain why `(list 1)` checks and bare `NIL` needs an element type.

Files and REPL entries erase types before execution. Only shape errors,
such as an arrow missing its result type, invalidate syntax in all modes.
`hm` and `simple` check the erasure and add `Input: erased` to the report
when type syntax was present. They never certify written types.
See [one file under three released systems](../README.md#try-system-f-from-source).

### System F Omega

Use the Linux archive or the [source setup](../README.md#run-it-from-source).
The selector is exactly `--check=system-f-omega`.
It works before a single file or before `--program`. The report says
`System: system-f-omega`. Plain `--check` still selects HM.

Save this as `seven.attl`. The function always returns `7`. Its one
type argument lets us isolate the rule for constructors.

```lisp
#lang attalambda
(def seven = (type-lambda ((: F (-> * *))) 7))
(print (type-apply seven List))
```

```sh
racket runner/attalambda.rkt --check=system-f-omega seven.attl
racket runner/attalambda.rkt seven.attl
```

The check passes and running prints `7`. Replace `List` with `(List Rat)`.
The checker reports `Expected kind (-> * *), got *.` at the argument.
Running still prints `7`. A kind describes the type arguments an
expression needs. `List` needs one. `(List Rat)` is complete.

| Syntax in a type or binder position | Meaning |
| --- | --- |
| `*` | The kind of a complete type, including function and universal types. Every value parameter must have a type of this kind. |
| `(-> K J)` | In a kind position, accept kind `K` and return kind `J`. Kinds can nest. In a type position `->` still forms a function type. |
| `(a)` or `((: a K))` | A single binder for `type-lambda`, `forall` or a type-level `lambda`. The short form defaults to `*`. |
| `(F A)` | Apply the type operator `F` to one type argument. `List`, `Option` and `Result` have kind `(-> * *)`. |
| `(Map String)` | A partially applied constructor. `Map` has kind `(-> * (-> * *))`. Both `((Map String) Rat)` and `(Map String Rat)` denote the same complete type. |
| `(lambda (a) (List a))` | A function on types. Applying it to `Rat` yields `(List Rat)`. The same spelling in a term still binds a value. |

The [term rules](#explicit-system-f) stay explicit. `type-apply` checks
the supplied argument against the kind of the universal's binder.
Types agree up to renaming bound variables, applying type-level lambdas
and removing a forwarding lambda such as `(lambda (a) (List a))` in
favor of `List`. This is [αβη equality](design/system-f-omega.md#checking-and-equality).
Even an argument discarded by a type-level function must be well-kinded.

A kind mismatch, unbound variable or incompatible callback gives
`FAIL`. Missing parameter types and unsupported [data domains](static-checking-contracts.md#constructors-and-data)
can leave a `PARTIAL` result. A malformed binder or arrow is invalid
source in every mode. System F reports a conflict on live Fω syntax,
including an explicit kind `((: a *))`. Use `(a)` in shared code.

Both explicit systems count each term `type-lambda` and `type-apply`
once. Type expressions and kinds add no term counts. The inference
systems check the erasure. See the [five checks on a callback](../README.md#keep-the-same-container).

### Type systems

`hm` is the checker described above and is unchanged from 0.9.0: `def`, `rec`,
and source `let` initializers are generalized to rank-1 schemes, so one
definition can be reused at several types. `simple` is the same inference
engine with generalization switched off, the simply typed lambda calculus over
a library of polymorphic constants:

- User definitions and source `let` bindings are monomorphic. Every reference
  to a definition shares the same type variables, so the whole file must agree
  on one type for it.
- Built-in contracts keep their audited polymorphic types under all three inference systems
  and are instantiated fresh at each reference; `NIL` can still be `List(Rat)`
  in one place and `List(String)` in another.
- One solution state is shared across the file: definitions are checked first,
  in dependency order, then top-level expressions in source order. A conflict
  is reported at whichever use is checked second, so when a later definition
  fixes a type, an earlier top-level use can be the one flagged. A failed
  equation commits nothing, so the definition itself stays established.
- Established signatures reflect the final state. A variable the file never
  fixes is shown as a letter without `forall`, for example `identity : a -> a`
  when `identity` is never applied. Letters restart at `a` in every signature,
  so under `simple` the same letter in two signatures need not be the same
  variable. A `:data` restriction on such an open variable is still enforced
  through the shared state but is not displayed.

Lambda parameters and a recursive definition's self assumption were already
monomorphic under `hm`. Verdicts, counts, and statuses are computed the same
way under simple, HM and occurrence. All retain library polymorphism.
Consider the following program.

```racket
#lang attalambda
(def identity x = x)
(identity 1)
(identity "text")
```

Under `--check` (abridged) the file passes:

```text
Static type check: FULL PASS
Scope: e3.attl; all source definitions and expressions
System: hm
Definitions: 1/1 fully checked (100.0%)
Expressions: 7/7 fully checked (100.0%)
...
  identity : forall a. a -> a
```

Under `--check=simple` the third form disagrees with the second (status 1):

```text
Static type check: FAIL
Scope: e3.attl; all source definitions and expressions
System: simple
Definitions: 1/1 fully checked (100.0%)
Expressions: 6/7 fully checked (85.7%)
Unproved regions: 0
Type conflicts: 1

Inferred definitions:
  identity : Rat -> Rat

Diagnostics:
e3.attl:4:10 [TYPE_CONFLICT]
  application argument expects Rat; this expression has type String.
```

`(rec sum xs = (list-case xs (lambda (h t) (add h (sum t))) 0))` is `FULL PASS`
with `sum : List(Rat) -> Rat` under all three inference systems.
Simple and HM leave the guarded `head`/`tail` formulation partial.
Occurrence proves both accesses in the nonempty arm.

You may explicitly check and then run using two invocations:

```sh
attalambda --check program.attl && attalambda program.attl
```

Execution reads the file again. The earlier check applies to its captured
snapshot, not later edits; this is not an atomic checked-execution guarantee.

## Syntax and values

| Form | Meaning |
| --- | --- |
| `(lambda (value) body)` | Unary function. |
| `(lambda (first second ...) body)` | One or more identifier parameters, curried to nested unary lambdas. |
| `(def name = value)` | Named acyclic value. |
| `(def name first second = body)` | Named acyclic definition; arguments curry to unary lambdas. |
| `(rec name first second = body)` | Pure self-recursive definition; syntax over the lambda fixed-point combinator. |
| `(let name = value body)` | Unary-lambda application sugar. |
| `(let ((name value) ...) body)` | Sequential nested lets; later values can use earlier bindings. Empty bindings return the body. |
| `(list expression ...)` | Nested existing typed `cons` ending in `NIL`; `(list)` is `NIL`. |
| `(cond (condition result) ... (else result))` | Nested existing typed `if`; exactly one result per clause and a required final `else`. |
| `(function first second)` | Curried application, equivalent to `((function first) second)`. |
| `-7/3`, `0`, `42` | Canonical exact Rat literals; inexact and complex literals are rejected. |
| `"hello"` | String literal, one byte-sized Char per UTF-8 byte. |
| `#\a`, `#\A`, `#\0`, `#\(`, `#\)` | ASCII Char literals (0–127). |
| `#\space`, `#\tab`, `#\newline`, `#\return` | Whitespace Char literals. |

The recursion rules below are included in 0.5.0; older 0.4.0 binaries lack
`rec` and permit recursive `def`. In 0.5.0, `def` cannot depend on itself
directly or through other top-level definitions; acyclic forward references
remain valid.
Use `rec` for self recursion, with zero or more source arguments. It binds
the recursive name inside a unary lambda and applies the existing pure
fixed-point combinator. `rec` is syntax, not a runtime primitive, and
`raw-fix` remains private. Mutual cycles between top-level definitions are
rejected, including cycles involving `rec`. Local `lambda` parameters,
`def`/`rec` arguments, and `let` names shadow top-level names normally; a
`let` name is in scope only in its body, not its value expression. Resulting
computation remains untyped unary lambda calculus.

The four 0.7.0 sugars change presentation only. For example,
`(let ((x 2) (y (add x 3))) y)` is `(let x = 2 (let y = (add x 3) y))`.
Each binding is visible only to later bindings and the body; repeated names
shadow earlier names. Multi-parameter lambdas likewise nest in source order,
including repeated parameter names. Zero-parameter lambdas remain invalid.
`cond` reserves the spelling `else` in its final clause. It requires Bool
conditions, propagates Errors exactly like `if`, and never evaluates an
unselected result or later condition. It has no implicit default or extra
Scheme clause features. `list` preserves existing typed `cons` evaluation,
including the checks that can force elements or tails when the List is used.
Sugar-generated `cons`, `NIL`, `if`, and unary-lambda bindings are hygienic:
user bindings with those names do not replace the generated operations.

The constants are `TRUE`, `FALSE`, `NIL`, `UNIT`, `NONE`, `EMPTY-STRING`,
and the four HTTP status constants listed below. Individual named Chars are
no longer exported; ordinary names such as `a`, `x`, `n`, and `m` are free for
user definitions. Direct Char literals reject non-ASCII characters during
expansion; `make-char` still accepts the full byte range 0–255. String literals
retain their UTF-8 byte encoding.

`Rat`, `List`, `Bool`, and the other type names in the tables describe
contracts; they are not additional exported identifiers. Likewise, `value`
and `function` denote parameters, not an Any or Function runtime type.

## Modules and libraries

Start with the
[two-file example](../README.md#share-a-form-across-files) or the
[four-file walkthrough](design/modules.md#four-files).
Two clients share a
[library for inspecting lambda terms](design/practical-lisp.md#five-modules).
The optional checkers analyze the clients and libraries. Terms
supplied through quotation or line input receive no static type
judgment as programs.

```sh
attalambda --program main.attl left.attl right.attl numbers.attl
attalambda --check --program main.attl left.attl right.attl numbers.attl
```

The entry path comes first. Supply every reachable library once, in any
order. Each file starts with `#lang attalambda` and has exactly one
`(module name (import ...) (export ...) body ...)`. Both clauses are
required. An import group such as `(numbers (rename if-zero choose))`
selects an exported name and gives it a local spelling. Module names
refer only to files you supplied. Imports never search the filesystem.

A library contains only `def`, `rec` and `define-syntax` declarations.
Export local definitions by name. Imports cannot be re-exported.
Only the entry may include expressions. Missing, ambiguous or cyclic
imports, duplicate names or files, unreachable files and malformed
source fail before any expression runs. See the [scope and path rules](design/modules.md).

Each definition is shared within one run. Each checker sees the whole
program, including private and unused definitions, once. Use any
[checker flag](#optional-static-checking) immediately before `--program`.
The report lists the entry, modules and dependencies before the system
line. It identifies definitions by file and gives macro call and rule
locations. Status codes are the same as for a single file.

At the prompt, `:load-program` takes one or more quoted paths in the
same order. The program sees the public language and its own imports.
Success replaces matching prompt names with the entry's exports.
Other names and earlier captured bindings survive. Failure or interruption
before publication leaves the old names in place. Already performed
effects persist. See [interactive loading](design/modules.md#interactive-loading).

## Hygienic macros

Declare a macro at the top level
of a file or shell entry. Use it at the head of an expression.

```lisp
#lang attalambda
(define-syntax twice
  (syntax-rules () ((_ x) (list x x))))
(print (twice (add 1 2)))
```

The pattern `(_ x)` matches the macro name and one argument. The template
`(list x x)` copies the argument into two places. The result is
`[3, 3]`. A copied expression such as `(read-line UNIT)` can run twice.
To share one read, use `(let ((t x)) (list t t))` as the template.
The new name `t` cannot capture a name from the caller. This protection
also applies to type variables.

Each rule consists of a pattern and a template. The first matching
rule wins. Matching looks at the written arguments before expanding
them. Use `_` to ignore a piece, a name to keep it, and a final
piece followed by `...` to match zero or more repetitions. The list
after `syntax-rules` names literal identifiers to match by binding.
Here that list is empty. A local value called `twice` takes precedence
in its scope. A macro by itself cannot be passed as a function.

Every file checker examines both copies without running either one.
The report counts each written expression once. Both copies must
pass for the argument to count as checked. A discarded argument
contributes nothing. A branch that survives expansion still gets
checked even if execution skips it. See the [worked examples](design/hygienic-macros.md#discarding-copying-and-skipping)
and the [rules for matching and repetition](design/hygienic-macros.md#patterns-and-templates).

Each file or shell entry has [expansion limits](design/hygienic-macros.md#limits-and-failures)
of 64 active calls, 1,048,576 work units and 65,536 emitted syntax nodes.
An invalid rule, unmatched call or exceeded limit stops expansion before
any expression in the unit runs. File mode reports status 65.

At the prompt, try one line at a time.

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

The results are `=> 5`, `=> 5` and `=> 6`. The first macro keeps its
original helper. The function `saved` keeps the expansion it received.
A later entry can replace a value with a macro or a macro with a value.
Only successful entries publish their definitions. A `:load` file sees
only its own bindings and the public language, then publishes its values
and macros together on success. Use `:names` or Tab to find them and
`:reset` to clear them. Static checking remains a file command.

## Symbols and quotation

A symbol is a name you can store, compare
and print. If `x` is bound to 2, then `x` gives 2, `'x` gives
`SYMBOL("x")`, and `"x"` gives a String. A quoted name needs no binding.
A quoted call is a proper List, so `(len '(stdout "quiet"))` returns
2 without writing anything.

| Long form | Short form | Meaning |
| --- | --- | --- |
| `(quote x)` | `'x` | Keep all contents as data, including commas and type forms. |
| `(quasiquote (x 2))` | `` `(x 2) `` | Build data with places to insert values. |
| `(unquote e)` | `,e` | Insert the value of one expression, even as the entire template. |
| `(unquote-splicing xs)` | `,@xs` | Insert the elements of a List, only in a template List. |

```lisp
#lang attalambda
(def n = 2)
(print `(1 ,n ,@(list 3 4)))
```

This prints `[1, 2, 3, 4]`. It runs like
`(print (cons 1 (cons n (append (list 3 4) NIL))))`. The template
passes all five checks. The hand-written `NIL` needs
`(type-apply NIL Rat)` for a full pass in either explicit system. A splice always uses
`append`, even in the last position. A non-List such as `1` there
fails all checks and produces an `append` Error if run.

Each form takes one operand. A nested backquote adds one level. Each
comma or comma-at removes one level. Only an escape at the outermost
template level makes its operand live. Inner markers are preserved as
data. Inside a template, `quote` is an ordinary name. Outside templates
a live escape is invalid. Bindings take precedence, including earlier
shell definitions, parameters, sequential lets and later definitions in
the same file. If you define `quote`, `'4` calls your function on 4.
A shadowed marker inside a template stays data.

Quoted numbers, Strings and ASCII Chars retain their values. Identifiers,
including `TRUE` and `NIL`, become symbols. An empty List is written
`'()`. The usual reader restrictions apply. Improper Lists, vectors,
host Booleans and inexact numbers are invalid.

| Call | Result |
| --- | --- |
| `(make-symbol "x")` | A Symbol with the given String's bytes. |
| `(symbol-name 'x)` | The String `"x"`. |
| `(symbol-eq 'x 'X)` | `FALSE`. Equality compares bytes and is case-sensitive. |
| `(symbol-to-string 'x)` | The String containing `SYMBOL("x")`, with the usual String escapes. |
| `(is-symbol 'x)` | `TRUE`. A String gives `FALSE`. |
| `(is-list '())` | `TRUE`. A String gives `FALSE`. |

The predicates inspect the outer tag of a data value and pass an Error
through. Untagged functions are outside their contract. The other four
operations enforce their argument tags with the ordinary curried checker.
Write `(Symbol)` in type position, for example `(List (Symbol))`.
Bare `Symbol` remains available as a type variable.

Each quotation or template counts as one source expression, plus its
active operands counted normally. The checkers require one element
type per List. The [expression walker](design/lisp-data.md#walking-a-mixed-tree)
shows a program that runs but fails that rule, followed by one that
passes. See [the worked cases](design/lisp-data.md#what-the-checkers-see)
for nested data, empty Lists and type erasure.

## Bool and List

| Application | Result |
| --- | --- |
| `if condition then-value else-value` | Require Bool; return only the selected branch without evaluating the other. |
| `not boolean` | Bool negation. |
| `and left right`, `or left right`, `xor left right` | Two Bool arguments, Bool result. |
| `cons value tail` | Proper List; tail must be List. An Error value propagates. |
| `head list` | First value; Error on NIL. |
| `tail list` | Remaining List; Error on NIL. |
| `is-nil list` | Bool indicating emptiness. |
| `list-case list cons-function nil-value` | Strict on the List, lazy on both branches. NIL selects nil-value without applying the function; `(cons h t)` returns `((cons-function h) t)` without evaluating nil-value. The callback's result is returned untouched. A non-List argument produces `ERROR(list-case(arg1 expected LIST got <TAG>))`; an Error argument propagates. |
| `len list` | Length as a whole Rat. |
| `take count list`, `drop count list` | Keep or omit the first count elements; require a nonnegative whole Rat. Counts beyond length exhaust the input. |
| `nth index list` | Some element at the zero-based index, otherwise NONE. Require a nonnegative whole Rat; negative or fractional indices produce InvalidCount. |
| `take-while predicate list`, `drop-while predicate list` | Keep or omit the matching prefix; stop predicate calls at the first FALSE. Drop retains that element and its suffix. |
| `append left right` | List containing all left elements, then all right elements. |
| `reverse list` | List in reverse order. |
| `zip left right` | Corresponding elements as two-element Lists; stop at the shorter input. |
| `concat lists` | Remove exactly one nesting level. Every outer element must be List; otherwise TypeMismatch. |
| `flatten list` | Recursively flatten nested Lists in order; retain ordinary non-List leaves and propagate encountered Errors. Result Err stays a value. |
| `map function list` | Apply function to each element in order; a callback Error propagates as the whole result. |
| `filter predicate list` | Retain elements whose predicate returns TRUE, in their original order. |
| `reduce function initial list` | Accumulate left to right; function receives accumulator, then element. NIL returns initial; callback Error stops reduction. |
| `any? predicate list`, `all? predicate list` | Bool; stop at the first true or false answer respectively. NIL yields FALSE for any? and TRUE for all?. |
| `find predicate list` | First matching element in Option, otherwise NONE. |
| `find-index predicate list` | First matching zero-based whole Rat index in Option, otherwise NONE. |
| `contains? equality value list` | Bool membership; apply curried equality to value, then each element. Stop at the first match; NIL yields FALSE. |
| `range start end` | Whole Rats, including negatives. Include start, exclude end, increment by one; start >= end yields NIL. Fractional bounds produce InvalidCount. |
| `repeat count value` | Repeat value a nonnegative whole Rat count of times. Zero yields NIL without using value; negative or fractional counts produce InvalidCount. |

List callbacks are pure unary or curried functions. Predicates must return tagged Bool;
Error propagates with the List operation's frame, and another tagged answer
produces TypeMismatch expecting Bool. Neither map nor filter calls its callback
on NIL. Result Err remains an ordinary element. No Function or Any tag is added.
Searches stop as soon as their answer is known. Checking for later callback
Errors in map/filter can require traversing a finite result; those transforms
make no infinite-List productivity guarantee.

## Rat

| Application | Result |
| --- | --- |
| `succ number` | Rat plus one. |
| `add left right`, `sub left right`, `mult left right` | Exact Rat arithmetic. |
| `div numerator denominator` | Result containing the exact Rat quotient; division by zero returns Err. |
| `exp base exponent` | Result containing the exact Rat power for a whole exponent. Fractional exponents and zero to a negative power return Err; zero to zero returns Ok 1. |
| `recip number` | Result containing the reciprocal; zero returns Err. |
| `neg number`, `abs number` | Negated Rat or its absolute value. |
| `floor number` | Whole Rat rounded toward negative infinity. |
| `eq left right`, `lt left right`, `lte left right`, `gt left right`, `gte left right` | Rat comparisons returning Bool. |
| `is-zero number`, `is-whole number`, `is-nonnegative-whole number` | Rat predicates returning Bool. |

## Byte, Char, and String

| Application | Result |
| --- | --- |
| `make-byte number` | Byte from whole Rat 0–255; otherwise InvalidByte Error. |
| `byte-value byte` | Whole Rat 0–255. |
| `byte-eq left right`, `byte-lt left right`, `byte-lte left right`, `byte-gt left right`, `byte-gte left right` | Byte comparisons returning Bool. |
| `make-char number` | Char from whole Rat 0–255. Negative/fractional values produce InvalidCount; values above 255 produce InvalidChar. |
| `char-eq left right`, `char-lt left right`, `char-lte left right`, `char-gt left right`, `char-gte left right` | Char comparisons returning Bool. |
| `make-string chars` | String from a List whose elements must all be Char. |
| `string-empty? string` | Bool indicating emptiness. |
| `string-length string` | Whole Rat count of byte-sized Chars, not Unicode characters. |
| `string-eq left right` | Bool equality. |
| `string-append left right` | Concatenated String. |
| `string-head string`, `string-tail string` | First Char or remaining String; Error on empty input. |
| `string-prefix? string prefix`, `string-contains? string substring` | Bool; searched String first, candidate second. An empty candidate matches. |
| `string-to-bytes string` | List of Byte, one per Char. |
| `bytes-to-string bytes` | String from a List of Byte; every element is checked. |

## Option, Map, and Result

| Application | Result |
| --- | --- |
| `some value` | Option holding a non-Error value; incoming Error propagates. |
| `is-some option`, `is-none option` | Bool variant checks. |
| `option-case option some-function none-value` | Apply the function to a Some payload, or select none-value. The unselected branch remains unevaluated. |
| `make-map equality` | Empty persistent Map with caller-supplied curried equality returning Bool. |
| `map-empty? map`, `map-size map` | Bool emptiness or whole Rat entry count. |
| `map-lookup map key` | Option containing the found value, otherwise NONE. |
| `map-contains? map key` | Bool membership. |
| `map-set map key value` | New Map with the key inserted or replaced; original Map is unchanged. |
| `map-remove map key` | New Map without the key. Absence is allowed. |
| `make-ok value` | Successful Result; incoming Error propagates. |
| `make-err error` | Failed Result deliberately containing an Error. |
| `is-ok result`, `is-err result` | Bool variant checks. |
| `unwrap-ok result`, `unwrap-err result` | Selected payload; WrongResultVariant Error when the variant differs. |

Map keys and values are non-Error values. Equality is supplied as a pure
curried function; each comparison must return tagged Bool. Error propagates;
another tagged answer produces TypeMismatch attributed to the Map operation.

## Value Rendering and Printing

The unary type-specific renderers return a language String. They
require the named tagged type and use ordinary TypeMismatch and incoming-Error
propagation, except that `error-to-string` deliberately consumes Error as data.
`(error-to-string 5)` therefore returns a TypeMismatch expecting ERROR.
The generic unary `value-to-string` also consumes Error as printable data.
The thirteen renderers are
pure. Calling them alone produces no output.

| Function | Display representation |
| --- | --- |
| `rat-to-string` | Exact decimal `0`, `42`, `-42`, `3/7`, or `-7/3`; no `/1` and no approximation. |
| `bool-to-string` | `TRUE` or `FALSE`. |
| `unit-to-string` | `UNIT`. |
| `byte-to-string` | `BYTE(n)`, where n is decimal 0–255. |
| `char-to-string` | Printable ASCII `#\A`; named `#\space`, `#\tab`, `#\newline`, `#\return`; otherwise decimal `CHAR(n)`. |
| `string-to-string` | Double-quoted, byte-escaped text, such as `"hello"`. |
| `symbol-to-string` | A name displayed as `SYMBOL("x")`. |
| `list-to-string` | `[]` or comma-separated recursive values, such as `[1, TRUE, "hello"]`. |
| `option-to-string` | `NONE` or `SOME(value)`; NONE ignores its unused payload. |
| `result-to-string` | `OK(value)` or `ERR(ERROR(...))`. |
| `map-to-string` | `{}` or recursive keys and values, such as `{"answer": 42}`. |
| `error-to-string` | `ERROR(...)`, containing the existing diagnostic body and frames. |
| `value-to-string` | Dispatch by the existing tag to the corresponding representation above. |

Lists, Maps, Options, and Results recurse through one generic renderer;
callers do not supply rendering callbacks. For example, a Some containing an
Ok containing a heterogeneous List displays as `SOME(OK([1, TRUE, "hello"]))`.
Map entries retain their stored traversal order, without sorting or invoking
the Map's equality function. Equivalent Maps can display in different orders.
These forms are human-readable display, not a stable serialization protocol
or a promise that the parser accepts the output.

String rendering escapes quote as `\"`, backslash as `\\`, newline as `\n`,
tab as `\t`, and return as `\r`. Other bytes in ASCII 32–126 appear directly;
all remaining bytes use uppercase two-digit `\xNN`. UTF-8 is escaped one byte
at a time: the String containing é displays as `"\xC3\xA9"`.
Char rendering uses direct notation for ASCII 33–126, the four named whitespace
forms, and `CHAR(n)` for all other byte values.

Error text retains existing kind/type names, decimal unknown-kind/type
fallbacks, argument positions, function names, oldest-first frame order,
and result frames. A framed TypeMismatch starts with its oldest function
frame and actual type, without duplicating a root label; later frames retain
their expected types. The runner's existing diagnostics keep their wording.

`value-to-string` and `print` support valid tagged data with printable contents.
Ordinary functions are untagged lambdas. Passing one directly or recursively
inside data has **unspecified behavior**; no structured Error is guaranteed.
There is no function detection, Function/Any tag, or host-side safety check.
`<UNPRINTABLE-TYPE:n>` is reserved for a well-formed tagged object with an
unknown tag; it is not a fallback for arbitrary functions. Rendering a
complete display requires finite contents.

`print value` applies `stdout` to `(value-to-string value)`. It returns exactly
stdout's success or failure result and adds no newline. `stdout string`
continues to emit the supplied String bytes exactly and rejects other tagged
types. There is no new host operation and no automatic top-level printing.

This complete program supplies its own line separators:

```racket
#lang attalambda

(stdout "hello")
(stdout "\n")
(print "hello")
(stdout "\n")
(print 5)
(stdout "\n")
(print (cons 5 (cons TRUE (cons "hello" NIL))))
(stdout "\n")
(print (some (make-ok (cons 1 (cons TRUE NIL)))))
```

It writes these bytes, with no newline after the last line:

```text
hello
"hello"
5
[5, TRUE, "hello"]
SOME(OK([1, TRUE]))
```

## Effects and HTTP

| Application | Successful outcome |
| --- | --- |
| `stdout string` | Write and flush bytes; Ok UNIT. |
| `read-line UNIT` | Read one line from standard input; Ok(Some(String)) or Ok(NONE) at end of input. |
| `print value` | Render tagged data through pure `value-to-string`, then delegate to stdout; Ok UNIT. Added in 0.6.0. |
| `read-file path` | Ok containing the complete List of Byte. |
| `write-file path bytes` | Atomically create or replace a file from a List of Byte and return Ok UNIT. |
| `exit status` | Terminate with status 0 or 1; no return value or automatic output. |
| `tcp-connect hostname port` | Ok containing a Rat connection handle. |
| `tcp-listen interface port backlog` | Ok containing a two-element List: listener handle and bound port. |
| `tcp-accept listener` | Ok containing a connection handle. |
| `tcp-read connection maximum` | Ok containing List of Byte; NIL means end of input. |
| `tcp-write connection bytes` | Write List of Byte; Ok UNIT. |
| `tcp-close handle` | Close the listener or connection; Ok UNIT. |
| `parse-http-request string` | Result containing the target String from the supported GET/HTTP/1.1 request grammar. |
| `render-http-response status body` | Result containing a complete response String for a supported status. |
| `make-http-path-handler path matched-status matched-body fallback-status fallback-body` | Unary target handler returning Result String. |
| `make-http-serve-one host handler listener maximum` | Serve one connection and close it; Ok UNIT. |
| `make-http-server host handler listener maximum` | Serve sequentially until an Error or failed Result; successful serving continues. |
| `host request` | Sole privileged bridge for the closed request List protocol. |

Paths, hostnames, and interface names are Strings; handles, ports, backlog,
maximum read sizes, and exit statuses are Rats with the exact constraints in
the [host boundary contract](design/host-boundary.md#closed-operation-table).
Expected external failures return Result Err. `exit` accepts only Rat 0 or 1:
other Rats return InvalidCount, wrong types return TypeMismatch, and neither
failure calls the host. Without explicit exit, normal completion is status 0.

`write-file` needs an existing, writable parent directory. Since 0.10.0 it
writes beside the destination and renames the completed file into place.
If the destination is a symbolic link, the new file replaces the link and
the former target keeps its contents. See the
[file replacement rules](design/host-boundary.md#bytes-paths-and-files).

<a id="terminal-line-input-unreleased"></a>

### Terminal line input

`read-line` follows Racket's native byte-line reader in `any` mode. LF, CRLF,
and CR are separators and are removed; other bytes are preserved, including
leading/trailing spaces and tabs. A blank line produces Some of the empty
String. A final line without a separator is returned before the next read
reports NONE. Reading writes no prompt and works with redirected files and
pipes as well as a terminal. Strings remain byte-based: input performs no
Unicode decoding, trimming, or parsing.

After CR, reading waits for another byte or end of input to determine
whether LF follows. A following LF completes the same separator; any other
byte belongs to the next line. A sender that keeps its stream open and waits
for a reply should end its line with LF or a complete CRLF, rather than CR
alone. No custom line reader or extra input state is used.

The exact example below is exercised by the input integration suite through
both the source language and the command-line runner:

<!-- terminal-input-example -->
```racket
#lang attalambda

(stdout "What is your name? ")
(def response = (read-line UNIT))
(if (is-ok response)
    (option-case (unwrap-ok response)
      (lambda (name)
        (stdout (string-append "Hello, " (string-append name ".\n"))))
      (stdout "\nNo input.\n"))
    (exit 1))
```
<!-- /terminal-input-example -->

The Unit argument preserves unary application. A wrong type or incoming
Error is rejected before reading. Expected failures return
Err(HostFailure(read-line, io-failure)); allocation failures use
resource-exhausted. No native exception message or port name is exposed.
Like whole-file input, there is no fixed line-length limit.

Reads follow the existing lazy effect rules. A saved result reads at most
once when demanded; an unused result reads nothing. Put a fresh call inside
the body of a function to read again on its next invocation. Top-level
expressions run in source order, so stdout displays and flushes the example's
prompt first. Inside a function, check an output Result with `if (is-ok ...)`
before entering the branch that reads or recurs. A lazy let binding by itself
does not force an effect or establish order between independent effects.

The interactive shell uses this unchanged operation while a program runs.
Source collection and program input share the original input port. The
[full input contract](terminal-input-spec.md) records the public and internal
request boundaries.

HTTP status constants are `HTTP-STATUS-OK` (200),
`HTTP-STATUS-BAD-REQUEST` (400), `HTTP-STATUS-NOT-FOUND` (404), and
`HTTP-STATUS-INTERNAL-SERVER-ERROR` (500). HTTP constructors retain the
existing diagnostic names `http-path-handler`, `http-serve-one`, and
`http-server` for the functions they construct; these names are lowercase.
The existing HTTP grammar, request-size cap, and cleanup rules are unchanged.

<a id="interactive-shell-unreleased"></a>

## Interactive shell

These behaviors are released in 0.8.0. The full source suite and fresh public
Linux download pass their tests; see [PLAN.md](../PLAN.md).
The older 0.7.0 executable has no shell.

With [Lisp data](#symbols-and-quotation), try `'x` before
and after entering `(def x = 4)`. Both entries display `=> SYMBOL("x")`.
Then enter `` `(x ,x) `` to see `=> [SYMBOL("x"), 4]`. The same syntax
works in files and at the prompt. Use `:reset` to clear any user
definitions shadowing the quotation forms.

[Load the demo](design/practical-lisp.md#run-the-interpreter)
to try quoted terms with `run-term`. The command runs the entry and
keeps just that exported name.

With [macros on main](#hygienic-macros), `:help` includes a macro example
and Tab completes `define-syntax`, `syntax-rules` and user macro names.
Tab completion includes public language names and successfully committed user
definitions, including loaded names. Redefinition updates the visible bindings;
reset removes user names. Completion does not force lazy values. Control characters
in names receive safe display spellings while their original source is preserved.

With terminal stdin and stderr, `attalambda` or `attalambda --no-history` starts
`atta> `. `attalambda --repl` explicitly allows redirected input/output;
`--repl` and `--no-history` may appear in either order. Duplicates and combinations
with file mode are rejected. A pipe without `--repl` receives a usage diagnostic.
Interactive UI uses stderr; automatic results and program output use stdout.
Redirected transcripts have no unsolicited prompts, banner, terminal controls,
or persistent-history access.

| Command | Effect |
| --- | --- |
| `:help` | Show syntax, commands, and the automatic-printing limitation. |
| `:names` | List sorted committed user names without demanding their values. |
| `:load "path.attl"` | Validate and run a standalone file; publish its definitions after success. |
| `:load-program "entry.attl" "lib.attl" ...` | Run a [program](#modules-and-libraries) and retain the entry’s exports. |
| `:echo on` / `:echo off` | Enable or disable automatic expression-result observation. |
| `:reset` | Discard definitions and close session resources; preserve echo and history preferences. |
| `:quit` | End the shell with its current status. |

Commands occupy a fresh entry. Command-looking text inside source strings,
comments, unfinished expressions, or program answers is ordinary content.
`:load` takes one literal quoted path, with no shell expansion. The file must
begin with `#lang attalambda`; it sees only the public language, never shell
names. Each load is fresh, emits only the file's requested output, and publishes
all definitions together after successful evaluation. Earlier closures keep
their captured bindings across reloads and redefinitions. A failed file may
already have performed effects; those cannot be rolled back.

A definition is silent and lazy. Redefinition affects subsequent entries;
existing closures and delayed values retain the earlier binding. Recursive
`def` stays forbidden, including `(def x = (add x 1))`. Use `rec` for self
recursion. Unknown names cannot be supplied by a future entry.

<!-- interactive-snapshot-example -->
```text
(def x = 1)
(def plus-x n = (add x n))
(def x = 10)
(plus-x 1)
(add x 1)
:quit
```
<!-- /interactive-snapshot-example -->

In transcript mode the exact stdout is:

```text
=> 2
=> 11
```

The complete entry is read and expanded before any expression runs. Multiple
forms in one accepted buffer are one entry. Incomplete source continues on the
next line; the plain fallback shows `...> `. Reader extensions such as `#reader`
and entry-level `#lang` are rejected. A reader or expansion failure runs none of
that entry. A native failure or interruption during evaluation stops later
expressions and leaves the previously committed names available.

Echo applies the existing pure `value-to-string` to the computed result, then
observes its String. It does not rerun the expression. Definitions and unselected
branches remain unforced. Raw functions, including functions inside containers,
have unspecified rendering behavior: use `:echo off` before demanding them.
Program stdout is immediate even with echo off, including a prompt awaiting input.

`(read-line UNIT)` reads only when demanded and returns `Ok(Some(String))`,
`Ok(NONE)` at end of input, or a Result Err for expected failure. An unused saved
read consumes nothing; demanding one saved result repeatedly consumes at most
one line. Put a fresh call inside a function to read again. The source entry's
terminating newline belongs to source; the next answer line belongs to the
program. Wait for the program prompt before pasting answers: text already
accepted by the editor as one buffer is source, and the shell cannot infer a
source/answer boundary inside that buffer. Answer bytes retain the input
operation's byte semantics and are never recorded in source history.

In interactive mode, Ctrl+C cancels the pending entry or running demand and
returns to a fresh prompt. Ctrl+D at a fresh prompt exits; during a program read
it supplies the input operation's EOF behavior. Terminal state is restored on
exit and cancellation. If the advanced editor cannot initialize, the shell uses
a plain interactive collector on the same input port.

History retains at most 1,000 submitted source entries per shell. On Linux,
persistence uses the Racket preference directory's `attalambda/history-v1` file
(normally `~/.config/racket/attalambda/history-v1`). Its inert, versioned format
is bounded to 1 MiB; oversized entries can execute but are omitted from the
file. Unsafe, damaged, missing, or unwritable history does not stop the shell.
Private directory/file permissions and atomic replacement protect persisted
source. `--no-history` prevents all persistent-history access while retaining
in-memory navigation. Cancelled unsubmitted source and program answers are not
saved. Neither shell nor editor runs personal Racket initialization files.

| Exit situation | Status |
| --- | ---: |
| Normal interactive EOF or `:quit`, including after recovered errors | 0 |
| Transcript EOF or `:quit` after any reader, expansion, command, or native entry failure | 1 |
| Transcript EOF with unfinished source | 65 |
| Transcript Ctrl+C | 130 |
| Explicit `(exit 0)` or `(exit 1)` | Exactly the chosen status, overriding earlier transcript failures |
| Unexpected shell/stream initialization or infrastructure failure | 70 |

Ordinary language Error and Result Err values do not count as native failures.
The shell is not a sandbox: entered source and loaded files have the same
program capabilities as file mode, including file writes, TCP, and process exit.
