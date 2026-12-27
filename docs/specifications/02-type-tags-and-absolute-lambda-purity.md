# Addendum — Type Tags and Absolute Lambda Purity

This addendum modifies and strengthens the architectural requirements of the **AttaLambda — Greenfield Core Language Specification**.

Where this addendum is more restrictive than the original specification, this addendum wins.

## A. Type-tag encoding decision

Canonical runtime type tags MUST use **Church numerals**.

For example:

```text
church-zero → ERROR-TYPE
church-one  → BOOL-TYPE
church-two  → LIST-TYPE
church-three → NAT-TYPE
...
```

Continue assigning successive Church numerals as additional types are introduced.

Do not replace these with Scott numerals merely for performance.

The project may eventually contain another five, ten, or more runtime types. This is still a sufficiently small numeric domain that the operational difference between Church and Scott numeral tags is not important enough to outweigh the simplicity and extensibility of Church tags.

Church numerals are therefore deliberately retained for:

```text
type tags
small discriminants
other tiny fixed metadata where appropriate
```

They are **not** the practical number representation.

Normal numeric values remain binary-digit-list-backed.

The architecture is explicitly:

```text
tiny identity/discriminant values
    → Church numerals

ordinary numeric computation
    → binary digit lists
```

If profiling much later demonstrates that tag comparison itself is a material bottleneck, optimization may be reconsidered then. Do not optimize it preemptively.

---

# B. Absolute object-language purity rule

This project MUST preserve the same purity discipline as `all_the_lambdas`.

This is one of the project's defining invariants, not a stylistic preference.

Before the future introduction of `host`, **every production object-language value and computation must ultimately consist only of pure untyped lambda-calculus terms.**

At the computational level, there are only:

```text
variables
one-argument lambda abstraction
function application
```

Nothing else may provide computational power.

---

# C. Every lambda takes exactly one argument

This requirement is absolute.

Production object-language code MUST NEVER use a Racket multi-argument lambda such as:

```racket
(lambda (x y) ...)
```

or:

```racket
(lambda (x y z) ...)
```

or any equivalent multi-argument host function definition.

All apparent multi-argument functions must ultimately be curried:

```racket
(lambda (x)
  (lambda (y)
    (lambda (z)
      ...)))
```

Therefore:

```text
f : A → B → C
```

really is represented as:

```text
λa.λb.result
```

not as a host-language function accepting two parameters simultaneously.

This applies everywhere in the production computational core, including:

- pair constructors;
- Boolean operators;
- list constructors;
- binary arithmetic;
- type checking;
- Error construction;
- Result operations;
- Char operations;
- String operations;
- recursive helpers;
- higher-order functions;
- the generalized arbitrary-arity typed-function machinery.

---

# D. `lambda` is the only function-construction primitive

The only primitive used to construct computational functions is:

```racket
lambda
```

and each such lambda takes exactly one parameter.

Do not use host alternatives such as:

```text
case-lambda
procedure-reduce-arity
match-lambda
lambda with multiple formals
optional arguments
keyword arguments
rest arguments
```

in production object-language computation.

Function application remains ordinary Lisp-shaped application:

```racket
(f x)
```

A call that conceptually takes several arguments is nested application:

```racket
((f x) y)
```

and not a host multi-argument call.

---

# E. `def` is sugar only

The project may provide the same style of `def` macro used by `all_the_lambdas`.

For example:

```racket
(def add x y = body)
```

is permitted only because it mechanically expands to the equivalent of:

```racket
(define add
  (lambda (x)
    (lambda (y)
      body)))
```

The apparent multi-argument syntax is therefore purely cosmetic.

`def` MUST never compile to:

```racket
(lambda (x y) body)
```

The macro's expansion should make the unary-currying invariant obvious and testable.

---

# F. Other sugar has the same restriction

Macros such as:

```text
_let
_if
_cons
```

may exist for readability.

They are not new computational primitives.

Every such form must mechanically expand into terms whose object-language computation consists only of:

```text
one-argument lambdas
application
already-pure lambda values
```

For example, `_let` is merely immediate lambda application.

Raw `_if` is merely application of a lambda-encoded Boolean selector.

Sugar must never smuggle a Racket conditional, arithmetic operation, list operation, mutation, or other host computation into the object language.

---

# G. Generalized typed functions must themselves obey unary currying

The arbitrary-arity typed-function mechanism is especially important here.

It must NOT solve arbitrary arity by constructing a host function that accepts a Racket list or multiple Racket arguments.

Instead, it must generate/return **one unary lambda at a time**.

Given expected types:

```text
[NAT-TYPE, STRING-TYPE, BOOL-TYPE]
```

the resulting typed function behaves structurally like:

```text
λarg1.
    check arg1
    λarg2.
        check arg2
        λarg3.
            check arg3
            final-result
```

The expected-type LIST tells the mechanism whether another unary lambda must be returned.

Arguments are never accumulated into a Racket array, Racket list, vector, or variadic argument structure.

Each argument arrives naturally through one lambda application.

The partially applied raw lambda function carries the computation forward.

---

# H. Error-absorbing continuations must also be unary lambdas

When type checking fails before all arguments have arrived, the mechanism described in the main specification must preserve remaining arity entirely with pure unary lambdas.

For example, failure on the first argument of a three-argument function produces the equivalent of:

```text
λignored.
    λignored.
        ERROR
```

not a host variadic function and not a Racket data structure holding pending arguments.

---

# I. No host data structures inside object-language representations

Production object-language values may not secretly contain:

```text
Racket lists
Racket vectors
Racket hashes
Racket structs
Racket strings
Racket numbers
Racket booleans
mutable cells
host exceptions
```

as computational representations.

If the AttaLambda language contains a List, Nat, Bool, Error, Result, Char, or String, that value must genuinely be represented by the lambda encodings defined by the project.

Host values may appear only at the explicit observation/tooling boundaries described below.

---

# J. Exactly allowed pre-`host` exceptions

Before `host` is introduced, deviation from the pure object-language rule is allowed only for these categories.

## 1. Tests

Test infrastructure may use ordinary Racket freely to:

- execute terms;
- compare observed outputs;
- enforce deadlines;
- create fixtures;
- report results.

Test machinery must never become part of production object-language computation.

## 2. Readers and human-facing output

Readers may use Racket to inspect completed lambda encodings and produce convenient human-readable output.

Examples:

```text
binary Nat → host number/string
Char → host character
String → host string
Error → formatted diagnostic text
```

This is a strictly one-way observation boundary.

A reader's host-level result MUST NOT be fed back into object-language logic to determine a computational result.

## 3. Macros / syntactic sugar

Macros may use Racket's syntax facilities to mechanically translate convenient notation into the permitted pure terms.

This includes tools such as:

```text
define-syntax
syntax-case
syntax-rules
```

when used solely for translation.

Macros must not perform object-language computation on behalf of programs.

---

# K. Module/tooling scaffolding is not object-language computation

Racket is also permitted to provide ordinary repository/module infrastructure such as:

```text
#lang
require
provide
top-level module bindings
CI/test discovery
```

This is implementation scaffolding, not computational machinery available to AttaLambda programs.

Top-level bindings generated by `def` may ultimately use host `define` to give a lambda term a repository-visible name.

The value bound by that name must still satisfy the pure unary-lambda invariant.

---

# L. Forbidden production shortcuts

The following must not be used to determine production object-language results:

```text
Racket if/cond/case
Racket arithmetic
Racket equality
Racket list operations
Racket strings
Racket regex
Racket loops
Racket mutation
Racket exceptions
Racket structs
Racket collections
Racket pattern matching
host recursion
```

If a feature can be built from the lambda universe, build it there.

This applies even when using the Racket operation would be dramatically easier or faster.

Performance does not justify breaking the experiment's defining rule.

---

# M. Raw algorithms remain raw

The preferred architecture is:

```text
strict typed public operation
        ↓
validate tagged arguments
        ↓
unwrap raw lambda values
        ↓
call raw lambda algorithm
        ↓
wrap resulting lambda value
```

Do not implement one typed operation by repeatedly invoking other typed public operations when the same computation can use their raw counterparts internally.

This:

- avoids redundant runtime tag checks;
- keeps type-tag performance negligible;
- mirrors the distinction between representation and public contract;
- keeps raw algorithms reusable.

---

# N. Purity tests

Add automated checks specifically for these invariants.

At minimum, test/scan production computational modules for forbidden multi-argument lambda forms.

The repository must fail CI if production object-language code introduces something equivalent to:

```racket
(lambda (x y) ...)
```

Every production lambda must have exactly one formal parameter.

Also scan for forbidden host computational forms outside explicitly allowed directories/files.

The purity checker should treat at least these locations as separately classified:

```text
production object-language code
macros
readers
tests
tooling
```

Do not rely solely on code review to enforce this requirement.

---

# O. Documentation language

`ARCHITECTURE.md` should state this prominently:

> AttaLambda does not merely avoid using host libraries for major algorithms. Its production computational terms are built exclusively from unary lambda abstraction and application. Every multi-argument function is represented by nested one-argument lambdas. Racket is used only to host/evaluate the terms, provide mechanical syntactic sugar and module tooling, test them, and observe completed values for humans. Until `host` is deliberately introduced, no other computational escape hatch exists.

This should be treated as one of the project's primary claims.

---

# P. Future `host` exception

When `host` is eventually introduced, it becomes the **single deliberate new exception** to this boundary.

At that point the architecture becomes:

```text
pure unary-lambda computational universe
                 ↕
               host
                 ↕
             outside world
```

Do not loosen any other purity rule when `host` is added.

`host` is not permission to begin implementing ordinary language functionality in Racket.

It is solely the explicit effect boundary.

---

# Milestone 4 Amendment (2026-09-01) — Tags and purity for rational and foundational types

Where this amendment conflicts with Sections A through P above, this
amendment wins. It accompanies the Milestone 4 amendments to the main
specification and the naming addendum.

## Q. Canonical tag table after Milestone 4

Type tags remain Church numerals. The canonical table becomes:

```text
0  ERROR
1  BOOL
2  LIST
3  (retired — formerly NAT; permanently unassigned)
4  RESULT
5  CHAR
6  STRING
7  RAT
8  UNIT
9  BYTE
10 OPTION
11 MAP
```

The Nat tag is retired without renumbering any existing non-Nat tag.
Church-three is never reassigned to another type. Future types continue
upward from the highest assigned tag.

Small Church discriminants remain correct for error kinds, host-operation
codes, argument positions, and similar tiny fixed metadata. Every ordinary
numeric value is a Rat backed by private binary digit lists.

## R. Absolute purity extends verbatim to the new types

Every new object-language value and every computation involving private Nat,
private Int, public Rat, Unit, Byte, Option, or Map must consist, after macro
expansion, only of variables, one-argument lambda abstraction, and function
application. This governs representations, constructors, normalization,
arithmetic, comparison, powers, conversions between object-language types,
type and value checks, error decisions, Option selection, and every Map
operation.

Racket must not calculate or decide an AttaLambda program's result. In
particular:

- Rat and Int operations may not use Racket arithmetic.
- Map may not use a Racket hash table, association list, dictionary, or any
  other host collection, and may not use Racket equality.
- No new type may use Racket conditionals, pattern matching, equality,
  loops, mutation, exceptions, or data access for object-language
  computation.

## S. Existing seams keep their exact purpose

The classified seams do not widen:

- macros may mechanically expand source — including exact integer and
  fraction literals — into pure unary lambda terms;
- the deterministic codec may translate validated values across the
  Racket/AttaLambda boundary (extended only by the exact conversions the
  approved boundary work requires, such as exact numbers and external
  bytes), but may not perform object-language arithmetic or decide
  object-language results;
- the single host bridge performs only its explicitly approved external
  effects and conversions at its existing narrow boundary;
- readers, tests, and tooling may observe or verify values but may not
  enter a production computation path.

The purity checker and structural boundary gates must classify and scan
every new production module under these same rules, and the repository must
fail if a public or production typed Nat surface is reintroduced after the
public switch.

---

# Explicit Exit Amendment (2026-09-05)

This amendment supplements the main specification's Explicit Exit Amendment.
It overrides earlier sections of this document only to permit explicit
process termination through the existing sole host boundary. No other purity
rule or classified module role is relaxed.

Exit argument typing, exact Rat 0/1 validation, Error construction and
propagation, request construction, and the decision to call exit are all
object-language computation. After macro expansion they must contain only
variables, unary lambda abstraction, and application. The pure wrapper may
apply only its injected unary host argument for the external effect.

Only `runtime/host.rkt` may carry out program-requested process exit. The
codec remains a deterministic conversion exception and may not terminate
processes or decide whether a program succeeded. Host defensive validation
only checks the decoded canonical status; it never chooses a status from an
Error, Result, or arbitrary final lambda value. Runner-native exit remains
limited to launcher/source/scaffolding failures. Native exit is forbidden
in pure effects, codec, readers, and other production modules.

HTTP delimiter detection, suffix tracking, counting, accumulation, reversal,
and parsing remain pure unary lambda computation under the existing rules.
Neither the HTTP change nor explicit exit permits native Racket arithmetic,
conditionals, strings, buffers, collections, or mutation in object-language
computation. Both architectural checkers must enforce these boundaries.

---

# Public API and List Library Amendment (2026-09-06)

This amendment applies the existing absolute-purity rules to the approved
public API and List update. It supersedes earlier syntax examples only to
permit mechanical Char literal expansion; no computational exception widens.

Every new List algorithm, callback application, predicate-result check,
Error construction/propagation, Option result, count/index calculation,
range/repetition, and flattening type-tag decision is object-language
computation. After expansion it consists only of variables, unary lambdas,
and application. Use existing tagged values, Michaelson Lists, fixed-point
recursion, and private binary arithmetic. No Racket collection algorithms,
arithmetic, conditionals, equality, mutation, or host values may determine
these results. The closed type-tag table and generalized checker stay intact.

Reuse `raw-append`, `raw-reverse`, `raw-map`, and `raw-filter` where their raw
contracts fit, with strict public adapters for the new contracts. Preserve
existing raw behavior and callers. New raw algorithms remain raw; strict
typing belongs at their typed boundary. Left-to-right reduce requires its
specified accumulator behavior, not renaming the existing right fold.

Public renaming consists of module export renaming and mechanical updates to
lambda-encoded diagnostic names. It adds no executable compatibility wrappers
or public aliases. Char literals use the existing reader and Char emitter:
host character inspection at expansion time may validate the ASCII literal
and mechanically emit its canonical binary representation. No host Char,
Unicode runtime representation, parser, or new runtime helper is introduced.

All existing boundary classifications remain: codec performs deterministic
conversion; the sole host owns its ten approved effects; readers only
observe; tests/tooling cannot enter production dependencies. Source inventory
and expanded-purity checks cover every new production module. Do not weaken
those gates. Host-side edits remain simple explicit export entries, literal
checks, and necessary test/checker updates. No new dependency, registry,
dispatcher, callback/type framework, or unrelated feature is authorized.

---

# Recursive Definitions Amendment (2026-09-07)

Top-level names are module scaffolding only. No cycle among object-language
top-level bindings may provide computational recursion. Public `def` gives
an acyclic module name to a lambda term; it cannot recursively depend on
itself directly or indirectly. Acyclic forward references remain permitted.

Public `(rec name argument ... = body)` is mechanical syntax over the
existing private `core/fix.rkt` fixed-point term. It creates an acyclic
top-level binding whose recursive name is lambda-bound inside that term;
every declared argument introduces another unary lambda. Zero arguments
are allowed. `raw-fix` remains private. `rec` supports self recursion only,
not mutual module-binding cycles. Lexical shadowing follows the existing
argument, `lambda`, and `let` rules.

The public language must reject cyclic module dependencies at expansion
time. The production purity checker must independently reject cycles among
expanded same-module phase-0 bindings using binding identity; lambda-bound
self-application and imported references must not be mistaken for such
cycles. This strengthens Sections E and K without changing representations,
typing, evaluation, host capabilities, or any other purity rule.

---

# Generic Pure Printing Amendment (2026-09-07)

The [printing specification](../generic-pure-printing-spec.md), as clarified
by its [raw-function addendum](../raw-function-printing-contract.md), adds no
purity exception. All production rendering must expand to variables, unary
lambdas, and application. Decimal conversion stays on private binary Nats;
only tiny fixed metadata may be converted from Church numerals. No runtime
codec, reader, host formatter, Racket predicate, or native collection enters
the rendering computation or its dependency graph.

One fixed-point value renderer passes recursion explicitly to container
helpers. Module-binding cycles remain forbidden. Error-formatting policy
moves to pure core; the Error reader may only decode its resulting String.
Print receives the already-created stdout wrapper, never a new host injection,
and delegates the final String through the existing stdout protocol. Tags,
representations, codec authority, and the ten host operations remain unchanged.

Do not detect, tag, inspect, stringify, or safely reject arbitrary functions.
Their printing behavior is unspecified even when nested, with no guaranteed
Error. Unknown-tag fallback is defined only for well-formed tagged objects.
Retain or strengthen expanded purity, source inventory, and boundary checks.

---

# Small Lisp Sugar Amendment (2026-09-09)

The [Small Lisp Sugar contract](../small-lisp-sugar-spec.md) changes source
notation only. Every resulting abstraction remains unary and untyped;
object-language computation remains variables, unary lambdas, and application.
Typed cons and if preserve their existing checks, Error behavior, and demand
on expressions. Definition dependency analysis must preserve sequential let
scope and all lambda parameter scopes, and must continue rejecting module
cycles. No core/runtime/host change or weakening of either gate is permitted.

# Terminal Line Input Amendment (2026-09-14)

The [Terminal line input contract](../terminal-input-spec.md) extends the
sole host exception with reading one byte-preserving line from standard input.
Only `runtime/host.rkt` may use `current-input-port` and `read-bytes-line` for
this effect. The codec may construct existing Option values deterministically;
it gains no effect authority. The Unit wrapper and zero-argument request
validation remain pure unary-lambda computation through the generalized
checker and schema walker. The language facade injects the same sole host.
All other purity rules and structural enforcement remain in force; this
amendment overrides earlier ten-operation limits only for this eleventh effect.


# Interactive Tooling Amendment (2026-09-14)

The [Interactive AttaLambda contract](../interactive-implementation-spec.md)
permits exactly classified private tooling modules to read restricted source,
configure an editor and bounded inert history, declare and instantiate checked
in-memory modules, retain binding identities, and own session namespaces and
custodians. These shell responsibilities may use native control and collections;
they may not decide object-language results. The expander shares its existing
checked analysis and mechanically exposes lazy bindings/results through private
module scaffolding. Automatic echo applies the existing pure value-to-string and
observes its String through the existing reader. It does not use the runtime
codec, detect raw functions, or add a formatter. Echo-off skips that observation.

Only runtime/host.rkt performs program input and the other approved program
effects; source collection/editor/history I/O are separately classified tooling.
The codec and host import/definition/export path remains closed. Pure core/effects
never depend on tooling or readers. Every new helper is classified by exact path
and its necessary capabilities, never a blanket runner-directory exception.
Actual generated object-language terms remain only variables, unary lambdas and
application, and both purity and boundary gates must reject violations. No new
object-language effect, evaluator, mutable global, type or representation is added.
This amendment overrides earlier tooling exclusions only for these responsibilities.


---

# Optional Static Checking Amendment (2026-09-17)

The [Optional Static Inference and Checking specification, revision 3](../optional-static-checking-spec.md)
permits narrowly classified host-side source analysis and report tooling. Static
types, schemes, substitutions, constraints, proof states, and source metadata
are tooling data; they are never object-language values or computations. Core,
effects, runtime codec, runtime host, readers, and the generalized runtime type
checker retain their existing roles. Every expanded object-language computation
still consists only of variables, unary lambdas, and application.

The trusted frontend may mechanically expose a private, opt-in inert analysis
view before lowering erases literal kinds, source-level let/rec boundaries,
lexical binding identity, declaration dependencies, and source locations.
Inference algorithms stay outside the expander. Analysis reuses the existing
restricted reader, binding rules, declaration recognition, and sugar semantics;
it must not introduce a second grammar or attach built-in contracts by spelling.
Separate request/result metadata keys have one defined owner and validated
payloads. Missing or corrupt source accounting is an internal failure, never a
successful empty analysis. Ordinary expansion remains binding-equivalent.

Trusted expansion and loading the fixed trusted language declaration graph are
permitted. Instantiating, evaluating, demanding, or rendering the user's module
is forbidden in checking. The checker must not use the evaluating session
preparation path or a live REPL namespace, follow source-supplied import paths,
read program data files, perform program I/O, or reread the source snapshot.
Existing declaration, encoding, reader-extension, regular-file, symlink, and
dotenv-path restrictions remain intact. Analysis state is isolated between
inputs; reports do not use object-language rendering or the runtime codec.

Private checker modules may live under runner/static/, classified individually
by exact path, required capabilities, and import direction as they are added.
A necessary shared compile-time frontend helper requires the same explicit
classification and remains independent of inference. The launcher may dispatch
the exact check invocation, format/emit its completed report, and return its
specified process status. The backend returns structured analysis data; it
does not print, exit, open sockets, execute source, or mutate a REPL session.
Pure production modules never depend on checker, reader, test, or tooling code.
No blanket directory permission, new privileged binding, host operation, codec
import path, evaluator, runtime function detection, or purity-gate exemption is
authorized. Structural gates must still reject unknown sources and forbidden
dependencies. This amendment overrides earlier tooling exclusions only for
these responsibilities; all object-language purity requirements remain binding.

---

# Explicit System F Amendment (2026-12-22)

This amendment extends the Optional Static Checking Amendment only for
mechanical erasure and inert analysis of the new forms. The object language
and host capabilities retain their existing definitions.

## Erasure defines execution

Resolve syntactic roles and term bindings in the existing frontend. Validate
form shapes in every mode. In a binder erase `(: x A)` to `x`. Erase
`(type-lambda (a) e)` and `(type-apply e A)` to the erasure of `e`.
Recurse over ordinary forms, preserving binding identities, lexical scope,
source order, dependencies, and the existing hygienic lowering. Do not
reparse stripped text. Type names never create value references or hide
term cycles. A wrapped expression cannot become a declaration or a clause
marker through erasure.

Run files and interactive expressions solely by this erasure. A type
abstraction introduces no delay. A type application introduces no
runtime argument, evaluation, specialization, or copy of its operand.
Preserve sharing, demand, divergence, values, Error traces, and effect
order and multiplicity. The same erasure applies even after a failed
static check. Ordinary computation still expands exclusively to variables,
unary lambdas and applications. No new tag, representation, runtime check,
cast, primitive or host operation is authorized. Keep all existing runtime
checks.

## Optional analysis

On an explicit check request only, the trusted frontend may expose the
type syntax, binding identities and original spans alongside the term
view. Preserve a well-shaped free type name for a System F diagnostic.
Validate the transport before any projection. Missing, inconsistent,
duplicate, cyclic or forged metadata is an internal failure. Never accept
an omitted obligation as successful coverage.

Use the same validated snapshot and restricted reader for each mode.
`hm` and `simple` consume the erased view. System F checks the typed
view. Keep substitution, equality, contract matching,
and all judgments in classified checker tooling. No type algorithm runs
during ordinary expansion. No check instantiates or evaluates user code,
performs program effects, or consults a live interactive session.
Maintain the exact source inventory and per-module boundary checks for
any new helper. This amendment grants no blanket permissions.

---

# Lisp Data Amendment (2026-12-23)

In accordance with section Q, extend the closed table by exactly one
entry, `12 SYMBOL`. Its tag is the Church successor of the Map tag.
All earlier assignments remain fixed and 3 stays retired. This supersedes
earlier limits on tags and rendering solely for the new data type. Type
annotations and their erasure still introduce no runtime values.

A Symbol is the existing tagged object whose payload is the same
canonical List of Char used as a String payload. Use the existing String
literal construction for identifier bytes. Construction and name access
replace only the outer tag. Use pure String equality on the payloads.
No host interning, comparison, table, decoding or formatting may decide
a program result. Use the shared curried checker for the four strict
operations, including argument frames and exact absorption of remaining
arguments on failure. The two tag predicates are pure observations
on supported data. They add no new argument checker or function test.
Extend the one pure renderer and existing type-name diagnostics.

Lower each template List from right to left starting with `NIL`. Use
`(cons value rest)` for each element and `(append e rest)` for each active
splice, including the final one. A root insertion lowers directly to
its operand. This construction fixes demand, sharing, argument order
and Error frames. Preserve the original `cons` propagation of a head
Error and the original `append` checks on both Lists. Include each live
term exactly once. No construction step may evaluate an insertion.

Apply one binding and depth interpretation to dependency collection,
ordinary expansion, erasure and the validated source views. Only active
operands resume expression processing. Retain their scopes, spans and
dependencies. Inert names introduce no lexical
dependency or declaration. Quoted type syntax imposes no annotation
obligation. Checkers must never execute any source term.
Use only the existing restricted reader and mechanical syntax expansion.
All resulting computation still consists of variables, unary lambdas
and applications. No additional reader authority, host capability, codec
path, evaluation primitive or boundary exemption is granted.

---

# Hygienic Macros Amendment (2026-12-24)

The trusted frontend may mechanically implement the
[declarative rules](../design/hygienic-macros.md). Allow only restricted
syntax inspection, matching, hygienic substitution, source accounting
and validation. Preserve the single restricted snapshot, existing
classification of every helper, closed trusted dependencies and one-way
analysis boundary. No source-supplied transformer code, arbitrary Racket
form, evaluation, generated declaration, reader extension, path lookup,
import, or program effect is authorized by a rule. A runtime Symbol has
no lexical authority. Never convert data back into code.

Apply the [inclusive expansion limits](../design/hygienic-macros.md#limits-and-failures)
to each unit. Allow 64 active invocations, 1,048,576 units of structural
work and 65,536 emitted syntax nodes. Charge unsuccessful matches,
intermediate output and duplicated pieces as specified there. Check
before allocation and fail deterministically at the first excess.
Do not introduce a limit on existing macro-free programs. Preserve
interruption and cancellation.

Expand the complete unit before evaluation. Use the same validated
expansion for dependency analysis, execution and optional checking.
The result has precisely the demand, sharing, effects, Error frames and
divergence of the corresponding hand-written expression. Copying a term
does not introduce a shared computation. Copying a reference keeps its
binding. Ordinary computation still lowers to variables, unary lambdas
and application. No new runtime type, operation, effect, evaluator,
host capability, codec path or structural exemption is added.

The trusted source view may retain inert declaration, call, rule,
scope, occurrence and origin records. Validate coverage of the full
input and the correspondence of every expansion to its source and
judgments, including after erasure. Reject missing or forged metadata
as an internal failure. No checker runs user code or consults a live
session. Only the existing interactive tooling may retain an entry's
macro bindings and definition context, subject to the same transactional
publication, reset and isolation rules as term bindings.

---

# Modules and Libraries Amendment (2026-12-24)

For [explicit programs](../design/modules.md#choosing-sources) only,
the single-snapshot rule applies to one closed program snapshot made
of the caller's explicitly supplied files. This is the only extension
to source authority. Inspect each file with the restricted source path,
read it once, and retain its validated contents. Resolve logical names
only within that snapshot. Source code cannot supply paths, initiate
search, or import Racket. Interactive program loading follows the same
selection rules. Existing single-file commands keep their boundaries.

Private tooling may validate the graph and prepare scoped syntax and
inert link data. Resolve all imports mechanically before expansion.
Only normal execution may instantiate a program. Checking uses its
isolated frontend, with no live session, history access or program
I/O. The existing macro limits cover the entire linked program.
Keep the source inventory, exact capability checks and the sole host.
No additional object-language operation, value or effect is authorized.

---

# System F Omega Amendment (2026-12-25)

The [System Fω forms](../design/system-f-omega.md#reading-types)
extend the existing mechanical type erasure. Validate shape in every
mode. Erase annotated binders to their term names. Erase an entire
type abstraction over a term or type application to its underlying
term, recursively, regardless of the kinds involved. A type-level
lambda or application disappears with its enclosing type. Preserve
all term dependencies, demand, sharing, evaluation order, divergence,
Errors and effects. Retain the same erasure for files, linked programs
and interactive entries. No new runtime operation or host capability
is authorized.

Carry type and kind syntax, scopes and locations as validated inert
metadata. Check the complete projection, including operator heads and
macro origins, before erasing or checking it. Preserve lexical identity
through imports and saved macros. Only explicitly requested static
analysis may check kinds or compute with type operators. It must use
the existing closed snapshot without executing the program. No new
source authority, runtime registry, evaluator for terms or dependency
on the checker from object-language computation is authorized.

---

# Occurrence Typing Amendment (2026-12-27)

The [occurrence checker](../design/occurrence-typing.md) may use
the existing private static analysis boundary. Its branch facts,
two-input signatures, substitutions, dependencies and proofs are
inert checker metadata. Associate every proof with its resolved
binding and exact expanded use, including generated and copied code.
Validate projections, assumptions and proof dependencies before
awarding coverage. Reject missing or inconsistent internal evidence
as an operational failure.

Retain the same erasure, lexical identities, unary applications,
sharing, laziness, divergence, Error propagation and effect ordering
whether a check succeeds, fails, remains partial or is never requested.
Checking may neither execute user code nor perform a program effect.
A proof authorizes no change to an object-language term, runtime
contract, tag or host capability. Preserve individual classification
of private tooling and the existing closed source boundary.
