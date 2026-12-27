# Occurrence typing

**Implemented on `milestone-occurrence-typing`.** See the
[implementation plan](../../PLAN.md#occurrence-typing) for verification.
The 0.12.0 executable runs these programs and offers four checkers.
It rejects `--check=occurrence` with exit 64. The [example tables](occurrence-examples.md)
show the released results alongside the fifth checker's measured judgments.

## What did the test tell us?

```lisp
#lang attalambda
(def first-or-zero xs =
  (if (is-nil xs) 0 (head xs)))
(print (first-or-zero (list 7)))
```

If `xs` is empty, the program returns zero without asking for its head.
If it asks for the head, the test must already have returned false on
**that very List**. This makes the access safe on every permitted input.
The checker uses the test to learn something about one occurrence of
`xs`. That is occurrence typing.

HM leaves the definition partial because the general contract of `head`
allows an Error. The new checker can prove this use safe. The zero in
the other arm requires the element to be a Rat, so the function accepts
a List of Rats and returns a Rat. Its type still matters at a call.

Three edits isolate the rule.

- Replace the whole body with `(head xs)`. It still prints `7`. A run
  on one List leaves the empty case open, so checking is partial.
- Replace just the access with `(head (tail xs))`. The tail exists
  but could be empty. This run returns an Error and the check stays
  partial at the outer `head`.
- Swap the arms. On empty input `head` now returns Error, while the other
  arm returns Rat. The two result types conflict. Converting that known
  Error with `error-to-string` and returning `"ok"` in the other arm
  gives two Strings and a full pass.

The [recursive sum](occurrence-examples.md#sumattl) uses one guard
for two operations. On the nonempty path the head is a Rat and the tail
is a List of Rats. The recursive call accepts that List, tests it
again and returns a Rat. Zero ends the recursion. The [list-case version](occurrence-examples.md#casesattl) already gives the callback
an element and a tail, so both inference systems in 0.12.0 can check it.

## Two questions about process

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process 5))
(print (process (list 1 2 3)))
```

**What inputs can we promise to handle?** Length requires a homogeneous
List of supported data. Doubling requires a Rat. Each operation returns
Rat. These requirements give the function two possible input shapes.
Inferring them from an unannotated parameter is a separate, limited rule.

**Which input do we have here?** Given those two possibilities, the
test selects List in the true arm. Excluding List leaves Rat in the
false arm. This second step is occurrence typing. It is sound because
each caller has to establish membership in the inferred domain first.

The first print demands the multiplication and writes `10`. The second
demands the length and writes `3`. Together they write `103`. Removing
the calls leaves exactly the same input requirements. Swapping the
branches violates both requirements. Calling with `TRUE` fails at the
argument. The false result of `(is-list TRUE)` supplies no numeric
evidence. A List of Booleans works because length never requires numeric
elements. [Doubling the first element](occurrence-examples.md#specificattl)
does require them.

## What the checker sees

Use the same validated single-file or [closed program](modules.md)
snapshot as HM. Check the complete input first, including the syntax of
any annotations. Resolve names, expand hygienic macros and validate the
projection before applying the same type erasure as HM. Retain source
`let`, `rec`, definition dependencies, lexical identities, the registry
of written expressions and expansion histories. Check all reachable
definitions including unused private ones, all bodies and both arms of
every conditional. Analyze acyclic forward references in dependency order.

Execution follows the existing lowering to variables, unary lambda and
application. Arguments curry left to right. A `let` shares its initializer
at that binding. A `rec` uses the existing fixed point. A `cond` lowers
to the built-in conditional. Lists lower through the usual constructors.
Quotation stays data except for active template operands. Every type
annotation, type abstraction and type application erases exactly as before.
No test, type, cast, wrapper, optimization or extra demand is inserted.
An unsuccessful check still has no effect on running the program.

You can see the difference between a source annotation and a runtime
operation in [typedBad](occurrence-examples.md#typedbadattl). The source
claims the parameter is Bool. System F and Fω detect the mismatch with
the List operations. The [curried form](occurrence-examples.md#curriedattl),
[`cond` version](occurrence-examples.md#guardedcondattl) and
[explicit type application](occurrence-examples.md#eraseattl) have
the same erased body as this annotated version. Each prints `7`.
The fifth checker proves each surviving access.

Analysis uses only inert metadata. It never instantiates user modules,
reads program input, forces values, performs effects or changes a live
session. The [sharing examples](occurrence-examples.md#sharedattl)
read from the terminal only when run. A single Result bound by `let`
yields the first line. Testing one read and unwrapping a second yields
the second line. Only the shared Result admits the proof.

## Facts inside a branch

Recognize three successive applications of the resolved built-in `if`.
The condition must directly apply the resolved unary predicate to one
variable reference. Both condition and operand must check, including
the predicate's input and data restrictions. A failure or a suggested
result of an incomplete contract supplies no fact. Preserve ordinary
argument checking before considering any new evidence.

| Test | Established input | True arm | False arm |
| --- | --- | --- | --- |
| `(is-nil xs)` | List | Empty | Nonempty |
| `(is-ok r)` | Result | Ok | Err |
| `(is-err r)` | Result | Err | Ok |
| `(is-list x)` | Supported data | Outer List tag | Exclude the List tag |

A List tag by itself proves neither nonemptiness nor an element type.
`is-list` on an incoming Error propagates it. Functions and Errors are
outside the supported data domain. Keep the existing handling of
unsupported inputs. Only the [two-input rule](#inferring-two-inputs)
can introduce alternative input types in this milestone.

1. Match operators by catalog identity and variables by lexical binding.
   Curried application, generated `cond` branches and macro expansions
   with the same structure qualify. A renamed import keeps its binding.
   A user binding named `if`, an alias for a predicate, a stored partial
   conditional and a predicate on an arbitrary expression do not qualify.
2. Give each arm the incoming facts plus its own evidence. A fact is
   tied to the tested binding, its assumptions and the branch where it
   holds. It cannot transfer by spelling, type equality, another call
   or assignment of the value to a new name. A closure created in that
   arm can rely on a captured binding because it keeps the tested value.
   A fresh invocation gets its own parameter. Never generalize a fact
   into a predicate about future arguments. Require the same checked
   input assumptions at the use. An independent type instantiation
   cannot import a proof just because it has the same name.
3. For nested tests retain consistent evidence. If a path contradicts
   a known fact, check that path with ordinary constraints and no
   refinement evidence. This includes descendants of the contradiction.
   Preserve every independent error. Do not infer arbitrary conclusions
   or skip an arm. Restore the incoming facts at the join.
4. Share the solution for outer variables across both arms. Require one
   common result type using the ordinary conditional contract. Failure
   of an equation commits none of its tentative bindings. Check other
   obligations even after a conflict.

### Which applications gain a proof?

| Direct application on the tested binding | Positive evidence | Opposite evidence | Unknown |
| --- | --- | --- | --- |
| `(head xs)` | Nonempty gives the element type | Empty gives Error | Partial |
| `(tail xs)` | Nonempty gives the List type | Empty gives Error | Partial |
| `(unwrap-ok r)` | Ok gives the success type | Err gives Error | Partial |

For [ratio](occurrence-examples.md#divattl), division produces a Result
of Rat. In the Ok arm the payload is Rat. The Err arm supplies zero
without unwrapping. Reversing the predicate and arms preserves the proof.
Unwrapping Ok on an Err produces the wrong-variant Error. `unwrap-err`
already returns Error in either case. Preserve the distinction between a
Result carrying an Error and a propagated Error.

Use the [audited contracts](../static-checking-contracts.md) without
changing a partial entry globally. At one eligible application, check
the ordinary input first. Give the operator occurrence a contextual
judgment valid only as the operator of that application with that operand.
The application itself receives the established result above. A bare
operator, a function alias and a higher-order use keep the original gap.
The contextual judgment cannot be substituted for an ordinary arrow.
An Error is an ordinary result. Use the existing finite equations and
data restriction, including the [restricted variable case](occurrence-examples.md#mixedattl).

## Inferring two inputs

This rule deliberately covers one small fragment. A nonrecursive
`def` or source `let` must bind a unary lambda whose body is a complete
conditional testing its own parameter with `is-list`. Recognize that
shape after macro expansion and erasure, including equivalent sugar.
Inspect no function names, caller examples or chosen pairs of library
operations. The [Bool alternative](occurrence-examples.md#othertagattl)
works by the same rule as the numeric one.

1. Check the outer predicate on supported data. Represent the parameter
   within each arm by a separate fresh **monomorphic** data variable.
   Within one arm, all uses refer to that one variable. Keep one shared
   environment for every captured binding, including unsolved types.
   A local generalization must exclude those variables and the arm's
   parameter. Never split a captured variable.
2. Infer each arm once. Collect requirements imposed by its uses of the
   parameter before equating the arm results or considering callers.
   Include checked input obligations of partial operations. For example,
   `head` requires a List even when its output is unproved. Its success
   hint is never a constraint on the output. Record where each input
   requirement came from.
3. Inspect the solved outer constructors. A List and one known disjoint
   supported data shape give two candidate inputs. The true requirement
   must be List and the false requirement must exclude List. A reversed
   pair produces a conflict at each incompatible use. If there is no
   such pair, equate the variables and use ordinary HM inference.
   An unconstrained arm contributes no default tag. This rule does not
   infer every function the language could express.
4. Require the common result, check all restrictions and resolve
   outstanding obligations. Keep captures shared through this step.
   A [captured value](occurrence-examples.md#unsafecaptureattl) cannot
   become a List in one arm and a Rat in the other. [Incompatible
   results](occurrence-examples.md#typemismatchattl) still conflict.
   Failure to prove a body leaves the definition incomplete. Never
   publish a result type from a partial case.
5. For a proved pair, store the two input types and one output together.
   Apply the solved substitution and generalize once over the whole
   signature, excluding variables free in the solved environment. Keep
   shared variable identities, data restrictions and each arm's proof.
   This is a private alternative to an ordinary HM scheme. Permit it
   only for the binder, its defining function and direct references at
   calls. Within the test the parameter ranges over both inputs. Within
   each arm it has that arm's type. No public type form is added.

The [fallback examples](occurrence-examples.md#unneededattl) matter.
With two literal arms the input remains any supported data value.
With `(if (is-list x) (len x) 0)` only the first arm requires a type.
Ordinary inference restricts the parameter to List, so a Boolean call
fails even though it would run. Two compatible List requirements leave
one List input. A known wrong input and an unknown input must remain
distinguishable throughout.

### Checking a direct call

Instantiate **the entire signature** once with fresh variables at
each call. For a proved argument, use its known outer constructor to
select exactly one alternative. Unify the complete argument type with
that input, including all nested data restrictions. Report an incompatible
supported type at the argument. Only a successful match provides the
substituted output. Reject mixed List elements independently. A bare
function, incoming Error or other unsupported data value retains the
ordinary domain gap.

If the argument tag is still open, record a pending obligation. Solve
independent constraints in this binding or top-level expression before
generalization. Revisit pending calls when their input evidence becomes
available, including an inner call that establishes the input of an outer
one. Neither the expected result nor a speculative output may select
the input. Resolve dependencies to a fixed point without guessing.
Unresolved or circular evidence leaves a gap. Do not revisit a closed
binding when a later caller appears.

In [either order](occurrence-examples.md#pendinglattl), `(mult x 1)`
independently establishes Rat, so `(process x)` can then check. In
`(def again x = (process x))` there is no such evidence. Leave the wrapper
partial. A bare reference to the two-case function, rebinding it as an
ordinary alias, storing it or passing it as a higher-order argument also
stays partial. A library import rename keeps the original binding and
therefore qualifies at a direct call. Preserve ordinary HM use of all
other functions.

Keep at most two inputs per eligible binder. Do not enumerate paths
through nested tests, duplicate bodies per call, or change the ordinary
occurs check. Count arm visits, instantiations and case selections on
nested and repeated examples. Compare elapsed time and peak memory
with HM at the same sizes. Require one visit per written arm per
expanded occurrence and one successful selection per resolved call.

## Evidence and coverage

Every fact records the guard occurrence, predicate, tested binding,
arm and dependencies. Every use links the operator occurrence,
application and operand to that fact. Use the checked expanded tree.
For a generated node without a registry ID, use its path of child
indices from a registered ancestor or definition root. Retain the
written origin and expansion history for display. A source position
alone cannot identify a copy.

- Keep the [HM coverage denominator](../../runner/static/coverage.rkt)
  and exactly one final judgment per registered occurrence. Include
  written intermediate applications in curried calls. Synthetic nodes
  add no counts. Aggregate only after checking all expanded copies.
  A written position counts as proved only if every live copy qualifies.
  Preserve the existing macro-call, quotation, discard and erasure rules.
- Validate occurrence-specific judgments separately from ordinary
  monotypes and schemes. Verify the actual catalog operator, input
  equation, binding, enclosing arm, proof of the test, selected case and
  required output. A use-specific operator can count only together with
  its matching checked application. A valid two-case function must have
  a proved body and its references must agree with the declaration.
- Keep the monomorphic self assumption local to `rec`. Check the final
  recursive equation before closing proofs. If it fails, invalidate all
  judgments depending on it, including facts obtained through a `let`
  or a guard outside the use's subtree. Keep independent judgments and
  the original conflict. In [bad](occurrence-examples.md#recuseattl) the
  self call must give a List to `is-nil`, while the two arms return Rat.
  The recursive equation fails even though the program only prints `1`.
- Unproved user obligations keep their gaps and dependencies. Missing
  internal evidence for a claimed proof, duplicate classifications,
  mismatched bindings, a use outside the recorded arm, a dangling
  dependency or an inconsistent projection is an internal failure.
  Validate before emitting a completed report.

The [macro](occurrence-examples.md#guardscopeattl) substitutes one
`(head xs)` twice. Its body becomes
`(add (if (is-nil xs) 0 (head xs)) (head xs))`. The two operators have
the same written line and column. Only occurrence 7 inherits nonempty.
Occurrence 11 retains the empty-List gap. The comparison tool shows both
judgments and a partial whole program. The same rule applies through
a macro in a renamed library.

## Running and reporting a check

The selector is `--check=occurrence`. Accept the same single
file operand or `--program` with an entry file and its supplied libraries
as the other selectors. Keep plain `--check` equivalent to `--check=hm`.
No new alias, prompt command, source form, binding, public tag or runtime
operation is involved. The [offline comparison](learning-tools.md)
appends a fifth row after System Fω and retains its existing exit
policy. Checking a file and running it remain separate commands.

Use the [existing report](../../runner/static/report.rkt), including
the scope, module order, escaping, `Input: erased` when applicable,
percentages, macro summary, definition order, diagnostic order and
dependency paths. Use `System: occurrence`. Ordinary definitions use
the existing HM printer. Describe a two-input definition in one sentence
with the List input first. Under `Inferred definitions`, show

```text
  process accepts (List a) or Rat and returns Rat for every data type a.
```

Use the same sentence for each such definition. Print compound types
as Lisp S-expressions with stable names shared across the two inputs
and the result. List generalized variables in first-use order. Use
`data type` for restricted variables and `type` for unrestricted ones,
repeating `and every` as needed. Omit the quantifier clause when there
are no generalized variables. This explanation adds no source notation.

After inferred definitions and before diagnostics, add a blank line
and `Evidence:` only when at least one validated use exists. Order
lines by the expanded registry, one per proven application, indented
two spaces. Start at the operator location for a guarded operation and
at the argument location for a case selection. Use the existing
file, line and zero-based column convention. Append the existing
expansion chain and occurrence to every copied location. For a
synthetic operation use the enclosing written form and its child path.
Use the resolved public spelling and escaped source names for display.

For [first.attl](occurrence-examples.md#firstattl), expect this report.

```text
Static type check: FULL PASS
Scope: first.attl; all source definitions and expressions
System: occurrence
Definitions: 1/1 fully checked (100.0%)
Expressions: 15/15 fully checked (100.0%)
Unproved regions: 0
Type conflicts: 0

Inferred definitions:
  first-or-zero : List(Rat) -> Rat

Evidence:
  first.attl:3:21 head uses nonempty xs from is-nil false at first.attl:3:7.
```

Use `empty`, `nonempty`, `Ok` or `Err` in the fact position. For
[process.attl](occurrence-examples.md#processattl) the evidence section
names both the test and the use that imposed the input requirement.

```text
Evidence:
  process.attl:6:16 process accepts Rat from is-list false at process.attl:3:7, required at process.attl:5:12.
  process.attl:7:16 process accepts (List Rat) from is-list true at process.attl:3:7, required at process.attl:4:11.
```

Use the first argument occurrence establishing the outer constructor
in registry order. Retain the constraints establishing nested types for
diagnostics. The offline inspector shows the same evidence at a
selected guard, operator or application, including which arm proved
it. For an unguarded use show the original missing proof. A direct
call with no matching input names both expected alternatives and the
actual type at the argument. A nested mismatch names the selected
case and reports the failed component equation there. A reversed pair
names the incompatible use and the test that excludes it.

| Outcome | Treatment |
| --- | --- |
| Every obligation discharged | FULL PASS, exit 0 |
| Finite conflict, reversed pair or incompatible supported argument | `TYPE_CONFLICT`, FAIL, exit 1 |
| Unknown variant or emptiness | `UNREPRESENTED_ERROR_ALTERNATIVE`, PARTIAL, exit 2 |
| Unsupported data domain or infinite type | Existing `UNSUPPORTED_DATA_DOMAIN` or `RECURSIVE_TYPE_REQUIRED`, PARTIAL, exit 2 |
| Unresolved input or use of a two-case function outside direct calls | `UNSUPPORTED_CONTRACT` at the use, PARTIAL, exit 2 |

Keep all primary reasons. A conflict wins over gaps. A failed definition
retains ordinary dependency reporting. Preserve exit 64 for command
misuse, 65 for invalid source, 66 for unavailable input, 70 for internal
or catchable delivery failure and 130 for interruption. A successful
exit requires complete analysis and flushed output. Do not replay a
partly delivered report. A full pass says what holds on a normal
return under the contracts. It proves neither termination nor success
of effects.

## Acceptance boundaries

The [executable examples](occurrence-examples.md) fix the sources,
released outcomes and measured occurrence judgments. Apply the following
comparisons as well.

- Replace a guarded call with its handwritten expansion. Change only
  the spelling of the variable or supply a library rename. Require the
  same erasure up to binding names, runtime behavior and local judgment.
  Shadowing must follow the new identity. Keep the ordinary source counts
  for each spelling. Test both an active unquote and a discarded copy.
- Preserve the [comparison examples](learning-tools.md), the
  [static corpus](../static-checking-corpus.md) and every old command.
  For examples outside these new rules the fifth checker uses the HM
  judgment on the erasure. No behavior changes in the prompt or in
  ordinary files and linked programs.
- Validate the same evidence in the command and checkout tool. Test
  absent and mismatched evidence, failed recursion, interruption,
  invalid input, delivery failure, aliasing and hand-expanded forms.
  Replay the comparisons from source and a relocated candidate as
  specified in the [plan](../../PLAN.md#phase-ot9--verify-a-clean-candidate).
  Keep the checkout tool separate from the binary.

The [core amendment](../specifications/01-greenfield-core-language.md#occurrence-typing-amendment-2026-12-27),
[purity amendment](../specifications/02-type-tags-and-absolute-lambda-purity.md#occurrence-typing-amendment-2026-12-27)
and [naming amendment](../specifications/03-canonical-public-naming-and-host-isolation.md#occurrence-typing-amendment-2026-12-27)
define the limits of this work. General unions, subtyping, user-defined
predicate rules, arbitrary logical formulas and numeric refinements
remain outside it.
