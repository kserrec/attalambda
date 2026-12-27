# Acceptance evidence

This is the compact evidence map for the implemented language. The three
[language specifications](specifications/README.md) define the contract; tests
and structural checkers show how the repository enforces it. The
[plan index](../PLAN.md#historical-plans) links to completed phases. Binary
release facts are in the
[standalone-distribution ledger](design/standalone-distribution.md).

## Occurrence typing candidate

The [fifth checker](API.md#occurrence-typing) is available from source
on `milestone-occurrence-typing`. The [measured comparisons](static-checking-corpus.md#occurrence-typing-from-source)
give the five verdicts, coverage counts and reasons for changes.
The [source review](../PLAN.md#phase-ot8--review-the-guarantees-and-prepare-the-candidate)
compared the checker's predictions with execution. The [Linux candidate](../PLAN.md#phase-ot9--verify-a-clean-candidate)
matched the source launcher on 4,262 commands before and after relocation.
The public [0.12.0 download](releases/0.12.0.md) has four checkers.

| Question | Evidence |
| --- | --- |
| Does each proof refer to the right binding, branch and application? | [Tracking](../tests/static-occurrence-test.rkt), [Lists](../tests/static-occurrence-list-test.rkt), [Results](../tests/static-occurrence-result-test.rkt) and [report validation](../tests/static-occurrence-report-test.rkt) |
| Do the arms establish two inputs before callers are checked? | [Definition constraints](../tests/static-occurrence-inputs-test.rkt) and [direct calls](../tests/static-occurrence-calls-test.rkt) |
| Do the predicted shapes agree with execution? | [Enumerated examples, sharing and effects](../tests/static-occurrence-runtime-test.rkt) |
| Can a check execute the program or report success after failed delivery? | [Isolated effects](../tests/static-effects-test.rkt), [CLI tests](../tests/static-cli-test.rkt) and [interruptions](../tests/static-cli-effects-test.rkt) |

## Offline comparisons

The [learning tool](design/learning-tools.md) is available in this checkout.
[Tests](../tests/learn-test.rkt) compare all five verdicts and local judgments with the
individual checking commands. They check distinct binding identities,
repeated macro substitutions and identical erasures after changing a type
argument. Inspection of a program containing output, input and an infinite
loop completes without demanding it. A saved snapshot survives a file edit.

## Practical Lisp programs

The [five modules](design/practical-lisp.md#five-modules) in 0.12.0
exercise the public language.

| Behavior | Executable evidence |
| --- | --- |
| Shape errors before free names, binding and input recovery | [Terms](../tests/lambda-terms-test.rkt), [lines](../tests/lambda-line-test.rkt) and [utility streams](../tests/lambda-check-test.rkt) |
| Definition and call environments, shared arguments, unused loops and deliberate mistakes | [Interpreter](../tests/lambda-interpreter-test.rkt) and [evaluation](../tests/lambda-evaluation-test.rkt) |
| Direct code, erasure, quoted data and four checker reports | [Typing tests](../tests/lambda-typing-test.rkt) and [comparison](design/practical-lisp.md#checking-the-interpreter) |
| Recreate both programs from the offline lesson and try them at the prompt | [Guide extraction](../tests/lambda-guide-test.rkt), [shell](../tests/program-shell-test.rkt) and [Linux installation test](../tooling/test-linux-distribution.sh) |

[I7](../PLAN.md#phase-i7--review-and-teach-both-programs) covers the
source exercises. [I8](../PLAN.md#phase-i8--verify-a-clean-candidate)
verified the Linux archive from `22c4572`. The [reviewed build](../PLAN.md#verification-of-the-reviewed-practical-lisp-programs)
from `ff07240` reproduced the lesson from the guide alone and matched
all 3,197 I8 commands before and after relocation.

<a id="system-fω-on-the-development-branch"></a>

## System Fω on main

The [four-checker comparison](../README.md#keep-the-same-container)
uses the source launcher on `main`. The
[published 0.11.0 command](#published-0110--explicit-system-f)
has three checkers.

| Behavior | Executable evidence |
| --- | --- |
| Constructor kinds, capture-free substitution, αβη equality and agreement with System F on shared types | [Type operations](../tests/system-f-omega-test.rkt) |
| Scope, erasure, shadowing, quoted syntax and expansion origins | [Source](../tests/system-f-omega-source-test.rkt) and [macros](../tests/system-f-omega-macro-test.rkt) |
| Conflicts, missing annotations, data restrictions after specialization and coverage | [Terms](../tests/system-f-omega-core-test.rkt) and [library calls](../tests/system-f-omega-library-test.rkt) |
| One constructor shared across files, bad callbacks, incorrect kinds and shell loads | [Program reports](../tests/program-check-test.rkt) and [shell](../tests/program-shell-test.rkt) |
| Public commands, report bytes, status codes and execution after erasure | [Fresh installation](../tests/runner-test.rkt) and [measured files](static-checking-corpus.md) |

The [Linux installation test](../tooling/test-linux-distribution.sh)
uses the [guide](../distribution/GETTING_STARTED.md.in) as input.
[Candidate verification](../PLAN.md#phase-o7--verify-the-system-f-omega-candidate)
covers running the compiled executable at both installation paths.

## Modules and libraries

[Modules and libraries](design/modules.md) are on `main`.
[Graph tests](../tests/program-test.rkt) cover source identity, snapshots,
exports, cycles and errors before demand. [Runtime tests](../tests/program-runtime-test.rkt)
compare shared and independent reads and verify that unused definitions
remain lazy. [Checker tests](../tests/program-check-test.rkt) distinguish
shared from separate type constraints under all four systems, in both
import orders. [Shell tests](../tests/program-shell-test.rkt) exercise
private helpers, retained bindings, independent clients and failed loads.
The [terminal tests](../tests/interactive_pty.py) interrupt a load before
publication. The [fresh install](../tests/runner-test.rkt) exercises
the public launcher. The [Linux consumer](../tooling/test-linux-distribution.sh)
uses the actual guide examples before and after relocation. See
the [module review](../PLAN.md#review-of-modules-and-libraries) for build evidence.

## Hygienic macros

The [macro rules](design/hygienic-macros.md) apply on `main`.
The [file tests](../tests/macro-program-test.rkt) compare handwritten
and generated programs, including term and type capture and the exact
order of reads. The [checking tests](../tests/macro-check-test.rkt)
cover copied and discarded arguments, skipped branches, erasure and
nested diagnostics. The [metadata tests](../tests/macro-data-test.rkt)
reject incomplete records, stale locations, substituted rules and
traces from other programs at the same locations. They also reject
changes to term or type bindings in the typed tree and changes to
surviving term bindings after erasure.

The [purity tests](../tests/purity-test.rkt) expand representative public
definitions without running them. They apply the production term checker
to quotation, splicing, wide Lists, macro-generated binders and repetitions,
and erased type syntax. They also check that renaming the privileged
`host` binding cannot hide it in those terms. The
[template tests](../tests/templates-test.rkt) check order, scope,
skipped output and Error frames across the
[joins in a long List](../ARCHITECTURE.md#quotation-on-the-lisp-data-branch).

[Session tests](../tests/interactive-macros-test.rkt) cover definition-site
bindings, redefinition, failed entries, file reloads, diagnostics and reset.
[Cancellation tests](../tests/interactive-lifetime-test.rkt) interrupt an
entry before it publishes its definitions. The [terminal tests](../tests/interactive_pty.py)
exercise Tab completion for typed and loaded definitions. The
[Linux installation tests](../tooling/test-linux-distribution.sh) read
the macro examples directly from the [guide](../distribution/GETTING_STARTED.md.in)
and check failure locations, type capture and all three expansion limits.

## Lisp data candidate

The [data rules](design/lisp-data.md) apply on `main`.
The Linux archive includes them starting with 0.12.0.

| Behavior | Executable evidence |
| --- | --- |
| Tag 12, shared name bytes, comparison, display and Error propagation | [Pure operations](../tests/symbols-test.rkt) and [public language](../tests/symbol-language-test.rkt) |
| Quotation, lexical shadowing and inert type forms | [Quotation](../tests/quotation-test.rkt) |
| Template depth, splices, dependencies, lazy input and checker counts | [Templates](../tests/templates-test.rkt) |
| Mixed and flat walkers from the guide, hand-built trees and inert effects | [Public examples](../tests/lisp-data-test.rkt) |
| Both installation paths, including invalid source and the shell | [Linux consumer](../tooling/test-linux-distribution.sh) |

Keep these cases for the macro and module milestones. Compare the same
source before adding expansion or imports, then repeat under shadowing
and across the new boundaries.

## Published 0.11.0 — explicit System F

The [comparison](releases/0.11.0.md) passes a polymorphic function to
`use-both`. The public Linux executable printed `1` and reported a full
pass under System F. Both inference systems reported a conflict after
erasure. All 11 [example pairs](design/system-f.md) agreed on execution
before and after erasure. The five existing files kept all 15 default,
Hindley–Milner and simple reports from 0.10.0.

| Behavior | Executable evidence |
| --- | --- |
| Renaming a bound type variable preserves the type. Substitution avoids capturing free variables. | [Type operations](../tests/system-f-types-test.rkt) |
| A function can accept and return a polymorphic argument. A type argument can itself contain a universal type. | [Core rules](../tests/system-f-core-test.rkt) |
| Library calls and the two uses of the parameter in `use-both` are checked at their chosen types. | [Library checks](../tests/system-f-library-test.rkt) |
| The System F report counts 19 expressions. The inference systems count 16 after erasure. | [Source and coverage](../tests/system-f-source-test.rkt) |
| The installed command checks the source without performing effects. Running it separately ignores the annotations. | [Fresh installation](../tests/runner-test.rkt) and [Linux distribution](../tooling/test-linux-distribution.sh) |

## Published 0.10.0 — List elimination and selectable static checking

The [publication record](../HANDOFF.md) identifies `a370b48` as the build
commit and records 106 test files, 27,097 reported Racket tests, 49 Python
terminal methods, the 40-module purity check and the repository boundary
check. The [release notes](releases/0.10.0.md) cover compatibility.

| Behavior | Executable evidence |
| --- | --- |
| `list-case` evaluates only the selected branch and passes head and tail to a curried callback. | [List tests](../tests/lists-test.rkt) cover partial application, laziness and Errors. [Language tests](../tests/language-test.rkt) exercise the public name and callback Error frames. |
| Both systems infer `List(Rat) -> Rat` for a sum using `list-case`. Empty-list Errors keep the equivalent `head` and `tail` implementation partial. | [List inference](../tests/static-lists-test.rkt) and [system comparisons](../tests/static-simple-system-test.rkt) check both outcomes. [Catalog tests](../tests/static-contracts-test.rkt) compare public exports against the [130 audited contracts](static-checking-contracts.md). |
| Plain `--check` agrees with `--check=hm`. Under `simple`, later uses can constrain earlier definitions. Unknown system names exit 64. | [Launcher tests](../tests/static-cli-test.rkt) check report bytes, line numbers, signatures and statuses. [Callable tests](../tests/static-incomplete-callables-test.rkt) retain input conflicts when an argument is unproved. |
| File runs ignore adjacent bytecode, reject reader extensions and report source positions and interruptions. | [Runner tests](../tests/runner-test.rkt) check diagnostics, exit status and absence of unintended effects. |
| File replacement is atomic and TCP listeners enable address reuse. | [File tests](../tests/file-host-test.rkt) cover failed renames, permissions and symbolic links. [TCP tests](../tests/tcp-host-test.rkt) rebind a closed loopback port. |

## Published 0.9.0 — optional static checking

The clean merged build revision is `0960a79ae797007da850a6d6f1c449482d333614`.
Versioned local verification passes 104 Racket files / 26982 reported tests,
49 Python terminal methods, 40-module purity and the complete source boundary
inventory in 29m42s. All 226 executable, packaging and workflow input hashes
match the tested snapshot. The same counts and gates pass in both
[PR CI](https://github.com/kserrec/attalambda/actions/runs/35311618086) and
[merged-head CI](https://github.com/kserrec/attalambda/actions/runs/35312808000),
with all ten jobs successful in each. Native transfer artifacts are removed.

The exact 19,873,515-byte Linux archive has SHA-256
`1dc9493bf041463fa9ec7226af2fbe5f078a43e4d707f4f4e2d502f4dccf8186`.
Its isolated no-Racket consumer passes static checking and all prior
runtime/input/guide/relocation checks, including 25 terminal methods in 64.910s
and 59.393s at the two paths. Fresh unauthenticated public downloads return
HTTP 200 and match both uploaded hashes. The actual downloaded archive passes
the same complete consumer, with terminal groups in 48.968s and 48.750s.
Build/consumer containers and consumer transfers are removed; original archives
and evidence remain. [Release notes](releases/0.9.0.md) record exact identities.

The independent review below remains the scoped correctness/security evidence;
no formal soundness proof is claimed. PR #8 is merged, and 0.9.0 was published
at `2026-09-18T06:25:52Z`. Seven earlier releases, fourteen assets and seven
annotated tags are preserved. The final publication record changes documents
only and does not alter the tagged artifact.

## Independent review of optional static checking (pre-release)

The [focused independent review](static-checking-independent-review.md) corrected
four defects in the original candidate below. A fresh cold review found no
additional proved defect. The updated source passes all 104 Racket test files /
26981 reported tests, 49 Python terminal methods, 40-module purity and the complete
source boundary inventory. All 225 executable/packaging inputs match the tested
snapshot. The unchanged five-example corpus retains identical reports.

Regressions retain independent partial-callable input constraints without proving
unknown results, ordinary explicit application/literal syntax, all six actual
TCP success shapes, and correct user-versus-internal syntax-fault classification.
The new standalone consumer passes the corrected conflict/partial/syntax cases
at both installation paths. The clean tested/build source is
`7d577444bca5b8c101125d7cbf10e638a6e26cd0`. Its 19,873,969-byte archive has SHA-256
`a39febf5db4c7e6b2871252e52d863d903c04d3e62ad01377252e9a7690b0828`.
The transferred no-Racket consumer also passes all 25 terminal methods at each
path, failed/interrupted report delivery, existing API, guide, input, file/network
and relocation checks. Original/transferred/final digests match. The cold review
has no open finding; no fix is deferred. Owned temporary containers/transfer
state are removed. [HANDOFF.md](../HANDOFF.md) records exact paths and identities.
This later documentation record is not the archive's source. Remote CI and
native macOS/Windows runs remain outside this local-only verification.

## Original unreleased optional static-checking candidate (historical)

The local feature branch implements the [revision-3 checking contract](optional-static-checking-spec.md).
This is separate from published 0.8.0 evidence below; that public binary has no
`--check` command. The final tested/build source at
`576d8837797f254fb068d19fd839ea1174e28151` passes 102 Racket test files / 26973
reported tests, 49 Python terminal methods, purity over 40 production modules,
and the complete boundary inventory. Its 223 recorded executable/packaging inputs match
the tested snapshot. Reviews were self-reviews, with no open finding; no
independent review or formal soundness theorem is claimed.

| Requirement group | Observable evidence |
| --- | --- |
| Existing execution, grammar and authority (A01–A04, A19) | Full legacy suites, actual-expansion equivalence, binding/shadowing/hygiene tests, exact inventory and negative boundary mutations. |
| Finite inference and recursion (A05–A09, A23) | Kernel equations, occurs/data checks, substitution composition, source let versus lambda, captured variables, forward definitions, ordinary and divergent `rec` checked without execution. |
| Audited library and partial boundaries (A10–A15, A24) | [129 contracts](static-checking-contracts.md): 106 complete, 23 explicit partial, zero pending; export drift and source locators; real wrapper/host/codec tests; Error/alias/callback/partial-application counterexamples. |
| Coverage and diagnostics (A16–A17, A25) | Exact original-source counts, empty and rounded-percentage cases, rejected missing/pending states, deterministic dependency paths, golden reports, original CRLF/Unicode/tab positions, escaped names and lambda spans. |
| Real command and non-execution (A03, A18, A26) | Subprocess status matrix 0/1/2/64/65/66/70, actual input/file/network/history observations and positive controls, private faults, failed write/flush, real analysis interrupt and owned-resource cleanup, final-flush cancellation with status 130, repeated-process equality. |
| Usefulness (A20) | Fixed seed/combined semantic fixtures and [all five unchanged examples](static-checking-corpus.md), with every gap reason and no imposed percentage target. |
| Standalone delivery and handoff (A21–A22) | Early embedded frontend probe passed with source/package paths hidden. Final clean-source archive passes the transferred no-Racket consumer, including the checker and all 25 terminal methods before/after relocation. The durable handoff records exact identities, cleanup and the completed local-only endpoint. |

The 19,870,393-byte Linux candidate's SHA-256 is
`80c08ff21090d3b725a5c6df50b56783c5f434b5129dd60fc423c2abe35a3816`.
It was built from the clean source above with corrected Racket CS 9.3, without
`--allow-dirty`. Original/transferred/final digests match. The actual Ubuntu
24.04 consumer had no Racket/raco or checkout, test-only Python 3.12.3, no
external network, a read-only root and non-root user. It reports
`static_checking_acceptance=passed-at-both-paths` and `consumer_acceptance=passed`;
the two 25-method terminal groups passed in 64.927s and 67.255s. Real failed
output and interrupted delivery passed in the packaged command. Native
macOS/Windows checks were not run. [HANDOFF.md](../HANDOFF.md) retains the exact
archive path, image identities and logs. This later record is not the archive's
source; retained 0.8.0 metadata does not make the candidate a published release.

The active [plan](../PLAN.md) and [handoff](../HANDOFF.md) retain phase logs,
input hashes, review scope and local-only authority. Version metadata,
dependencies, runtime implementations and existing releases are preserved.

## Published 0.8.0 — Interactive AttaLambda

The clean merged build revision is `f309199baa170ba5b12ff6b18b60dc49c114a8a1`. The
complete corrected Racket CS 9.3 source suite passes 69 test files / 26,845
assertions, 43 shared Python terminal methods, 6 source-only visual methods,
40 production purity modules and the complete source boundary inventory.
The merged-source CI terminal groups took 48.887s and 3.627s; all ten
[CI jobs](https://github.com/kserrec/attalambda/actions/runs/35017215218) pass.
[HANDOFF.md](../HANDOFF.md) records the current-head CI and final delivery state.

The checks cover lazy binding snapshots, generated-module purity, input sharing,
cancellation, failure publication, resource lifetime, standalone loads, transcript
status, inert bounded history, completion and terminal restoration. The 18-row
contract map is in [PLAN.md](../PLAN.md). Independent current-source, completion,
visual-editor and dependency-preparation reviews closed their confirmed findings.

The exact 19,602,535-byte Linux archive passes the isolated consumer: all 25
CLI/transcript methods at both paths in 99.417s and 57.933s, runtime input and
snapshot transcripts, guide examples, provenance, dependencies and relocation.
There is no external Racket or source checkout in the consumer and no Python in
the archive. The native terminal test locale is C.UTF-8; surrounding archive byte
checks retain C. Builder/consumer containers and transfer directories were removed.
Fresh unauthenticated public downloads return HTTP 200 and match both uploaded
hashes. The actual downloaded archive passes the same complete consumer, with
25 methods in 52.529s and 59.059s before/after relocation. Its container and
transfer directory were also removed. [Release notes](releases/0.8.0.md) record
all three exact artifact hashes and the published release identity.

Three Phase 9 local 200-entry sessions kept 7 descriptors. Their retained heaps were
125,518,000, 125,715,392 and 125,670,160 bytes; reset heaps were 115,860,096,
115,845,952 and 115,864,736 bytes versus 116,036,976 initially. These are
observations, not universal memory or performance guarantees. Earlier baseline
and development-artifact evidence stays historical in PLAN.md. PR #7 is merged;
0.8.0 was published on 2026-09-15. Older releases and their assets are preserved.

## Earlier published baselines

The published 0.7.0 source passes 46 suites with 17,290 assertions,
39-module expanded purity, and the full boundary scan. The 157 sugar
assertions include actual frontend-expanded terms judged by the existing
purity expression checker, syntax rejection, scoping/recursion, laziness,
partial application, and equivalence to existing forms. The Racket CS 9.3
Linux release archive and fresh public download each pass the isolated
no-Racket consumer, including packaged sugar and existing API/printing,
file/network, exit, and relocation checks. This is
published-release evidence: PR #6 merged as `ab8c9b28bf544fe368695b40a33b1a254d1cf8dc` and
[0.7.0](https://github.com/kserrec/attalambda/releases/tag/v0.7.0) is published and verified. All ten jobs passed in
[PR CI](https://github.com/kserrec/attalambda/actions/runs/34340037249); the merged
tree equals the reviewed and tested PR tree.
PLAN.md and the release ledger record exact provenance and logs.

Run [`run-all-tests.sh`](../run-all-tests.sh) for the source acceptance gate.
It runs every test suite, the expanded purity proof, and the repository-wide
boundary inventory. Release 0.6.0 passed 45 suites with 17,065 assertions,
39 pure production modules, and the complete boundary scan. The earlier 0.5.0
release passed 41 suites with 14,210 assertions and 32 pure modules;
0.4.0 passed 41 suites with 14,100 assertions;
0.3.0 source passed 38 suites with 12,298 assertions. The
completed non-core refactor at `f772e8d` passed 38 suites with
12,301 assertions, all 29 pure production modules, and the complete boundary
scan.

Release 0.6.0 adds pure value rendering and `print`, retaining the 0.5.0
`rec` rules and safe recursion-specific diagnostics. It also retains
0.4.0's incremental HTTP request reading, a 21-case canonical-empty codec
matrix, explicit program exit, lowercase callable
exports and diagnostic names, ASCII Char literals, and the complete
25-function List API. Source and release verification are recorded in
[`PLAN.md`](../PLAN.md) and below; earlier unpublished build evidence remains
explicitly historical.

## Language criteria

Milestone 6, published as 0.6.0, adds the thirteen printing
callables documented in [the API](API.md#value-rendering-and-printing).
Its Phase 6 complete gate passed all 45 files, 17,064 assertions, 39 pure
production modules, and the full boundary inventory. Interrupted runs resumed
at the interrupted test without changing source or weakening deadlines;
[PLAN.md](../PLAN.md) records the complete evidence. The separate 0.6.0
release verification and publication are recorded below; the 0.5.0 assets
remain preserved.

Phase 7's final local run passed the same 45 files and 17,064 assertions in
one uninterrupted run. [PR #4](https://github.com/kserrec/attalambda/pull/4)
records the complete scope. All ten jobs in
[CI run 34181311603](https://github.com/kserrec/attalambda/actions/runs/34181311603)
passed at `a9ae2f6`, including the Racket CS 9.3 source suite with identical
counts, Linux distribution, macOS and Windows build/consumer jobs, and cleanup.
The complete API example also passed six isolated-install checks with exact
output; all 185 local documentation links and five specification hashes passed.
The subsequent closure record changes documentation only.

Kyle approved merging PR #4 on 2026-09-07. The merge completed at
`2026-09-08T03:33:50Z` as `e088e1fc22463c1118127badcdc066c4f8b6cef6`, with
exactly the same tree as final PR head `c3d61fd`. All ten jobs in
[the final PR CI run](https://github.com/kserrec/attalambda/actions/runs/34182567747)
passed at that head with the same source counts and purity/boundary results.
The follow-up merge record changed documentation only. That source merge
published no binary, version, or tag; the separately authorized 0.6.0 release
is recorded below.

| Printing contract | Executable evidence |
| --- | --- |
| All eleven tagged types render to canonical language Strings. | [`to-string-test.rkt`](../tests/to-string-test.rkt) checks every Byte/Char and String byte, exact large Rats, UTF-8 escapes, heterogeneous containers, 72 alternating container levels, stored Map order, unused-payload laziness, wrong types, and Error propagation. Independent codec validation checks each rendered representation. |
| Error formatting is pure and preserves previous diagnostics. | [`render-error-test.rkt`](../tests/render-error-test.rkt) covers every current kind, numeric fallbacks, frame order and result frames, wrong arguments, deliberate Error consumption, and canonical String results. Existing Error-reader and runner tests retain their original expected messages. |
| Public rendering is pure; print uses only existing stdout. | [`printing-language-test.rkt`](../tests/printing-language-test.rkt) runs public-only programs for every renderer and real output. [`print-test.rkt`](../tests/print-test.rkt) proves one String-only delegation, identical return values, no newline, laziness, and no repeated effect. |
| No new host or recursion authority enters printing. | The unchanged expanded purity checker passes all 39 modules. [`boundary-check-test.rkt`](../tests/boundary-check-test.rkt) rejects native printing, host injection into print, and an independent Error-reader formatting policy; exact inventories and facade wiring are pinned. |

The purity and contract review compared all new paths with the supplied
contracts and identified no production defect. Tags, value representations,
numeric algorithms, generalized
typing, macro primitives, stdout, the host protocol, and runtime codec remain
unchanged. Raw functions are deliberately untested as supported printable
values: their behavior is unspecified, directly or recursively, and no Error
is guaranteed. Unknown-tag tests use well-formed tagged objects only. Map
display is stored-order inspection, not canonical serialization.

Milestone 5's final 0.5.0 preparation passed all 41 source suites with 14,210
assertions, 32 pure production modules, and the complete boundary inventory.
The source now rejects recursive module bindings, provides pure `rec` syntax,
and reports safe recursion-specific launcher diagnostics. The Linux consumer
fixture's 31 public-API assertions and the complete migration example also
passed exact source-launcher probes. Evidence is recorded in
[`PLAN.md`](../PLAN.md); the published archive evidence appears below.

| Criterion | Executable evidence |
| --- | --- |
| Production computation expands to variables, unary lambdas, and unary application. | [`check-purity.rkt`](../tooling/check-purity.rkt) expands and inspects every `core/` and `effects/` module; [`purity-test.rkt`](../tests/purity-test.rkt) proves forbidden host forms and non-unary lambdas are rejected. |
| Public syntax is `lambda`, `def`, `rec`, `let`, `if`, and the specified `cons`; literals expand mechanically. | [`macros-test.rkt`](../tests/macros-test.rkt) covers hygiene and generated terms; [`language-test.rkt`](../tests/language-test.rkt) covers the installed `#lang attalambda` surface, shadowing, and rejected names/literals. |
| Module dependencies are acyclic; `rec` derives self recursion from the private pure fixed-point term. | [`language-test.rkt`](../tests/language-test.rkt) covers execution, currying, partial application, laziness, lexical shadowing, and rejected direct/indirect cycles. [`purity-test.rkt`](../tests/purity-test.rkt) independently checks expanded binding cycles; [`runner-test.rkt`](../tests/runner-test.rkt) pins safe diagnostics and status 65. |
| All 63 renamed callables use lowercase exports and diagnostic names; retired uppercase callable names are unbound. | [`language-test.rkt`](../tests/language-test.rkt) exercises every renamed operation, expands a public module rejecting each old name, and observes public Error frames. Existing diagnostic suites pin encoded names, roots, and propagation details. |
| ASCII Char literals agree with `make-char` and UTF-8 String bytes; named Char exports are removed. | [`language-test.rkt`](../tests/language-test.rkt) checks all 128 ASCII values through public operations and canonical codec conversion, rejects non-ASCII literals and all retired names, and proves ordinary user definitions. |
| Values carry closed Church type tags, and one arbitrary-arity checker owns strict runtime typing. | [`tags-test.rkt`](../tests/tags-test.rkt), [`objects-test.rkt`](../tests/objects-test.rkt), [`typecheck-test.rkt`](../tests/typecheck-test.rkt), and [`errors-test.rkt`](../tests/errors-test.rkt) cover tags, positions, partial application, laziness, and early Error absorption. |
| Bool and strict `if` preserve typed, lazy branch choice. | [`logic-test.rkt`](../tests/logic-test.rkt) and [`typed-logic-test.rkt`](../tests/typed-logic-test.rkt) prove canonical values, wrong-type Errors, chosen-branch forcing, and unchosen-branch laziness. |
| List uses the Michaelson representation; `NIL` is distinct from false and zero, and every tail is a List. | [`lists-test.rkt`](../tests/lists-test.rkt) and [`errors-test.rkt`](../tests/errors-test.rkt) cover proper construction, operations, contracts, and malformed tails. |
| List append/reverse preserve order and representation; map/filter enforce callback contracts. | [`list-transform-test.rkt`](../tests/list-transform-test.rkt) checks ordering, heterogeneous values, canonical NIL, partial application, wrong types, first/later callback failures, Bool validation, and stopping after Error; public programs exercise all four names. |
| Left reduction preserves argument/accumulation order; searches short-circuit and return Bool or Option as specified. | [`list-transform-test.rkt`](../tests/list-transform-test.rkt) proves left subtraction, NIL identity, Error absorption and stopping; [`list-search-test.rkt`](../tests/list-search-test.rkt) covers all five searches, asymmetric equality, canonical Rat indices, first/later stopping, Bool validation, and preserved diagnostic frames. |
| nth returns Option and validates whole nonnegative indices; predicate prefixes stop at the first false answer. | [`list-nat-test.rkt`](../tests/list-nat-test.rkt) covers valid, boundary, past-end, invalid, and Error indices; [`list-search-test.rkt`](../tests/list-search-test.rkt) proves prefix order, canonical NIL, suffix retention, callback stopping, and Error propagation. |
| Zip constructs two-element Lists, concat removes one level, and flatten recursively preserves leaf order. | [`list-transform-test.rkt`](../tests/list-transform-test.rkt) covers unequal lengths, canonical NIL, preserved concat nesting, nested empty Lists, heterogeneous leaves, invalid inner Lists, and nested Error propagation without evaluating later leaves. |
| Range uses signed whole bounds with an exclusive end; repeat validates counts and skips its value at zero. | [`list-nat-test.rkt`](../tests/list-nat-test.rkt) checks signed/cross-zero/equal/reversed ranges, fractional rejection, canonical Rat/List output, repetition counts and mixed values, lazy zero, and Errors/partial application. |
| Supported empty-producing List/String operations remain codec-compatible without weakening canonicality. | The 21 labeled cases in [`codec-test.rkt`](../tests/codec-test.rkt) assert both empty host conversion and canonical NIL identity across generic Lists, List Byte, Strings, and composition. Forged-terminator rejection remains; no producer or codec repair was needed. |
| Rat is the only public number; private Nat/Int representations remain canonical. | [`binary-nat-test.rkt`](../tests/binary-nat-test.rkt), [`int-test.rkt`](../tests/int-test.rkt), [`rat-test.rkt`](../tests/rat-test.rkt), and [`typed-rat-test.rkt`](../tests/typed-rat-test.rkt) cover normalized binary magnitude, one signed zero, reduced fractions, exact arithmetic, comparison, division, powers, and strict wrappers. [`language-test.rkt`](../tests/language-test.rkt) proves retired public Nat/Int names do not resolve. |
| Exact integer and fraction literals become canonical Rats; inexact and complex numbers are rejected. | [`language-test.rkt`](../tests/language-test.rkt) round-trips representative positive, negative, fractional, zero, and large literals through the codec and rejects floating-point, infinity, NaN, and complex forms. |
| Error represents contract/invariant failure; Result Err represents expected computational failure. | [`errors-test.rkt`](../tests/errors-test.rkt) pins distinct kinds and argument positions; arithmetic, file, TCP, and HTTP suites prove the Error/Result boundary. |
| Char is a byte-valued character, Byte has exactly 256 values, String is `List Char`, and binary payloads are `List Byte`. | [`chars-test.rkt`](../tests/chars-test.rkt), [`byte-test.rkt`](../tests/byte-test.rkt), [`strings-test.rkt`](../tests/strings-test.rkt), [`codec-test.rkt`](../tests/codec-test.rkt), and real file/TCP host tests cover canonical conversion and byte-exact round trips. |
| Unit carries successful no-value results; Option represents expected absence; Map is persistent and pure. | [`unit-test.rkt`](../tests/unit-test.rkt), [`option-test.rkt`](../tests/option-test.rkt), and [`map-test.rkt`](../tests/map-test.rkt) cover tags, operations, contracts, laziness, persistence, and custom equality. |
| Effects construct typed requests and invoke only the injected unary host. | [`stdout-test.rkt`](../tests/stdout-test.rkt), [`files-test.rkt`](../tests/files-test.rkt), [`tcp-test.rkt`](../tests/tcp-test.rkt), and [`exit-test.rkt`](../tests/exit-test.rkt) use fake-host traces to pin request shape, order, validation precedence, and one invocation. |
| The host implements eleven operations covering stdout, line input, whole-file I/O, blocking TCP and explicit exit. | [Host](../tests/host-test.rkt), [input stream](../tests/stdin-stream-test.rkt), [file](../tests/file-host-test.rkt), [TCP](../tests/tcp-host-test.rkt) and [exit](../tests/exit-test.rkt) tests cover the routes, native failures, byte preservation, partial writes, bounds, cleanup and process termination. |
| Only Rat 0/1 can request exit; pure programs decide fatal versus recoverable failure. | [`exit-test.rkt`](../tests/exit-test.rkt) proves pure validation, Error bubbling, invalid-argument non-dispatch, and fake-host laziness. [`runner-test.rkt`](../tests/runner-test.rkt) proves exact silent OS statuses 0/1, unchanged no-exit Error/Err completion at 0, missing-file Err choices, unselected exit, and before/after effect ordering. |
| Pure HTTP values, incremental framing/accumulation, parsing/rendering, routing, and the sequential server stay lambda-built. | [`http-test.rkt`](../tests/http-test.rkt) and [`http-server-test.rkt`](../tests/http-server-test.rkt) cover every nonempty two-chunk split, byte-at-a-time input, delimiter overlaps, exact/over-cap requests, EOF, trailing data, failures, cleanup, re-forcing, and real loopback behavior. Source inspection proves no incomplete-chunk full parse or repeated old-prefix append/recount. |
| A source file runs through the public language without exposing loader machinery. | [`runner-test.rkt`](../tests/runner-test.rkt), [`language-test.rkt`](../tests/language-test.rkt), and [`milestone-two-acceptance-test.rkt`](../tests/milestone-two-acceptance-test.rkt) cover paths, diagnostics, one load, public examples, effects, Error/Err completion, and the foundational values together. |

## One privileged bridge

| Boundary fact | Sole production location | Enforcement |
| --- | --- | --- |
| Definition and producer export of `host` | [`runtime/host.rkt`](../runtime/host.rkt) | The boundary checker requires exactly one definition and sole export, locks its imports and vocabulary, and rejects another producer. |
| Deterministic lambda/host conversion | [`runtime/codec.rkt`](../runtime/codec.rkt), imported in production only by the host | Exact exports and imports are checked; the codec has no effects or registry. Codec tests prove canonical conversion, malformed-value rejection, and cycle handling. |
| Native stdout, line input, filesystem, DNS, TCP, handle registry, failure mapping, and program-requested exit | [`runtime/host.rkt`](../runtime/host.rkt) | Closed imports, host-only primitives, dispatcher vocabulary, and production-wide scans reject the capabilities elsewhere. Real-host suites exercise each route. Runner-native exit has only its separate launcher role. |
| Request construction and all higher computation | [`effects/`](../effects) | The expanded purity scanner permits only pure core/effect dependencies and application of the injected unary host argument. Fake-host tests pin canonical requests. |
| Public binding of that host to the eleven direct wrappers | [`lang/expander.rkt`](../lang/expander.rkt) | Exact imports, exports and injection definitions pin each wrapper to the same host. Generic `print` receives the existing stdout wrapper. Only the public export may use the name `exit`, including in nested syntax data. |
| Process launch and one requested module load | [`runner/attalambda.rkt`](../runner/attalambda.rkt) | The non-exporting runner validates only its requested source, emits fixed diagnostics, imports neither host nor codec, observes no lambda value, and is unreachable from production computation. |
| Observation, tests, and repository checks | [`readers/`](../readers), [`tests/`](../tests), and [`tooling/`](../tooling) | These nonproduction classes are inventoried separately. Reader capability is constrained, unknown source locations fail closed, and production dependencies on support code are rejected. |

[`check-boundaries.rkt`](../tooling/check-boundaries.rkt) owns this complete
inventory. It also pins public exports, allowed dependency directions,
privileged imports, reader limits, runner limits, and the exact source classes.

## Standalone acceptance

The [standalone contract](design/standalone-distribution.md) fixes the command,
source validation, diagnostic statuses/text, version projection, Racket CS 9.3
build, archive layout, legal bytes, and supported platform. The distribution
suite checks all build/consumer scripts and the CI workflow. The Linux consumer
then verifies a real archive in digest-pinned Ubuntu 24.04 without Racket or a
checkout, including checksum, guide commands, relocation, stdout, file/TCP/HTTP
behavior, explicit/default program statuses, and the complete public List API
with Char literals and ordinary identifiers. The
[Linux archive test](../tooling/test-linux-distribution.sh) also compares both
static systems, checks a recursive `list-case` sum and verifies its printed
result before and after relocation. The source runner suite covers the
complete set of launcher failures.

The 0.3.0 publication used release commit `1b51603` and annotated tag
`v0.3.0`. Its sole binary archive is 13,938,743 bytes with SHA-256
`7adc7343720b0a1d6ed86af47059f031f571ab93649a314303c56d6b8a3d7870`.
It passed the independent no-Racket consumer before upload and matched a fresh
public download afterward. Building or testing a future archive grants no
publication authority.

### AttaLambda 0.6.0 publication — 2026-09-08

Release preparation commit `dfa5d52a1c9f4a5841bacbba88e06b8eae90e824` passed all ten
[CI jobs](https://github.com/kserrec/attalambda/actions/runs/34233310627).
Both the local and CI source gates passed 45 files, 17,065 assertions,
39-module expanded purity, and the complete boundary inventory. The new
version state is the only launcher change; the pure printing implementation
was already merged through PR #4. Focused release checks passed 581 assertions,
including the release-note example and exact packaged-consumer program.

The clean commit produced the final Linux archive with full Racket CS 9.3.
The isolated consumer passed the existing 31 public-API checks plus 13 printing
checks for every new callable, nested values, Error text, byte escapes, lazy
output, returned Result, and exact output without an implicit newline. Guide,
file/TCP/HTTP, process-status, and relocation checks also passed.
Annotated tag `v0.6.0` points to that exact build commit. Publication completed
at `2026-09-08T13:59:26Z`: <https://github.com/kserrec/attalambda/releases/tag/v0.6.0>.

GitHub's asset digests, authenticated draft downloads, and fresh unauthenticated
public downloads matched the verified local archive and checksum exactly. The
public copy independently passed the same complete isolated consumer. All four
older releases and their assets were preserved. The
[release ledger](design/standalone-distribution.md#attalambda-060--2026-09-08)
records exact hashes, sizes, tag/asset IDs, and provenance. Linux x86-64 remains
the sole supported binary download; publication records change no build input.

### AttaLambda 0.5.0 publication — 2026-09-07

PR https://github.com/kserrec/attalambda/pull/3 merged as
`d770b8335a06a8ec6e5925030c4a92cde88e85d8`, with the same tree as reviewed
revision `39fa142`. The one automated suggestion was evaluated on both source
Racket 8.10 and packaged Racket CS 9.3: definition bodies use module-wide
bindings, so the proposed source-order syntax scan did not match execution.
No source repair was justified; the thread is resolved and PLAN.md retains
the probe evidence. All ten PR CI jobs and all ten post-merge jobs passed.
The merged source job independently confirmed 41 suites, 14,210 assertions,
32-module purity, and complete structural boundaries.

The exact clean merged commit produced the Racket CS 9.3 Linux archive.
Its isolated consumer passed 31 public-API checks, including recursive
partial application, and the guide, file/TCP/HTTP, exit-status, and relocation
checks. Annotated tag `v0.5.0` points to the build commit. The release was
published at `2026-09-07T20:21:07Z`:
https://github.com/kserrec/attalambda/releases/tag/v0.5.0.
Fresh public downloads matched the verified local archive and checksum
manifest exactly. Exact hashes, sizes, tag/asset IDs, and CI URLs are in the
[release ledger](design/standalone-distribution.md#attalambda-050--2026-09-07).
Linux x86-64 remains the sole supported binary download. Publication-record
documentation is separate from the tagged build inputs.

### AttaLambda 0.4.0 publication — 2026-09-06

PR https://github.com/kserrec/attalambda/pull/2 received a completed automated
review with no actionable findings. The subsequent version-only preparation
passed the local 41-suite, 14,100-assertion gate and both architectural checks;
all ten PR CI jobs passed on `d6f50ee`. The merged commit
`bd1dd56925765f8d8359609a49e333ba570bcfc6` has exactly the same file tree, and
all ten post-merge CI jobs passed before publication.

The clean merged commit produced the final 0.4.0 Linux archive with Racket CS
9.3. That exact archive passed the isolated Ubuntu consumer, including all 30
public-API markers, guide, file/TCP/HTTP, exit-status, and relocation checks.
The annotated tag points to the exact build commit. That release is
https://github.com/kserrec/attalambda/releases/tag/v0.4.0; fresh public
downloads of its archive and checksum manifest matched both verified local
hashes. Exact tag/asset IDs, sizes, SHA-256 values, and CI URLs are in the
[release ledger](design/standalone-distribution.md#attalambda-040--2026-09-06).
Linux x86-64 remains the sole supported binary download. Later documentation
records do not change the tagged build inputs.

### Public API and List library implementation acceptance — 2026-09-06

The final Phase 8 source run passed all 41 suites with 14,099 assertions, expanded
purity for 32 production modules, and the complete boundary/inventory gate.
Exact export comparison against the baseline and normative inventory found
105 callables, 10 constants, and seven syntax/module bindings: exactly 63
lowercase renames, 85 removed named Chars, and 18 new List operations. The API
reference covers that complete surface. Installed-language tests exercise the
renamed/new operations and all 128 ASCII literals, reject retired names, and
prove that ordinary former Char names can be defined.

The complete production diff contains two new pure List modules, extensions
to the existing numeric List module, encoded diagnostic names, explicit facade
imports/exports, the small Char literal expansion case, and the runner's
matching literal diagnostic text. Existing raw List algorithms, generalized
checker, tags, macros, readers, effects, codec, and host modules are unchanged.
No new dependency, representation, runtime wrapper, dispatcher, or host
capability was added. The existing boundary checker changes only its exact
facade tables/vocabulary; the purity checker is unchanged.

The unchanged Linux builder produced an archive from clean implementation
commit `17641cc41f53d00e96308846500f8ed65e633203` with Racket CS 9.3 in cached
image `sha256:f9c540abe281413dc9e25bfbe6e35276f1a5bca1fa40213c40ac7bac6bb69c62`.
The source checkout and existing Git executable were mounted read-only;
external networking was disabled. The manifest records the clean commit.
Archive SHA-256 is
`38329c11591b5d724ced243bc3327576dbe2bc3d06b428ae65fbad6b84af3acf`:
14,016,761 compressed bytes, 59,860,173 unpacked regular-file bytes, 11 files,
including two runtime files. It remains at
`/tmp/attalambda-public-api-final-linux/attalambda-0.3.0-linux-x86_64.tar.gz`
with sibling `SHA256SUMS`. This is unpublished branch evidence; it does not
replace the published 0.3.0 archive.

The existing Linux consumer ran in
`ubuntu:24.04@sha256:561618e2c15bf2397621dd04f96926663a3b5616c189cf7e38db7e82f5c538ea`,
with no Racket, raco, checkout, or external network. One additional ordinary
public-language program exercised all 25 List functions, left reduction,
one-level concat versus recursive flatten, signed range, lazy zero repeat,
predicate stopping, Char literals/whitespace, user-defined a/x/n/m, and Map
alongside List map. It produced exactly 30 success markers. Checksum, guide,
stdout, file/TCP/HTTP, explicit/default exit statuses, and relocation also
passed. The final marker was `consumer_acceptance=passed`; first/relocated
version startup measured 331/311 ms, without a performance guarantee.

The later Phase 8 acceptance commit changes only the consumer program and
documentation. Its production sources and shipped examples are identical to
the recorded build commit. At that completion point, version and legal bytes
were unchanged and no pull request, merge, tag, or publication had occurred.
The separately authorized 0.4.0 publication above followed this verification.

### HTTP/List/exit milestone acceptance — 2026-09-05

The final source run passed all 39 suites with 13,606 assertions, expanded
purity for 30 production modules, and the complete boundary/inventory gate.
Fresh review of all 28 milestone-delta files and their direct interactions
found no confirmed defects or material test gaps; its independent focused run
passed 980 assertions. Isolated mutations proved rejection of native arithmetic
in HTTP framing and native exit in effects, codec, and readers. The copied
sources passed before mutation, were rejected after mutation, and passed again
after restoration with hashes identical to their originals.

The unchanged builder produced the Linux archive from clean implementation
commit `31138222bd5299d6554ad036c4f44e9c74fe0d4c`, as recorded in its manifest.
It used Racket CS 9.3 from cached image
`sha256:f9c540abe281413dc9e25bfbe6e35276f1a5bca1fa40213c40ac7bac6bb69c62`,
with the existing Git executable mounted read-only for provenance checks.
The archive has SHA-256
`cb2eab3a0041b8733467f4839869e9a726b129b362dce9a8e2632218c4c5b981`:
13,948,353 compressed bytes, 59,765,547 unpacked regular-file bytes, 11 files,
including two runtime files. It remains only at
`/tmp/attalambda-http-exit-build-X0sRsh/attalambda-0.3.0-linux-x86_64.tar.gz`;
this is unpublished acceptance evidence, not a replacement for released 0.3.0.

The independent consumer used
`ubuntu:24.04@sha256:561618e2c15bf2397621dd04f96926663a3b5616c189cf7e38db7e82f5c538ea`,
with no Racket, raco, checkout, or external network. Checksum, guide workflow,
stdout, file/TCP/HTTP behavior, and relocation checks all passed. The new
public-only programs also passed these exact checks, each with empty stdout
and stderr:

| Program completion decision | Observed OS status |
| --- | ---: |
| Explicit `(exit 0)` | 0 |
| Explicit `(exit 1)` | 1 |
| No exit, including ordinary Error and Result Err values | 0 |
| Missing-file Err deliberately treated as fatal | 1 |
| Missing-file Err deliberately treated as recoverable | 0 |

First and relocated version startup took 461 ms and 409 ms in this run;
these are observations, not performance guarantees. The final consumer marker
was `consumer_acceptance=passed`. The later acceptance-record commit changes
only this document and `PLAN.md`; it is not the built implementation revision.
Version and legal bytes are unchanged. No pull request, merge, tag, or release
was created for this milestone.

## Limits

The project does not claim sandboxing or per-program permission prompts. A
real-host program inherits the launching process's relevant authority. It has
no program-argument API, general parser, optimizer, compiler, records, JSON,
environment access or process spawning, directory operations,
TLS, UDP, timeouts, asynchronous server, production concurrency, or general
HTTP framework. The HTTP server implements only its documented blocking
HTTP/1.1 subset and serves one connection at a time. Linux x86-64 is the sole
supported public binary; no compatibility floor below the exact Ubuntu 24.04
consumer, signature, installer, or broader support policy is claimed.

AttaLambda is an interpreted lazy-lambda tower. Rat arithmetic reduces through
binary gcd and is orders of magnitude slower than host arithmetic. Map lookup
walks linearly and calls a lambda-encoded equality at each entry.

HTTP request buffering remains capped at 8,192 bytes. Framing now examines
only each new chunk plus at most three preceding characters; accumulation
walks the new chunk, and a private binary running count replaces whole-request
recounts. The server reconstructs and parses once at header completion or EOF.
This removes the documented repeated-prefix/reparse work without redesigning
the semantic parser. The blocking server still has no read deadline.

## Material corrections before 0.3.0

The Milestone 4 branch received an adversarial review before release. All ten
confirmed findings were fixed in commit `3254354` and independently reviewed.
The lasting corrections were:

- new Error kinds moved to 14, 15, and 16 after collision with the existing
  HTTP kind 13, and all kinds are pairwise pinned;
- `MAKE-STRING` and `DROP` restore canonical `NIL` on empty results;
- codec List decoding uses linear Floyd cycle detection and canonical cached
  Byte/Char objects;
- the expanded purity proof includes the entire effects layer;
- TCP tests use a raw peer where crossing a lazy promise between threads would
  violate Racket's re-entrant-promise rule.

The earlier HTTP security pass added the 8,192-byte request cap after proving
that hostile peers could otherwise cause unbounded buffering. These corrections
are part of the current implementation, not open work.
