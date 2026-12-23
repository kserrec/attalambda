# Explicit System F for AttaLambda

**Implemented on the development branch.** Use the
[source launcher](../../README.md#try-system-f-from-source) to compare all
three systems. The published 0.10.0 download supports `hm` and `simple`.
Only the untyped examples and erasures run on that release.
The [System F amendments](../specifications/README.md#explicit-system-f-amendments-2026-12-22)
specify the rules behind the examples.

## The first example

An identity function takes a value and returns it. To say this works for
every type, introduce a type parameter before the value parameter.

```lisp
(def identity =
  (type-lambda (a)
    (lambda ((: x a)) x)))

((type-apply identity Rat) 7)
```

Read the call from the inside out. Choosing `Rat` gives a function of type
`(-> Rat Rat)`. Applying that function to `7` gives a `Rat`. Only the second
application survives when the program runs.

## One program, three explanations

Here is the [README experiment](../../README.md#compare-two-programs)
with a polymorphic parameter. The new information is exactly what
`use-both` needs to know about `f`.

**System F source**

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

**Erasure, runnable in 0.10.0**

```lisp
#lang attalambda
(def identity = (lambda (x) x))
(def use-both f = (if (f TRUE) (f 1) 0))
(print (use-both identity))
```

| Mode | Result | Reason |
| --- | --- | --- |
| Run | Prints `1` | The first call returns true, so only the branch returning `1` is selected. |
| `simple` | FAIL | Both calls through `f` must agree on one input type. |
| `hm` | FAIL | The definition of `identity` is polymorphic, but the parameter `f` still has one monomorphic type. |
| `system-f` | FULL PASS | The type of `f` allows both specializations. The condition is a `Bool` and both branches are `Rat`. |

The checker must derive `(-> (forall (a) (-> a a)) Rat)` for
`use-both`. The universal is the **input type** of the function. The caller
supplies one function and the body chooses how to specialize it. This
is higher-rank polymorphism.

Now keep `use-both` and replace the definition and call around it.

| System F source | Erasure |
| --- | --- |
| `(def inc (: n Rat) = (add n 1))` | `(def inc n = (add n 1))` |
| `(print (use-both inc))` | `(print (use-both inc))` |

All three must fail. The older systems still find the conflict inside
`use-both`. System F accepts its body and rejects `inc` at the call site.
It needs `(forall (a) (-> a a))` and receives `(-> Rat Rat)`. Running the
erasure produces an Error from `add` on `TRUE`, propagated through `if`.

## Five forms

| Source | Where it belongs | Meaning |
| --- | --- | --- |
| `(: x A)` | Binding position | Bind the value name `x` at type `A`. |
| `(-> A B)` | Type | A function taking an `A` and returning a `B`. |
| `(forall (a) B)` | Type | For every type `a`, the type `B`. |
| `(type-lambda (a) e)` | Expression | Bind the type variable `a` in the term `e`. |
| `(type-apply e A)` | Expression | Instantiate the outermost universal in the type of `e` at `A`. |

This is Church-style System F. The programmer supplies parameter types
and writes type abstractions and applications explicitly. The checker
computes the result type. The names `forall` and `type-lambda` also appear
in [Typed µScheme](https://www.cs.tufts.edu/comp/105-2020f/slide-cache/slides-29f066307b56392bc7377655e914b413.pdf).
Here `type-lambda` introduces a type parameter in a term and `type-apply`
supplies it. The language gains no type-level functions.

Use the [same Lisp grammar](../specifications/01-greenfield-core-language.md#permanent-lisp-syntax-amendment-2026-12-22)
throughout. Each arrow has two operands. Each universal or type abstraction
binds one variable. Each type application supplies one type. Nest these
forms for more arguments. Existing currying still makes
`(def choose (: x Rat) (: y Bool) = x)` shorthand for a definition with
two nested unary lambdas. Its type is `(-> Rat (-> Bool Rat))`.

### Binding and scope

- A parameter of `lambda`, `def`, or `rec` may be an identifier or one
  annotated binder. In `(lambda ((: x Rat)) x)` the outer list holds
  parameters and the inner list describes one. In `(lambda (x : Rat) x)`
  all three identifiers remain ordinary parameters. Mixing annotated and
  plain parameters is legal. Each plain parameter leaves a gap in System F.
- Recognize `:` only in that binding shape and the annotated recursive
  name described below. The name of a `def` and each `let` binder remain
  plain identifiers. Recognize type constructors only in type positions.
  A term named `Rat`, `forall`, `->`, or `:` keeps its meaning.
- Resolve `type-lambda` and `type-apply` as shadowable expression forms
  using the existing lexical binding rules. A user's local, module, or
  interactive binding wins. A call to such a binding is ordinary value
  application, even when its shape resembles one of these forms.
- Maintain separate contexts for type variables and term variables.
  A `forall` binds only in its body type. A `type-lambda` binds in its
  body, including all nested annotations and type arguments. A type name
  creates no term dependency. Resolve each occurrence to its nearest
  binder in the appropriate context. Reusing a name introduces a fresh
  identity, leaving all prior references intact. A type binder accepts
  any identifier except `forall`, `->`, and the fixed base and container
  names [below](#library-constants). Term binders keep their existing rules.

The type grammar is closed. A type is a variable, a base name, or an
arrow, universal, or container form with exactly its required operands.
A bare `List`, `(-> Rat)`, or `(F Rat)` is malformed. A bare `F` is a variable whose
scope the System F checker must verify. A type binder list contains
exactly one identifier. No type position admits a value expression.

## The five typing rules

The pure fragment follows the [System F rules in Cambridge's Type Systems
lectures](https://www.cl.cam.ac.uk/teaching/2122/Types/lec-5-handout.pdf#page=5).
Start with empty contexts. A type variable must be in scope, an arrow
requires two well-formed types, and a universal checks its body with its
variable in scope. Universals are legal on either side of an arrow and
inside other universals.

| Term | What to check | Synthesized type |
| --- | --- | --- |
| `x` | Look up the resolved term binding. | Its exact type, including any universals |
| `(lambda ((: x A)) e)` | Check `A`. With `x` bound to `A`, derive `B` for `e`. | `(-> A B)` |
| `(f x)` | Derive `(-> A B)` for `f` and `A` for the argument. | `B` |
| `(type-lambda (a) e)` | Introduce a fresh, rigid type variable. Under it derive `B` for `e`. | `(forall (a) B)` |
| `(type-apply e A)` | Derive `(forall (a) B)` for `e` and check that `A` is well formed. | `B` with `A` substituted for the bound `a` |

Fresh means the new variable is absent from the free type variables of
the incoming term context. Rigid means the body must work for an arbitrary
type. It cannot decide that `a` means `Rat` because it uses `add`.

For example, in `(type-lambda (a) (lambda ((: x a)) (type-lambda (a) x)))`
the inner binder does not rebind the type of `x`. The result is
`(forall (a) (-> a (forall (b) a)))`. Ending it with `(forall (b) b)`
would let a caller turn an arbitrary value into a value of any other type.

Compare types structurally up to consistent renaming of bound variables
(alpha-equivalence). For example, `(forall (a) (-> a a))` and
`(forall (b) (-> b b))` are equal. Distinct free variables stay distinct.
There are no casts or subtyping rules.

### Two tests that distinguish the rules

**Capture avoidance.** Let `keep` return the first of two arguments.
Its type is `(forall (a) (forall (b) (-> a (-> b a))))`. In a scope
with its own `b`, the type of `(type-apply keep b)` must be
`(forall (c) (-> b (-> c b)))` for fresh `c`. The argument still refers
to the outer `b`. Substitution follows binder identities, stops at
shadowing binders, and renames inner binders as needed for display.

**Impredicativity.** A type argument may itself be universally quantified.
The [polymorphic self-application example](https://groups.seas.harvard.edu/courses/cs152/2024sp/lectures/lec14-polymorphism.pdf#page=3)
uses this property. In AttaLambda, using the definition above,

```lisp
((type-apply identity (forall (b) (-> b b))) identity)
```

has type `(forall (b) (-> b b))`. For any type `T`, specializing `identity`
at `T` gives `(-> T T)`. Here `T` is the entire universal type. The argument
has exactly that type up to renaming. The erasure is `(identity identity)`.

## What the three checkers see

| Mode | Input | Meaning |
| --- | --- | --- |
| Run a file or enter an expression | Erased term | No static judgment. Evaluate as usual. |
| `--check=simple` | Erased term | One consistent type per user binding |
| `--check` or `--check=hm` | Erased term | Rank-1 inference with generalization at definitions and source lets |
| `--check=system-f` | Source with explicit types | Check the written types and uses against the rules above and the contracts below |

The new command `attalambda --check=system-f FILE.attl` follows the same
one-file rules and never evaluates user code. The older checkers **do
not validate annotations**.
Only when the file contains type syntax, add `Input: erased` after their
`System:` line. Preserve reports byte for byte on existing source. Show
`System: system-f` on the new path and display inferred types as Lisp
forms with stable, unambiguous binder names.

### Erasure

Strip `(: x A)` to `x` in a binder. Replace both `(type-lambda (a) e)`
and `(type-apply e A)` by the erasure of `e`. Recurse over the ordinary
term structure. Preserve source binding identities, declaration order,
literal kinds, and the original locations of surviving terms. An annotation
cannot introduce a reference to a value, hide a dependency cycle, or
turn an expression into a declaration.

Erase **resolved syntax**. For example, consider this condition.

```lisp
(let else = (type-lambda (a) FALSE)
  (cond ((type-apply else Rat) 1)
        (else 0)))
```

The first clause tests a variable. Only the second uses the `else` marker.
After erasure and lowering `cond`, this is `(let else = FALSE (if else 1 0))`
with the built-in `if`. It returns `0`. Stripping the type syntax and
reading the text again would instead produce two `else` clauses.

Erasure defines execution even when checking would fail. No type argument,
extra thunk, wrapper lambda, cast, or extra evaluation survives. In
particular, `(type-lambda (a) (stdout "once"))` erases to `(stdout "once")`.
Demanding two specializations of the same shared binding must still perform
the output once. A type abstraction by itself cannot delay an effect.
Keep runtime tags, Error propagation, lazy branches and the sole host.

## AttaLambda extensions

The five rules describe the calculus. These additional rules account for
the language in which we use it. They rely on the same trusted library and
host contracts as the [released checkers](../API.md#optional-static-checking).
They give no guarantee of termination, successful I/O, or parametric behavior
of arbitrary host operations.

### Definitions and recursion

Check an acyclic `def` or a `let` initializer once. Bind its exact type
in the usual scope, including explicit universals. A use of a polymorphic
variable retains those universals until `type-apply` removes one. Never
generalize a user binding implicitly, guess an omitted parameter type, or
fall back to `hm`. Sequential `let`, forward references, and currying keep
their existing scopes. The checker synthesizes result types, so a separate
return annotation is unnecessary.

General recursion is an extension. To check a `rec`, use the same binder
notation to give the recursive name its entire type.

```lisp
(rec (: loop (-> Rat Rat)) (: n Rat) = (loop n))
```

Assume that closed type for self-references only while checking the
curried body. Require the derived type to equal the assumption. Publish
the binding only if the proof succeeds. On failure, invalidate every use
that depended on the provisional assumption. Check before fixed-point
lowering. Initially support a self type with no `forall` anywhere inside
it. A missing self type or one containing a universal leaves a gap. Neither
licenses an assumption. Still visit the entire body. An independently
known mismatch is a conflict. The example checks and diverges if called.
Its erasure is `(rec loop n = (loop n))`.

### Library constants

Use the [audited catalog](../static-checking-contracts.md) by resolved
binding identity. The base types are `Rat`, `Bool`, `String`, `Char`, `Byte`,
`Unit`, and `Error`. The container forms are `(List A)`, `(Option A)`,
`(Result A)`, and `(Map K V)`. In type positions these constructor names
are fixed. Keep `String` distinct from `(List Char)`. Only the success
type varies in `Result`. Its Err payload is always `Error`.

Keep ordinary calls such as `(if TRUE 1 0)` and `(print 1)` short. A
library scheme describes a family of permitted instances. Determine an
instance locally at the **resolved library occurrence**.

1. Take any leading explicit type arguments in catalog order, one at a
   time. For example, `(type-apply NIL Rat)` has type `(List Rat)`. A
   supplied argument fixes its variable. A conflicting use fails.
2. For remaining scheme variables, match the supplied value argument types
   against the catalog's input types in that call. Determine each argument's
   type independently. Treat `(f x y)` and `((f x) y)` identically. Stop
   at the catalog arity, a binding boundary, or a type application to the
   result. Apply any remaining arguments using the ordinary rules.
   Only the catalog variables may be solved. Repeated occurrences must
   agree up to alpha-equivalence. For `if`, the condition must be `Bool`
   and the two branches must agree. Use the same rule for the hygienic
   `if` in `cond`. A nonempty `list` supplies the common element type to
   its generated `cons` and `NIL`. The empty `(list)` follows `NIL`.
3. Require a unique instance and discharge every data restriction before
   using its type. If the arguments leave a variable undetermined, report
   a gap and name the missing type argument. For example, bare `NIL` needs
   an element type. Write `(cons 1 (type-apply NIL Rat))` or `(list 1)`.
   Specialize a polymorphic primitive before passing or aliasing it.
   Never transfer implicit instantiation to user bindings or to a
   returned universal.

Classify the library reference and the intermediate applications using
the instance found for that occurrence. For example, `((if TRUE) 1 0)`
has a single consistent instance at `Rat`. Its inner `(if TRUE)` is fully
checked there. In `(def choose = (if TRUE))` no evidence fixes the result
type. This is PARTIAL even if a later use of `choose` supplies numbers.
Writing `(def choose = ((type-apply if Rat) TRUE))` makes it explicit.
No argument from another occurrence can complete a proof.

This is local inference for library schemes only. For an explicitly
polymorphic `identity`, the call `(identity 7)` is a type conflict. The
required call is `((type-apply identity Rat) 7)`.

The catalog's `:data` restriction cannot become an unrestricted universal.
Data includes the six non-Error base types and recursively valid containers.
Check every container parameter, including map keys and values. Retain the
map comparator obligation. A function, a universal, `Error`, or an arbitrary
rigid type variable cannot supply evidence of this domain. Preserve
unsupported data uses as gaps. In particular, `(type-lambda (a) ...)`
cannot justify printing an arbitrary value of type `a`.

Apply the same restriction when forming a container in an annotation
or a type argument. `(List (-> Rat Rat))` is syntactically valid but
outside the data domain. A later specialization cannot discharge a gap
inside a universal body. Quantified types remain unrestricted in the
pure calculus, including as arguments to `identity`.

Partial catalog rows retain their gaps through aliases, type applications,
and higher-order uses. Check known input obligations up to their audited
arity. Never use a success hint as a result type, even if an annotation
would agree with it. An unproved operand cannot turn a known nonfunction
into a function or suppress another independently established conflict.

### Source errors and verdicts

| Situation | Outcome |
| --- | --- |
| Malformed binding or type form, wrong constructor arity, invalid ordinary source | Existing invalid-source path, status 65 for files. All modes require well-shaped syntax. |
| Unbound type variable, wrong argument type, applying a nonfunction, or instantiating a nonuniversal | `FAIL` (1) under System F. Only this mode checks the scope and meaning of written types. |
| Missing binder annotation, insufficient library evidence, or an unsupported contract | `PARTIAL` (2) unless there is a conflict |
| Every source obligation discharged | `FULL PASS` (0) |

In a partial body, visit all children and report independent conflicts.
An unknown has no established type. Distinguish it from a bound universal
variable. Preserve conflict precedence, reason paths, source locations,
and the existing operational statuses. Point to the offending argument
or binder and give the rule and expected and actual types when available.
For an unbound type variable, identify the unbound occurrence directly.
Never invent a comparison type just to format the diagnostic.

Count each source definition and expression once. In System F, count each
explicit type abstraction and application as one expression with a body or
operator child. Attach type and binder obligations to the owning expression
or definition. They are never extra executable expressions. In erased modes
count only the surviving source terms. Generated curried applications and
sugar never inflate the counts. Include dead branches and unused definitions.

For the [complete comparison](#one-program-three-explanations) the
denominators are two definitions in all three modes, 16 expressions after
erasure and 19 in System F. The difference is one type abstraction and
two type applications. The parameter annotations add no expressions.

## Acceptance examples

Use a fresh file for each row. Rows mentioning `identity` use the
corresponding definition from [the comparison](#one-program-three-explanations).
The run, `simple`, and `hm` columns describe 0.10.0 on the erasure. The
final column gives the required judgment on the System F source.

| System F source | Erasure | Run | `simple` | `hm` | `system-f` |
| --- | --- | --- | --- | --- | --- |
| `(print ((type-apply identity Rat) 7))` | `(print (identity 7))` | `7` | FULL PASS | FULL PASS | FULL PASS |
| `(print (identity 7))` | `(print (identity 7))` | `7` | FULL PASS | FULL PASS | FAIL, missing instantiation |
| `(print ((type-apply identity Rat) TRUE))` | `(print (identity TRUE))` | `TRUE` | FULL PASS | FULL PASS | FAIL, expected `Rat` |
| `(print (type-apply 7 Rat))` | `(print 7)` | `7` | FULL PASS | FULL PASS | FAIL, expected universal |
| `(print ((lambda (x) x) 7))` | Same | `7` | FULL PASS | FULL PASS | PARTIAL, missing parameter type |
| `(print (head (list 1)))` | Same | `1` | PARTIAL | PARTIAL | PARTIAL, possible Error |

In the first five rows both older checkers can assign a single consistent
type to every use in that file. The final row retains the catalog gap
even though this particular list has an element.

For impredicativity, follow the `identity` definition with these two forms.

| System F source | Erasure |
| --- | --- |
| `(def copy = ((type-apply identity (forall (b) (-> b b))) identity))` | `(def copy = (identity identity))` |
| `(print ((type-apply copy Rat) 7))` | `(print (copy 7))` |

This prints `7`. The `simple` result is PARTIAL because a single type for
both occurrences would require a recursive type. The `hm` result is FULL
PASS because it can instantiate the two occurrences independently. System F
must also give FULL PASS, for the [explicit derivation](#two-tests-that-distinguish-the-rules)
above. Acceptance of the erasure by `hm` alone would miss that distinction.

### Review cases

Use each fragment independently. These cases separate syntax, conflicting
types, and missing evidence. A type error can coexist with a successful run.

| Fragment | System F | Reason |
| --- | --- | --- |
| `(lambda ((: x (-> Rat))) x)` | Invalid source (65) | The arrow lacks a result type. Every mode rejects the form. |
| `(lambda ((: x a)) x)` | FAIL | The type variable is free. Other modes see the identity function. |
| `(type-lambda (a) (lambda ((: x a)) (add x 1)))` | FAIL | The parameter is rigid. The body requires a number. |
| `(type-lambda (a) (lambda ((: x a)) (print x)))` | PARTIAL | No proof that every type belongs to the catalog's data domain. |
| `(type-apply NIL Rat)` | FULL PASS | The supplied type establishes the element domain. |
| `(type-apply NIL (-> Rat Rat))` | PARTIAL | A function lacks the required data representation. Check only. |
| `(rec (: f (-> Rat Rat)) (: n Rat) = TRUE)` | FAIL | The body returns a Boolean. Discard the assumed signature. |
| `(rec f (: n Rat) = (f n))` | PARTIAL | The recursive name lacks a type. |
| `(add TRUE (head (list 1)))` | FAIL with a gap | The first argument conflicts independently of the unproved second argument. |

Keep a separate compatibility case where `type-apply` is a value binding.
Its use precedes its definition. A left-to-right search for new keywords
would misread the value argument `5` as a type.

```lisp
#lang attalambda
(def result = (type-apply (lambda (n) n) 5))
(def type-apply f x = (f x))
(print result)
```

This file prints `5`. Both released checkers fully check it. Their reports
must omit `Input: erased`. In System F the plain parameters leave gaps.

### Compatibility tests for implementation

1. **Erasure and scope.** Compare the pre-runtime expansion of each pair
   up to bound names and source locations. Exercise local, forward, and
   interactive shadowing of both new expression forms. Retain the three
   arguments of `(lambda (x : a) x)`. Test nested type binders with equal
   names, a type and a term with the same name, capture avoidance, an
   escaped variable, and rejection of `add` on a rigid type variable.
2. **Laziness and Errors.** Use the annotated `loop` above in
   `(print (if TRUE 1 (loop 0)))`. Both versions must print `1` and
   terminate. A bad application in an unselected branch must still be
   checked. Compare the entire Error trace and exit status for the
   `inc` example. Keep runtime checks even after a static pass.
3. **Effects and sharing.** Define
   `(def act = (type-lambda (a) (stdout "once")))`, then demand
   `(type-apply act Rat)` and `(type-apply act Bool)`. Both this and
   `(def act = (stdout "once"))` followed by two references to `act`
   must print `once` exactly once. Contrast two independent calls and
   check their order. Run the existing non-execution tests in all modes,
   including file, network, input, output, and exit cases.
4. **Reports.** Compare every 0.10.0 [corpus](../static-checking-corpus.md)
   report and status under all three existing flag spellings. Include
   unused code, aliasing a partial contract, a gap plus an independent
   conflict, and malformed metadata. Verify both coverage denominators
   against original spans. Reject an implementation that treats a
   `:data` obligation as arbitrary polymorphism.

<a id="before-implementation"></a>

## Implementation boundaries

One restricted reader and one binding-aware expander serve all modes.
The [source view](../../lang/static-source.rkt) preserves type syntax
until [validation and projection](../../lang/static-data.rkt). A nested
universal is a [System F type](../../runner/static/system-f-types.rkt).
The older [rank-1 scheme](../../runner/static/types.rkt) remains an
environment entry. The [explicit checker](../../runner/static/system-f.rkt)
and [library matcher](../../runner/static/system-f-library.rkt) share the
trusted catalog, source accounting and report boundaries.

The [implementation phases](../../PLAN.md#system-f-milestone) track the
work separately from the [released API](../API.md#type-systems).
