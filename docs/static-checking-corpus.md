# Optional static checking: measured example corpus

## Occurrence typing from source

The [occurrence typing branch](../PLAN.md#phase-ot8--review-the-guarantees-and-prepare-the-candidate)
adds a fifth optional checker. Measurements used `92b785d` on corrected
Racket CS 9.3. The public 0.12.0 command has the original four checkers.
The same file runs after any verdict. Each row below uses the program
as written, without supplying any extra types to the explicit systems.

| Program | Simple | HM | System F | System Fω | Occurrence | Run |
| --- | --- | --- | --- | --- | --- | --- |
| [Sum](design/occurrence-examples.md#sumattl) | Partial | Partial | Partial | Partial | Pass | `6` |
| Sum taking the head of the tail | Partial | Partial | Partial | Partial | Partial | Empty List Error |
| [Ratio](design/occurrence-examples.md#divattl) | Partial | Partial | Partial | Partial | Pass | `3` |
| [Wrong Result guard](design/occurrence-examples.md#failresultattl) | Partial | Partial | Partial | Partial | Fail | Wrong variant Error |
| [Process a Rat and a List](design/occurrence-examples.md#processattl) | Fail | Fail | Partial | Partial | Pass | `103` |
| [Process a Boolean](design/occurrence-examples.md#otherattl) | Fail | Fail | Partial | Partial | Fail | Argument Error |

**Sum.** On line 3, `is-nil` tests the binding used by both `head` and
`tail` on line 5. Only the false arm reaches them. Replacing `(head xs)`
with `(head (tail xs))` changes the operand. The last nonempty List has
an empty tail. Both calls to `tail` are proved, while the outer `head`
at 5:12 keeps a gap. The edited file has 17 of 26 expressions checked.

**Ratio.** The Ok arm extracts a Rat. The Err arm returns zero, so
changing the divisor to zero also passes and prints `0`. If the guard
instead selects Err for `unwrap-ok`, that call produces Error. The
other arm has type Rat. Proving what the call returns reveals a conflict.

**Process.** HM reports incompatible demands on `x` at `mult`. The
occurrence checker infers two possible inputs from `len` at 4:11 and
`mult` at 5:12. It checks the whole argument at each call. Replacing
both prints with `(print (process TRUE))` moves the conflict to 6:16.
The definition still checks. A Boolean fits neither input.

System F and Fω leave obligations open for missing explicit types in
these programs. A full pass in one column says nothing about termination.

### All 72 comparisons

The [source files, counts and evidence](design/occurrence-examples.md)
cover branch checks, direct calls, conflicting inputs, partial contracts,
macros, erasure, sharing and a linked program. The counts below sum the
reports. A copied source expression counts once and needs every live
copy proved. The explicit systems retain type abstractions and applications
that the inference systems erase.

| Checker | Full pass | Partial | Fail | Definitions checked | Expressions checked |
| --- | ---: | ---: | ---: | ---: | ---: |
| Simple | 6 | 36 | 30 | 10/78 | 841/1,283 |
| HM | 6 | 36 | 30 | 10/78 | 841/1,283 |
| System F | 2 | 66 | 4 | 0/78 | 316/1,287 |
| System Fω | 3 | 66 | 3 | 1/78 | 321/1,287 |
| Occurrence | 35 | 24 | 13 | 50/78 | 1,083/1,283 |

Compared with HM, 15 partial programs and 14 failing programs now pass.
Seven failures become partial because a valid two-input definition still
has a caller or use the checker cannot justify. Four partial programs
now fail. Three expose incompatible arm results. In the fourth,
[`recUse`](design/occurrence-examples.md#recuseattl), the recursive call
must return a List for the guard to work, yet the body returns Rat.
The checker withdraws evidence that depended on this assumption.
That is the only decrease in expression coverage, from 10/16 to 7/16.
Coverage increased in 48 files and stayed level in 23.

### The five original example files

The released selectors kept their measured verdicts and counts. A fresh
local installation produced these results for `--check=occurrence`.
The examples were checked without running them.

| File | Verdict | Definitions | Expressions | Gaps | Conflicts |
| --- | --- | --- | --- | ---: | ---: |
| [file-round-trip.attl](../examples/file-round-trip.attl) | Fail | 2/2 | 28/32 | 0 | 1 |
| [foundations.attl](../examples/foundations.attl) | Partial | 1/1 | 126/138 | 3 | 0 |
| [hello.attl](../examples/hello.attl) | Full pass | 0/0 | 3/3 | 0 | 0 |
| [http-server.attl](../examples/http-server.attl) | Partial | 3/5 | 134/199 | 9 | 0 |
| [stdout.attl](../examples/stdout.attl) | Full pass | 0/0 | 3/3 | 0 | 0 |

Only the file round trip changes verdict. The guard at 11:13 proves
`unwrap-ok` at 12:38. Now the inner conditional must join the
`(Result Unit)` from `stdout` with `read-result` at 13:12, whose
declared result is `(Result (List Byte))`. Even in the Err arm the
binding retains that type. The checker cannot equate Unit with a
List of bytes. The runtime still propagates the original Err.

## System Fω from source

On `milestone-system-f-omega`, checking each of the same five files
with `--check=system-f-omega` reproduced the System F statuses and
counts below. The reports matched byte for byte after replacing the
`System:` line. Plain `--check` matched `--check=hm` on all five.
These files contain no higher-kinded parameters. See the
[callback comparison](../README.md#keep-the-same-container) for an
example where the two explicit systems differ.

## System F in 0.11.0

The source launcher processed each of the five unchanged files with
`--check=system-f`. No program ran during checking. The existing three
flag spellings produced the same 15 reports and statuses as 0.10.0.

| Example | System F | Definitions | Expressions | Unproved regions | Conflicts |
| --- | --- | --- | --- | ---: | ---: |
| file-round-trip.attl | PARTIAL (2) | 2/2 | 24/32 | 1 | 0 |
| foundations.attl | PARTIAL (2) | 0/1 | 76/138 | 15 | 0 |
| hello.attl | FULL PASS (0) | 0/0 | 3/3 | 0 | 0 |
| http-server.attl | PARTIAL (2) | 1/5 | 65/199 | 40 | 0 |
| stdout.attl | FULL PASS (0) | 0/0 | 3/3 | 0 | 0 |

The examples predate typed parameters. Missing annotations can leave
System F with fewer established expressions than the inference systems.
The [polymorphic parameter example](../README.md#try-system-f-from-source)
shows the reverse result when the program provides explicit type arguments.

## Original inference measurements

Measured from local source `61a87c2ee56c3dd5e74ebf3173f6336f1ce8ff5e`
with corrected Racket CS 9.3 in the isolated implementation container.
These pre-release measurements describe the checker now released in 0.9.0.
The independent review confirmed that all five reports remained identical.
All five tracked public `.attl` examples were analyzed unchanged with
`racket runner/attalambda.rkt --check FILE.attl`. No example was executed to
obtain these results. Commands exited with their reported static status and
empty stderr. Exact logs, example hashes, and machine-readable results are in
`/tmp/attalambda-static-implementation-mmgdshl_/corpus-results.json` and
`step-5.1.log`; the complete human-readable results are retained below.

| Example | Status | Definitions | Expressions | Unproved regions | Conflicts |
| --- | --- | --- | --- | ---: | ---: |
| [file-round-trip.attl](../examples/file-round-trip.attl) | PARTIAL (2) | 2/2 (100.0%) | 24/32 (75.0%) | 1 | 0 |
| [foundations.attl](../examples/foundations.attl) | PARTIAL (2) | 1/1 (100.0%) | 126/138 (91.3%) | 3 | 0 |
| [hello.attl](../examples/hello.attl) | FULL PASS (0) | 0/0 (n/a) | 3/3 (100.0%) | 0 | 0 |
| [http-server.attl](../examples/http-server.attl) | PARTIAL (2) | 3/5 (60.0%) | 134/199 (67.3%) | 9 | 0 |
| [stdout.attl](../examples/stdout.attl) | FULL PASS (0) | 0/0 (n/a) | 3/3 (100.0%) | 0 | 0 |

The two greeting programs establish all obligations. The other three examples
have the limitations fixed before implementation, with no definite type
conflicts. `foundations.attl` unwraps three represented arithmetic Results;
V1 does not prove their variants. `file-round-trip.attl` guards its unwrap with
`is-ok`, but V1 deliberately performs no variant refinement. Its two String
definitions are complete while the whole file remains partial.

`http-server.attl` leaves two definitions incomplete: `nat-to-decimal` unwraps
division, and `close-listener` uses a numerically constrained TCP wrapper. Its
top-level expression also uses TCP listen, unwrap, three List accesses, an
injected HTTP host factory, and raw host. The precise locations and all nine
primary reasons follow. Independent `decimal-digit`, `force-result`, and
`handler` contracts remain established. These are accepted V1 limits, not
permission to rewrite the examples, invent refinements, or claim whole-file
success from complete declarations alone.

The earlier [seed pilot](static-checking-pilot.md) remains historical. Its 18
fixed fixtures still meet their expectations with the complete inventory; the
25-case combined fixture set also covers C01–C18 (both divergent C05 forms) and
the complete specification Section 3.2 example. They pass through the backend
and real CLI in the Phase 4 checkpoint. Command faults/non-execution/C19–C22 are
covered separately. There is no arbitrary corpus percentage target.

Coverage counts discharged source obligations, not execution safety or tests.
The [contract inventory](static-checking-contracts.md) is a trusted basis; these
checks do not infer or formally verify library/runtime implementations. Ordinary
execution remains available for partial files. No claim of termination or
successful external operations follows from a complete type.

## Measured under `--check=simple` (0.10.0)

Measured from local source `023a110` (branch `milestone-10-comparable-checkers`)
with corrected Racket CS 9.3 in the isolated container, over the same five
unchanged example files (same SHA-256 values as below). The `hm` table above
remains the 0.9.0 record; under `--check` on this revision every report is
identical to it apart from the added `System: hm` line.

| Example | Status | Definitions | Expressions | Unproved regions | Conflicts |
| --- | --- | --- | --- | ---: | ---: |
| [file-round-trip.attl](../examples/file-round-trip.attl) | PARTIAL (2) | 2/2 (100.0%) | 24/32 (75.0%) | 1 | 0 |
| [foundations.attl](../examples/foundations.attl) | PARTIAL (2) | 1/1 (100.0%) | 126/138 (91.3%) | 3 | 0 |
| [hello.attl](../examples/hello.attl) | FULL PASS (0) | 0/0 (n/a) | 3/3 (100.0%) | 0 | 0 |
| [http-server.attl](../examples/http-server.attl) | PARTIAL (2) | 3/5 (60.0%) | 134/199 (67.3%) | 9 | 0 |
| [stdout.attl](../examples/stdout.attl) | FULL PASS (0) | 0/0 (n/a) | 3/3 (100.0%) | 0 | 0 |

No example reuses a definition at two types, so verdicts, counts, statuses,
diagnostics, and locations are identical under both systems. The only textual
differences are `System: simple` on line 3 and one signature in
`http-server.attl`: `force-result : Result(a) -> (Result(a) -> b) -> b`
instead of `forall a:data b. Result(a) -> (Result(a) -> b) -> b`, because its
only use sits in an unproved region that never fixes the variables, so they
remain open letters under the monomorphic system.

## file-round-trip.attl

Source SHA-256: `6d93711e3a96fe2372a2037a33d42592a1380dd8d9e56a50e7ac30213a998ba4`.

```text
Static type check: PARTIAL
Scope: examples/file-round-trip.attl; all source definitions and expressions
Definitions: 2/2 fully checked (100.0%)
Expressions: 24/32 fully checked (75.0%)
Unproved regions: 1
Type conflicts: 0

Inferred definitions:
  path : String
  contents : String

Diagnostics:
examples/file-round-trip.attl:12:38 [UNREPRESENTED_ERROR_ALTERNATIVE]
  WrongResultVariant may return Error; V1 does not refine Result variants.
```

## foundations.attl

Source SHA-256: `bb14118a1fcda1fb96b1d1a4bb0029e5f450d0f84141f9f85eebdb0d3040e908`.

```text
Static type check: PARTIAL
Scope: examples/foundations.attl; all source definitions and expressions
Definitions: 1/1 fully checked (100.0%)
Expressions: 126/138 fully checked (91.3%)
Unproved regions: 3
Type conflicts: 0

Inferred definitions:
  show : String -> Bool -> Result(Unit)

Diagnostics:
examples/foundations.attl:12:28 [UNREPRESENTED_ERROR_ALTERNATIVE]
  WrongResultVariant may return Error; V1 does not refine Result variants.
examples/foundations.attl:13:19 [UNREPRESENTED_ERROR_ALTERNATIVE]
  WrongResultVariant may return Error; V1 does not refine Result variants.
examples/foundations.attl:14:28 [UNREPRESENTED_ERROR_ALTERNATIVE]
  WrongResultVariant may return Error; V1 does not refine Result variants.
```

## hello.attl

Source SHA-256: `1f3cfbadbd4a2dcf6e6245af8e4b414f31442f7299f52c32d927a7c9dcb20ae4`.

```text
Static type check: FULL PASS
Scope: examples/hello.attl; all source definitions and expressions
Definitions: 0/0 fully checked (n/a)
Expressions: 3/3 fully checked (100.0%)
Unproved regions: 0
Type conflicts: 0
```

## http-server.attl

Source SHA-256: `2934b61dab540ffe5bd48a4494b8bbede86ae9a9dc524ee4389c812a14b78e42`.

```text
Static type check: PARTIAL
Scope: examples/http-server.attl; all source definitions and expressions
Definitions: 3/5 fully checked (60.0%)
Expressions: 134/199 fully checked (67.3%)
Unproved regions: 9
Type conflicts: 0

Inferred definitions:
  decimal-digit : Rat -> Char
  force-result : forall a:data b. Result(a) -> (Result(a) -> b) -> b
  handler : String -> Result(String)

Diagnostics:
examples/http-server.attl:30:30 [UNREPRESENTED_ERROR_ALTERNATIVE] in nat-to-decimal
  WrongResultVariant may return Error; V1 does not refine Result variants.
examples/http-server.attl:42:23 [UNREPRESENTED_ERROR_ALTERNATIVE] in close-listener
  Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error.
examples/http-server.attl:55:22 [UNREPRESENTED_ERROR_ALTERNATIVE]
  Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error.
examples/http-server.attl:57:32 [UNREPRESENTED_ERROR_ALTERNATIVE]
  WrongResultVariant may return Error; V1 does not refine Result variants.
examples/http-server.attl:58:25 [UNREPRESENTED_ERROR_ALTERNATIVE]
  An empty List returns Error; V1 has no nonempty refinement.
examples/http-server.attl:59:23 [UNREPRESENTED_ERROR_ALTERNATIVE]
  An empty List returns Error; V1 has no nonempty refinement.
examples/http-server.attl:59:29 [UNREPRESENTED_ERROR_ALTERNATIVE]
  An empty List returns Error; V1 has no nonempty refinement.
examples/http-server.attl:68:21 [UNSUPPORTED_CONTRACT]
  anonymous lambda at examples/http-server.attl:65:13 (source span 351 characters)
  The injected host protocol is outside V1; numeric listener/read limits can also return Error.
examples/http-server.attl:68:41 [UNSUPPORTED_CONTRACT]
  anonymous lambda at examples/http-server.attl:65:13 (source span 351 characters)
  Raw host uses an operation-dispatched request protocol; V1 establishes no result contract.

Incomplete definitions (one reason path each):
  nat-to-decimal: [UNREPRESENTED_ERROR_ALTERNATIVE] at examples/http-server.attl:30:30
  close-listener: [UNREPRESENTED_ERROR_ALTERNATIVE] at examples/http-server.attl:42:23

Dependent top-level expressions:
  examples/http-server.attl:55:0 depends on nat-to-decimal: [UNREPRESENTED_ERROR_ALTERNATIVE] at examples/http-server.attl:30:30
```

## stdout.attl

Source SHA-256: `1f3cfbadbd4a2dcf6e6245af8e4b414f31442f7299f52c32d927a7c9dcb20ae4`.

```text
Static type check: FULL PASS
Scope: examples/stdout.attl; all source definitions and expressions
Definitions: 0/0 fully checked (n/a)
Expressions: 3/3 fully checked (100.0%)
Unproved regions: 0
Type conflicts: 0
```
