# Architecture

AttaLambda keeps ordinary production computation inside pure untyped lambda
calculus. The three documents in
[`docs/specifications/`](docs/specifications/README.md) define the language;
this file explains how the current implementation is arranged.

Operation spellings below describe the public language unless an internal
`raw-*` or `typed-*` binding is named. The facade exposes lowercase callable
names through explicit export renaming; core implementation exports may retain
their earlier names. This changes neither the operations nor their imports.

## Computational boundary

After mechanical expansion, object-language computation contains only:

1. variables;
2. unary `lambda`;
3. application.

This rule covers `core/`, the request and HTTP computation in `effects/`, and
the terms emitted by the frontend. Multiple arguments are nested unary
lambdas, so partial application is ordinary application.

Racket provides modules, lazy evaluation, mechanical expansion, tests, and
tooling. Two runtime files have narrower roles:

- [`runtime/codec.rkt`](runtime/codec.rkt) converts between validated lambda
  representations and private Racket bytes, integers, lists, and exact
  rationals. It performs no external effect and owns no mutable state.
- [`runtime/host.rkt`](runtime/host.rkt) alone defines `host`. It may perform
  the approved standard-output, standard-input line, file, blocking TCP, and
  explicit process-exit operations and own the TCP handle registry.

Only `runtime/host.rkt` performs the approved program effects, only the language
facade imports that host, and only the host imports the codec. Readers can
observe completed values for people, shell tooling, and tests; pure production
computation never depends on them. Source/editor/history I/O has its own exact
tooling classification and does not extend the program's host protocol.

## One runtime, multiple type systems

The word *untyped* describes the calculus that runs the program. The
library encodes runtime type tags as lambda terms. For example,
[`raw-check-argument`](core/typecheck.rkt) inspects a tag and can propagate
an Error. That computation belongs to the program. The
[static checker](#optional-static-checking) instead reasons about source
expressions without running them. A static pass cannot remove a runtime
check, and a static failure cannot prevent a separate run.

Keep these properties as [new type systems](PLAN.md#direction) are added.

- **Backward compatibility.** Existing source must keep its meaning without
  edits. Preserve binding resolution, including names that a proposed type
  form might otherwise reserve. Adding a checker must preserve the default
  and the results of existing checkers on existing programs.
- **Erasure.** Removing type-only constructs leaves the same untyped program.
  For example, specializing a function at a type must introduce no runtime
  argument. Preserve which expressions are forced, whether they terminate,
  the values and Errors they produce, and the order and number of effects.
- **Comparable results.** Identify the rule and source location behind a
  disagreement. Distinguish a type conflict from an obligation the checker
  cannot prove. Document which rules come from the type theory and which
  depend on AttaLambda's built-ins, recursion, or other assumptions.

## Where to start

Read only the row for the work you are doing:

| Task | Start here | What follows |
| --- | --- | --- |
| Pure value or algorithm | the relevant file in [`core/`](core) | raw dependencies below it, then its strict wrapper |
| Value display or generic printing | [`core/to-string.rkt`](core/to-string.rkt) | `render-value.rkt`, scalar/Error helpers, then `effects/print.rkt` for output composition |
| Effect request or HTTP behavior | the relevant file in [`effects/`](effects) | `protocol.rkt` for request/Error data; no runtime import |
| Native effect behavior | `dispatch-request` in [`runtime/host.rkt`](runtime/host.rkt) | one local decoder path and one `perform-*` function |
| Representation conversion | the matching exported function in [`runtime/codec.rkt`](runtime/codec.rkt) | raw constructors/accessors imported from `core/` |
| Source syntax or public exports | [`lang/expander.rkt`](lang/expander.rkt) | [`lang/reader.rkt`](lang/reader.rkt) and [`macros/`](macros) only as needed |
| Command-line launch | `main` in [`runner/attalambda.rkt`](runner/attalambda.rkt) | file validation/loading or [`runner/repl.rkt`](runner/repl.rkt) |
| Optional static checking | [`runner/static/command.rkt`](runner/static/command.rkt) | expansion-only frontend, inference under a selected type system ([`systems.rkt`](runner/static/systems.rkt)), exact coverage, then report construction |
| Interactive definitions and lifetime | [`runner/session.rkt`](runner/session.rkt) | shared expander analysis, checked modules, per-entry and per-session custodians |
| Terminal/history behavior | [`runner/editor.rkt`](runner/editor.rkt) | restricted source reader, scoped editor-output adapter, bounded inert history |
| Human-readable observation | the matching file in [`readers/`](readers) | one-way conversion only |
| Structural enforcement | [`tooling/check-purity.rkt`](tooling/check-purity.rkt) and [`tooling/check-boundaries.rkt`](tooling/check-boundaries.rkt) | focused rejection fixtures in `tests/` |

Dependencies point toward the pure center:

```text
macros <- core
core <- effects <- lang
core <- runtime/codec <- runtime/host <- lang
effects/protocol <- runtime/host
```

The diagram shows module dependency, not authority. `effects/` receives the
host as an ordinary unary argument; it never imports `runtime/`. The language
facade is the single place that imports the real host and injects it into the
eleven direct effect wrappers. Generic `print` receives the already-created
stdout wrapper and does not receive another host injection.

The `read-line UNIT` wrapper in `effects/stdin.rkt` constructs the
zero-argument request `["read-line"]`. The host reads a byte line from its
current standard-input port and converts it through the codec to
Ok(Some(String)) or Ok(NONE). Only the host reads program answers; deterministic
Option construction uses existing core terms. Prompting and sequencing remain
ordinary program choices. The [input contract](docs/terminal-input-spec.md)
defines separators, failures, demand, and the shell/program input boundary.

<a id="optional-static-checking-unreleased"></a>

## Optional static checking

`--check FILE.attl` is a separate tooling path. It reads through the existing
`inspect-source-file`, preserving its snapshot, reader offsets, and path policy.
`runner/static/frontend.rkt` uses the restricted source reader and expands the
trusted language in a fresh namespace/custodian. It never declares, instantiates,
evaluates, or demands the user module. Embedded execution bootstraps only the
fixed trusted language declaration graph. File mode and the REPL do not invoke
the static inference engine.

An opt-in syntax property asks the real expander for inert prefab metadata.
`lang/static-source.rkt` mechanically preserves resolved binding identities,
literal kinds, `let`/`rec` boundaries, original expression IDs and source spans;
`lang/static-data.rkt` validates the transport. Request and result properties
have distinct keys. Ordinary expansion has no analysis payload and preserves
the same object-language computation. There is no parallel name-based parser
or public source syntax for supplying trusted contracts.

Private `runner/static/` modules separate structural types and rank-1 schemes,
substitution/generalization, finite unification with an occurs check, proof
states, binding-aware inference, and whole-file dependency ordering. Solver
state and fresh variables belong to one analysis. Failed equations do not
commit tentative substitutions. Incomplete proof remains separate from a type
variable; a partial contract's conditional input obligations cannot establish
its success hint. `contracts.rkt` owns the audited public inventory, including
data restrictions and explicit Error/unsupported-protocol gaps. Its source/test
locators are inert strings and identifiers, not runtime imports.
`systems.rkt` resolves five `--check=SYSTEM` tokens on the
[occurrence typing branch](PLAN.md#phase-ot7--explain-and-expose-the-fifth-check).
They are `simple`, `hm` (the default), `system-f`, `system-f-omega`
and `occurrence`. The launcher
passes the selected system through `command.rkt` to `analyze-view` and
`render-report`. The three inference systems use `infer-expression` on
the validated erasure. Under `simple` the
analysis threads one solution through every binding and top-level expression
and applies the final state to signatures; under `hm` each top-level inference
still starts from the empty solution and schemes stay closed.

For `--check=occurrence`, `analyze-occurrence-view` starts with HM inference
and tracks facts for individual variable references.
[`occurrence.rkt`](runner/static/occurrence.rkt) identifies complete
conditionals in the expanded, erased tree. Inference checks the test
before adding facts to either arm. Both arms share type constraints.
Each gets its own facts, including any facts inherited from an enclosing
branch. A failed recursive assumption invalidates facts that depend on it.

A direct application to the tested binding can receive a proof for
that use alone. After `is-nil`, a `head` or `tail` on a nonempty List
has the element or List type. On an empty List it has type `Error`.
After `is-ok` or `is-err`, `unwrap-ok` on Ok has the payload type.
On Err it produces a wrong-variant Error. Testing one read cannot prove
a second read safe. A `let` binding lets both operations use one Result.

The operator itself has no reusable type. [Coverage](runner/static/coverage.rkt)
reconstructs the enclosing branch and verifies the guard, operand and
result before counting the operator.

For a nonrecursive unary `def` or `let` function that starts by testing
its own parameter with `is-list`, inference checks each arm once with a
fresh type for that parameter. Captures still share one solution.
[`two-inputs.rkt`](runner/static/two-inputs.rkt) records where each arm
constrains the input. A List requirement in the true arm and a disjoint
data requirement in the false arm can prove two inputs. Reversing them
gives conflicts at the uses. Without such a pair the parameter keeps
one HM type. Both arms must agree on the result.

Only a complete proof gives the binding a private signature. Inference
generalizes the two inputs and result together, keeping captured types
shared. At each [direct call](PLAN.md#phase-ot6--check-callers-against-the-inferred-inputs)
it makes one fresh substitution for the whole signature. The argument's
outer type selects an input. The complete argument must match that
input before the result can contribute any constraints. For example,
checking a List of numbers also requires checking its element type.

A call with an unknown argument type starts with a gap. Independent
equations in the same binding or top-level expression can supply its
type. Inference revisits affected judgments until no more calls resolve,
without walking the source again. It closes each binding before checking
its callers. Bare references, ordinary aliases and higher-order uses
of a two-input function stay partial. A renamed import keeps the
original binding. Coverage verifies each selection against the exact
operator, argument, declaration and result. It checks the input requirements
against the uses recorded in each arm.

[Evidence display](runner/static/evidence.rkt) links validated uses back
to the selecting guard, branch and source locations. Renamed imports keep
their local spelling for display. Only binding identity determines which
proof applies. The [comparison tool](tooling/learn.rkt) checks a single
source snapshot with all five systems. It uses the same evidence as the
individual report, indexed by expanded occurrence so a proof for one
copy of an expression cannot appear on another.

The [runtime comparison](tests/static-occurrence-runtime-test.rkt)
computes expected results from test data, checks the static judgments
and runs ordinary files through the launcher in separate processes.
The checker receives no observed value. Each program uses the same
erased view and coverage totals as HM. An [example with recursion](docs/design/occurrence-examples.md#recuseattl)
shows why a stronger check can reduce the numerator. When the recursive
equation fails, coverage must exclude proofs that used its assumption.

For [System F](docs/design/system-f.md), the frontend preserves the
annotations, type binders and applications in the validated source view.
`system-f.rkt` checks it directly. Term references use resolved binding
IDs. Each type binder introduces a fresh rigid variable in a separate
scope. `system-f-types.rkt` compares types up to bound names, substitutes
by identity and prints Lisp types. `system-f-library.rkt` matches only
catalog variables at the resolved call. An incomplete contract can still
constrain its remaining arguments. The shared proof and coverage checks
distinguish these constraints from established signatures.

The [System Fω](docs/design/system-f-omega.md) grammar is shared by
files, linked programs and the shell. The reader preserves kinds and
operator heads as syntax. A type binder has its own identity even
when a macro and its caller use the same spelling. Each annotation
is recorded with its owner and source location. Validation checks that correspondence before
erasure. The macro trace also accounts for the origins of types and
kinds. They add no term dependencies or expression counts.

The Fω analysis shares the explicit term rules and library
catalog with System F. `system-f-annotations.rkt` checks written types
in their lexical scope. System F reports a conflict on Fω syntax.
In Fω, the builders in `system-f-omega.rkt` check kinds before
reduction and reuse ordinary System F types wherever possible. Each
analysis shares a normalizer that refreshes bound variables during
substitution to avoid capture. Equality compares βη-normal forms up
to renaming of bound variables.

Only proper types can describe terms or instantiate catalog variables.
After specialization, the checker inspects both the result and any
remaining input constraints for newly exposed data restrictions.
An incomplete call can still reveal a conflict without supplying a
result type. No type reduction takes place during execution.

For compatibility, Fω uses the original System F judgments for
top-level forms written entirely in System F, including the definitions
they depend on. A form uses the extended rules if it contains Fω syntax
or references a definition that uses it. In a mixed program the checker
can revisit an incomplete System F definition to retain additional input
constraints for Fω callers. Its original proof, signature and coverage
stay in place. See [the two calls to `first-in`](docs/static-checking-contracts.md#constructors-and-data).

During ordinary expansion the two type macros return their operand and
the binder forms retain only the name. Resolving syntax in context keeps
ordinary bindings named `type-apply` or `type-lambda` working. No checker
module is imported into the language, core, effects or runtime.

Consider the [callback example](README.md#keep-the-same-container).
When checking `(type-apply transform List)`, Fω substitutes `List` for
the constructor `F` in both sides of the callback type. It compares
`change` with `(-> (List Rat) (List Bool))`. During execution that same
type application erases to `transform`. Its body still applies the
callback to the input. There is no runtime argument for `List` and no
extra test of the callback's result.

`coverage.rkt` validates every final definition and registered source node,
checks dependency/child closure, and derives exact counts and verdicts. It
retains one memoized explanation path per incomplete binding. `report.rkt`
constructs deterministic, escaped host strings with original positions and
verified signatures; it never calls a language renderer. `command.rkt` owns
source inspection, cleanup, final report emission/flush, safe operational
diagnostics, and status selection. Private parameters permit fault tests around
the real launcher; no product flag or environment variable injects failures.

The boundary gate individually enumerates each helper, its exact imports,
exports and host vocabulary. Pure checker helpers cannot perform I/O or enter
the production computation graph; only the narrowly classified command adapter
reads its explicit source and writes diagnostics/reports. No core, effects,
codec, or host algorithm is inferred or changed. The library, recursive lowering,
and host/codec contracts remain an explicit trusted basis. See the
[checking reference](docs/API.md#optional-static-checking),
[contract audit](docs/static-checking-contracts.md), and
[measured corpus](docs/static-checking-corpus.md). Optional checking arrived in
0.9.0, `list-case` and checker selection in 0.10.0, and explicit System F
in 0.11.0. System Fω joined them in 0.12.0.

## Pure value rendering and printing

Milestone 6 introduced twelve pure public renderers in
[`core/to-string.rkt`](core/to-string.rkt). Version 0.12.0 adds
`symbol-to-string`, which wraps the existing escaped String display in
`SYMBOL(...)`. The value dispatcher in
[`core/render-value.rkt`](core/render-value.rkt) constructs one fixed-point
engine using the existing `raw-fix`. Container helpers receive its recursive
argument explicitly, keeping all top-level dependencies acyclic. They produce
canonical Char Lists, wrapped once as the final String.

[`core/render-numeric.rkt`](core/render-numeric.rkt) converts binary magnitudes
to decimal by division/remainder ten, and byte values to two hexadecimal
digits. Only tiny Church metadata enters its metadata conversion.
[`core/render-scalars.rkt`](core/render-scalars.rkt) owns scalar spellings and
byte escaping; [`core/render-text.rkt`](core/render-text.rkt) builds fixed
Char sequences with the existing mechanical text macro.
[`core/render-error.rkt`](core/render-error.rkt) owns diagnostic policy, and
the Error reader only decodes its pure String as described below.

[`effects/print.rkt`](effects/print.rkt) is the unary composition factory:
given the existing stdout, it renders a value and calls that stdout once.
The facade captures stdout in its private `language-print` binding and exports
the lowercase name. The host sees only the existing final String request.
The codec, protocol, stdout implementation, type tags, representations, and
purity primitives are unchanged. Boundary checks pin this exact wiring and
reject native Racket printing in facade helpers and independent Error-reader
formatting. Raw functions have unspecified printing behavior, including when
nested; the unknown-tag placeholder applies only to well-formed tagged objects.

## One host request

For a call such as `write-file`:

1. `lang/expander.rkt` exposes the wrapper already bound to the one real
   `host` value.
2. `effects/files.rkt` checks the String path and proper `List Byte` payload
   using lambda computation, then constructs a proper List request.
3. The `host` value built by `make-host-bridge` in `effects/protocol.rkt`
   applies its strict dispatcher only after pure request validation succeeds.
4. `dispatch-request` in `runtime/host.rkt` decodes the operation and arguments
   through `runtime/codec.rkt`, then calls `perform-write-file`.
5. The performer does the replacement write and returns `Ok(UNIT)` through the
   codec. Expected operating-system failure becomes `Result Err`; a malformed
   direct request becomes a bare contract `Error`.

The other nine returning operations use the same route. Explicit exit uses
the same request boundary but ends at `perform-exit`, without returning a
Result. `runtime/host.rkt` keeps decoding next to each route and keeps resource
acquisition, registration, cleanup, and failure mapping in the corresponding
`perform-*` helpers. The
exact request shapes, bounds, results, failure codes, byte rules, and lifecycle
contract live once in
[`docs/design/host-boundary.md`](docs/design/host-boundary.md).

For `(exit status)`, the pure wrapper in `effects/exit.rkt` uses the generalized
checker and raw Rat equality to accept only 0 or 1. Wrong types return
TypeMismatch, other Rats return InvalidCount, and an incoming Error bubbles;
none calls the host. The public `exit` name is a renamed private
`language-exit` binding, with the real host injected once. The host defensively
decodes a canonical whole Rat in range 0..1 and terminates with that exact
status, without printing or returning `Ok UNIT`. Fake hosts may return normal
values for tests. Pure code decides whether an Error or Result Err is fatal;
neither the host nor runner derives a status from an arbitrary final value.
Without explicit exit, normal completion remains status 0. Unselected exit
branches stay lazy; performed exit prevents later effects.

## Incremental HTTP request reading

`effects/http-server.rkt` keeps reversed accumulated characters, a running
private binary Nat count, and at most three preceding characters. Each read
converts, counts, and reverses only the new chunk, then places its reverse
before the old accumulation without walking the old prefix. The running count
enforces the unchanged 8192-byte cap before parsing.

`raw-scan-http-header-end` in `effects/http.rkt` looks for `CR LF CR LF` in only
that suffix plus the new chunk. Incomplete nonempty reads do not invoke the
full parser. At completion or EOF, the server reconstructs once and invokes
the existing semantic parser once; every byte of the completing chunk remains
present, preserving trailing-data rejection. All of this is pure lambda
computation. Grammar, errors, cleanup, and blocking reads are unchanged. The
server still serves one connection at a time, with no timeout or nonblocking
guarantee.

## Frontend, runner, and observation

The [permanent Lisp syntax rule](docs/specifications/01-greenfield-core-language.md#permanent-lisp-syntax-amendment-2026-12-22)
applies to source files and interactive expressions alike. Future type
systems must express types and annotations as Lisp S-expressions within
the same language. A checker can give those forms their own meaning
without introducing a separate parser for non-Lisp type notation.

[`lang/reader.rkt`](lang/reader.rkt) delegates Lisp reading to
`syntax/module-reader`. [`lang/expander.rkt`](lang/expander.rkt) owns the public
surface. Its application transformer curries source calls, its `lambda`
transformer curries one or more parameters into unary lambdas, and its datum
transformer turns exact Rat, String, and ASCII Char literals into canonical
lambda terms. The shared sugar helper lowers `list` to typed cons/NIL,
sequential `let` to unary lets, and `cond` to typed if with a required final
else. Dependency analysis shares that lowering to preserve lexical scopes.
The two files in
[`macros/`](macros) provide the smaller expansion machinery used by production
modules. Their different lexical contexts are deliberate.

### Program linking

The [program reader](runner/program.rkt) takes the entry and a finite
list of library paths from the caller. It validates and snapshots each
file once. Import edges refer to module names in that set. A depth-first
walk checks reachability and cycles and orders dependencies before
clients. Each file has a distinct syntax scope. A link maps a local
name and source file to the defining name and source file.

The [language expander](lang/expander.rkt) resolves value and macro
references in those scopes. The combined body has one lazy definition
per binding. No module object, lookup operation or type witness enters
the lambda terms. The checker expands the same unit in a fresh namespace
and attributes each judgment and rule to its original file. It infers
with one constraint environment across client uses. See the
[shared identity test](tests/program-check-test.rkt).

The launcher runs a program in a fresh [session](runner/session.rkt).
`:load-program` uses the current session with an empty list of prior
imports. It publishes only explicit entry exports after demand succeeds.
A saved rule can need an unexported term in a later interaction.
Private terms receive fresh internal module names disjoint from the
entry exports. Racket's `only-in` can import these interned names under
private scopes. The shell filters them out of its binding table before
publication. See [retained helper tests](tests/program-shell-test.rkt).

### Private macro expansion

Files, [interactive entries](runner/session.rkt),
`:load` and the [checking frontend](runner/static/frontend.rkt) use the same
[language expander](lang/expander.rkt).
The expander collects ordinary definitions first. A value named
`define-syntax` keeps its ordinary meaning, even in forward references.
Units without declared or imported macros follow the existing path.

- [Macro rules](lang/macro-rules.rkt) validates each pattern and template
  together. A repeated pattern stores one row of captures per match.
  Nested repetitions live in their enclosing row, including empty rows.
  A template selects rows by index and rejects unequal lengths.
- [Macro expansion](lang/macro-expansion.rkt) collects the keyword
  bindings for a unit, matches calls before visiting their arguments
  and enforces the [expansion limits](docs/design/hygienic-macros.md#limits-and-failures).
  Each substitution gives template identifiers a fresh scope. It keeps
  their definition-site bindings and copies caller syntax with its
  original scope and source span.
- [Source traversal](lang/macro-source.rkt) resolves term and type
  names separately. It visits only live expressions, including active
  insertions in quasiquotation. It preserves the original declaration
  positions. The existing graph checker sees dependencies in the
  expanded bodies, including references introduced by templates.
- [Source validation](lang/macro-data.rkt) compares declarations and
  rule locations with the reader snapshot. Each emitted piece has its
  own identity and a link to the piece it copied, if any. Validation
  checks the recorded tree against the selected pattern and accounts
  for every piece that survived or entered another expansion. Two
  programs can have the same spans and resolve a name differently.
  The expander saves the original data and source locations alongside
  its selected rules and typed tree. It shares the immutable records.
  The frontend checks the data and locations against its reader input.
  The checker requires the same trace and either the typed tree or
  its exact erasure. This checks consistency across a trusted expansion.

Checking stops before the program runs. Each expanded expression gets
a separate judgment. System F and Fω keep the type syntax. The inference
systems erase it and retain the identities of surviving expressions.
[Coverage](runner/static/coverage.rkt) combines judgments only after
the verdict is known. A written expression needs every live copy to
pass. A written macro call needs its entire expansion to pass, including
generated code. The [report](runner/static/report.rkt) traces failures
to the caller or template and identifies each selected rule.

### Quotation on the Lisp data branch

The reader already supplies the long forms for apostrophe, backquote,
comma and comma-at. The expander checks bindings before interpreting
them. [`walk-quotation`](lang/static-source.rkt) visits that syntax once
per consumer. It tracks template depth and whether the current position
accepts a splice. Only active operands return to ordinary term processing.

- Dependency analysis follows those operands under the surrounding
  binders. A quoted name creates no edge, even to its own definition.
- Lowering constructs pure values with the original library bindings of
  `make-symbol`, `cons`, `append` and `NIL`. Each active operand occurs
  once. Lazy demand, sharing and Error frames come from those operations.
- The source view registers the outer quotation and the live expressions.
  Nonempty data Lists retain element and splice locations without
  inventing source IDs. Both inference modes constrain each against
  one List contract. Both explicit systems check the written operands
  independently, using the resulting element type only for generated constructors.
  Type erasure visits active terms. Quoted type syntax is ordinary data.

For long Lists the expander divides the syntax into halves until each
group contains at most 16 elements. It binds each suffix as the single
lazy argument of the preceding group. Substituting that argument gives
the original right-to-left construction, including the final `NIL`.
This keeps the host expander from repeatedly traversing a long nested
argument. Ordinary Lists and quotation share this builder with the raw
Lists used for literal bytes and bits. Only the constructors differ.

See the [examples and checker counts](docs/design/lisp-data.md#what-the-checkers-see).

[`runner/attalambda.rkt`](runner/attalambda.rkt) selects file mode, interactive
mode, explicit transcript mode, or optional checking. The shared `runner/source-file.rkt` validates
source paths, regular-file status, the exact first line, and UTF-8. File mode
loads once without automatic echo. Shell commands and input phases live in
`runner/repl.rkt`; sanitized source/native diagnostics live in
`runner/diagnostics.rkt`. The launcher exports nothing.

`runner/source-reader.rkt` configures a fixed restricted Racket data reader for
source and completeness checks. `runner/session.rkt` constructs an entry module
with no runner lexical context. The language's checked expansion path validates
the entire entry before instantiation. The session receives lazy binding
identities and results through private exports. The expander returns new
macro declarations through a private syntax property on the expanded module.
After demanding the entry's results, the session publishes values and macros
in one table. Failure or cancellation leaves the previous table intact.

Each new entry starts with the latest committed bindings. A `:load` file
starts with the public language alone. Earlier modules keep their imports.
A [saved macro](lang/macro-expansion.rkt) carries its validated rules and
the definition-site bindings they reference. References between macros
are linked as a group so that forward calls work. If a later entry hides
a helper, [source expansion](lang/macro-source.rkt) imports the original
helper under a private scope. Only the generated reference sees it.
No entry replays earlier source or runs a user-supplied transformer.
[Diagnostics](runner/diagnostics.rkt) can point from a saved template
to its use in the current entry.

Each session has a fresh namespace and resource custodian; each evaluated entry
has a child custodian. Successful entries retain their resources until reset or
close. Failure releases the candidate entry's resources. Reset prepares a fresh
session before replacing the old one. `exit` raises a private unwind request via
the host's configured exit handler so terminal/session cleanup precedes the
launcher's final status. No program-visible exception mechanism is added.

Source and running programs share the original stdin port. The editor owns
source collection only while a prompt is active; it closes before program
evaluation. Already-buffered bytes use the plain collector on that same port.
On Linux, the small `editor-output.rkt` adapter redirects Expeditor's native
descriptor1 UI to stderr and restores it under every checked unwind. It imports
only the three fixed native operations `dup`, `dup2`, and `close`. Loading that
POSIX helper remains conditional. No personal editor/Racket initialization runs.

`runner/output.rkt` forwards program bytes immediately and maintains legible
result boundaries. Echo demands the already-computed result through pure
`value-to-string`, then uses the existing String reader; echo-off skips this
observation. The shell cannot safely classify or render arbitrary raw functions.
`runner/history.rkt` retains only submitted source in a bounded inert format,
uses private regular-file storage and atomic replacement, and performs no
persistent access for transcripts or `--no-history`.

The source inventory and exact per-file boundary checks separately classify
the launcher, source reader/file validator, session, diagnostics, shell output,
editor, descriptor adapter, and history. Fixed module dependencies are declared
for executable embedding. The embedded language initializes once in the
executable's namespace so Racket can transfer its declarations and shared
cross-phase-persistent primitives. This unused origin graph opens no resources
and captures no program ports. Fresh session namespaces instantiate their own
ordinary language modules and host registries. The fixed `racket/runtime-config` declaration and public-name mapping also
transfer into each embedded session for Racket's generated entry scaffolding.
There is no blanket permission for arbitrary runner imports or native
computation. Completion combines actual public exports with committed names,
spells them as readable identifiers, and supplies only inert placeholders to the
editor namespace. It never imports or demands the definitions' values.

Each file in [`readers/`](readers) turns one completed representation into a
Racket value or display string. Readers may force and inspect values, but they
perform no external effect, own no registry, and never enter a production
dependency path.

## Representation contracts

### Tiny discriminants

The runtime type tags use Church numerals:

| Tag | Type |
| ---: | --- |
| 0 | Error |
| 1 | Bool |
| 2 | List |
| 3 | retired (was Nat; never reassigned) |
| 4 | Result |
| 5 | Char |
| 6 | String |
| 7 | Rat |
| 8 | Unit |
| 9 | Byte |
| 10 | Option |
| 11 | Map |
| 12 | Symbol |

Tags are closed discriminants, not public arithmetic values. Structured Error
kinds and argument positions also reuse tiny Church values as explicitly
permitted metadata. Ordinary numeric computation always uses Rat, backed by
private binary Nat machinery.

### Objects

A runtime-typed object carries a tag and payload using lambda-encoded
structure. The representation must remain entirely inside the calculus.

### Booleans and conditional

`TRUE` and `FALSE` are Bool-tagged objects containing `raw-true` and
`raw-false`. `typed-not`, `typed-and`, `typed-or`, and `typed-xor` use the
generalized checker with List signatures, unwrap their Bool inputs, run the
existing raw operations, and wrap the raw result as Bool. The language facade
exports them as `not`, `and`, `or`, and `xor`; the core module retains its
implementation exports.

`typed-if` validates only its tagged Bool condition because both branches are
intentionally polymorphic. A valid condition unwraps to the raw selector and
chooses without forcing the other branch. A wrong condition or incoming Error
returns two unary ignoring continuations before exposing the failure, so the
conditional retains its full curried application shape. The generalized
monomorphic checker remains unchanged, as the specification allows.

### Lists

Lists use an explicit Michaelson-style representation. A nonempty List is a
List-tagged object whose payload pairs a head with another List object. `NIL`
is itself List-tagged; its payload contains the canonical empty-List Error in
both positions, so it is neither false nor numeric zero. That Error's empty
frame List is the same `NIL`; `raw-fix` ties this finite lazy graph without a
host reference or module cycle. `typed-cons` is the only strict constructor
and accepts only a List tail; it validates that tail with the shared
`raw-check-argument` step described under Runtime typing. NIL recognition checks the tail's Error tag in
O(1), so an Error head does not make a nonempty List look empty.

`typed-head`, `typed-tail`, and `typed-is-nil` use the generalized checker with
a one-element List signature. Wrong concrete types create structured
TypeMismatch roots, while incoming Errors gain the current argument frame.
`typed-cons` is not built by the checker because its head is intentionally
polymorphic and therefore has no expected runtime tag for a signature entry.
Its polymorphic head preserves an incoming Error without inventing an expected
type; its List tail has ordinary framed propagation. `head` and `tail` on
`NIL` return the canonical EmptyList Error with a result frame naming the
operation. Deciding that requires reading the tail's tag, which `cons` has
already validated for every public List; a raw-built List pays one extra cell
step, and the second cell's contents are never forced.
`typed-is-nil` now wraps its O(1) raw predicate result as a tagged Bool. The raw
layer currently provides a right fold, append, reverse, map, and filter; the
fold callback receives the head followed by the folded tail.

`core/list-nat.rkt` adds raw length, take, and drop after binary Nat is
available. Length returns canonical raw Nat bits. Take and drop accept raw Nat
bits first and a List second; taking beyond the end returns the complete List,
while dropping beyond the end returns `NIL`. The strict wrappers now use the
generalized checker. `len` returns a tagged whole Rat; `take` and `drop` accept
a nonnegative whole Rat count and a List. They bubble incoming Errors and
preserve the one remaining application after a bad first argument.

`core/list-transform.rkt` adds public `append`, `reverse`, `map`, and
`filter` without changing the foundational raw algorithms. The structural
wrappers reconstruct canonical List inputs after checker unwrapping. Map
folds its lazy raw results to propagate an Error as the whole answer; filter
adapts its existing branch selector to validate Bool results and propagate
suffix Errors before retaining a node. A small pure predicate-result helper
uses the same checker and diagnostic convention as Map equality. There is no
new tag, callback registry, or host computation.

The transform module also implements `reduce` as a direct left accumulator
loop, receiving accumulator before element and stopping at callback Error.
`core/list-search.rkt` implements `any?`, `all?`, `find`, `find-index`, and
`contains?` through direct loops and the same predicate-result helper. Any and
contains share their identical Boolean traversal; supplied equality receives
the sought value before the element. Find returns Option; find-index counts
with private binary Nat and wraps a canonical whole Rat in Option. Each search
stops before another predicate call once its answer is determined.

`nth` extends the numeric List module by reusing drop after the same count
validation and returning Some or NONE. The search peer also supplies
`take-while` and `drop-while`: both stop predicate calls at the first false
answer, and drop returns the retained suffix directly. Take propagates a
later predicate Error before constructing an earlier output node.

The transform peer supplies `zip` as raw pairwise List traversal with typed
List arguments, `concat` as checked one-level append, and `flatten` as a direct
List-tag recursion. Flatten passes the remaining output as a suffix when
entering a nested List, preserving order without repeated prefix append.
Encountered Error leaves propagate; Result Err is retained as an ordinary leaf.

The numeric List module completes the library with `range` and `repeat`.
Range validates whole Rat endpoints and advances with existing raw Rat
comparison and successor operations; repeat validates a nonnegative whole
count and counts down with private binary Nat. Zero repetition returns the
canonical NIL before examining its value. Both preserve the existing
List/Rat representations and generalized argument checker.

### Natural numbers (private machinery)

Binary Nat values are private machinery since Milestone 4: no public Nat type
or tag exists, and the boundary gate scans against any reintroduced Nat
surface. Rat's numerator magnitude and denominator are normalized binary
digit lists in most-significant-bit first order. Zero has exactly one
representation, `[0]`; positive values have no leading zeroes. Each digit is
a raw lambda Boolean inside the same proper List structure used elsewhere.

`core/binary-nat.rkt` normalizes empty or all-zero internal inputs to `[0]` and
removes every unnecessary leading zero. It implements raw zero testing,
successor, addition, saturating subtraction, multiplication, equality, and all
four order comparisons directly on MSB-first digit Lists. Addition and
subtraction reverse their operands for carry and borrow propagation;
multiplication scans one operand with binary shift-and-add. Division performs
MSB-first binary long division: one traversal produces a raw pair holding
both quotient and remainder, `raw-nat-div` selects the quotient, and
`raw-nat-rem` selects the remainder. The greatest common divisor iterates
Euclid's algorithm on that remainder, and the least common multiple divides
the product by the greatest common divisor behind explicit zero guards, so
no zero divisor ever reaches the division loop. The raw division contract
still requires a nonzero divisor; the strict layer owns the zero policy.
Parity reads the final bit of the normalized value, halving drops it, and
exponentiation recurses on the halved exponent with one squaring per bit —
never one multiplication per exponent decrement.
None of these algorithms converts through Church numerals or host numbers.
Since Step 32.1 the module contains only normalized binary-list values and
raw operations: it requires exactly the macro layer, the fixed-point helper,
raw Lists, raw logic, and raw pairs, exports only `raw-` bindings, and
depends on no tag, object, typed function, effect, codec, or host machinery.

`core/int.rkt` is the private signed layer above raw binary Nat: an Int is a
raw untagged pair of a raw Boolean sign (true means nonnegative) and a
normalized magnitude. Every supported construction routes through
`raw-make-int`, which turns any attempted negative zero into positive zero,
so Int zero has exactly one representation. Same-sign addition adds
magnitudes; mixed-sign addition subtracts the smaller magnitude from the
larger and keeps the larger operand's sign; subtraction adds the negation;
multiplication compares signs and multiplies magnitudes; ordering puts any
negative below any nonnegative and reverses the magnitude comparison between
two negatives; parity reads the magnitude. Every result routes through the
canonical constructor, so operations whose mathematical result is zero
produce positive zero. Int exists solely as Rat's
numerator machinery: it has no type tag, no typed layer, no literal, no
reader in any production path, and no language export. `readers/int.rkt`
observes a completed Int as a signed host integer for tests and humans only.

`core/rat.rkt` holds private exact rationals: a raw untagged pair of an Int
numerator and a positive normalized binary Nat denominator. `raw-make-rat`
reduces both parts by their greatest common divisor and forces every zero to
positive `0/1`, so equal rational values have one stored representation and
the sign lives only in the numerator. A zero denominator is an internal
invariant failure, never a value: as with raw division, the raw
constructor's contract requires a nonzero denominator, and every supported
entry path guards zero before construction. Addition cross-multiplies
against the opposite denominator, subtraction adds the negation,
multiplication multiplies parts, ordering cross-multiplies signed
numerators, equality compares canonical parts directly, wholeness is a
denominator-one check, and floor divides magnitude by denominator and
decrements for negative fractions with a nonzero remainder; every Rat
result routes back through the canonical constructor. Reciprocal and
division guard a zero operand and return raw Result values: the expected
failure is the canonical DivideByZero Error inside Err, never an exception
or a sentinel. Exponentiation accepts only whole Rat exponents — a
fractional exponent is the expected NonWholeExponent failure (error kind 14,
numbered after the host-protocol and HTTP kinds)
even when that power would happen to be rational — computes magnitudes with
the private squaring exponentiation, takes reciprocals for negative
exponents, keeps `0^0 = 1`, and turns zero raised to a negative exponent
into DivideByZero. `readers/rat.rkt`
observes a completed Rat as an exact host rational for tests and humans
only.

`core/typed-rat.rkt` is the strict tagged Rat layer (tag 7, church-seven)
over the private rationals, built entirely on the unchanged generalized
exact-tag checker: `succ`, `add`, `sub`, `mult`, `neg`, `abs`, and `floor`
wrap Rat returns; the comparisons and the zero/whole/nonnegative-whole
checks wrap Bool returns; `div`, `exp`, and `recip` keep their
already-typed Result, re-wrapping a successful raw payload as a tagged Rat.
Since the Step 35.5 public switch this is the language's entire number
surface: `core/typed-nat.rkt` is deleted, the Nat tag (3) is permanently
retired, the constants `ZERO` through `TEN` are replaced by exact literals,
and the boundary gate fails if any production source reintroduces a retired
Nat spelling. Unary operations use one Rat signature entry, and binary
operations use two, so partial application, wrong-type failures,
incoming-Error bubbling, and remaining-arity absorption all behave exactly
as with every other strict typed function; every boundary records its
canonical function-name String, argument position, and expected Rat type
when it creates or propagates an Error.

### Errors and results

Every Error is an Error-tagged object whose payload pairs one immutable root
with a proper List of propagation frames. Root kinds are the small Church
discriminants TypeMismatch, EmptyList, InvalidNat, DivideByZero, InvalidChar,
InvalidString for a List that violates the String element invariant,
WrongResultVariant for unwrapping the variant a Result does not hold,
NonWholeExponent for exp with a fractional exponent, InvalidCount for a
count-valued Rat that is not a nonnegative whole within bounds, and
InvalidByte for a Byte construction outside 0 through 255; the host protocol
and HTTP layers extend the same kind space with their own discriminants. A
TypeMismatch root additionally stores its argument position,
expected runtime type, and actual runtime type. The other current roots need
no extra details.

A frame contains a canonical function-name String, argument position, and
expected runtime type for the current boundary. `raw-bubble-error` reuses the
exact root and prepends one frame, so the frame List is newest-first and root
metadata never changes. Fresh TypeMismatch roots receive the same named frame
as propagated Errors.

A strict operation whose valid arguments still make its algorithm fail —
`head` or `tail` on `NIL`, `make-char` above 255, `make-string` with a
non-Char element, `string-head` or `string-tail` on the empty String, and
`unwrap-ok` or `unwrap-err` on the wrong variant — returns the canonical root
with one *result frame*: the function name, argument position `church-zero`
(argument positions start at one, so zero unambiguously means "at the
result"), and the Error type of the value produced. `raw-add-result-frame`
builds it, and each failing raw algorithm attaches it explicitly, so an Error
that a strict operation merely yields as ordinary data — a stored List element
or a `Result` payload — is returned unchanged. The polymorphic `typed-cons`
head and `make-ok` likewise preserve an incoming Error without adding a frame
because neither position has an expected runtime type to record.

`core/render-error.rkt` constructs diagnostic text entirely through pure lambda
computation. It reverses the stored frame List for causal display, renders the
oldest mismatch frame with its actual type, uses `NAME(result)` for a result
frame, and joins later frames with arrows. `raw-error-diagnostic-string`
returns that historical body as an AttaLambda String; `error-to-string` adds
`ERROR(...)`. `readers/error.rkt` only converts the completed diagnostic String
for host observation. Function names and the original Error remain structured
lambda values. Language-level failures never use host exceptions or strings.

`core/result.rkt` represents Result as a Result-tagged object whose payload
pairs a raw Boolean discriminator with a payload. True identifies Ok; false
identifies Err. `make-ok` accepts a polymorphic value but preserves an incoming
Error instead of hiding it. `make-err` is the intentional exception to normal
Error bubbling: it requires an Error and stores that Error as data. A wrong
non-Error argument remains a TypeMismatch Error.

`is-ok`, `is-err`, `unwrap-ok`, and `unwrap-err` strictly require Result via
the generalized checker. The predicates return tagged Bool values. `unwrap-ok`
returns the payload of an Ok and `unwrap-err` the payload of an Err, each
without automatically propagating it; asking for the variant a Result does not
hold is a contract failure and returns the WrongResultVariant Error with a
result frame. This is the semantic boundary: a Result Err is an ordinary valid
Result until a caller explicitly unwraps and uses its Error payload.

### Symbols

[`core/symbols.rkt`](core/symbols.rkt) gives a name the Symbol tag and
shares the String's List of Chars. `symbol-name` restores the String
tag. `symbol-eq` compares the underlying bytes using pure String equality.
No name table or host lookup participates. The two predicates inspect
only the tag and preserve incoming Errors. The static constructor
`(Symbol)` has no parameters. Bare `Symbol` keeps its older meaning as a
type variable, including inside a type that also mentions `(Symbol)`.

### Characters and strings

`core/chars.rkt` represents Char as a Char-tagged object containing normalized
raw Nat bits rather than a nested Nat object. Its pure upper bound is computed
as `(16 × 16) − 1` with raw binary operations. `make-char` uses the generalized
checker for its Rat argument, requires a nonnegative whole value, returns Char
for values 0 through 255, and returns the canonical InvalidChar Error above
that range.

`char-eq`, `char-lt`, `char-lte`, `char-gt`, and `char-gte` use two-Char
signatures through the same checker. They reuse raw binary Nat comparisons on
unwrapped Char payloads and return tagged Bool values.

The module defines every required upper- and lowercase letter, decimal digit,
control constant, and named punctuation constant as a genuine lambda-built
Char. Constants are derived from binary Nat values and unary successor chains;
core computation contains no host numbers or character literals. These
constants remain internal. Public ASCII Char literals use the existing reader
and `language-char-expression` during mechanical expansion; the facade
rejects non-ASCII Char literals and exports no named Char constants.

`readers/char.rkt` converts a completed Char payload to a host integer or
display string. It renders TAB, LF, CR, and printable ASCII directly and uses
`char:<integer>` for unsupported values. This observation is one-way and never
feeds host characters back into production computation.

`core/strings.rkt` represents String as a String-tagged object whose payload is
the canonical List object containing typed Char elements. `EMPTY-STRING` uses
`NIL`. `make-string` strictly requires a List and recursively checks every
element's Char tag using lambda computation; a well-typed List containing any
non-Char element returns the canonical InvalidString Error.

`string-empty?`, `string-length`, `string-eq`, `string-append`,
`string-head`, `string-tail`, `string-prefix?`, and `string-contains?` all use
the generalized checker. The raw algorithms traverse List structure and
compare Char binary payloads directly. Length reuses the canonical raw binary
List counter and returns a whole Rat. Head returns Char; tail returns String; either
partial operation returns EmptyList Error on the empty String. Prefix and
contains take the searched String first and the candidate prefix or substring
second; an empty candidate succeeds.

`readers/string.rkt` traverses the completed Char List and joins the Char
reader's host output. No production module imports it, and no host string
operation participates in equality, append, prefix, or substring search.

## Runtime typing

`make-typed-function` accepts, in order, a raw curried function, a canonical
function-name String, an AttaLambda List of expected type tags, and one
unary return policy. It constructs strict typed functions of arbitrary arity
by:

- validating one argument per application;
- bubbling an existing Error with the current function name, expected type,
  and Church-encoded argument position;
- creating and framing a structured Error for a wrong runtime type;
- unwrapping a valid argument and partially applying the raw function;
- preserving remaining arity with one unary absorbing continuation per
  unconsumed signature entry after an early failure; and
- applying `raw-wrap-return` for a raw result or `raw-keep-return` for a result
  that is already typed.

The empty signature also supports a zero-argument raw value. No host arity
counting or arity-specific checker variant exists. The purity gate explicitly
rejects numbered checker names.

One-argument validation lives in a single shared step, `raw-check-argument`:
given a function name, argument position, expected type, a failure
continuation, and a success continuation, it bubbles an incoming Error,
frames a fresh TypeMismatch, or passes a valid argument on. The checker uses
it with the remaining-arity absorber as its failure continuation; `typed-if`
(the specified custom polymorphic conditional) uses it with a two-branch
absorber and the raw selector as its success continuation; `typed-cons` uses
it for its List tail. The polymorphic positions — the `typed-cons` head, `typed-make-ok`, and
`typed-make-err`, which intentionally accepts Error as data — have no expected
tag and therefore test for the Error tag directly rather than through this
step.

## Naming

Internal names state their semantic layer:

- `raw-*` for raw representations and algorithms;
- `typed-*` for strict runtime-typed operations.

Public exports use canonical language vocabulary. Underscore prefixes must not
exist solely to avoid Racket bindings. Host collisions are handled at module
boundaries through renaming and selective export.

## An interpreter at the application layer

The [practical Lisp programs](docs/design/practical-lisp.md) in
0.12.0 use five public AttaLambda modules. The
[scope utility](examples/lambda-check.attl) sends input through the
[line parser](examples/lambda-line.attl) and the [term library](examples/lambda-terms.attl).
The [demo](examples/lambda-demo.attl) sends quoted data through the
[interpreter](examples/lambda-interpreter.attl), which uses the same
library. Only the two entry files perform effects.

The interpreter implements a small language as ordinary functions
over data. A closure remembers its defining environment. A single
lazy binding shares the operand in the caller's environment. The
line parser never invokes the AttaLambda reader. The interpreter
cannot resolve guest names through the host or the surrounding
AttaLambda module. The runner and type checkers see ordinary source
files and data throughout. See the [tests that distinguish these choices](docs/design/practical-lisp.md#how-would-a-mistake-show-up).

## Repository layout

| Path | Responsibility |
| --- | --- |
| [`macros/`](macros) | Mechanical expansion used by production modules. |
| [`core/`](core) | Pure representations, raw algorithms, and strict typed operations. |
| [`effects/`](effects) | Pure requests, wrappers, HTTP messages, routing, and sequential serving. |
| [`runtime/`](runtime) | Deterministic conversion and the sole privileged host. |
| [`lang/`](lang) | The public `#lang attalambda` reader and expander. |
| [`runner/`](runner) | Command-line launch, source inspection, interactive sessions and optional static checking. |
| [`readers/`](readers) | One-way observation outside production computation. |
| [`examples/`](examples) | Programs using only the public language. |
| [`tests/`](tests) | Behavioral and adversarial verification. |
| [`tooling/`](tooling) | Structural gates and distribution build/consumer scripts. |
| [`distribution/`](distribution) | Text and notices placed in standalone archives. |

`VERSION` is the single product-version source. `info.rkt` contains the Racket
package metadata. New source locations fail the boundary inventory until they
receive an explicit class.

## Verification boundary

`tooling/check-purity.rkt` expands every `core/` and `effects/` module and
accepts only the trusted shapes of unary lambda and unary application. It also
checks production imports, exports, names, and module forms. The macro shell is
the trusted expansion base.

`tooling/check-boundaries.rkt` inventories every Racket and `.attl` source and
enforces the roles described above: one host producer, one production codec
importer, closed frontend and runner surfaces, effect-free readers, no upward
production dependency, and no unknown source location. Its rules include
closed imports and vocabularies so renamed or implicit host capabilities do not
slip through a shorter blacklist.

The ordered `required-modules` list in [the boundary checker](tooling/check-boundaries.rkt)
maps each required path to its class. It incorporates the paths and classes
from [the static helper rules](tooling/static-boundary-contracts.rkt).
The checker visits every required path even when a file is absent. It also
scans the checkout for unexpected modules. A module copied to a new path
cannot inherit permissions from its filename. The
[boundary tests](tests/boundary-check-test.rkt) keep independent expectations
for the mapping and the order of missing-file diagnostics.

Focused suites exercise representations, strict typing, errors, laziness,
request precedence, codec canonicality, native failure mapping, TCP cleanup,
frontend hygiene, runner diagnostics, and hostile boundary mutations. Real
file tests use temporary directories and real network tests use ephemeral
loopback ports. `./run-all-tests.sh` runs every behavioral suite followed by
both structural gates. [`docs/ACCEPTANCE.md`](docs/ACCEPTANCE.md) maps the
released promises to their evidence.
