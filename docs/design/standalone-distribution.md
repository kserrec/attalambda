# Standalone distribution

This document records the current launcher and binary-distribution contract,
then preserves the evidence for the public releases. The language itself
is defined by the [specifications](../specifications/README.md); the
[host-boundary design](host-boundary.md) defines the effects available to a
running program.

The [0.12.0 release](../releases/0.12.0.md) adds Lisp data, macros,
modules and System Fω. The [0.11.0 release](../releases/0.11.0.md) adds explicit System F.
The [0.10.0 release](../releases/0.10.0.md) adds `list-case` and selectable
static checking. It also changes file-run diagnostics, file replacement
and TCP address reuse. The [API reference](../API.md) describes the complete
public surface. The [release ledger](#public-release-ledger) records the
published artifacts.

<a id="macro-candidate-builds"></a>
<a id="module-candidate-builds"></a>

## Local candidate builds

Use a clean checkout of `milestone-occurrence-typing` for the
[fifth checker](../API.md#occurrence-typing). The [Linux consumer](../../tooling/test-linux-distribution.sh)
extracts the sum, ratio and two-input function from the guide. It checks
their original and edited forms under all five systems and runs each
separately. It also checks the default against HM and exercises linked
programs. The [verified candidate](../../PLAN.md#phase-ot9--verify-a-clean-candidate)
from `da19dd0` passed before and after relocation. The comparison tool
stays in the checkout. The public 0.12.0 archive remains separate.
Build using the same isolated
[corrected Racket](../../tooling/patches/README.md) as the suite. Run
these commands at the project root on Linux x86-64 with Docker available.

```sh
candidate=$(mktemp -d)
tooling/build-linux-distribution.sh "$candidate"
(cd "$candidate" && sha256sum -c SHA256SUMS)
tooling/test-linux-distribution.sh "$candidate"
```

Keep this output separate from release downloads. Local builds can
share a version and filename with a public archive. Identify
the local build by the source commit and clean tree in
`BUILD-MANIFEST.txt` and by its own checksum. It is unpublished.
The five example files stay the same. The guide includes a
[walker](lisp-data.md#walking-a-mixed-tree) and a flat alternative.
The isolated consumer runs both at each installation path, alongside
quotation, template, binding, shell and static checking cases.

The [installation tests](../../tooling/test-linux-distribution.sh) also
extract the macro examples from the installed guide. They check a helper
and private temporary, a caller-supplied binder, a skipped branch and
interactive redefinition. Temporary programs exercise type capture,
caller and template diagnostics, failed entries, `:load`, `:reset` and
all three expansion limits. The [verification phase](../../PLAN.md#phase-m6--verify-the-macro-candidate)
records the macro build and relocation results separately.

For [P6](../../PLAN.md#phase-p6--verify-the-module-candidate), the
consumer also extracts the [four program files](modules.md#four-files)
from the guide. It runs the two clients together and independently,
checks the program in every mode, changes a helper to produce a type
conflict, and loads the program at the prompt. Module sources are
temporary fixtures. The archive keeps its original example inventory.

The System Fω candidate keeps those five bundled examples. Its
[guide](../../distribution/GETTING_STARTED.md.in) adds a System F
comparison, a constructor argument and a two-file callback. The consumer
creates these files in a temporary directory. It checks the original and
edited programs, runs them separately and loads the library in the shell.
[O7](../../PLAN.md#phase-o7--verify-the-system-f-omega-candidate)
covers the clean build and relocation of this candidate.

For [I7](../../PLAN.md#phase-i7--review-and-teach-both-programs), the
guide carries the complete source of five modules for two programs.
The [source tests](../../tests/lambda-guide-test.rkt) compare each block
with its file and run the extracted programs in a temporary directory.
The Linux consumer reconstructs them from the installed guide alone,
checks both entries in all five modes including the default, and runs
the shell transcript. [I8](../../PLAN.md#phase-i8--verify-a-clean-candidate)
verified the clean archive from `22c4572` at both installation paths.
The [reviewed build](../../PLAN.md#verification-of-the-reviewed-practical-lisp-programs)
from `ff07240` passed the same checks. The five original standalone
examples matched the checkout. The candidate remains unpublished.

## Current public support

Linux x86-64 is the sole supported public binary target. The supported
workflow is to download the archive and its sibling `SHA256SUMS`, verify it,
extract it, and run:

```text
attalambda FILE.attl
```

The archive includes its private Racket CS runtime. Running it requires no
Racket installation, package registry, AttaLambda checkout, build directory,
or network service. This is a distribution promise, not a sandbox promise: a
program using the real host receives the launching process's documented
stdout, filesystem, DNS, connection, and listening authority.
The current source also permits a program to terminate its own process through
explicit `exit`; it grants no process-spawning or signal capability.

The macOS and Windows builders and consumers remain portability checks in CI.
They do not make those systems supported public targets. Public macOS binaries
would require a normal downloaded-user Gatekeeper path, including appropriate
signing and notarization. No Windows client machine is available to establish
the corresponding downloaded-user path.

## Source and command contract

The [launcher](../../runner/attalambda.rkt) supports the following
commands in 0.12.0.

```text
attalambda
attalambda --no-history
attalambda --repl
attalambda --repl --no-history
attalambda --no-history --repl
attalambda FILE.attl
attalambda --check FILE.attl
attalambda --check=hm FILE.attl
attalambda --check=simple FILE.attl
attalambda --check=system-f FILE.attl
attalambda --check=system-f-omega FILE.attl
attalambda --help
attalambda --version
```

Replace any file operand above with `--program ENTRY.attl [LIB.attl ...]`
to supply a [closed program](modules.md). For example, use
`attalambda --check=system-f-omega --program main.attl lib.attl` to
check two files together. The default for `--check` remains `hm`.

This branch also accepts `attalambda --check=occurrence FILE.attl`
and `attalambda --check=occurrence --program ENTRY.attl [LIB.attl ...]`.
The released 0.12.0 command returns 64 for either invocation.

The shell forms are released in 0.8.0. The exact Linux archive and fresh public
download pass isolated terminal and relocation checks; the
[handoff](../../HANDOFF.md) records delivery evidence. Older 0.7.0
supports only file/help/version. `--repl` explicitly permits transcripts;
without it, no-file startup requires terminal stdin and stderr. See the
[shell contract and statuses](../API.md#interactive-shell).

Optional checking first shipped in 0.9.0. In 0.10.0, `--check` and
`--check=hm` select the same type system. `--check=simple` gives each user
binding one type across all its uses. Both systems retain polymorphic
built-ins. Version 0.11.0 adds `--check=system-f` for checking explicit
type annotations. The inference systems check the erasure.
A system name outside the selected version’s list is command misuse (64).

Each check accepts either a single file or one complete program.
It uses
the same source validation and restricted reader, then expansion-only type
checking over the captured snapshot. It does not instantiate/evaluate the user
module, perform program effects, consume answers, or access shell history.
Completed reports use stdout; source/operational diagnostics use stderr. See
the [checking contract](../API.md#optional-static-checking) for exact
coverage, trusted contracts and deliberately partial cases.

There are no aliases, short flags, program arguments, compiler, or package-manager
modes. A source path beginning with `-` must use
an explicit directory component such as `./-example.attl`.

A runnable source has these properties:

- Its supplied final component ends in exact lowercase `.attl` bytes.
- It is a regular file rather than a directory, device, FIFO, or symbolic-link
  entry.
- Its first logical line is exactly `#lang attalambda`, followed by LF, CRLF,
  or end of file.
- Its remaining bytes are valid UTF-8 and are read and expanded by the
  existing language reader and expander. The launcher has no second parser,
  evaluator, or literal implementation.
- Relative and absolute paths, spaces, and non-ASCII path characters are
  supported. The launcher leaves the caller's working directory unchanged.
- File mode compiles the supplied source directly, ignoring adjacent compiled
  bytecode. The module reader disables reader extensions, nested language
  declarations and compiled input. Checking analyzes the validated snapshot
  without instantiation. Neither mode performs project,
  import, package, directory, or network discovery.

A path component is refused, case-insensitively, when its name is `.env`
or starts with `.env.`. The launcher checks both supplied components and resolved
parent components before reading source content. It may inspect only the path
metadata needed to make that decision. The original command-line spelling is
always the public diagnostic name.

Validation has one fixed order:

1. command shape;
2. forbidden supplied path spelling;
3. lowercase `.attl` suffix;
4. symbolic-link source entry;
5. resolved parent path and its forbidden components;
6. existence, regular-file status, and readability;
7. declaration, encoding, read, and expansion; file mode then instantiates one
   module, while check mode analyzes and reports without instantiating it.

`--help` prints exactly:

```text
Usage:
  attalambda [--no-history]
  attalambda --repl [--no-history]
  attalambda FILE.attl
  attalambda --check FILE.attl
  attalambda --check=SYSTEM FILE.attl
  attalambda --help
  attalambda --version
```

`--version` prints `AttaLambda VERSION` and one newline. Both commands write
only stdout and inspect no source. Successful source execution reserves stdout
for effects explicitly requested by the program; launcher diagnostics use
stderr.

### Completion and diagnostics

Launcher-controlled completion uses this table:

| Status | Meaning | Conditions |
| ---: | --- | --- |
| `0` | success | help/version completed, or the source instantiated without an uncaught host failure |
| `64` | command misuse | unknown, duplicate, incompatible, or extra arguments; implicit no-file startup without terminal stdin and stderr |
| `65` | invalid source | suffix, declaration, encoding, read, syntax, or expansion failure |
| `66` | unavailable/refused input | forbidden path, symlink, missing path, nonregular input, or inspection/read failure |
| `70` | unexpected launcher failure | a catchable Racket failure outside the preceding classes and approved host Results |
| `130` | interrupted | a caught Ctrl+C during file execution |

Checking has separate success semantics: 0 means FULL PASS plus successful
report emission/flush, 1 means a static FAIL, and 2 means PARTIAL. It retains
64/65/66 for arguments/source/path policy, uses 70 for analyzer or report-delivery
failure, and returns 130 on interruption. A conflict wins over simultaneous gaps.
There is no provisional success or report replay. Interrupted/failed delivery
may leave report bytes but cannot return 0. These meanings do not change normal
file-mode completion or map language Error values to process failures.

The launcher imposes no execution timeout. External signals, forced process
termination, or failures too severe for Racket to catch may produce another
operating-system status.

An object-language Error, `Result Err`, or `Result Ok` is ordinary completed
lambda data. The module wrapper forces each top-level expression for requested
effects and discards its value; the launcher never decodes that value or bases
its exit status on it. Without a performed explicit exit, normal completion
remains status `0`, including when an expression produces Error or Err. An
operating-system failure from a valid returning host request becomes the
specified `Result Err`, not status `70`.

Separately from launcher-controlled completion, `(exit 0)` and `(exit 1)`
request those exact operating-system statuses. Pure AttaLambda code decides
whether a condition is fatal and validates the status; only the real host
terminates the process, without returning a value or printing a diagnostic.
Wrong types yield TypeMismatch Error, other Rats yield InvalidCount Error, and
incoming Errors bubble without dispatch. An unselected exit remains lazy; a
performed exit prevents later expressions from running. The
[host-boundary contract](host-boundary.md) defines this tenth operation.

Ordinary file-mode diagnostics use one of these shapes, where `SOURCE` is the safely quoted
original spelling, line numbers are one-based, and columns are zero-based:

```text
AttaLambda: REASON
AttaLambda: "SOURCE": REASON
AttaLambda: "SOURCE":LINE:COLUMN: REASON
```

The exact reasons are:

| Class | Status | Reason |
| --- | ---: | --- |
| command misuse | 64 | `expected attalambda [--repl] [--no-history], attalambda FILE.attl, attalambda --check FILE.attl, attalambda --check=SYSTEM FILE.attl, attalambda --help, or attalambda --version` |
| implicit nonterminal startup | 64 | `a terminal is required; use attalambda --repl for redirected source` |
| forbidden path | 66 | `refused source path because dotenv files are never loaded as source` |
| wrong extension | 65 | `source file name must end in lowercase .attl` |
| source symlink | 66 | `refused symbolic-link source; choose a regular .attl file` |
| uninspectable metadata | 66 | `source path could not be inspected` |
| missing source | 66 | `source file was not found` |
| nonregular source | 66 | `source path is not a regular file` |
| unreadable source | 66 | `source file could not be read` |
| malformed declaration | 65 | `line 1 must be exactly #lang attalambda` |
| invalid encoding | 65 | `source is not valid UTF-8` |
| reader failure | 65 | `source could not be read; check delimiters and UTF-8 encoding` |
| duplicate definition | 65 | `duplicate definition: IDENTIFIER` |
| self-reference in `def` | 65 | `recursive def binding is not allowed; use rec for self recursion` |
| definition cycle | 65 | `module-binding recursion is forbidden; rec supports only self recursion` |
| unavailable identifier | 65 | `unknown AttaLambda name: IDENTIFIER` |
| unsupported datum | 65 | `unsupported literal; only exact Rat, String, and ASCII Char literals are supported` |
| other expansion failure | 65 | `source has invalid syntax` |
| unexpected failure | 70 | `unexpected launcher failure; verify the AttaLambda installation` |
| interrupted file run | 130 | `interrupted` |

No exception message, stack trace, package path, checkout path, or build path
is copied into a diagnostic.

Checking uses the shared escaped source diagnostic formatter for operational
errors. Its report names original source positions, inferred definitions,
primary reasons and bounded dependency paths, with no internal exception text.
The safe internal reason is `unexpected static checking or report-delivery
failure`; failure to load the checking adapter instead requests installation
verification. Cancellation says `static checking interrupted`.

## Trusted launcher boundary

The runner is process-loading scaffolding, separate from object-language
computation. It may inspect its command-line arguments, write the fixed output
above, set the process exit status, validate the one requested path and source,
load that source once, classify failures, and read embedded product-version
metadata.

The exact private `runner/static/` classes additionally permit expansion-only
preparation, structural host-data type inference, coverage validation, safe
report construction, and the explicit command adapter's source/report I/O.
Each module's imports, exports and vocabulary are closed individually. The
checker cannot import session evaluation or perform program effects; the
language's source grammar and host protocol are unchanged.

It exports no binding. Production modules cannot import it, and AttaLambda
source cannot name or invoke it. It imports neither the host nor the codec,
does not observe a completed lambda value, and cannot add an object-language
effect. It may not enumerate environment variables, launch another process,
use a shell or FFI, contact a network service, or discover another source.
[`tooling/check-boundaries.rkt`](../../tooling/check-boundaries.rkt) enforces
this class and rejects unknown Racket source locations.

The interactive milestone adds separate exact tooling classes for source
collection, session modules, diagnostics, shell output, editor integration,
the scoped POSIX descriptor adapter, and inert source history. The launcher
loads only its fixed shell entrypoint in shell mode. Source files remain checked
by the same validator and language expander. Session loading may reference only
the fixed language and generated checked entry modules. The embedded language
initializes once in the executable's namespace before declaration transfer,
which requires Racket's shared cross-phase-persistent primitives to be ready.
The unused origin graph opens no resources or program ports; each session
instantiates a separate ordinary language graph and host registry. The fixed
`racket/runtime-config` declaration also transfers so runtime expansion can
resolve Racket's generated entry scaffolding. Only the descriptor adapter
may use its three exact FFI operations. None of these exceptions expands the
language's program effects or permits arbitrary runner imports. See
[ARCHITECTURE.md](../../ARCHITECTURE.md#frontend-runner-and-observation).

## Version authority

Root [`VERSION`](../../VERSION) is the sole manually edited product version.
It contains one approved value and one LF. The CLI, archive names, guide,
manifest, and release naming derive from it. Racket package metadata needs a
different syntax, so build tooling checks this closed projection:

| Product version | `info.rkt` version |
| --- | --- |
| `0.2.0-dev` | `0.1.900` |
| `0.2.0-rc.1` | `0.1.901` |
| `0.2.0` | `0.2` |
| `0.3.0-dev` | `0.2.900` |
| `0.3.0` | `0.3` |
| `0.4.0` | `0.4` |
| `0.5.0` | `0.5` |
| `0.6.0` | `0.6` |
| `0.7.0` | `0.7` |
| `0.8.0` | `0.8` |
| `0.9.0` | `0.9` |
| `0.10.0` | `0.10` |
| `0.11.0` | `0.11` |
| `0.12.0` | `0.12` |

A new version state requires an explicit plan change.
The release ledger records observed publication and public-download verification.
Completed releases do not authorize another release.

## Build, archive, and consumer contract

[`tooling/build-linux-distribution.sh`](../../tooling/build-linux-distribution.sh)
builds with full Racket CS 9.3 plus the
[pinned dependency corrections](../../tooling/patches/README.md). Explicit isolated
environment preparation applies them; the source suite and builders only check
their source hashes and loaded behavior, without modifying an installation:

1. copy package sources into an isolated temporary package home;
2. compile the runner with `raco exe` using the default `-U` isolation and
   explicit `++lang attalambda` language embedding;
3. assemble the private runtime with `raco distribute`;
4. inventory and archive the result outside the checkout;
5. write the archive digest to an external sibling `SHA256SUMS`.

The build refuses an output inside the checkout, an existing destination,
wrong version metadata, the wrong Racket variant/version, symlinks, unsafe
archive paths, missing runtime files, unresolved native libraries, legal-byte
changes, or absolute build-path leakage. A release build also requires a clean
source tree; `--allow-dirty` exists only for internal testing and records that
state in the manifest. Runtime closure must not depend on a Racket command,
user package registry, checkout, build directory, or network service.

The archive root is `attalambda-VERSION-linux-x86_64/` and contains exactly
these top-level entries:

```text
bin/
lib/
examples/
BUILD-MANIFEST.txt
GETTING_STARTED.md
LICENSE
THIRD_PARTY_NOTICES.md
```

`bin/` contains only `attalambda`. `examples/` contains `hello.attl`,
`stdout.attl`, `file-round-trip.attl`, `http-server.attl`, and
`foundations.attl`. `BUILD-MANIFEST.txt` records the product version, source
commit and tree state, target, Racket version/variant, promise and Expeditor patch
hashes, corrected source hashes, exact file inventory,
legal hashes, checksum arrangement, and observed native-library assumptions.
It records no user name, secret, timestamp, package registry, checkout path,
or temporary path.

The shipped Apache-2.0 [`LICENSE`](../../LICENSE) is exactly 11,358 bytes with
SHA-256
`cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`.
The approved Racket CS 9.3
[`THIRD_PARTY_NOTICES.md.in`](../../distribution/THIRD_PARTY_NOTICES.md.in) is
exactly 103,764 bytes with SHA-256
`d480dcda59df5e54a4185fa2293a04f6ff40ebf1e79712d29e51d8490b87b024`.
The build copies these bytes unchanged.

[`tooling/test-linux-distribution.sh`](../../tooling/test-linux-distribution.sh)
prepares a test-only image from
`ubuntu:24.04@sha256:561618e2c15bf2397621dd04f96926663a3b5616c189cf7e38db7e82f5c538ea`,
adding Ubuntu's Python3 standard library with an empty build context. Acceptance
then runs that exact image ID without network access, as a non-root user with
a read-only root filesystem and the existing capability/process/memory limits.
The consumer has no Racket command or source checkout and receives only the
archive, checksum, self-contained shell harness, and `interactive_pty.py`.
The [handoff](../../HANDOFF.md) records the runtime, commands and consumer
results for the published builds.
Existing checks verify the checksum,
layout, permissions, manifest, legal bytes, guide commands, version/help,
stdout, byte-exact file-example round-trip, TCP/HTTP loopback behavior, and
relocation. The current consumer also checks explicit/default program statuses
and both fatal and recoverable missing-file decisions. Its 31 existing public-API
checks cover the List surface and recursion; 13 additional printing checks cover
every new callable, nested data, Error text, UTF-8 byte escapes, lazy output,
returned Result, and exact output without an implicit newline. The foundations example
is inventoried but not executed by this consumer. Fixed launcher-failure
statuses and sanitized diagnostics are covered by `tests/runner-test.rkt`;
foundations execution is covered by `tests/milestone-two-acceptance-test.rkt`.
Those are source-suite checks, not packaged-consumer results. External
networking is disabled; only ephemeral loopback service is used. Added checks
exercise saved runtime input, byte preservation, EOF, the documented snapshot
transcript, and the actual executable's CLIProbe/TranscriptProbe terminal cases
before and after relocation. Source-only Racket probe classes are excluded.
At both paths the consumer compares plain `--check` with `--check=hm` on
the same file, checks the conflicting uses of `identity` under
`--check=simple`, and rejects an unknown system. It checks a recursive
`list-case` sum under both inference systems and verifies the output.
It also checks and runs the annotated `use-both` example, including its
different expression counts before and after erasure.
The terminal invocations use `LC_ALL=C.UTF-8` to match their UTF-8 input with
the native editor's console encoding. Archive sorting and byte comparisons retain
the surrounding `C` locale. The consumer records this terminal locale explicitly.
The consumer records the harness digest, selected classes, prepared image ID,
and Python package versions. These test dependencies do not enter the archive.

Building or verifying an archive does not authorize a tag, Release, upload,
signing or notarization operation, paid account use, purchase, or publication.
Each publication needs Kyle's explicit approval for the exact commit, tag,
files, checksums, support claims, and public action.

## Public release ledger

### AttaLambda 0.12.0 — 2026-12-26 UTC

[Release 498990015](https://github.com/kserrec/attalambda/releases/tag/v0.12.0)
was published at `2026-12-26T23:55:22Z`. Annotated tag `v0.12.0`,
object `50c3e93eaf6f13180052dddc32642e41674e7ff8`, points to
`5a66c8de58b0fab880aaa9b3e86bac72b89da0e5`, tree
`aab1a695d71d748e497fba2767118cb06b9b503f`. The clean Linux x86-64 build
used corrected Racket CS 9.3. The [release notes](../releases/0.12.0.md)
compare all four checkers.

| Asset | GitHub ID | Bytes | SHA-256 |
| --- | ---: | ---: | --- |
| `attalambda-0.12.0-linux-x86_64.tar.gz` | 949290304 | 20,483,479 | `1c15ab7964e643e90667af76fa2886eba2998c81f201b8390e7f8f91c193fb2f` |
| `SHA256SUMS` | 949290311 | 104 | `8c4eb21018483f05b6cecb76702cdba42e3b37e44c694ddfb08ed1343099644c` |

The internal manifest has SHA-256
`653840df76041a0d9860c1c547f831e300ad53f322e26e951faa35c5f7046f31`.
Both draft and unauthenticated public downloads matched the build byte
for byte. The download directory created files with mode 0664. We set
both local files to 0644 as required by the consumer harness. The
original and public archives passed isolated installation and relocation
on Ubuntu 24.04 without a system Racket. Both paths passed all four
checks of the guide programs with the expected verdicts, the default
mode, practical Lisp programs and 26 terminal tests. The ten earlier
releases retained their tags, publication dates, asset IDs, sizes and
digests. See the [handoff](../../HANDOFF.md) for site verification.

### AttaLambda 0.11.0 — 2026-12-23 UTC

[Release 494892851](https://github.com/kserrec/attalambda/releases/tag/v0.11.0)
was published at `2026-12-23T16:35:07Z`. The annotated tag `v0.11.0`,
object `7a9b0a436a03873a1fc36910400accf170619c22`, points to the merge of
[PR #13](https://github.com/kserrec/attalambda/pull/13) at
`9811c1b347a666dab0c3645976b0b0513bd1da46`, tree
`52f8a7e64431dc727fedb11f7cd7ebc920f9f406`. The clean Linux x86-64 build
used Racket CS 9.3 with the recorded promise and editor corrections.
The [release notes](../releases/0.11.0.md) explain explicit System F.

| Asset | GitHub ID | Bytes | SHA-256 |
| --- | ---: | ---: | --- |
| `attalambda-0.11.0-linux-x86_64.tar.gz` | 929141130 | 20,000,487 | `5183b2ca07b249883c6ece69152c6c8311da2c876b50dd8964229620ceee46cb` |
| `SHA256SUMS` | 929141126 | 104 | `c41726176df8ee064255e436daee556547f881ad606225202aaaf0024898dddf` |

The internal manifest has SHA-256
`497b41e2d95e5054ea27a3d74aebfc6822c1754b991a92b754b79df63a2e2fe8`.
Both the draft assets and anonymous public downloads matched the original
files byte for byte. The original and downloaded archives passed the
isolated Ubuntu 24.04 installation and relocation tests, including all
three type checkers and 25 terminal tests at each location. The nine
earlier releases retained their tags, asset IDs and checksums.

### AttaLambda 0.10.0 — 2026-09-20 UTC

The annotated tag `v0.10.0` points to the merged source
`a370b482c82ab4111d0726a20ec840c2fb2c2e08`, tree
`7e01678c84b1f3bef2a222b553eb4e29f9a9ffc6`.
[Release 392521750](https://github.com/kserrec/attalambda/releases/tag/v0.10.0)
was published at `2026-09-20T17:57:32Z`. The [release notes](../releases/0.10.0.md)
describe compatibility and known limits.

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `attalambda-0.10.0-linux-x86_64.tar.gz` | 19,896,130 | `00489a12b9ac974d09a38b5674bc7dd9b426f24d5165bdca1b9357012f742260` |
| `SHA256SUMS` | 104 | `9da043050ab0dae470d771b0cf16e746ad2f2e8433f015c434a751b1e7a93c04` |

The [publication record](../../HANDOFF.md) documents verification of both
the original archive and a fresh public download before and after relocation.

### AttaLambda 0.9.0 — 2026-09-18 UTC

The [optional-static-checking release](../releases/0.9.0.md) was built from the
clean merged source `0960a79ae797007da850a6d6f1c449482d333614`, tree
`af74508c74cc7f3ca710cb0566914c67ab56c58a`, using isolated corrected Racket CS
9.3. The 226 executable, packaging and workflow inputs match the local full-suite
receipt: 104 Racket files / 26982 reported tests, 49 Python methods, 40-module
purity and the complete source boundary gate. All ten exact-head jobs pass in
[PR CI](https://github.com/kserrec/attalambda/actions/runs/35311618086) and
[merged-head CI](https://github.com/kserrec/attalambda/actions/runs/35312808000).
Their temporary macOS/Windows transfer artifacts are removed.

Unsigned annotated tag `v0.9.0`, object
`ad7fa3a6b5e31a599e7f1ef5a4aaadf8a343d0ba`, peels to that build commit.
GitHub Release `391256649` was published at `2026-09-18T06:25:52Z` and marked
latest: <https://github.com/kserrec/attalambda/releases/tag/v0.9.0>.

| Asset | GitHub asset ID | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `attalambda-0.9.0-linux-x86_64.tar.gz` | `571975742` | 19,873,515 | `1dc9493bf041463fa9ec7226af2fbe5f078a43e4d707f4f4e2d502f4dccf8186` |
| `SHA256SUMS` | `571975740` | 103 | `dc8e14364c9cc17d94822085ce07cafc5c2b0bff0880c0a6edb4f5781e3d2138` |

The internal manifest SHA-256 is
`ecd5ca1fef96e9acbbbb8133691b47ae512d0a6b06678330547448a020712afb`.
The archive contains 11 files, two runtime files and no Python. Its actual
transferred consumer has no external Racket/raco or checkout, uses a non-root
user and read-only root, and disables external network access. Static checking,
guide/runtime/input checks and all 25 terminal methods pass at both paths;
terminal groups take 64.910s and 59.393s.

Authenticated draft downloads and fresh unauthenticated public downloads match
both verified hashes. Both public requests return HTTP 200. The actual public
archive passes the same complete consumer, with all 25 terminal methods in
48.968s and 48.750s before/after relocation. Build and consumer containers and
consumer transfer directories are removed. Exact images, paths, logs and receipts
are retained under `/tmp/attalambda-090-release-g5_0101v/` and in the handoff.

Seven earlier releases, fourteen assets and seven annotated tags remain
unchanged. Linux x86-64 is the only public binary target. Earlier 0.8.0-metadata
checking candidates are preserved as historical evidence. This later
documentation record is not the archive's source.

### AttaLambda 0.8.0 — 2026-09-15

After the verified interactive candidate, Kyle explicitly authorized merge,
rebuild/verification, tag, publication and public-download verification.
PR #7 merged as `f309199baa170ba5b12ff6b18b60dc49c114a8a1`; its tree
`0ed67ac08a6f0fc2696741791e272b407d30f5c6` equals reviewed PR head
`fd8bafa4b2c38d67046febe44b250e8c82a927f8`.
All ten [merged CI jobs](https://github.com/kserrec/attalambda/actions/runs/35017215218)
pass: 69 Racket test files, 26,845 assertions, 43 shared terminal methods,
6 visual methods, 40 pure production modules and the full boundary inventory.
Independent source, dependency-preparation, exact artifact and terminal reviews
closed without outstanding findings.

The clean merged source built with full Racket CS 9.3 image
`sha256:f9c540abe281413dc9e25bfbe6e35276f1a5bca1fa40213c40ac7bac6bb69c62`
and its reviewed, hash-pinned promise/editor corrections. Unsigned annotated tag
`v0.8.0`, object `8628ca652e7ebf9ff3932d332fc57b611e3fd023`, peels to that
exact build commit. GitHub Release `389458950` was published at
`2026-09-15T20:32:24Z` and marked latest:
<https://github.com/kserrec/attalambda/releases/tag/v0.8.0>.

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `attalambda-0.8.0-linux-x86_64.tar.gz` | `19,602,535` | `f1b8b49ba659485e089ffcf38d1d5999016131de65e21177bb922fa86013d3fc` |
| `SHA256SUMS` | `103` | `9129165ef63481b39a35a47035ab7bff72e194427e7811ef179481639a8d4fde` |

Asset IDs are `566456157` and `566456156`, respectively. Internal manifest
SHA-256 is `359b53bfca5c0cd11ed42f5528c3e8ea2bb60093b895d962cb45c689eeb3afc9`.
The archive contains 11 regular files, two runtime files, and 68,881,444
unpacked regular-file bytes. It contains no Python. GitHub digests,
authenticated draft downloads and fresh unauthenticated public downloads match
the verified originals. Both public requests returned HTTP 200.

The local archive and actual public copy pass the existing isolated Linux
consumer without external Racket, a checkout, or external networking. All 25
CLI/transcript methods run once at each path: local 99.417s/57.933s, public
52.529s/59.059s. Runtime input, binding snapshots, guide, APIs, file/network,
exit and relocation checks pass. The pinned consumer uses Python 3.12.3's
standard library only; the terminal locale is C.UTF-8. All owned containers
and transfer directories are removed. The public wrapper initially rejected
downloaded-file mode 0664 from host umask 002 before starting a container;
correcting only those two files to 0644 preserved their bytes and every check.
The unchanged wrapper then completed the full public consumer.

The six earlier releases, twelve assets and six tags retain their saved
identities, metadata and digests. Linux x86-64 remains the sole supported public
binary. The pre-merge candidate was not published. Later publication-record
commits change documentation only and do not relabel the tagged build source.

Local evidence: `/tmp/attalambda-0.8.0-release/`,
`/tmp/attalambda-0.8.0-draft-download/`, `/tmp/attalambda-0.8.0-public-download/`,
`/tmp/attalambda-080-release-state.json`,
`/tmp/attalambda-080-public-final-verification.json`, and
`/tmp/attalambda-080-public-consumer01.log`. PLAN.md and HANDOFF.md record the
source/build/consumer reviews, commands, pins and final documentation checks.

### AttaLambda 0.7.0 — 2026-09-09

Kyle authorized the four Small Lisp Sugar forms, PR #6 merged to main, and
publication. PR #6 merged as `ab8c9b28bf544fe368695b40a33b1a254d1cf8dc`;
its tree equals the tree of reviewed head
`8e18f043607b1295b4ae6b765ebfbc9213347c74`.
All ten jobs passed in [PR CI](https://github.com/kserrec/attalambda/actions/runs/34340037249).
Both local and CI source gates pass 46 suites, 17,290 assertions, 39 pure
production modules, and complete boundaries. Automated PR review completed
without actionable findings. The expander diff is 56 added and 16 removed
lines; core, effects, runtime, host, representations, dependencies, the purity
checker, and legal bytes retain their prior implementation.

The clean merged revision built with full Racket CS 9.3 image
`sha256:f9c540abe281413dc9e25bfbe6e35276f1a5bca1fa40213c40ac7bac6bb69c62`.
Unsigned annotated tag `v0.7.0` (object `4d69bcba41bc667cef53f6d260f213880f3e5e2d`) peels
to that exact build commit. GitHub Release `385434426` was published
at `2026-09-09T10:54:27Z` and marked latest: <https://github.com/kserrec/attalambda/releases/tag/v0.7.0>.

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `attalambda-0.7.0-linux-x86_64.tar.gz` | `14,163,954` | `af3e14784f7e6c885db38a055ab2d9faeaf7bf5a4e3a475d21e53055aa184f28` |
| `SHA256SUMS` | `103` | `49a79635332eb7144c82f7fd43413294a17b7f0c6fa8e5bffcf1753cc6fdd389` |

Asset IDs are `552566835` and `552566828`, respectively.
GitHub digests, authenticated draft downloads, and unauthenticated public
downloads match the verified originals. The final archive and public copy
both pass the isolated digest-pinned Ubuntu consumer without Racket, a
checkout, or external networking: the four sugars, existing API/printing,
guide, files, TCP/HTTP, exit statuses, and relocation all pass. The archive
contains 11 regular files, including two runtime files. Linux x86-64 remains
the sole supported public binary. All older releases and assets are preserved.
The earlier uncommitted preview was not published. These later publication
records change documentation only, outside the tagged archive inputs.

Local evidence: `/tmp/attalambda-0.7.0-release/`,
`/tmp/attalambda-0.7.0-draft-download/`, `/tmp/attalambda-0.7.0-public-download/`,
and `/tmp/attalambda-070-release-state.json`. Build, consumer, public-consumer,
source-suite, and CI logs are recorded in PLAN.md.

### AttaLambda 0.6.0 — 2026-09-08

Kyle explicitly authorized publication after PR #4 merged the pure-printing
implementation. Clean release-preparation commit `dfa5d52a1c9f4a5841bacbba88e06b8eae90e824`
adds the closed 0.6.0 / package 0.6 version state, release guidance, and a Linux
printing consumer. It changes no pure core, effects, runtime, facade, macro,
representation, dependency, specification text, or legal bytes.

The local Racket CS 8.10 gate and Racket CS 9.3 CI each passed 45 source files,
17,065 assertions, 39 pure production modules, and complete boundaries. All ten
jobs passed in [CI run 34233310627](https://github.com/kserrec/attalambda/actions/runs/34233310627).
The focused release/version/example checks passed 581 assertions independently.
The final archive was built from that exact clean commit with cached full
Racket CS 9.3 image
`sha256:f9c540abe281413dc9e25bfbe6e35276f1a5bca1fa40213c40ac7bac6bb69c62`.

Unsigned annotated tag `v0.6.0`, tag object
`af80443d34027d3c9c414c0506213da23f57c2a1`, peels to that build commit.
GitHub release `384776276` was published at `2026-09-08T13:59:26Z`
and marked latest: <https://github.com/kserrec/attalambda/releases/tag/v0.6.0>.
It contains exactly these supported assets:

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `attalambda-0.6.0-linux-x86_64.tar.gz` | `14,159,078` | `c3d9ea5263f7ab09e5f9b8d3260b8ead1335d8f1a052c7aba11edd4bf020bb4f` |
| `SHA256SUMS` | `103` | `5380ea26bf9bb906d70ac8f1b52301b763dfeb93a3ed737810cfe13f6093f3f6` |

Asset IDs are `550607281` and `550607275`, respectively. GitHub's digests,
authenticated draft downloads, and fresh unauthenticated public downloads all
matched the verified originals; the downloaded checksum manifest passed.
The final archive and the public copy each passed the isolated digest-pinned
Ubuntu consumer without Racket, a source checkout, or external networking.
That includes 31 existing public-API checks, 13 additional printing checks,
guide commands, file/TCP/HTTP examples, explicit/default process statuses,
and relocation. The archive contains 11 regular files totaling 60,083,750
bytes, including two runtime files.

All four older releases retain their IDs, descriptions, and asset names, IDs,
sizes, hashes, and URLs. Linux x86-64 remains the sole supported public binary;
macOS and Windows remain internal portability evidence. The archive has no
cryptographic signature. Publication records are later documentation changes
and do not alter the tagged build inputs.

Local evidence: `/tmp/attalambda-0.6.0-dfa5d52-release/`,
`/tmp/attalambda-0.6.0-draft-download/`,
`/tmp/attalambda-0.6.0-public-download/`, and the build, consumer, public-consumer,
source-suite, and CI logs recorded in [PLAN.md](../../PLAN.md).

### AttaLambda 0.5.0 — 2026-09-07

PR https://github.com/kserrec/attalambda/pull/3 merged at `20:04:33Z` as
`d770b8335a06a8ec6e5925030c4a92cde88e85d8`. Its tree
`28f5161e211c4cb2c32816c8fe28b640098b22ef` equals reviewed PR revision
`39fa142800c7bfc33e407fb93718960f91fe90d9`. The one automated review suggestion
was evaluated with source and packaged-runtime probes and did not match the
observed module-wide binding behavior in definition bodies. No repair was
justified; the assessment is in the PR and PLAN.md, and its thread is resolved.

All ten jobs passed in both PR and post-merge CI:

- https://github.com/kserrec/attalambda/actions/runs/34156900771
- https://github.com/kserrec/attalambda/actions/runs/34158001491

The local and merged CI source gates each passed 41 suites with 14,210
assertions, expanded purity for 32 production modules, and the complete
boundary/source inventory. The final archive was built from the clean merged
commit using full Racket CS 9.3 in cached image
`sha256:f9c540abe281413dc9e25bfbe6e35276f1a5bca1fa40213c40ac7bac6bb69c62`.
Unsigned annotated tag `v0.5.0`, tag object
`718078c3b8f7c68e165ddab0e157f0765234d5ff`, peels to that exact build commit.

GitHub release `384296811` was published at `2026-09-07T20:21:07Z` and marked
latest: https://github.com/kserrec/attalambda/releases/tag/v0.5.0.
It contains exactly these supported assets:

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `attalambda-0.5.0-linux-x86_64.tar.gz` | `14,027,976` | `9d87027d3fcad80c58668ce2d1d31365bba507131bc67889118e3d2ae7af36c4` |
| `SHA256SUMS` | `103` | `0f8a2b3ca0e63d8f2c8bf336c916ef7682b42701359f014d284754c993b1a1f6` |

Asset IDs are `549317035` and `549317036`, respectively. GitHub's digests,
authenticated draft downloads, and fresh unauthenticated public downloads
matched the local files exactly; the downloaded checksum manifest passed.
Older release assets were preserved. Linux x86-64 remains the sole supported
binary target; macOS and Windows remain internal portability evidence.

The exact final archive passed the isolated digest-pinned Ubuntu 24.04
consumer without Racket, a source checkout, or external networking. Its 31
public-API checks include `rec` execution and partial application. Guide,
stdout, file/TCP/HTTP examples, explicit/default process statuses, and
relocation also passed. The archive contains 11 regular files totaling
59,871,086 bytes, including two runtime files. First/relocated startup was
407/365 ms in that run, without a performance guarantee.

Local evidence: `/tmp/attalambda-0.5.0-release/`,
`/tmp/attalambda-0.5.0-draft-download/`,
`/tmp/attalambda-0.5.0-public-download/`, and the build/consumer/CI logs in
PLAN.md. Publication records are later documentation changes; the tagged
commit remains the exact artifact source.

### AttaLambda 0.4.0 — 2026-09-06

PR https://github.com/kserrec/attalambda/pull/2 merged as
`bd1dd56925765f8d8359609a49e333ba570bcfc6`. Its complete tree equals verified
PR revision `d6f50eec467062a0d33ce0697229f0b691735a06`. Automated review of the
language implementation found no actionable issue. All ten PR CI jobs and
all ten post-merge CI jobs passed; the local source gate passed 41 suites,
14,100 assertions, expanded purity for 32 production modules, and complete
boundaries. These are the CI runs:

- https://github.com/kserrec/attalambda/actions/runs/34048807658
- https://github.com/kserrec/attalambda/actions/runs/34049568221

The exact merged commit built cleanly with full Racket CS 9.3 from cached
image `sha256:f9c540abe281413dc9e25bfbe6e35276f1a5bca1fa40213c40ac7bac6bb69c62`.
Unsigned annotated tag `v0.4.0` has tag-object SHA
`baba89b99fafbc5109af1b5dc23f5f1df90ed591` and peels to that build commit.
GitHub release ID `383668323` was published at `2026-09-06T18:00:46Z` and
marked latest, with exactly these supported assets:

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `attalambda-0.4.0-linux-x86_64.tar.gz` | `14,016,817` | `29728792d17843c7c09faf5f9be0cb4b215e13a43113a7b65d83d909dd37ac8b` |
| `SHA256SUMS` | `103` | `4bf58df3b8ea6e5c9fc36b1227d7065283925aedcc744fe6cf40f7269bfc19dd` |

Their asset IDs are `547488679` and `547488678`, respectively. The release
page is https://github.com/kserrec/attalambda/releases/tag/v0.4.0.
Fresh unauthenticated downloads from its two public asset URLs matched both
local build hashes, and the downloaded checksum manifest passed verification.
Older release assets were preserved. macOS/Windows remain internal portability
evidence, not supported public downloads.

The exact archive passed the existing digest-pinned Ubuntu 24.04 consumer
without Racket, a checkout, or external networking. Its 30 public-API markers
covered all 25 List functions, Char literals, ordinary identifiers, Map, and
laziness. Guide workflow, stdout, file/TCP/HTTP, exit statuses, and relocation
also passed. The archive has 11 files and 59,860,179 unpacked regular-file
bytes, including two runtime files. First/relocated version startup measured
435/521 ms in that run, without a performance guarantee. The source, legal
bytes, and runtime assumptions are recorded in its clean build manifest.

Local evidence remains in `/tmp/attalambda-0.4.0-release/`,
`/tmp/attalambda-0.4.0-public-download/`, and the preparation/build/consumer
logs named in `PLAN.md`. Later publication-record commits change documentation
only; the tagged commit is the exact artifact source.

### AttaLambda 0.3.0 — 2026-09-02

The 0.3.0 release was built from clean commit
`1b51603671e87bcc524e2413491c94ad1ea7d763` with full Racket CS 9.3 in
`racket/racket:9.3-full`. Annotated tag `v0.3.0` peels to that commit. The
independent no-Racket Ubuntu 24.04 consumer passed checksum, guide, relocation,
and loopback networking with a 362 ms first startup. Linux x86-64 was the only
published binary target.

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `attalambda-0.3.0-linux-x86_64.tar.gz` | `13,938,743` | `7adc7343720b0a1d6ed86af47059f031f571ab93649a314303c56d6b8a3d7870` |
| `SHA256SUMS` | `103` | single-entry manifest for that archive |

Both [public download URLs](https://github.com/kserrec/attalambda/releases/tag/v0.3.0)
were downloaded again after publication. Their byte counts matched and the
manifest verified the archive. The archive contains 11 files totaling
59,742,960 unpacked bytes, including two runtime files. The release source
passed 38 suites with 12,298 assertions, the 29-module expanded purity proof,
and the complete boundary inventory.

### AttaLambda 0.2.0 — 2026-08-29

The first release's unsigned annotated tag `v0.2.0` has tag-object SHA
`5537cf8b4dc1db31f8855e10118729ac78bc0dd0` and peels to tested commit
`42ff0a7810ebeced445ab23561433a2dc423e433`. GitHub Release ID `379061612`
was originally published with these manually uploaded assets:

| Asset | Bytes | Asset ID | SHA-256 |
| --- | ---: | ---: | --- |
| `attalambda-0.2.0-linux-x86_64.tar.gz` | `13,728,716` | `535549598` | `86f980d696b45b42c251b78e6a66b9cd875f649217bfb09731cf6b47c66b00ac` |
| `attalambda-0.2.0-macos-arm64.tar.gz` | `13,743,188` | `535549609` | `5791ca3c28717972409d0d3503e135f685bcb7011ec24e6e4f9e70c7e5426b2b` |
| `attalambda-0.2.0-macos-x86_64.tar.gz` | `13,714,720` | `535549602` | `72f56f4d95665a3ca802160175c4082ce42b08054a35b963a10b0597b9d91fdc` |
| `attalambda-0.2.0-windows-x86_64.zip` | `15,296,844` | `535549611` | `0ffcf7cd7218459efe1de1de87c7ff650328d01b16caa253deb6aa621188015a` |
| `SHA256SUMS` | `410` | `535549605` | `7786bf553caac0087ab22f3636d546a1fe00f89a446611c1516cc58f411f6f7f` |

All four consumers passed in [Actions run 33262922610](https://github.com/kserrec/attalambda/actions/runs/33262922610),
and the public downloads matched the staged bytes. The macOS executables were
unsigned/unnotarized for the normal downloaded-user path; a consumer Mac then
showed a Gatekeeper malware-verification block. The Windows executable was
Authenticode `NotSigned`, and its only consumer evidence came from Windows
Server 2025 rather than a client system. Kyle therefore authorized withdrawing
both macOS archives and the Windows archive.

Before deletion, recovery copies matched the published hashes. Release
`379061612` now presents Linux x86-64 as its sole supported binary; its revised
body has SHA-256
`c25dca80acc2d53564be8a88f211d925e0d5fb79ef67f1ea251fd8d7db204db5`.
The Linux asset and original combined manifest remain byte-identical. The
manifest still lists the withdrawn files as an immutable record of the
original release. Re-uploading any withdrawn asset requires a new explicit
decision. The tag, source commit, Linux bytes, legal notices, and GitHub source
archives were not changed.
