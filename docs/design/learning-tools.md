# Compare five checkers on one expression

You can ask all five checkers about the same saved file. You can also
see what a macro produced and which term is left after the types
disappear. The tool never runs your program.

Use a checkout with [corrected Racket CS 9.3](../../tooling/patches/README.md).
Run the commands below from the checkout root. Use the
`milestone-occurrence-typing` branch for the fifth row. The 0.12.0
archive has the four original individual checkers. The comparison
tool and [occurrence checking](occurrence-typing.md) are available
from source.

## One function applied to itself

Save this as `identity.attl`.

```lisp
#lang attalambda
(print
  ((type-apply
     ((lambda ((: x (forall (a) (-> a a))))
        ((type-apply x (forall (b) (-> b b))) x))
      (type-lambda (c) (lambda ((: y c)) y)))
     Rat)
   42))
```

```sh
racket tooling/learn.rkt identity.attl
```

Simple, HM and occurrence each report **PARTIAL**. System F and Fω each report
**FULL PASS**. Why does the extra type information matter?

The erasure shows the same expression that inference checks.

```lisp
(print (((lambda (x·0) (x·0 x·0)) (lambda (y·1) y·1)) 42))
```

A number after a middle dot identifies a binding. Read `x·0` as “the x bound
by this lambda”. In `(x·0 x·0)`, both occurrences must have one type
under simple, HM and occurrence. To accept its own type as input, that type
would have to contain itself. None of these systems proves such a type.
HM can generalize a definition, but this `x` is a lambda parameter.

The explicit systems can use the promise written on `x`. It works at
every type. The left occurrence takes the entire identity type as a
type argument, so it accepts the right occurrence as a value.

Now change just `(type-apply x (forall (b) (-> b b)))` to
`(type-apply x Rat)`. Ask about the second `x` on that line.

```sh
racket tooling/learn.rkt --at 5 28 identity.attl
```

The explicit systems now report **FAIL**. They still know the second
`x` is a polymorphic function. The first occurrence now expects a
number. You can know the type of an argument and still reject the
call. The three inference results and the erased computation stay the
same. Running either file separately prints `42`.

## One call, two bindings with the same spelling

Save `rules.attl` and `client.attl` from
[the macro exercise](practical-lisp-assessment.md#share-a-binding-form-between-files).
In the client change `3` to `TRUE`. Try these commands in turn.

```sh
racket tooling/learn.rkt --at 5 36 --program client.attl rules.attl
racket tooling/learn.rkt --at 6 42 --in rules.attl --program client.attl rules.attl
```

The first command selects the changed argument. All five checkers know it has
type `Bool`. In expansion 2, the call and the result of its rule are

```lisp
(total start TRUE 5)
(let ((start 0)) (reduce add start (list start TRUE 5)))
```

Look at the two uses of `start` after erasure. The argument of
`reduce` belongs to the macro's own lambda. The first List element
still refers to the client's definition of `7`. The bare `add` is
the library operation. The client's replacement has its own number.

Select the whole call at line 5, column 23 to see its result.
The second command selects the List in the rule. The two expansions
get separate judgments there. The empty List in expansion 1 leaves a
type argument open in the explicit systems. Expansion 2 fails in every
system. Simple, HM and occurrence compare the Boolean with the numeric tail of
the generated List. System F and Fω compare it with the first element.
[Follow the locations](practical-lisp-assessment.md#debug-one-expansion).

## One access copied into two places

Save the [`both` macro example](../../PLAN.md#can-the-same-written-expression-be-safe-in-only-one-place)
as `both.attl`. Select the written `head`.

```sh
racket tooling/learn.rkt --at 3 27 both.attl
```

The macro copies `head` twice. In occurrence 7 the false arm of
`is-nil` tells us that `xs` is nonempty. **Proved here** applies only
to that call. Occurrence 11 is outside the conditional, so it still
needs a proof. The whole program stays **PARTIAL**. Select line 2,
column 57 to see which access the guard justifies.

## Inspect several locations in one snapshot

From a Racket prompt in the checkout, load the tool and keep one result.
These are Racket commands. The AttaLambda prompt continues to work as
before.

```racket
(require "tooling/learn.rkt")
(define lesson (study '("client.attl" "rules.attl")))
(show lesson 5 36)
(show lesson 6 42 "rules.attl")
```

Use a single path such as `(study "identity.attl")` for an ordinary
file. Use `(show lesson)` to see everything. After editing files, call
`study` again to capture the new version.

## How to read a comparison

- The table always describes the whole program. Counts refer to
  definitions and expressions each checker fully checked. Type syntax
  can change the denominator. Each checker names its own type variables.
- A location selects the start of a written form, expression or part of
  one. Lines begin at 1 and columns at 0. Use the path exactly as supplied.
  A call can lead to another call. Follow the expansion numbers back
  to the matching rule. Each copied occurrence gets its own evidence.
- **Erased** means an explicit type form disappears in inference. A
  discarded argument contributes no expression. Neither provides a
  separate successful judgment. An unproved expression has no confirmed
  type. A conflict anywhere takes priority over open questions.
- The final view gives each definition once. Multiple arguments become
  nested unary applications. A `let` becomes a lambda applied to a value.
  A `rec` uses the [fixed-point function](../../core/fix.rkt).
  Library names and literal values abbreviate their lambda encodings.
  This is a static explanation of the computation before evaluation.
- Use `--help` for usage. A completed comparison exits 0 even if all
  five systems reject the program. To require a full pass, use the
  [individual checking command](../API.md#optional-static-checking).

## Implementation and limits

The [entry point](../../tooling/learn.rkt) uses the existing file inspector,
program loader, restricted reader and expansion-only frontend. Each
source file is read once. The [term display](../../tooling/learn/terms.rkt)
uses the expander's recorded substitutions, binding identities and
validated erasure. The [comparison](../../tooling/learn/judgments.rkt)
uses the same analyses, proofs and coverage summaries as the five
checkers. An [executable test](../../tests/learn-test.rkt) compares
the table against those commands. No program input, shell history,
network service or AI is needed.

Incorrect usage or an unknown location exits 64. Invalid source exits
65 and unavailable input exits 66. Internal or output failure exits 70.
An interruption exits 130. No comparison certifies termination,
successful I/O or bounded memory.
