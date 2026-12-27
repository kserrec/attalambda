# Addendum — Canonical Public Naming and Host-Language Isolation

This addendum supplements the **AttaLambda — Greenfield Core Language Specification** and the **Type Tags and Absolute Lambda Purity Addendum**.

Where this addendum affects naming decisions, it takes precedence over earlier examples.

## A. Do not expose Racket collision workarounds as language design

The original `all_the_lambdas` project sometimes used names such as:

```text
_if
_let
_cons
```

primarily to avoid collisions with bindings supplied by Racket.

Do **not** carry that convention into AttaLambda merely because Racket is the implementation host.

Once AttaLambda is surfaced as its own language, it controls what its identifiers mean.

Therefore canonical programming-language names should be used where they are the natural names:

```text
if
let
cons
```

The fact that Racket also has bindings with those names is an implementation detail and must not leak into the AttaLambda user experience.

---

# B. Separate internal names from public names

Use explicit semantic names internally.

Prefer names such as:

```text
raw-if
raw-cons
raw-head
raw-tail

typed-if
typed-cons
```

rather than:

```text
_if
_cons
```

An internal name should explain **what layer the operation belongs to**, not merely signal that Racket already had the obvious name.

This distinction is useful architecture:

```text
raw-if
    operates on the raw lambda Boolean selector

typed-if
    accepts a runtime-tagged BOOL object

raw-cons
    performs whatever raw structural construction the list representation needs

typed-cons
    validates the public LIST contract
```

---

# C. Public language names

When the standalone AttaLambda language is surfaced, expose the canonical names:

```text
lambda
def
let
if
cons
```

as appropriate.

The public programmer should not need to know or care that internally these may map to:

```text
typed-if
typed-cons
lambda-let-sugar
```

The language implementation may rename/export internal bindings under their canonical public names.

Conceptually:

```text
internal                    public

typed-if        ----------> if
typed-cons      ----------> cons
lambda-let      ----------> let
```

---

# D. Public `if` means the strict typed conditional

Do not expose the raw Boolean selector as the normal public `if`.

The public:

```text
if
```

must be the strict runtime-typed conditional described in the main specification.

It accepts a tagged BOOL value.

Conceptually:

```text
(if condition then-value else-value)
```

must behave according to:

```text
condition : BOOL
```

The implementation:

1. validates or bubbles the condition;
2. unwraps its raw Boolean payload;
3. performs lambda-based selection;
4. preserves laziness so the unselected branch is not evaluated.

The underlying raw operation remains available internally as:

```text
raw-if
```

or an equivalent clearly named internal binding.

---

# E. Public `cons` means the proper typed List constructor

The public:

```text
cons
```

must construct the canonical AttaLambda LIST representation.

It must not merely expose an arbitrary raw pair constructor.

Conceptually:

```text
(cons value tail)
```

must:

1. require `tail` to be a LIST;
2. create a valid non-empty LIST object;
3. return/bubble Error on invalid input as defined by the List/type system.

The raw structural constructor remains internal under a name such as:

```text
raw-cons
```

if one is needed.

Keep generic pair construction distinct from List construction.

---

# F. Public `let` remains pure sugar

`let` does not need a typed runtime implementation.

It is purely syntactic convenience.

For example:

```text
(let x = value
  body)
```

must mechanically lower to the equivalent unary-lambda application:

```text
((lambda (x)
   body)
 value)
```

No host binding semantics, mutation, environment object, or Racket `let` computation may determine the object-language result.

Its public name should simply be:

```text
let
```

not:

```text
_let
```

---

# G. `def` remains project-defined sugar

Retain:

```text
def
```

as the convenient definition syntax.

For example:

```text
(def add x y = body)
```

must expand to a host top-level binding whose value is ultimately:

```text
lambda x.
    lambda y.
        body
```

Every apparent argument remains curried into a separate unary lambda.

`def` is an AttaLambda language feature implemented as mechanical syntax sugar, not Racket's `define` exposed to users.

---

# H. Do not fight Racket bindings prematurely inside implementation modules

During the greenfield core phase, before the standalone custom language is implemented, foundational files are still ordinary Racket/Lazy Racket modules.

Do not create unnecessary complexity merely so those implementation files themselves can use public names like:

```text
if
let
cons
```

while importing Racket environments that already contain those bindings.

Instead:

```text
core implementation
    → raw-if / typed-if / raw-cons / typed-cons

eventual language surface
    → if / cons / let
```

This keeps the implementation clear now and gives users canonical names later.

The public naming requirement applies to the **AttaLambda language surface**, not necessarily to every internal Racket module identifier.

---

# I. No underscore prefix solely for collision avoidance

As a general naming rule:

> Do not prefix an AttaLambda identifier with `_` merely because the obvious name already exists in Racket.

If an underscore is ever used in the future, it must have an actual AttaLambda semantic meaning.

Host-language namespace management should be handled using the implementation/module system, not exposed through awkward language vocabulary.

---

# J. Canonical language vocabulary takes priority over host vocabulary

When choosing between:

```text
_if
_if_
lambda-if
alt-if
```

and:

```text
if
```

the public language should choose:

```text
if
```

when that is the canonical programming concept being represented.

The same principle applies to:

```text
let
cons
```

and similar future names.

AttaLambda should look like a language designed on its own terms, not a collection of functions trying not to collide with Racket.

---

# K. Internal raw/public strict distinction should remain visible to maintainers

Although users should see the canonical vocabulary, maintainers should be able to tell immediately which layer a definition belongs to.

Prefer an internal convention such as:

```text
raw-*
typed-*
```

where useful.

Example:

```text
raw-if
typed-if

raw-cons
typed-cons

raw-add
typed-add
```

Do not force this prefixing mechanically on every definition if a module already makes the distinction obvious, but use semantic prefixes whenever ambiguity would otherwise exist.

This naming is preferable to underscores because it carries architectural information.

---

# L. Do not automatically rename every public operation in this milestone

This addendum specifically settles the canonical names of foundational language constructs such as:

```text
lambda
def
let
if
cons
```

It does not require an immediate global naming redesign for every typed arithmetic or library operation described elsewhere in the specification.

Names such as:

```text
ADD
SUB
MULT
STRING-APPEND
IS-NIL
```

may remain as specified during the core milestone.

A broader public-library naming convention can be decided when the standalone language surface is built.

Do not delay foundational implementation for cosmetic global renaming.

---

# M. Future standalone language requirement

When AttaLambda eventually becomes its own language, a normal program should be able to look conceptually like:

```text
(def choose x condition =
  (if condition
      (cons x NIL)
      NIL))
```

It should **not** need to look like:

```text
(def choose x condition =
  (_if condition
      (_cons x NIL)
      NIL))
```

The latter exposes a historical Racket-hosting workaround.

The former expresses the language AttaLambda is intended to be.

---

# N. Guiding naming principle

Use this rule whenever naming questions arise:

> **Public AttaLambda names should describe the programming concept. Internal names should describe the implementation layer. Neither should be distorted merely because Racket happens to use the same identifier.**

Racket is the host.

It does not own the vocabulary of AttaLambda.

---

# Milestone 4 Amendment (2026-09-01) — Public names for rational and foundational types

Where this amendment conflicts with Sections A through N above, this
amendment wins. It accompanies the Milestone 4 amendments to the main
specification and the purity addendum.

## O. Retained public spellings with new Rat contracts

These existing public arithmetic and comparison names are kept, and after
the public switch they denote the Rat operations:

```text
SUCC  ADD  SUB  MULT  DIV  EQ  LT  LTE  GT  GTE  IS-ZERO
```

Same spelling, new contract. No `RAT-ADD` style prefix is introduced for the
sole public number type.

## P. New public names

The exact new public spellings are:

```text
Rat     EXP  RECIP  NEG  ABS  FLOOR  IS-WHOLE  IS-NONNEGATIVE-WHOLE
Unit    UNIT
Byte    MAKE-BYTE  BYTE-VALUE  BYTE-EQ  BYTE-LT  BYTE-LTE  BYTE-GT  BYTE-GTE
Bytes   STRING-TO-BYTES  BYTES-TO-STRING
Option  SOME  NONE  IS-SOME  IS-NONE  OPTION-CASE
Map     MAKE-MAP  MAP-EMPTY?  MAP-SIZE  MAP-LOOKUP  MAP-CONTAINS?
        MAP-SET  MAP-REMOVE
```

The `Bytes` row names List-of-Byte conversion operations, not a type.
`MAP-EMPTY?` and `MAP-CONTAINS?` follow the existing `STRING-EMPTY?` /
`STRING-CONTAINS?` question-mark convention for uppercase predicates. The
lowercase Result operations (`make-ok`, `is-ok`, …) and effect wrapper names
(`stdout`, `read-file`, …) are unchanged.

## Q. Retired public names

At the public switch these public spellings are removed and must fail rather
than silently aliasing:

```text
ZERO ONE TWO THREE FOUR FIVE SIX SEVEN EIGHT NINE TEN
```

together with every other public Nat surface. Exact integer and fraction
literals replace the retired numeric constants. After the switch, no public
name contains `NAT` or `INT`, and no public or hidden alias exposes Nat or
Int as a language type.

## R. Internal layer naming

Internal machinery keeps describing its layer, per Sections B and K:
private binary Nat and private Int operations use internal semantic names
(for example `raw-nat-*`, `raw-int-*`, `raw-rat-*` where ambiguity would
otherwise exist) and are never exported by the language surface.

---

# Explicit Exit Amendment (2026-09-05)

This amendment supplements the matching main-specification and purity
amendments. It overrides earlier naming examples only for the new public
effect, whose exact spelling and application are:

```lisp
(exit status)
```

The argument contract is Rat 0 or 1, as defined in the main amendment.
Expose the pure wrapper under the public name `exit`; do not expose Racket's
native exit procedure or add public aliases or status constants. Resolve the
host-name collision through module imports and a private binding such as
`language-exit`, renamed on export. The language supplies the existing host
to the wrapper once, following stdout/files/TCP. `host` remains the sole
privileged binding; `exit` is an ordinary lambda wrapper around that boundary.

Internal pure names `exit-function-name` and `exit-operation` denote the
lambda-encoded String `"exit"`. A peer `effects/exit.rkt` owns pure request
construction and validation, while `runtime/host.rkt` owns the native effect.
Runner-native exit continues to describe launcher/source/scaffolding status;
host exit describes explicit AttaLambda-program-chosen status.

---

# Public API and List Library Amendment (2026-09-06)

This amendment overrides earlier public callable spellings, including the
Milestone 4 exact-name lists. Every public callable built-in uses lowercase
hyphenated names, retaining question marks where already specified. Existing
lowercase names keep their spelling. Old uppercase callable aliases are
removed from `#lang attalambda`, and user-facing Error metadata uses the new
public spelling. Internal raw/typed identifiers remain implementation names;
module renaming handles Racket collisions without new runtime wrappers.

The existing callable inventory becomes:

```text
if not and or xor
cons head tail is-nil len take drop
succ add sub mult div exp recip neg abs floor
eq lt lte gt gte is-zero is-whole is-nonnegative-whole
make-byte byte-value byte-eq byte-lt byte-lte byte-gt byte-gte
string-to-bytes bytes-to-string
some is-some is-none option-case
make-map map-empty? map-size map-lookup map-contains? map-set map-remove
make-ok make-err is-ok is-err unwrap-ok unwrap-err
make-char char-eq char-lt char-lte char-gt char-gte
make-string string-empty? string-length string-eq string-append
string-head string-tail string-prefix? string-contains?
stdout read-file write-file exit
tcp-connect tcp-listen tcp-accept tcp-read tcp-write tcp-close
parse-http-request render-http-response
make-http-path-handler make-http-serve-one make-http-server
host
```

The complete List inventory after the later List Phases is:

```text
cons head tail is-nil len
take drop nth take-while drop-while
append reverse zip concat flatten
map filter reduce
any? all? find find-index contains?
range repeat
```

Map stays Map: `map` transforms a List; `make-map` and `map-*` operate on Map.
The syntax names `lambda`, `def`, and `let` are unchanged. Constants retain
their exact names: `TRUE`, `FALSE`, `NIL`, `UNIT`, `NONE`, `EMPTY-STRING`,
`HTTP-STATUS-OK`, `HTTP-STATUS-BAD-REQUEST`, `HTTP-STATUS-NOT-FOUND`, and
`HTTP-STATUS-INTERNAL-SERVER-ERROR`. They are values, not callable API entries.

After the Char-literal Phase, remove all individual public Char identifiers:
`A` through `Z`, `a` through `z`, `DIGIT-0` through `DIGIT-9`, `SPACE`, `TAB`,
`CR`, `LF`, `DOT`, `COMMA`, `COLON`, `SEMICOLON`, `SLASH`, `BACKSLASH`,
`HYPHEN`, `UNDERSCORE`, `QUESTION`, `EQUAL`, `AMPERSAND`, `PERCENT`, `HASH`,
`LEFT-PAREN`, `RIGHT-PAREN`, `LEFT-BRACKET`, `RIGHT-BRACKET`, `LEFT-BRACE`,
and `RIGHT-BRACE`. Use the main amendment's ASCII `#\` literal contract.
Ordinary identifiers become user-defined names rather than implicitly bound
Chars; internal constants used by the implementation may remain.

Migrate live public examples, README, acceptance documentation, public API
reference, and shipped guide examples with each affected Phase. Retain
earlier specification sections and release evidence as explicitly historical;
this amendment supplies their current spelling interpretation. Document
implemented behavior separately from the later planned List and Char work.

---

# Generic Pure Printing Amendment (2026-09-07)

The [printing specification](../generic-pure-printing-spec.md) and controlling
[raw-function addendum](../raw-function-printing-contract.md) add exactly these
lowercase public callable names and their normal diagnostic name values:

```text
error-to-string bool-to-string list-to-string result-to-string
char-to-string string-to-string rat-to-string unit-to-string
byte-to-string option-to-string map-to-string value-to-string print
```

The first twelve functions are pure. `print` is composition through the
existing String-only stdout function, not a Racket printing binding or new
host operation. Keep raw helpers and typed implementation names private to
the language facade, resolve host collisions through module boundaries and
selective export renaming, and add no uppercase aliases. The pure diagnostic
helper `raw-error-diagnostic-string` is internal. Existing naming and host
isolation rules remain in force outside this explicitly extended API.

---

# Small Lisp Sugar Amendment (2026-09-09)

The [Small Lisp Sugar contract](../small-lisp-sugar-spec.md) adds public syntax
names list and cond and extends lambda and let without aliases. Generated
constructors, NIL, conditional, and unary binding forms retain their original
bindings under user shadowing. Cond recognizes the spelling else only as its
mandatory final clause marker, even when an ordinary variable has that name.
Each binding in multi-binding let scopes over later bindings and the body;
repeated names shadow earlier ones, as do nested lambda parameters. This
amendment supersedes earlier source-arity examples only; canonical naming,
strict typing, representations, and host isolation remain in force.

# Terminal Line Input Amendment (2026-09-14)

The [Terminal line input contract](../terminal-input-spec.md) adds exactly
the public callable name `read-line`, used as `(read-line UNIT)`. Its private
facade binding is `language-read-line`, renamed only on export so the native
Racket reader stays unavailable. `effects/stdin.rkt` supplies the pure
`make-read-line-request` and host-injected `make-read-line` builders.
The internal operation String is `"read-line"`; its request has no arguments.
No uppercase alias, raw reader, prompt helper, terminal handle, or REPL name
is added. Existing public spellings and isolation requirements remain in force.


# Interactive Tooling Amendment (2026-09-14)

The [Interactive AttaLambda contract](../interactive-implementation-spec.md)
fixes the fresh shell prompt as `atta> ` and the executable as `attalambda`.
The six shell commands are `:help`, `:names`, `:load`, `:echo`, `:reset`, and
`:quit`; they are recognized only at a fresh source entry, outside expression
syntax and program answers. Source files remain `.attl`. Public expression
names, values, sugar and binding hygiene retain their existing contracts.
Generated interaction exports and module plumbing remain private. User source
must not acquire native evaluator, import, port, registry or codec identities
from the runner. This amendment changes shell naming only and does not extend
the public language export surface or the existing host operation inventory.


---

# Optional Static Checking Amendment (2026-09-17)

The [Optional Static Inference and Checking specification, revision 3](../optional-static-checking-spec.md)
adds exactly the executable invocation `attalambda --check FILE.attl` for
standalone source analysis. The flag is launcher syntax, not an AttaLambda
identifier or REPL command. Existing invocation forms and public language
exports retain their meanings. No annotation syntax, compatibility alias,
reserved type-name identifier, `--full` flag, or check-and-run command is added.

Reports use the exact verdicts `Static type check: FULL PASS`, `Static type
check: FAIL`, and `Static type check: PARTIAL`, with definition and expression
coverage, source-located reasons, and inferred established bindings.
Locations follow the existing one-based line and zero-based column
convention. Source-controlled paths and names are escaped safely.
Conditional type shapes are not displayed as established signatures.

Static names Rat, Bool, String, Char, Byte, Unit, Error, List, Option, Result,
Map, arrow types, and quantified variables denote analysis metadata only.
Result has one success parameter and a fixed Error payload for Err. String
remains distinct from List(Char), and Nat, Int, native Pair, Any, Function,
Listener, and Connection do not become public types or bindings. Trusted
contracts identify resolved public bindings, preserving aliases, lexical
shadowing, and hygienic generated operations. Private analysis IDs, source
properties, scaffolding, and catalog entries are unavailable to user source.
Existing strict if/cons, pure lowering, host isolation, and public naming rules
remain unchanged outside the explicitly added launcher/report surface.

---

# List Eliminator and Comparable Checkers Amendment (2026-09-19)

The comparable-checkers specification (assigned 2026-09-19, kept outside the
repository) adds
exactly one new public spelling, `list-case`, used as
`(list-case list cons-function nil-value)`. Its private facade binding is
`LIST-CASE`, renamed only on export; its implementation is `typed-list-case`
in the List module and its function-name metadata is
`list-case-function-name`. No uppercase alias, raw public eliminator, or
other List name is added. `head`, `tail`, `is-nil`, and `option-case` keep
their existing spellings and contracts.

The launcher accepts `attalambda --check=hm FILE.attl` and
`attalambda --check=simple FILE.attl` beside the existing
`attalambda --check FILE.attl`, which means `--check=hm`. Each form takes
exactly one FILE that does not begin with `-`. Any other `--check=` value is
command misuse with status 64. `hm` and `simple` are launcher tokens, not
AttaLambda identifiers, REPL commands, or public bindings. The report gains
exactly one line, `System: hm` or `System: simple`, directly after `Scope:`.
Existing invocation forms, public language exports, host isolation, and
canonical naming rules remain unchanged outside this explicitly added surface.

---

# Explicit System F Amendment (2026-12-22)

This amendment supersedes earlier source-form, checker-selection, and
report restrictions only for the following additions. All forms use
Lisp S-expressions in the existing language. No alternate syntax, value
constructor, alias, REPL command or general-purpose annotation is added.

## Source forms

| Form | Exact position and scope |
| --- | --- |
| `(: x A)` | One parameter of `lambda`, `def`, or `rec`, or the name of a `rec` with its complete self type. The identifier keeps the ordinary binding rules. |
| `(-> A B)` | Binary function type, nested explicitly for additional parameters. |
| `(forall (a) B)` | Universal type. The single type binder scopes over `B`. |
| `(type-lambda (a) e)` | Expression. The single type binder scopes over the term body, including its type positions. |
| `(type-apply e A)` | Expression. Supply one type to one term. |

Plain parameters remain valid, including in a mixed parameter list.
The name of a `def` and all `let` binders remain plain identifiers.
In `(lambda (x : a) x)` there are still three parameters. Annotating
one parameter requires `(lambda ((: x a)) x)`.

In type positions use exactly `Rat`, `Bool`, `String`, `Char`, `Byte`,
`Unit`, `Error`, `(List A)`, `(Option A)`, `(Result A)`, `(Map K V)`,
the two type forms above, or a type variable. Any identifier except
these fixed type names, `->`, and `forall` may bind a type variable.
An unknown compound type form, wrong arity, illegal binder or malformed
annotation is invalid source in every mode. A well-shaped variable outside
its scope is a type error only in System F.

Type and annotation markers are contextual. The two expression forms
respect ordinary lexical shadowing, including module forward references,
previous interactive entries and local bindings. Resolve by binding
identity. A user call to a shadowing binding keeps all its arguments.
None of the new spellings reserves an existing value name.

## Checking and reporting

Add exactly `attalambda --check=system-f FILE.attl` under the existing
one-file command rules. The token `system-f` selects the explicit checker.
Keep `--check` equivalent to `--check=hm` and retain `--check=simple`.
All other unknown system tokens remain command misuse (64).

Use `System: system-f` immediately after `Scope:` for the new checker.
Display established System F types in the source notation with stable,
capture-free binder names. In the two older modes, include `Input: erased`
immediately after the system line only when the frontend recognized actual
type syntax. These modes give no verdict on the written types. Preserve
the exact former reports on previously valid source.

Count each original definition and expression once. System F counts each
explicit type abstraction and application as one expression. Type operands
and binder annotations belong to their owner and add no separate expression.
The older modes count surviving expressions only. Preserve original spans,
safe escaping, one-based lines, zero-based columns, dependency explanations,
and the existing rules for synthetic nodes. Locate failures at the offending
source and identify the failed rule or missing evidence. Do not invent a
type to display a diagnostic. No syntax grants user code access to checker
metadata or any host binding.

---

# Lisp Data Amendment (2026-12-23)

This amendment extends the public spellings and type grammar only as
follows. Preserve all previous bindings and reports on valid source.

- In a type position `(Symbol)` is a nullary base type. Print it this way
  in every static system. In a binder list such as `(type-lambda (Symbol) e)`,
  the identifier still binds the variable `Symbol`. Bare `Symbol` in a type
  remains a variable, including the System F error when free. A compound
  `(Symbol A)` is invalid. Keep type constructors and variable identities
  distinct throughout validation, substitution and printing.
- Add the ordinary value bindings `make-symbol`, `symbol-name`, `symbol-eq`,
  `symbol-to-string`, `is-symbol` and `is-list`. Use these spellings in
  argument frames and `SYMBOL` for the runtime type name. No aliases or
  type-name constants are added.
- The source forms are `(quote d)`, `(quasiquote t)`, `(unquote e)` and
  `(unquote-splicing e)`. The existing reader's apostrophe, backquote,
  comma and comma-at have exactly the same binding behavior. Recognize
  a form only when the head resolves to the corresponding language
  syntax. The last two forms require the template context described in
  the [core rules](01-greenfield-core-language.md#data-and-templates).
  The four syntax bindings cannot be used as bare values.

Respect local scope, sequential initializers, forward module definitions
and previous interactive bindings. A shadowed call keeps its ordinary
arguments and arity. A shadowed marker inside a template is ordinary
data. A generated constructor retains its library identity even if the
caller shadows its name. Reject malformed recognized forms and unsupported
data in every mode before any program effects. Use the offending source
span. No wrapper or escape can turn an expression into a declaration.

Count one expression per term-level quotation or template, plus the
ordinary expressions of each active operand. Inert data, structural
markers and generated nodes add no counts. Retain offending subspans for
diagnostics. Account for all obligations in the enclosing source judgment.
Only live type syntax can trigger `Input: erased` in inference modes.
Keep the existing file and shell protocols, statuses and isolation.

---

# Hygienic Macros Amendment (2026-12-24)

Use [the declaration grammar](../design/hygienic-macros.md#declarations-and-visibility)
for exactly `(define-syntax name (syntax-rules (literal ...) rule ...))`.
This is a top-level source declaration with one or more rules. Each
rule is `(pattern template)`. The pattern begins with `_` or the
declared name. Use `_` for a wildcard and a trailing `...` for
repetition. `syntax-rules` is contextual in this declaration. The
existing value spellings remain available. No new runtime binding,
alias, flag, shell command or non-Lisp syntax is introduced.

Preserve the source-order recognition of `def` and `rec`. A visible
value named `define-syntax`, including a forward module binding, keeps
its ordinary calls. Collect macro declarations before expanding uses.
Reject duplicate names within a unit. Recognize a macro only as a
resolved expression head. Respect ordinary shadowing. Bare macro
references in live code are invalid. Keep machinery and metadata
private.

Apply [the reporting rules](../design/hygienic-macros.md#what-gets-checked)
to programs using these declarations. Count each surviving written
expression once, including a written macro use. Require all its copies
to be established. Every generated obligation belongs to its use.
Keep `def` and `rec` as the definition denominator. Account separately
for macro declarations, expansions, discarded pieces and multiple
copies. Unused templates receive no term credit. Retain the call,
definition and rule locations with the offending span. Preserve safe
escaping and all earlier reports for programs without macros.

Preserve the [failure order](../design/hygienic-macros.md#limits-and-failures)
and existing status codes. An invalid rule, failed expansion or exhausted
expansion limit is invalid source. No earlier expression in the unit
may run. Apply the [shell snapshot rules](../design/hygienic-macros.md#demand-and-the-shell)
to successful definitions, redefinition, completion, help, `:names`,
`:load` and `:reset`. Failed entries do not replace committed bindings.
Retain the existing file, shell and host isolation boundaries.

---

# Modules and Libraries Amendment (2026-12-24)

Use exactly the [module declarations](../design/modules.md#declarations-and-scope)
and [commands](../design/modules.md#choosing-sources) defined for
explicit programs. The header clauses `import` and `export` and import
item `(rename original local)` are contextual. Preserve all earlier
single-file and prompt bindings. All source syntax remains Lisp syntax.

Use the specified [reports and statuses](../design/modules.md#checking-and-diagnostics).
Keep paths and names safely escaped. The new
[interactive command](../design/modules.md#interactive-loading)
publishes only entry exports in a single transaction. Earlier closures
and macros retain their original references. Ordinary `:load` is
unchanged. These rules authorize no host binding or release.

---

# System F Omega Amendment (2026-12-25)

Extend the [System F source forms](#source-forms) with the
[System Fω grammar](../design/system-f-omega.md#reading-types).
Each type binder accepts `(a)` or `((: a K))`. The latter supplies
a kind. In type positions add `(lambda (a) T)` with the same binder
options, unary application `(T U)` and unsaturated constructors.
Keep binary arrow syntax, `(Map K V)` and the nullary base type
`(Symbol)`. This supersedes the earlier closed-arity rule for exactly
these extensions. In particular, `(Symbol A)` is now an application
of the variable `Symbol`. All existing bindings keep their meanings.
All syntax remains Lisp-style.

Add exactly the selector `--check=system-f-omega` for ordinary files
and explicit programs. Follow the [report and verdict rules](../design/system-f-omega.md#execution-and-reports).
Preserve the earlier checkers on all previously valid inputs. Keep
`--check` equivalent to `--check=hm`. Inference modes check the
erasure. System F reports a conflict on live syntax outside its
fragment. Preserve malformed-source rejection in every mode.
Introduce no new term binding, shell command or alias.

---

# Occurrence Typing Amendment (2026-12-27)

Add exactly `--check=occurrence` for single files and explicit
`--program` inputs under the existing check command conventions.
Keep `--check` equivalent to `--check=hm` and preserve all previous
selectors. Use the [specified reporting rules](../design/occurrence-typing.md#running-and-reporting-a-check),
including `System: occurrence`, the HM erasure and coverage basis,
evidence for individual uses and the existing exit statuses.

The checkout comparison may show this fifth analysis on the same
snapshot. Report descriptions of permitted inputs do not introduce
type syntax. Preserve all Lisp source forms and existing bindings.
Add no reserved name, alias, prompt command, implicit analysis,
combined check-and-run mode or runtime operation.
