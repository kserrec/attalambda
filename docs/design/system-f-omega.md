# System Fω

**System Fω is the fourth optional checker on `milestone-system-f-omega`.**
The [source launcher](../../runner/attalambda.rkt) on this branch
accepts `--check=system-f-omega` for files and linked programs.
The public 0.11.0 download and `main` offer `simple`, `hm` and
`system-f`. See the [implementation plan](../../PLAN.md#system-f-omega)
for the verification record. To try the examples, follow the
[source setup](../../README.md#run-it-from-source) and the
[comparison of all four systems](../../README.md#keep-the-same-container).

## What can vary?

In [System F](system-f.md), you can give a function a type argument.
In System Fω, that argument can itself be a function from types to
types. For example, `List` takes `Rat` to `(List Rat)` and `Bool` to
`(List Bool)`. We call `List` a **type constructor**.

A **kind** describes what a type expression can do.

| Type expression | Kind | Meaning |
| --- | --- | --- |
| `Rat`, `Bool`, `(List Rat)` | `*` | A complete type suitable for a term |
| `List`, `Option`, `Result` | `(-> * *)` | Supply one complete type to get a complete type |
| `Map` | `(-> * (-> * *))` | Supply a key type, then a value type |
| `(Map String)` | `(-> * *)` | The key type is fixed, the value type is open |

A kind describes the shape of a type expression. Separate rules still
decide whether a library operation supports the data you give it.

### One difference, one rule

This **Fω** function takes a constructor as a type argument. It ignores
that choice when computing the answer.

```lisp
#lang attalambda
(def seven = (type-lambda ((: F (-> * *))) 7))
(print (type-apply seven List))
```

Change only `List` to `(List Rat)`. The first program passes Fω.
The second fails because `seven` expects `(-> * *)` and receives
`*`. Both erase to `(def seven = 7)` followed by `(print seven)`.
Both print `7`.

The reverse happens with the ordinary System F identity.

```lisp
#lang attalambda
(def id = (type-lambda (a) (lambda ((: x a)) x)))
(print ((type-apply id (List Rat)) (list 7)))
```

The short binder `(a)` means `a` has kind `*`. Here `(List Rat)`
works and bare `List` has the wrong kind. The version above already
runs and checks on `main`.

## One operation, two containers

Here is a **System F** program you can run today.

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

The result is `[7]SOME(7)`. System F can already express this because
the caller chooses one complete result type at a time. With **Fω**
we can move the choice of `Rat` into the function's type.

```lisp
#lang attalambda
(def at-seven =
  (type-lambda ((: F (-> * *)))
    (lambda ((: inject (-> Rat (F Rat)))) (inject 7))))
(def singleton (: n Rat) = (list n))
(def present (: n Rat) = (some n))
(print ((type-apply at-seven List) singleton))
(print ((type-apply at-seven Option) present))
```

The constructor determines the type. The caller still supplies the
operation that builds the value. Both programs erase to this runnable Lisp.

```lisp
#lang attalambda
(def at-seven inject = (inject 7))
(def singleton n = (list n))
(def present n = (some n))
(print (at-seven singleton))
(print (at-seven present))
```

### Where the extra power matters

Now require **the same constructor** on both sides of an arrow.
This **Fω** example uses `F` at two different arguments.

```lisp
#lang attalambda
(def transform =
  (type-lambda ((: F (-> * *)))
    (lambda ((: change (-> (F Rat) (F Bool))) (: xs (F Rat)))
      (change xs))))
(def change (: xs (List Rat)) = (list (is-nil xs)))
(print ((type-apply transform List) change (list 7)))
```

Choosing `List` requires `change` to have type
`(-> (List Rat) (List Bool))`. The program prints `[FALSE]`.
For `Option`, replace the final two forms with these.

```lisp
(def change (: x (Option Rat)) = (some (is-some x)))
(print ((type-apply transform Option) change (some 7)))
```

This prints `SOME(TRUE)`. To see the rule fail, return to the
`List` version and change only the definition of `change`.

```lisp
(def change (: xs (List Rat)) = (some (is-nil xs)))
```

Fω must identify the callback argument. It returns `(Option Bool)`
where `(List Bool)` was required. Execution still prints `SOME(FALSE)`.
Two unrelated System F parameters for the input and output types
would lose that constraint. You can check the specific `List` case on
`main` by writing the specialization yourself.

```lisp
#lang attalambda
(def transform (: change (-> (List Rat) (List Bool))) (: xs (List Rat)) =
  (change xs))
(def change (: xs (List Rat)) = (some (is-nil xs)))
(print (transform change (list 7)))
```

## Reading types

Keep the [System F binding positions](system-f.md#binding-and-scope).
The extension has three parts.

1. **Kinds.** Write `*` or `(-> K J)` in a kind position. Each
   `type-lambda` and `forall` binds one variable, either `(a)` for
   kind `*` or `((: a K))` for an explicit kind. For example,
   `(forall ((: F (-> * *))) (-> (F Rat) (F Rat)))` quantifies
   over constructors. No kind inference or kind variables.
2. **Application.** In a type position, `(T U)` applies one type
   expression to another. Its head can itself be an application or a
   type-level lambda. Nest applications for more arguments. Preserve
   `(Map K V)` as the established spelling of `((Map K) V)`.
   Bare `List`, `Option`, `Result` and `Map` name constructors.
   `(-> A B)` remains a binary type form, and `forall` always requires
   a binder and body. Neither marker stands alone.
3. **Abstraction.** In a type position, `(lambda (a) T)` computes
   a type from a type. The same single-binder convention applies,
   including `(lambda ((: F (-> * *))) (F Rat))`. In a term position,
   `lambda` still binds values, `type-lambda` still abstracts over
   a type argument and `type-apply` still supplies one.

For example `((lambda (a) (List a)) Rat)` computes `(List Rat)`.
One reason to allow both spellings is that an author can also write
`(lambda (a) (Option (List a)))` without naming a new constructor.

The new markers are contextual. Preserve all existing term bindings
and the existing set of legal type variable names. In particular,
`*` denotes a kind only in a kind position. The three-element type
form headed by `lambda` introduces a binder. In a two-element type
application `(lambda T)`, the head refers to a type variable spelled
`lambda`. The sole nullary form `(Symbol)` still denotes the base
type. Bare `Symbol` remains a variable, so `(Symbol A)` now applies
that variable, never the base type. A free variable is a checking
error even in operator position.

Reject malformed syntax during expansion in every mode. Examples
include `(Rat)`, `(List Rat Bool)`, `(-> Rat)`, `(forall (a b) a)`,
`(lambda (a b) a)` in a type position and a kind such as `(-> *)`.
Valid syntax with a wrong kind, such as `(: x List)` in a parameter
list or the type application `(Rat Bool)`, reaches the checker. This
is a deliberate change for previously rejected source. It can now
execute unchecked by erasure.

Resolve bound type names by fresh identity in their own lexical scope.
A binder scopes over its body only. Traverse the head and operand of a
type application. In macros, a caller's `F` must survive an introduced
binder of the same spelling, including after import, renaming or
interactive loading. Preserve existing term shadowing of `type-lambda`
and `type-apply`. A quoted form or a discarded macro argument creates
no type obligation. A live insertion follows the ordinary rules.

## Checking and equality

Use the kinding and polymorphic typing rules in
[Higher-Order Polymorphism](https://www.khoury.northeastern.edu/home/amal/course/7480-s12/fomega-notes.pdf#page=6)
with the Lisp spellings above. The [System F term rules](system-f.md#the-five-typing-rules)
still apply, with a kind for each rigid type variable.

- Base types, including `(Symbol)`, have kind `*`. Use the constructor
  kinds in the table. A variable has the kind of its lexical binder.
- An arrow needs two operands of kind `*`. A universal may bind a
  variable of any kind and must have a body of kind `*`. Each result
  has kind `*`. Every type assigned to a term must have kind `*`.
- If `T` has kind `(-> K J)` and `U` has kind `K`, then `(T U)` has
  kind `J`. A type-level lambda binding a variable of kind `K` with a
  body of kind `J` has kind `(-> K J)`. Kinds can nest to any finite
  depth. Check both operands, including unused arguments, before
  reducing an application.
- A term's `type-lambda` produces a universal with the binder's kind.
  For `type-apply`, require a universal and a type argument of its
  binder's kind. Substitute by identity, avoiding capture. Keep
  impredicative instantiation at kind `*`. Never specialize a user
  term implicitly.
- Compare well-kinded types at the same kind throughout the checker,
  including inside arrows, applications and binders. Use **αβη equality**
  at the type level. This choice makes a constructor interchangeable
  with a function that just applies it to its argument.

| Rule | Equal expressions | Limit |
| --- | --- | --- |
| α, rename a binder | `(forall (a) (-> a a))` and `(forall (b) (-> b b))` | Binder kinds must match. Preserve distinct free identities. |
| β, substitute an argument | `((lambda (a) (List a)) Rat)` and `(List Rat)` | Respect shadowing and freshen inner binders. |
| η, remove a forwarding lambda | `(lambda (a) (F a))` and `F` | The binder must be absent from the free variables of `F`. |

For a test that needs η, give `H` kind `(-> (-> * *) *)`. Then
`(H List)` and `(H (lambda (a) (List a)))` must agree even though
`H` is unknown. They must differ from `(H Option)`. For a capture test,
in the scope of a type variable `b`, reduce
`((lambda (a) (forall (b) (-> a b))) b)` to
`(forall (c) (-> b c))`. The input type is still the outer `b`.

Use structural comparison of normalized types with stable, capture-free
display names. Do not normalize terms, expand definitions to compare
types, infer higher-order substitutions or equate types by testing sample
values. Keep type reduction in the requested checker. Share repeated
work within a check. An interrupted or incomplete comparison supplies
no evidence of equality or inequality.

### What a kind cannot prove

Keep the [library restrictions](system-f.md#library-constants). In
particular, `*` does not prove a type is admissible data. A function
type has kind `*` too.

- Treat a constructor like `List` or its η expansion as an operator.
  Establishing its kind alone makes no claim about its elements.
  Evaluate type-level applications before testing the resulting
  container's data arguments. For example,
  `((lambda (a) (List a)) Rat)` is supported. With `(-> Rat Rat)`
  in place of `Rat`, the same operator leaves a data-domain gap.
- Check container obligations throughout normal term types, their
  annotations and proper type arguments, including inside universals.
  A rigid `a` in `(List a)` still leaves a gap. A constructor variable
  in `(F Rat)` is opaque. A function can pass such a value on, but
  cannot assume it is data, a List or a function.
- Recheck after substitution, including intermediate applications and
  retained input constraints. For example, the identity on
  `(F (-> Rat Rat))` can abstract over `F`. Specializing it to `List`
  exposes an unsupported element type and must withhold the result.
  A successful specialization elsewhere cannot repair an existing gap.
- Catalog variables range over proper types. Use the same occurrence,
  argument order, partial contracts and data restrictions as System F.
  Compare normalized types. Solve only catalog variables. Keep recursive
  assumptions closed and monomorphic, checking for hidden universals
  after normalization. Invalidate all dependent evidence on failure.

### Keep bidirectional checking separate

Consider `(def use (: f (-> Rat Rat)) = (f 7))`. With
`(print (use (lambda (x) x)))`, a bidirectional checker could use the
expected parameter type of `use` to supply the missing type of `x`.
In both explicit systems this remains partial, just like a standalone
`(lambda (x) x)`. Writing `(lambda ((: x Rat)) x)` instead gives a
full pass. Both programs print `7`. Keeping this rule fixed lets a
learner attribute a change in verdict to higher kinds alone.

## Execution and reports

The commands are `attalambda --check=system-f-omega FILE.attl`
and `attalambda --check=system-f-omega --program ENTRY.attl LIB.attl ...`.
The entry alone is legal. The checker token is ASCII and has no aliases.

| Mode | Treatment of live Fω syntax |
| --- | --- |
| File, explicit program, shell, `:load`, `:load-program` | Validate shapes and erase all type syntax before running. |
| `simple`, `hm`, default `--check` | Use the same erased input and `Input: erased` convention as today. |
| `system-f` | Report a conflict at the first Fω-only construct in each affected annotation or type operand. Do not silently run Fω. |
| `system-f-omega` | Check kinds and explicit types, retaining all term obligations. |

Explicit kind annotations, type-level lambdas, unsaturated constructors
and applications beyond the existing container forms are Fω syntax.
This includes an explicit `((: a *))` binder. Use `(a)` for compatibility.
For earlier valid source preserve earlier reports, counts and exit
statuses. On that fragment Fω must agree with System F on verdicts,
types and coverage. The new report begins with the usual verdict and
scope, then `System: system-f-omega`.

Attribute kind mismatches to the offending type operand with expected
and actual kinds. Attribute type mismatches to the offending expression.
Preserve file, line, column, caller, rule, definition and the existing
escaping rules. Use `TYPE_CONFLICT` for wrong kinds, free variables,
unsupported Fω syntax in System F and mismatched established types.
An unsupported data domain or missing parameter annotation leaves a gap.
Check independent children even when one fails. Retain the existing
exit statuses and precedence. Count each term-level `type-lambda` and
`type-apply` once in the explicit modes. Kinds and type-level syntax
belong to their enclosing judgment. They add no expression counts.

### Acceptance cases

Each row uses a fresh program. Checking never runs it. The output
column describes a separate unchecked run. A dash means no output.

| Program | Output | Simple | HM | F | Fω |
| --- | --- | ---: | ---: | ---: | ---: |
| `seven` applied to `List` | `7` | 0 | 0 | 1 | 0 |
| `seven` applied to `(List Rat)` | `7` | 0 | 0 | 1 | 1 |
| `id` applied to `(List Rat)`, then `(list 7)` | `[7]` | 0 | 0 | 0 | 0 |
| Same `id` applied to `List`, then `(list 7)` | `[7]` | 0 | 0 | 1 | 1 |
| System F `at-seven` with both calls | `[7]SOME(7)` | 1 | 0 | 0 | 0 |
| Fω `at-seven` with both calls | `[7]SOME(7)` | 1 | 0 | 1 | 0 |
| Fully erased `at-seven` | `[7]SOME(7)` | 1 | 0 | 2 | 2 |
| `transform` with the List callback | `[FALSE]` | 0 | 0 | 1 | 0 |
| `transform` with the Option callback | `SOME(TRUE)` | 0 | 0 | 1 | 0 |
| `transform` changing List to Option | `SOME(FALSE)` | 0 | 0 | 1 | 1 |
| Hand-specialized List to Option mismatch | `SOME(FALSE)` | 0 | 0 | 1 | 1 |
| `(lambda ((: x ((lambda (a) (List a)) Rat))) x)` | — | 0 | 0 | 1 | 0 |
| `(type-lambda (a) (lambda ((: x (List a))) x))` | — | 0 | 0 | 2 | 2 |
| `(lambda ((: x List)) x)` | — | 0 | 0 | 1 | 1 |
| `(lambda ((: x (-> Rat))) x)` | invalid source | 65 | 65 | 65 | 65 |

Here 0 is a full pass, 1 a conflict, 2 a partial result and 65 invalid
source. The two calls in `at-seven` use the same monomorphic function
in `simple`. HM generalizes the erased function. The explicit systems
require the declared type abstraction and the appropriate arguments.
For program mode repeat the examples with the abstraction in a library
and the calls in two clients. A shared definition counts once.
