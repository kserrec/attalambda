# Specifications

The [Explicit System F amendments](#explicit-system-f-amendments-2026-12-22)
shipped in [0.11.0](../releases/0.11.0.md). The [0.12.0 API](../API.md)
supports `simple`, `hm` (the default), `system-f` and `system-f-omega`.
The [Lisp Data amendments](#lisp-data-amendments-2026-12-23) specify
symbols and quotation for the [first Lisp milestone](../../PLAN.md#lisp-milestone-1--symbols-and-quotation).
They are implemented on `main` and verified in the [Linux candidate](../../PLAN.md#phase-l7--verify-the-data-candidate).
The [Hygienic Macros amendments](#hygienic-macros-amendments-2026-12-24)
specify the [second milestone](../design/hygienic-macros.md).
On `main`, file execution, all four file checkers and
[interactive entries](../API.md#hygienic-macros), including `:load`,
use the [same expander](../../ARCHITECTURE.md#private-macro-expansion).
The [module amendments](#modules-and-libraries-amendments-2026-12-24)
specify [modules and libraries](../design/modules.md), now on `main`.
The [System Fω amendments](#system-f-omega-amendments-2026-12-25)
define the fourth optional checker, available in [0.12.0](../releases/0.12.0.md).
The [occurrence typing amendments](#occurrence-typing-amendments-2026-12-27)
specify the fifth checker, verified in the [Linux candidate](../../PLAN.md#phase-ot9--verify-a-clean-candidate).
The public 0.12.0 download has four checkers.

These files are the canonical design inputs for AttaLambda. Phase 27 updated
only the superseded project identity from the original brief. Step 31.1
(2026-09-01) appended an explicitly dated Milestone 4 Amendment to each file
for the exact-rational-numbers-and-foundational-values milestone; each
amendment states that it wins over the earlier sections of its own file, and
the pre-amendment text remains the literal historical contract for the
completed milestones. The Explicit Exit Amendments (2026-09-05) add the
program-chosen exit 0/1 contract, preserve absolute object-language purity,
and specify the public name and existing host boundary before implementation.

The Public API and List Library Amendments (2026-09-06) specify lowercase
callable names, mechanical ASCII Char literals, and the expanded List API.
They preserve the earlier text as history and keep all purity boundaries.
The implementation is complete and published in AttaLambda 0.4.0.
[PLAN.md](../../PLAN.md) records verification; [docs/API.md](../API.md)
describes the implemented surface. The published 0.3.0 archive retains its
earlier API.

The Recursive Definitions Amendment (2026-09-07) in the absolute-purity
addendum rejects module-binding cycles and defines public `rec` over the
existing pure fixed-point term. It strengthens the earlier purity contract
only for recursion; all other rules remain in force. This amendment is
implemented and published in 0.5.0; older 0.4.0 binaries retain their earlier
recursion behavior. The [supplied specification](../recursive-purity-spec.md) and
[migration notes](../releases/0.5.0.md) preserve its scope and public behavior.

The Generic Pure Printing Amendments (2026-09-07) incorporate the
[supplied printing contract](../generic-pure-printing-spec.md) and its
controlling [raw-function addendum](../raw-function-printing-contract.md).
They extend only rendering and printing, retaining existing representations,
absolute purity, recursion rules, and host authority. All earlier text is
preserved verbatim. Milestone 6 implements these contracts following the
approved merge of PR #4. They are published in [0.6.0](../releases/0.6.0.md);
older 0.5.0 binaries lack printing. The
[API reference](../API.md#value-rendering-and-printing) records
the exact display spellings and chosen byte escapes.

Read them in this precedence order:

1. [01-greenfield-core-language.md](01-greenfield-core-language.md) defines the
   base language and first milestone, and its Milestone 4 Amendment defines
   the final public type set, Rat, Unit, Byte, Option, and Map contracts.
   Its [Permanent Lisp Syntax Amendment](01-greenfield-core-language.md#permanent-lisp-syntax-amendment-2026-12-22)
   applies to all present and future AttaLambda source syntax.
2. [02-type-tags-and-absolute-lambda-purity.md](02-type-tags-and-absolute-lambda-purity.md)
   strengthens the type-tag decision and object-language purity rules, and
   its Milestone 4 Amendment fixes the amended tag table and extends the
   absolute purity rule to the new types.
3. [03-canonical-public-naming-and-host-isolation.md](03-canonical-public-naming-and-host-isolation.md)
   overrides conflicting naming examples and isolates Racket-specific names
   from the public language; its Milestone 4 Amendment fixes the exact new
   and retired public spellings.

Later documents override earlier documents only where they explicitly refine
or replace a decision. Within each document, its Milestone 4 Amendment
overrides that document's earlier sections wherever they conflict. Each
Explicit Exit Amendment takes precedence over that document's earlier text
only for its explicitly stated scope. Each Public API and List Library
Amendment takes precedence over earlier text only for the naming, literal,
and List contracts it explicitly changes; all other contracts remain in force.

## Provenance

| File | SHA-256 |
| --- | --- |
| `01-greenfield-core-language.md` | `4236f0a0847c165fe4b84f3a697a094571a0ca76605d6844d24dd6ea9fb32b21` |
| `02-type-tags-and-absolute-lambda-purity.md` | `1fb58af46ddc57f49f7f3bd018040c4c03801e5d1477632569c66e16de59fe8e` |
| `03-canonical-public-naming-and-host-isolation.md` | `f4062a320da596ebb030e2018d4ea30ddc0a2911c6fb4bf7a8f476c48304e9b8` |

If a specification copy changes intentionally, update its hash here in the
same commit and explain why.

Hash history: the pre-amendment copies preserved verbatim since Phase 0
(identity wording updated in Phase 27) had SHA-256
`6ca00dd7659cacf869242726b136db379e384c0bfe69786cea12329d7236b45b`,
`50a18b3e7f8a40b9343ad6cb475b19d8431771d51f827d990219b27691fa419e`, and
`2a179720d307eeee68f373b5cc56c6bc71a717765d73cd834639dd9b348cd0a1`
respectively. The 2026-09-01 change appended the three Milestone 4
Amendments authorized by the approved Milestone 4 plan (Step 31.1) and
changed nothing above the amendment markers.

Before the 2026-09-05 Explicit Exit Amendments, the respective hashes were
`d4bdd84bb85f8ac0edba2bb993c5bdfb8efeeb33642f423ef3cfd1b66c6a5d20`,
`34b7caf70674979421c794460a8b33d89bc16fe93f8da7c78632cd21814381f7`, and
`d9830bfc16612ba88c1ab485720ea65ecafdb4c5c851f140be95452e2aaaf29d`.
Phase 0 of the approved HTTP/List/exit plan appended the new amendments,
preserving every byte of the preceding contract.

Before the 2026-09-06 Public API and List Library Amendments, the respective
hashes were
`6d03e5cb9181ef250c9e23ecabe2cf9e2774bf203a9be831e57e8035569e8fa4`,
`5561e0acb4ba2eb5399ffdb9fa0f5f4aa8cfd955b2b656aa93573c74ed4864df`,
`216457319c579eaf3ad506550f2467e3071117399f04242a418aee6f391c66fe`.
Step 1.1 appended the approved amendments without changing any preceding byte.

Before the 2026-09-07 Recursive Definitions Amendment, the absolute-purity
addendum's hash was
`153941fd5d83171146a7ea702f6b72b6e2a8061e5d4e1f715fbdc68181e462c0`.
Milestone 5 Phase 1 appended the authorized recursion amendment without
changing the earlier text. Phase 2 corrects this index's previously stale hash.

Before the Generic Pure Printing Amendments, the respective hashes were
`503e8873f92bb5436df863eb095b871de385e5d6f7ba2d7c6c8240ddccc3df25`,
`07ec56d2c9922478f5eff55ac54a12754ac8d2b564e24d6288e4ebe9b4c97da1`, and
`9e39495ef071bab601f16f025f7721154142d45bf2ce96012e5680bd982106a5`.
Milestone 6 Phase 7 appends the scoped amendments without changing preceding
bytes. The saved supplied contracts remain verbatim: printing SHA-256
`125120685fc1d2df8161f53fd152ac9f43c2bd9fd5784400bb42dcdbd4bc9291`;
raw-function addendum SHA-256
`2f89c6672905c06dd53344008bac9a101990a88f44ced4f56907de30db1597cf`.

The Small Lisp Sugar Amendments (2026-09-09) incorporate the
[supplied sugar specification](../small-lisp-sugar-spec.md). They extend only
source notation; every expanded lambda remains unary. They are implemented
and published in [0.7.0](../releases/0.7.0.md); PLAN.md records verification. Earlier
specification bytes are preserved. Before these amendments, the hashes were
`c3f9ed4e23cc31724fb6cc9483b9468a6d9a665656d235c61edfa56c5e75dc27`,
`49ba636c5e1af5f5f5d23066ddbf35e0d7c5cb10783dbdfda633c9f676a10a91`,
`5a5bd4cb2447aa667a1a130c71471f3651a8639997759870a523a06cace921f7` respectively.

The Terminal Line Input Amendments (2026-09-14) incorporate the
[authorized input contract](../terminal-input-spec.md). They add only unary
`read-line UNIT` and its standard-input host operation, preserving every
earlier specification byte. Line input shipped with the interactive shell in
[0.8.0](../releases/0.8.0.md). Before these amendments,
the respective hashes were `382e2ff41b46deff3f5dd9d519d47e323155016d6ea6e59c3009301de5bf9386`,
`4ad64530f84bb96fb37424318a631b022a7cc7ec9a0f44e0f4a4ed3ed3834be3`,
`c97a8e9527fe495b27c03f879f49773e7da51bf7762751a9beecfc1e1f2f5142`.

The Interactive Tooling Amendments (2026-09-14) incorporate the
[authorized REPL contract](../interactive-implementation-spec.md) without
changing any earlier canonical bytes. They authorize exact private shell/module
scaffolding, preserve absolute object-language purity and the sole host, and
add no public language operation. Before these amendments,
the respective hashes were `cf91183a48194707c48f33d4dde83030475b34c8c2e72ad3491e588e642459a1`, `63acc294b842f9bb7d01495fa5239b84d9cfcea8bcc6ab56c0f3d7048d7ef6c7`, `1afb240d197d268b1b7e8e73d8396c3420aa8132d195ccf17ea61e45e846d8cd`.

Implementation record: the exact source classes and observed module/session
mechanism are described in [ARCHITECTURE.md](../../ARCHITECTURE.md#frontend-runner-and-observation).
The session uses fixed language declarations and fresh runtime instances.
Source, editor, history and result observation remain separate tooling roles.
The [0.8.0 acceptance record](../ACCEPTANCE.md#published-080--interactive-attalambda)
covers completion, terminal behavior and the relocated Linux download.

## Optional Static Checking Amendments (2026-09-17)

The [complete revision-3 contract](../optional-static-checking-spec.md) authorizes
optional standalone-file inference/checking and its narrowly classified private
frontend/launcher scaffolding. These appended amendments supersede earlier
exclusions only within that scope. They do not change runtime typing, grammar,
representations, host capabilities, public expression bindings, or ordinary
execution. Optional `--check` shipped in [0.9.0](../releases/0.9.0.md).
The [contract inventory](../static-checking-contracts.md) distinguishes
complete from partial contracts for the current public bindings.

Every preceding canonical byte is preserved. The hashes immediately before
these amendments were:

- `01-greenfield-core-language.md`: `f681a8c34548b81b219cd1a3bdd9ac8025b92ea266976291d45fa73f786ed448`.
- `02-type-tags-and-absolute-lambda-purity.md`: `1223746f4b281195ee2a4bf2543b021067c6e73069098a7dd52340c36ad22d65`.
- `03-canonical-public-naming-and-host-isolation.md`: `afb63b2a8a85ad77b91dc5c77059263ec617745bde4e077d0ad504e96358ee37`.

Commit `8bde48d` saved the supplied specification verbatim with SHA-256
`56aa3e0e8ef7688b439168e8f382698dcafa9e8f043097241fb29f588299f6c0`.
Commit `f3afa42` trimmed the report example and related requirements.
The supporting document now has SHA-256
`d8a8054dfa0df6558b19daa1e3f145d134db1e6b64ea63528d5ab6e73cc3d190`.
Phase 0 covered planning and contracts. The
[implementation record](../../PLAN.md#static-checking) documents the
structural checks and acceptance checkpoints that followed.

## List Eliminator and Comparable Checkers Amendments (2026-09-19)

The comparable-checkers specification assigned on 2026-09-19
authorizes one public List eliminator, `list-case`, and a selectable static
type system (`--check=hm`, the unchanged default, and `--check=simple`,
monomorphic definitions over the same polymorphic library). These appended
amendments to the core-language and canonical-naming documents change no
earlier canonical byte; the type-tag addendum is unchanged. The runtime gains
only `list-case`, built from existing pure pieces. Both changes shipped in
[0.10.0](../releases/0.10.0.md). See the
[type-system comparison](../API.md#type-systems) for example reports.

The hashes immediately before these amendments were:

- `01-greenfield-core-language.md`: `74a5c90ec3acb4364a14a296f5c4c91fd03124a3012c00b91ec8976ee933328c`.
- `03-canonical-public-naming-and-host-isolation.md`: `c8309089893d7a19446684628f00d9a5ec48770125c7278464860a77394fa638`.
  The table above had listed `4498613f146120a8437704eb5dcc9c7f2c094f1682befc357856c383fa8b6a6d`
  for this file since the 2026-09-18 report-boilerplate removal (`f3afa42`)
  amended it without refreshing this index; the corrected pre-amendment hash
  is recorded here and the table now matches the file.

The amendments as first committed linked to a saved copy of that specification
(`e384705f05041b3490a8b4bb6919688b275215557a6bacf1e5b9edc180efce4f` and
`86a5be4cf3bd8580a180809aa8d281beb7f6dbaa30462d25d91fb02704fa2c79`). The copy
was removed from the repository and the link text replaced by a plain
reference. Release preparation commit `c4389a8` restored the original supporting copy
at `docs/comparable-checkers-spec.md`. The canonical amendment text still
reflects the earlier removal. The three hashes above cover the canonical
documents only.

## Permanent Lisp Syntax Amendment (2026-12-22)

The [core language amendment](01-greenfield-core-language.md#permanent-lisp-syntax-amendment-2026-12-22)
records the goal of a full-fledged Lisp and makes Lisp-style syntax a
permanent requirement, including for optional type systems. It preserves
every earlier byte and leaves both addenda unchanged. The previous SHA-256
of `01-greenfield-core-language.md` was
`12fa3e7831327db22f919ac4ed0298fbdf1cd69bb9d3e4af8cf8bbbc1260b308`.

## Explicit System F amendments (2026-12-22)

The [reviewed design](../design/system-f.md) adds a third optional
checker to the language specification. Each dated amendment takes
precedence only in its stated scope. The [plan](../../PLAN.md#system-f-milestone)
tracks implementation separately.

| Amendment | Scope | SHA-256 before amendment at `8959638` |
| --- | --- | --- |
| [Core language](01-greenfield-core-language.md#explicit-system-f-amendment-2026-12-22) | Typing, library instantiation, recursion and verdicts | `c645fd89650f7f04b49c0d319cf428eb017371e1c5fa3894fb1a0451f6666584` |
| [Absolute purity](02-type-tags-and-absolute-lambda-purity.md#explicit-system-f-amendment-2026-12-22) | Erasure, sharing and the analysis boundary | `5bbe050ad8ddb223eac1681d738950248e70c2905c47faef4c985fe87be31409` |
| [Canonical naming](03-canonical-public-naming-and-host-isolation.md#explicit-system-f-amendment-2026-12-22) | Lisp forms, binding rules, the launcher and reports | `8a9c9ea1c228bcc810da75b5b4265a119fa3dcb4321c3cb7122431df434da595` |

All three amendments preserve the earlier specification bytes. They
authorize no additional runtime behavior, host operation or release.

## Lisp Data amendments (2026-12-23)

[Phase L1](../../PLAN.md#phase-l1--specify-data-and-binding-rules)
specifies the [data forms and examples](../design/lisp-data.md).
Each amendment preserves every earlier byte and takes precedence only
within its stated scope. Nothing here adds a host operation or grants
release authority.

| Amendment | Scope | SHA-256 before amendment at `5a3feeb` |
| --- | --- | --- |
| [Core language](01-greenfield-core-language.md#lisp-data-amendment-2026-12-23) | Symbol contracts, data, template depth and static checking | `2bec20bafacea3c8c2b0fd13af49be14ced50942f8ed113e5af26a20252b401a` |
| [Absolute purity](02-type-tags-and-absolute-lambda-purity.md#lisp-data-amendment-2026-12-23) | Tag 12, byte names, pure construction, sharing and erasure | `c15a2639a6f78491a28c0824a9c6a32bae47a0b18893386477e850b972da5089` |
| [Canonical naming](03-canonical-public-naming-and-host-isolation.md#lisp-data-amendment-2026-12-23) | Type spelling, public names, scope and source counts | `aaad45dc39a93afb29c0038964d160ffb0bc1d09664151c1d6e762745bd8c172` |

## Hygienic Macros amendments (2026-12-24)

[Phase M1](../../PLAN.md#phase-m1--specify-a-small-macro-language)
specifies [hygienic expression macros](../design/hygienic-macros.md).
The amendments incorporate the linked rules for the new forms only.
All earlier bytes are preserved. This design adds no runtime operation
or release authorization.

| Amendment | Scope | SHA-256 before amendment at `2e96ba4` |
| --- | --- | --- |
| [Core language](01-greenfield-core-language.md#hygienic-macros-amendment-2026-12-24) | Rules, repetition, lexical scope and judgments | `3264351dc799b7b877aa75503f4eb54511a59bb3ea58f48571275d00e7372b98` |
| [Absolute purity](02-type-tags-and-absolute-lambda-purity.md#hygienic-macros-amendment-2026-12-24) | Mechanical expansion, limits, demand and trust | `a472aba3be6c2bd967f369426764ea65cce4fe02ac364bf68cae34bd1d6007b6` |
| [Canonical naming](03-canonical-public-naming-and-host-isolation.md#hygienic-macros-amendment-2026-12-24) | Source forms, visibility, diagnostics and the shell | `43a2c503bbf3c036495c4bf29c0fc97b4adc0410b9e43923914545883834104f` |

## Modules and Libraries amendments (2026-12-24)

[Phase P1](../../PLAN.md#phase-p1--specify-how-a-program-gets-its-sources)
specifies [closed programs](../design/modules.md). These amendments
supersede the earlier single-file limits only for explicit programs.
They preserve all earlier bytes and authorize no runtime primitive.

| Amendment | Scope | SHA-256 before amendment at `a86fdd7` |
| --- | --- | --- |
| [Core language](01-greenfield-core-language.md#modules-and-libraries-amendment-2026-12-24) | Bindings, demand and checking | `57483f18b343e5fe92d09dd2a488e4e6d602882a2a36abc423e1569154e4b618` |
| [Absolute purity](02-type-tags-and-absolute-lambda-purity.md#modules-and-libraries-amendment-2026-12-24) | Source authority and isolation | `bdf1f98e3b306b1e6be0719111913d76522f77f9d7b70c4467e2142674c1eb5b` |
| [Canonical naming](03-canonical-public-naming-and-host-isolation.md#modules-and-libraries-amendment-2026-12-24) | Names, commands and publication | `74988683f946a87a829c761878e75c1fbf82a17e725c596d7d7f1feec925af95` |

## System F Omega amendments (2026-12-25)

[Phase O1](../../PLAN.md#phase-o1--specify-system-f-omega) defines
[System Fω](../design/system-f-omega.md), a fourth optional checker.
These additions extend the grammar and the explicit typing rules for
constructor arguments. Each amendment preserves the earlier text in full.
[Phase O5](../../PLAN.md#phase-o5--enable-the-public-syntax-and-fourth-checker-together)
enables the syntax and checker on the milestone branch. The release,
object-language runtime and host capabilities remain unchanged.

| Amendment | Scope | SHA-256 before amendment at `1302ec2` |
| --- | --- | --- |
| [Core language](01-greenfield-core-language.md#system-f-omega-amendment-2026-12-25) | Kinds, application, equality and contracts | `0ed02d2e65f80318c97f863d157918c3c17984d1c87585e58256ef927ac808b9` |
| [Absolute purity](02-type-tags-and-absolute-lambda-purity.md#system-f-omega-amendment-2026-12-25) | Erasure and the analysis boundary | `542f0a5c24edbe68cc6479fdcea3d638a2e623a078ae5554ea9114fdc7c0b76b` |
| [Canonical naming](03-canonical-public-naming-and-host-isolation.md#system-f-omega-amendment-2026-12-25) | Type grammar, checker selection and reporting | `5dcd81a1549116eccffac748410d4267b3f795b0d3215ff864efa03faec6dafc` |

## Occurrence typing amendments (2026-12-27)

These amendments authorize the [design](../design/occurrence-typing.md)
for an optional fifth checker on `milestone-occurrence-typing`.
The [comparison](../design/occurrence-examples.md) records the four
released checkers' results alongside the fifth checker's measured
judgments. The amendments preserve every preceding byte and add no
source syntax or runtime behavior.

| Amendment | Scope | SHA-256 before amendment at `3a92792` |
| --- | --- | --- |
| [Core language](01-greenfield-core-language.md#occurrence-typing-amendment-2026-12-27) | Guarded contracts, two possible inputs and direct calls | `1c305280fe330b103792cddfee45cfc47c5aa09ce2ea827428cbe6b5dc3e28bc` |
| [Absolute purity](02-type-tags-and-absolute-lambda-purity.md#occurrence-typing-amendment-2026-12-27) | Evidence, erasure and the static analysis boundary | `9f2df29576c321fb7a509511eda984d3f7aa4ce4b5b9dea5c74ed4eb3e5b3f53` |
| [Canonical naming](03-canonical-public-naming-and-host-isolation.md#occurrence-typing-amendment-2026-12-27) | Checker selection and reporting | `e26fa613cc2de04cd410e901b0c664300fb62026444b91171b14cecb3202fae7` |
