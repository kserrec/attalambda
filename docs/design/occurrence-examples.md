# Occurrence typing examples

The [design](occurrence-typing.md) explains the proposed rules. These
examples separate observed results in **0.12.0** from predictions for
the fifth checker. Run and check the very same source. For example,
save [first.attl](#firstattl) and use the 0.12.0 Linux executable.

```sh
attalambda first.attl
attalambda --check=hm first.attl
```

## Reading the results

These 72 programs use 73 source files. The linked program uses two.
We extracted the files below and replayed them from source at `3a92792`.
All 72 outputs matched the Linux release. All 288 verdicts and pairs
of coverage counts from the [comparison tool](learning-tools.md) agreed
with the individual release reports.

Each program was run and checked with `--check=simple`, `--check=hm`,
`--check=system-f`, `--check=system-f-omega` and plain `--check`. The
last had the same exit status and byte-for-byte report as HM. All runs
exited 0, even those printing an Error. Standard error was empty throughout. The command line for [linked](#clientattl) ends with
`--program client.attl choices.attl` in every mode. Only [shared](#sharedattl)
and [reads](#readsattl) receive standard input, the lines `first` and
`second`, each terminated by a line feed.

- The output column records the exact printed characters with `\n` for
  a line feed and `\\` for a literal backslash. Quotes belong to the output.
  There is no implicit trailing newline.
- Each measured checker entry gives the verdict, checked definitions
  and checked expressions. FULL PASS exits 0, FAIL exits 1 and PARTIAL
  exits 2. A shared entry means these measurements agree. Type displays
  can differ between the two modes.
- Only the final column is a prediction. Read it alongside the
  [reported diagnostics](#released-diagnostics). A partial judgment
  retains a specific gap even when this particular run succeeds.

## The 18 comparisons and the macro

| File | Output | Simple and HM | F and Fω | Proposed occurrence verdict and reason |
| --- | --- | --- | --- | --- |
| [sum](#sumattl) | `6` | PARTIAL · 0/1 · 13/24 | PARTIAL · 0/1 · 7/24 | **FULL PASS**. Each recursive step tests its own List. Only a nonempty List reaches either access. |
| [cases](#casesattl) | `6` | FULL PASS · 1/1 · 19/19 | PARTIAL · 0/1 · 6/19 | **FULL PASS**. The List eliminator already passes HM. The callback runs once per element. |
| [div](#divattl) | `3` | PARTIAL · 0/1 · 11/17 | PARTIAL · 0/1 · 6/17 | **FULL PASS**. Division succeeds. The Ok arm extracts a Rat. |
| [first](#firstattl) | `7` | PARTIAL · 0/1 · 9/15 | PARTIAL · 0/1 · 4/15 | **FULL PASS**. Only the nonempty arm takes the head. |
| [bare](#bareattl) | `7` | PARTIAL · 0/1 · 4/9 | PARTIAL · 0/1 · 2/9 | **PARTIAL**. One successful run cannot establish that every input has a head. |
| [rev](#revattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | PARTIAL · 0/1 · 8/14 | PARTIAL · 0/1 · 2/14 | **FAIL**. The empty arm produces Error. The other produces Rat. |
| [otherList](#otherlistattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | PARTIAL · 0/1 · 10/16 | PARTIAL · 0/1 · 4/16 | **PARTIAL**. Testing the first List establishes nothing about the second. |
| [tail](#tailattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | PARTIAL · 0/1 · 9/17 | PARTIAL · 0/1 · 4/17 | **PARTIAL**. The tail access is safe. Its result may be empty. |
| [handled](#handledattl) | `"ERROR(EMPTY-LIST\\n  -> head(result))"` | PARTIAL · 0/1 · 9/16 | PARTIAL · 0/1 · 3/16 | **FULL PASS**. The empty arm converts its known Error to String. Both arms return String. |
| [revguard](#revguardattl) | `0` | PARTIAL · 0/1 · 11/17 | PARTIAL · 0/1 · 6/17 | **FULL PASS**. Division by zero selects the Err arm and skips the unwrap. |
| [process](#processattl) | `103` | FAIL · 0/1 · 17/25 | PARTIAL · 0/1 · 7/25 | **FULL PASS**. The number takes the false arm. The List takes the true arm. Both return Rat. |
| [untyped](#untypedattl) | No output | FAIL · 0/1 · 10/12 | PARTIAL · 0/1 · 2/12 | **FULL PASS**. No call contributes to the inferred inputs. No body is demanded. |
| [direct](#directattl) | No output | FAIL · 0/1 · 15/21 | PARTIAL · 0/1 · 7/21 | **FULL PASS**. Both applications check even without a print. |
| [swap](#swapattl) | `ERROR(len(arg1 expected LIST got RAT))ERROR(mult(arg1 expected RAT got LIST))` | FAIL · 0/1 · 17/25 | PARTIAL · 0/1 · 7/25 | **FAIL**. The positive arm requires Rat and the negative arm requires List. Report both. |
| [other](#otherattl) | `ERROR(mult(arg1 expected RAT got BOOL))` | FAIL · 0/1 · 12/17 | PARTIAL · 0/1 · 3/17 | **FAIL**. Bool selects neither accepted input. Reject the argument. |
| [listbool](#listboolattl) | `2` | FAIL · 0/1 · 14/19 | PARTIAL · 0/1 · 5/19 | **FULL PASS**. Length accepts any one supported element type. |
| [unguardedDomain](#unguardeddomainattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | FAIL · 0/1 · 10/17 | PARTIAL · 0/1 · 2/17 | **PARTIAL**. A List input is required but emptiness is unknown. Preserve the head gap. |
| [calleeGap](#calleegapattl) | `4` | FAIL · 0/1 · 13/20 | PARTIAL · 0/1 · 4/20 | **PARTIAL**. The call depends on a head whose result is unproved. |
| [guardscope](#guardscopeattl) | `4` | PARTIAL · 0/1 · 5/11 | PARTIAL · 0/1 · 2/11 | **PARTIAL**. Prove copy 7. Preserve the gap at copy 11 and at the original source position. |

## Scope, element types and shared constraints

| File | Output | Simple and HM | F and Fω | Proposed occurrence verdict and reason |
| --- | --- | --- | --- | --- |
| [shadow](#shadowattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | PARTIAL · 0/1 · 10/17 | PARTIAL · 0/1 · 4/17 | **PARTIAL**. The inner binding has a different identity. |
| [different](#differentattl) | `ERROR(WRONG-RESULT-VARIANT\n  -> unwrap-ok(result))` | PARTIAL · 0/1 · 15/21 | PARTIAL · 0/1 · 10/21 | **PARTIAL**. The guard concerns the first Result. The second is Err. |
| [closure](#closureattl) | `7` | PARTIAL · 0/1 · 11/19 | PARTIAL · 0/1 · 3/19 | **FULL PASS**. The selected closure retains the tested value and reads it when applied. |
| [mixed](#mixedattl) | `7` | PARTIAL · 0/1 · 9/17 | PARTIAL · 0/1 · 2/17 | **PARTIAL**. Both accesses have evidence. Matching the data variable with Error exceeds its data domain. |
| [specific](#specificattl) | `ERROR(mult(arg1 expected RAT got BOOL))` | FAIL · 0/1 · 19/28 | PARTIAL · 0/1 · 9/28 | **FAIL**. The List arm doubles an element. Bool conflicts with Rat at the call. |
| [specificRat](#specificratattl) | `6` | FAIL · 0/1 · 18/27 | PARTIAL · 0/1 · 8/27 | **FULL PASS**. The inner guard proves nonemptiness and the element meets the Rat requirement. |
| [pendingL](#pendinglattl) | `6` | FAIL · 0/2 · 17/26 | PARTIAL · 0/2 · 6/26 | **FULL PASS**. Multiplication independently fixes the parameter to Rat before generalization. |
| [pendingR](#pendingrattl) | `6` | FAIL · 0/2 · 18/26 | PARTIAL · 0/2 · 6/26 | **FULL PASS**. Reordering the addends leaves the same constraint. |
| [unsafeCapture](#unsafecaptureattl) | `6` | FAIL · 0/1 · 18/27 | PARTIAL · 0/1 · 4/27 | **FAIL**. The captured variable would need to be both a List and a Rat. Only the numeric arm runs. |
| [ambig](#ambigattl) | `ERROR(mult(arg1 expected RAT got BOOL))` | FAIL · 0/2 · 13/20 | PARTIAL · 0/2 · 3/20 | **PARTIAL**. The wrapper has no independent input tag. A later Boolean call cannot complete its definition. |
| [alias](#aliasattl) | `ERROR(mult(arg1 expected RAT got BOOL))` | FAIL · 0/2 · 12/18 | PARTIAL · 0/2 · 3/18 | **PARTIAL**. A bare two-case function cannot supply an ordinary HM signature to the alias. |
| [unneeded](#unneededattl) | `0` | FULL PASS · 1/1 · 12/12 | PARTIAL · 0/1 · 4/12 | **FULL PASS**. Both arms are literals. The input remains any supported data value. |
| [typeMismatch](#typemismatchattl) | `10` | FAIL · 0/1 · 12/17 | PARTIAL · 0/1 · 3/17 | **FAIL**. Both input cases fit but the results Bool and Rat conflict. |
| [guardedCond](#guardedcondattl) | `7` | PARTIAL · 0/1 · 8/14 | PARTIAL · 0/1 · 3/14 | **FULL PASS**. The generated conditional supplies the same evidence as a direct test. |
| [recUse](#recuseattl) | `1` | PARTIAL · 0/1 · 10/16 | PARTIAL · 0/1 · 5/16 | **FAIL**. The recursive result must be a List but the body returns Rat. Retract the dependent head proof. The call never runs. |
| [withError](#witherrorattl) | `"ok"` | PARTIAL · 0/1 · 10/17 | PARTIAL · 0/1 · 5/17 | **FULL PASS**. Both arms return String. The nonempty path skips error conversion. |

## Demand, aliases and branch selection

| File | Output | Simple and HM | F and Fω | Proposed occurrence verdict and reason |
| --- | --- | --- | --- | --- |
| [shared](#sharedattl) | `SOME("first")` | PARTIAL · 0/0 · 10/15 | PARTIAL · 0/0 · 7/15 | **FULL PASS**. One read produces Ok. The same Result yields the first line. |
| [reads](#readsattl) | `SOME("second")` | PARTIAL · 0/0 · 11/15 | PARTIAL · 0/0 · 8/15 | **PARTIAL**. The guard consumes the first line and the unwrap consumes a separate Result from the second. |
| [unselected](#unselectedattl) | `9` | PARTIAL · 1/2 · 14/20 | PARTIAL · 0/2 · 3/20 | **FULL PASS**. The empty arm could diverge. It is typed but skipped on this input. |
| [predicate](#predicateattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | PARTIAL · 1/2 · 9/15 | PARTIAL · 0/2 · 3/15 | **PARTIAL**. The user predicate always returns false. It supplies no List fact. |
| [shadowIf](#shadowifattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | PARTIAL · 1/2 · 9/15 | PARTIAL · 0/2 · 1/15 | **PARTIAL**. The user conditional always chooses its final argument. |
| [partialIf](#partialifattl) | `7` | PARTIAL · 0/1 · 11/18 | PARTIAL · 0/1 · 3/18 | **PARTIAL**. The stored conditional lacks a direct test at the branch applications. |
| [curried](#curriedattl) | `7` | PARTIAL · 0/1 · 11/17 | PARTIAL · 0/1 · 4/17 | **FULL PASS**. The same three unary applications form one complete conditional. |
| [headAlias](#headaliasattl) | `7` | PARTIAL · 0/2 · 9/16 | PARTIAL · 0/2 · 4/16 | **PARTIAL**. The bare head in the alias retains its partial contract. |
| [varAlias](#varaliasattl) | `7` | PARTIAL · 0/1 · 10/17 | PARTIAL · 0/1 · 4/17 | **PARTIAL**. The test and use refer to different bindings, even when they share a value. |
| [predicateAlias](#predicatealiasattl) | `7` | PARTIAL · 1/2 · 10/16 | PARTIAL · 0/2 · 4/16 | **PARTIAL**. A predicate stored under a new binding supplies no branch fact. |
| [dead](#deadattl) | `1` | PARTIAL · 0/1 · 14/21 | PARTIAL · 0/1 · 6/21 | **PARTIAL**. The inner empty path contradicts the outer fact. Keep the access unproved. |
| [rawFalse](#rawfalseattl) | `0` | FAIL · 1/1 · 12/14 | PARTIAL · 0/1 · 3/14 | **FAIL**. Only the List arm constrains the input. HM fallback requires List and rejects Bool despite the zero result. |
| [same](#sameattl) | `1` | FULL PASS · 1/1 · 17/17 | PARTIAL · 0/1 · 2/17 | **FULL PASS**. Both arms demand the same List type. Ordinary HM applies. |
| [failResult](#failresultattl) | `ERROR(WRONG-RESULT-VARIANT\n  -> unwrap-ok(result))` | PARTIAL · 0/1 · 11/17 | PARTIAL · 0/1 · 6/17 | **FAIL**. An unwrap on Err yields Error, incompatible with the other arm’s Rat. |
| [handledResult](#handledresultattl) | `"ERROR(WRONG-RESULT-VARIANT\\n  -> unwrap-ok(result))"` | PARTIAL · 0/1 · 12/19 | PARTIAL · 0/1 · 7/19 | **FULL PASS**. The selected arm converts the wrong-variant Error to String. |

## Calls and erasure

| File | Output | Simple and HM | F and Fω | Proposed occurrence verdict and reason |
| --- | --- | --- | --- | --- |
| [moreCalls](#morecallsattl) | `0110` | FAIL · 0/1 · 17/28 | PARTIAL · 0/1 · 5/28 | **FULL PASS**. Fresh instantiation at each call permits an empty List, a List of Bool and a Rat. |
| [string](#stringattl) | `ERROR(mult(arg1 expected RAT got STRING))` | FAIL · 0/1 · 12/17 | PARTIAL · 0/1 · 3/17 | **FAIL**. String has its own tag even though its payload represents characters. |
| [mixedInputs](#mixedinputsattl) | `2` | FAIL · 0/1 · 13/19 | FAIL · 0/1 · 4/19 | **FAIL**. The List violates the homogeneous element equation even though length returns two. |
| [forwarded](#forwardedattl) | `6` | FAIL · 0/2 · 15/23 | PARTIAL · 0/2 · 4/23 | **FULL PASS**. Resolve the forward definition first. Addition independently constrains the parameter. |
| [badCall](#badcallattl) | `ERROR(DIVIDE-BY-ZERO\n  -> if(arg1 expected BOOL))` | FAIL · 0/1 · 17/22 | PARTIAL · 0/1 · 8/22 | **PARTIAL**. An incoming Error lies outside the data restriction. The conditional propagates it. |
| [nested](#nestedattl) | `2` | FAIL · 0/1 · 13/20 | PARTIAL · 0/1 · 4/20 | **FULL PASS**. The inner call establishes Rat before the outer call selects its numeric case. |
| [otherTag](#othertagattl) | `1` | FAIL · 0/1 · 13/18 | PARTIAL · 0/1 · 4/18 | **FULL PASS**. The inner condition requires Bool, giving a List or Bool input. |
| [laterIssue](#laterissueattl) | `7` | FAIL · 0/1 · 12/21 | FAIL · 0/1 · 6/21 | **FAIL**. Keep the Boolean addition conflict and the unproved second access. Only the latter runs. |
| [erase](#eraseattl) | `7` | PARTIAL · 0/1 · 9/16 | PARTIAL · 0/1 · 4/18 | **FULL PASS**. Erase type abstraction, annotation and application. The surviving List guard proves the access. |
| [identity](#identityattl) | `7` | FULL PASS · 1/1 · 4/4 | F FAIL · 0/1 · 1/6<br>Fω FULL PASS · 1/1 · 6/6 | **FULL PASS**. Erasure leaves a constant and its print. F rejects the kind syntax, Fω accepts it. |

## Further checks on expansion, binding and libraries

| File | Output | Simple and HM | F and Fω | Proposed occurrence verdict and reason |
| --- | --- | --- | --- | --- |
| [emptyTail](#emptytailattl) | `ERROR(EMPTY-LIST\n  -> tail(result))` | PARTIAL · 0/1 · 8/14 | PARTIAL · 0/1 · 0/14 | **FAIL**. The known Error from tail cannot match the List returned by the other arm. |
| [guardGap](#guardgapattl) | `ERROR(EMPTY-LIST\n  -> tail(result)\n  -> is-nil(arg1 expected LIST)\n  -> if(arg1 expected BOOL))` | PARTIAL · 0/0 · 5/15 | PARTIAL · 0/0 · 2/15 | **PARTIAL**. The initializer can return Error. The test never supplies a usable nonempty fact. |
| [discarded](#discardedattl) | `1` | FULL PASS · 0/0 · 3/3 | FULL PASS · 0/0 · 3/3 | **FULL PASS**. Expansion discards the access. It contributes no live obligation. |
| [quoted](#quotedattl) | `[SYMBOL("head"), SYMBOL("xs")]` | FULL PASS · 0/0 · 3/3 | FULL PASS · 0/0 · 3/3 | **FULL PASS**. The printed symbols are data. No head is applied. |
| [active](#activeattl) | `[7]` | PARTIAL · 0/1 · 10/17 | PARTIAL · 0/1 · 5/17 | **FULL PASS**. An active unquote evaluates its head in the guarded arm. |
| [local](#localattl) | `7` | FAIL · 0/0 · 15/25 | PARTIAL · 0/0 · 6/25 | **FULL PASS**. The locally bound lambda meets the same rule at two direct calls. |
| [asFunction](#asfunctionattl) | `4` | FAIL · 1/2 · 15/20 | PARTIAL · 0/2 · 3/20 | **PARTIAL**. Passing the two-case function to an ordinary parameter exceeds the direct-call rule. |
| [functionInput](#functioninputattl) | `1` | FAIL · 0/2 · 15/20 | PARTIAL · 0/2 · 5/20 | **PARTIAL**. An untagged function is outside the data domain. The body is checked even though it never runs. |
| [typedBad](#typedbadattl) | `7` | PARTIAL · 0/1 · 9/15 | FAIL · 0/1 · 6/15 | **FULL PASS**. The inference checker erases the Bool annotation. The explicit systems find a conflict there. |
| [captured](#capturedattl) | `ERROR(EMPTY-LIST\n  -> head(result))` | PARTIAL · 0/1 · 11/19 | PARTIAL · 0/1 · 3/19 | **PARTIAL**. The closure takes the head of its own argument. The guard tested a different value. |
| [macroGuard](#macroguardattl) | `103` | FAIL · 0/1 · 8/15 | PARTIAL · 0/1 · 5/15 | **FULL PASS**. The expanded test and both operations refer to the same parameter. Its two inputs match process. |
| [linked](#clientattl) | `210` | FAIL · 0/1 · 16/24 | PARTIAL · 0/1 · 6/24 | **FULL PASS**. The imported rename preserves the definition identity. Both calls use its inferred signature. |

## Released diagnostics

These are the primary diagnostic codes and source positions, grouped
by code. Lines start at 1 and columns at 0. A suffix such as `#7` identifies
an expansion occurrence, even when two copies share a written position.
For the linked example each position includes the module. An em dash
means there was no primary diagnostic. The table omits repeated
dependency paths and explanatory prose.

| Label | Diagnostic code |
| --- | --- |
| conflict | `TYPE_CONFLICT` |
| domain | `UNSUPPORTED_DATA_DOMAIN` |
| Error | `UNREPRESENTED_ERROR_ALTERNATIVE` |
| annotation | `MISSING_ANNOTATION` |
| type argument | `MISSING_TYPE_ARGUMENT` |

| File | Simple and HM | F and Fω |
| --- | --- | --- |
| [sum](#sumattl) | Error 5:12, 5:27 | annotation 2:5, 2:9<br>type argument 3:7, 5:12, 5:27, 6:1<br>Error 5:12, 5:27 |
| [cases](#casesattl) | — | annotation 2:5, 2:9, 3:25, 3:27<br>type argument 3:3, 4:1 |
| [div](#divattl) | Error 3:17 | annotation 2:11<br>type argument 3:7, 3:17, 4:1<br>Error 3:17 |
| [first](#firstattl) | Error 3:21 | annotation 2:19<br>type argument 3:7, 3:21, 4:1<br>Error 3:21 |
| [bare](#bareattl) | Error 2:17 | annotation 2:11<br>Error 2:17<br>type argument 2:17, 3:1 |
| [rev](#revattl) | Error 2:33 | annotation 2:11<br>type argument 2:21, 2:33, 3:1, 3:14<br>Error 2:33 |
| [otherList](#otherlistattl) | Error 2:38 | annotation 2:11, 2:14<br>type argument 2:24, 2:38, 3:1, 3:23<br>Error 2:38 |
| [tail](#tailattl) | Error 2:36, 2:42 | annotation 2:12<br>type argument 2:22, 2:36, 2:42, 3:1<br>Error 2:36, 2:42 |
| [handled](#handledattl) | Error 2:53 | annotation 2:14<br>type argument 2:24, 2:53, 3:1, 3:17<br>Error 2:53 |
| [revguard](#revguardattl) | Error 2:33 | annotation 2:11<br>type argument 2:20, 2:33, 3:1<br>Error 2:33 |
| [process](#processattl) | conflict 5:12, 6:16 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1, 7:1 |
| [untyped](#untypedattl) | conflict 5:12 | annotation 2:13<br>type argument 3:3, 3:7, 4:7 |
| [direct](#directattl) | conflict 5:12, 6:9 | annotation 2:13<br>type argument 3:3, 3:7, 4:7 |
| [swap](#swapattl) | conflict 5:11, 7:16 | annotation 2:13<br>type argument 3:3, 3:7, 5:7, 6:1, 7:1 |
| [other](#otherattl) | conflict 5:12, 6:16 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1 |
| [listbool](#listboolattl) | conflict 5:12 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1 |
| [unguardedDomain](#unguardeddomainattl) | Error 2:28<br>conflict 2:42 | annotation 2:7<br>type argument 2:12, 2:16, 2:28, 3:1, 3:10<br>Error 2:28 |
| [calleeGap](#calleegapattl) | conflict 5:12<br>Error 6:17 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1<br>Error 6:17 |
| [guardscope](#guardscopeattl) | Error 3:27#7, 3:27#11 | type argument 2:57#3, 3:27#7, 3:27#11, 4:1<br>annotation 3:12<br>Error 3:27#7, 3:27#11 |
| [shadow](#shadowattl) | Error 2:54 | annotation 2:11<br>type argument 2:21, 2:44, 2:54, 3:1<br>Error 2:54 |
| [different](#differentattl) | Error 2:32 | annotation 2:11, 2:13<br>type argument 2:22, 2:32, 3:1<br>Error 2:32 |
| [closure](#closureattl) | Error 2:59 | annotation 2:10, 2:40, 2:55<br>type argument 2:16, 2:20, 2:59, 3:1<br>Error 2:59 |
| [mixed](#mixedattl) | Error 2:32, 2:42 | annotation 2:10<br>type argument 2:16, 2:20, 2:32, 2:42, 3:1<br>Error 2:32, 2:42 |
| [specific](#specificattl) | Error 2:55<br>conflict 2:73 | annotation 2:11<br>type argument 2:16, 2:20, 2:36, 2:55, 3:1<br>Error 2:55 |
| [specificRat](#specificratattl) | Error 2:55<br>conflict 2:73 | annotation 2:11<br>type argument 2:16, 2:20, 2:36, 2:55, 3:1<br>Error 2:55 |
| [pendingL](#pendinglattl) | conflict 5:12, 6:39, 7:15 | annotation 2:13, 6:12<br>type argument 3:3, 3:7, 4:7, 7:1 |
| [pendingR](#pendingrattl) | conflict 5:12, 6:41 | annotation 2:13, 6:12<br>type argument 3:3, 3:7, 4:7, 7:1 |
| [unsafeCapture](#unsafecaptureattl) | conflict 2:82, 2:84, 2:94, 3:16 | annotation 2:13, 2:35<br>type argument 2:39, 2:43, 2:60, 2:68, 3:1 |
| [ambig](#ambigattl) | conflict 5:12, 7:14 | annotation 2:13, 6:11<br>type argument 3:3, 3:7, 4:7, 7:1 |
| [alias](#aliasattl) | conflict 5:12, 7:14 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 7:1 |
| [unneeded](#unneededattl) | — | annotation 2:10<br>type argument 2:19, 3:1 |
| [typeMismatch](#typemismatchattl) | conflict 2:44, 3:10 | annotation 2:7<br>type argument 2:12, 2:16, 2:28, 3:1 |
| [guardedCond](#guardedcondattl) | Error 2:45 | annotation 2:11<br>type argument 2:24, 2:45, 3:1<br>Error 2:45 |
| [recUse](#recuseattl) | Error 2:52 | annotation 2:5, 2:9<br>type argument 2:38, 2:52<br>Error 2:52 |
| [withError](#witherrorattl) | Error 2:50 | annotation 2:11<br>type argument 2:21, 2:50, 3:1<br>Error 2:50 |
| [shared](#sharedattl) | Error 2:50 | type argument 2:29, 2:36, 2:63<br>Error 2:50 |
| [reads](#readsattl) | Error 2:37 | type argument 2:1, 2:8, 2:65<br>Error 2:37 |
| [unselected](#unselectedattl) | Error 3:38 | annotation 2:5, 2:10, 3:7<br>type argument 3:13, 3:17, 3:38, 4:1<br>Error 3:38 |
| [predicate](#predicateattl) | Error 3:35 | annotation 2:12, 3:11<br>Error 3:35<br>type argument 3:35, 4:1, 4:14 |
| [shadowIf](#shadowifattl) | Error 3:35 | annotation 2:8, 2:10, 2:12, 3:11<br>type argument 3:21, 3:35, 4:1, 4:14<br>Error 3:35 |
| [partialIf](#partialifattl) | Error 2:60 | annotation 2:11<br>type argument 2:31, 2:35, 2:60, 3:1<br>Error 2:60 |
| [curried](#curriedattl) | Error 2:39 | annotation 2:11<br>type argument 2:23, 2:39, 3:1<br>Error 2:39 |
| [headAlias](#headaliasattl) | Error 2:9 | Error 2:9<br>type argument 2:9, 3:21, 4:1<br>annotation 3:11 |
| [varAlias](#varaliasattl) | Error 2:50 | annotation 2:11<br>type argument 2:36, 2:50, 3:1<br>Error 2:50 |
| [predicateAlias](#predicatealiasattl) | Error 3:34 | type argument 2:13, 3:34, 4:1<br>annotation 3:11<br>Error 3:34 |
| [dead](#deadattl) | Error 2:51 | annotation 2:11<br>type argument 2:21, 2:39, 2:51, 3:1<br>Error 2:51 |
| [rawFalse](#rawfalseattl) | conflict 3:10 | annotation 2:7<br>type argument 2:16, 2:28, 3:1 |
| [same](#sameattl) | — | annotation 2:7<br>type argument 2:12, 2:16, 2:28, 2:36, 3:1 |
| [failResult](#failresultattl) | Error 2:27 | annotation 2:7<br>type argument 2:16, 2:27, 3:1<br>Error 2:27 |
| [handledResult](#handledresultattl) | Error 2:44 | annotation 2:7<br>type argument 2:16, 2:44, 3:1<br>Error 2:44 |
| [moreCalls](#morecallsattl) | conflict 5:12, 8:16 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1, 6:16, 7:1, 8:1 |
| [string](#stringattl) | conflict 5:12, 6:16 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1 |
| [mixedInputs](#mixedinputsattl) | conflict 5:12, 6:16 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1<br>conflict 6:24 |
| [forwarded](#forwardedattl) | conflict 2:33, 6:12, 7:15 | annotation 2:12, 3:13<br>type argument 4:3, 4:7, 5:7, 7:1 |
| [badCall](#badcallattl) | conflict 5:12, 6:16 | annotation 2:13<br>type argument 3:3, 3:7, 4:7, 6:1 |
| [nested](#nestedattl) | conflict 2:41 | annotation 2:7<br>type argument 2:12, 2:16, 2:28, 3:1 |
| [otherTag](#othertagattl) | conflict 2:39, 3:10 | annotation 2:7<br>type argument 2:12, 2:16, 2:28, 3:1 |
| [laterIssue](#laterissueattl) | conflict 2:33<br>Error 2:42, 2:48 | annotation 2:7<br>type argument 2:13, 2:17, 2:42, 2:48, 3:1<br>conflict 2:33<br>Error 2:42, 2:48 |
| [erase](#eraseattl) | Error 2:75 | domain 2:51<br>type argument 2:61, 2:75, 3:1<br>Error 2:75 |
| [identity](#identityattl) | — | F conflict 2:27, 3:25<br>type argument 3:1<br>Fω — |
| [emptyTail](#emptytailattl) | Error 2:32 | annotation 2:10<br>type argument 2:16, 2:20, 2:32, 3:1, 3:13<br>Error 2:32 |
| [guardGap](#guardgapattl) | Error 2:11, 2:52 | Error 2:11, 2:52<br>type argument 2:11, 2:16, 2:27, 2:38, 2:52 |
| [discarded](#discardedattl) | — | — |
| [quoted](#quotedattl) | — | — |
| [active](#activeattl) | Error 2:64 | annotation 2:11<br>type argument 2:21, 2:64, 3:1<br>Error 2:64 |
| [local](#localattl) | conflict 2:51, 3:17 | annotation 2:18<br>type argument 2:22, 2:26, 2:38, 3:3 |
| [asFunction](#asfunctionattl) | conflict 5:12, 7:14 | annotation 2:13, 6:11<br>type argument 3:3, 3:7, 4:7, 7:1 |
| [functionInput](#functioninputattl) | conflict 5:12, 6:35 | annotation 2:13, 6:23, 6:44<br>type argument 3:3, 3:7, 4:7 |
| [typedBad](#typedbadattl) | Error 2:44 | type argument 2:30, 2:44, 3:1<br>conflict 2:37, 2:49, 3:14<br>Error 2:44 |
| [captured](#capturedattl) | Error 2:59 | annotation 2:10, 2:40, 2:55<br>type argument 2:16, 2:20, 2:59, 3:1, 3:24<br>Error 2:59 |
| [macroGuard](#macroguardattl) | conflict 3:24#9, 4:16 | type argument 2:46#1, 2:50#2, 2:62#5, 4:1, 5:1<br>annotation 3:13 |
| [linked](#clientattl) | conflict choices 4:34, client 4:14 | annotation choices 3:15<br>type argument choices 4:5, client 3:3, choices 4:9, choices 4:21, client 4:3 |

## Exact source files

Each block is the entire file. Keep the line breaks and spacing to
reproduce the diagnostic positions. The [last two files](#clientattl)
belong to the same program.

### sum.attl

```lisp
#lang attalambda
(rec sum xs =
  (if (is-nil xs)
      0
      (add (head xs) (sum (tail xs)))))
(print (sum (list 1 2 3)))
```

### cases.attl

```lisp
#lang attalambda
(rec sum xs =
  (list-case xs (lambda (h t) (add h (sum t))) 0))
(print (sum (list 1 2 3)))
```

### div.attl

```lisp
#lang attalambda
(def ratio r =
  (if (is-ok r) (unwrap-ok r) 0))
(print (ratio (div 6 2)))
```

### first.attl

```lisp
#lang attalambda
(def first-or-zero xs =
  (if (is-nil xs) 0 (head xs)))
(print (first-or-zero (list 7)))
```

### bare.attl

```lisp
#lang attalambda
(def first xs = (head xs))
(print (first (list 7)))
```

### rev.attl

```lisp
#lang attalambda
(def first xs = (if (is-nil xs) (head xs) 0))
(print (first (list)))
```

### otherList.attl

```lisp
#lang attalambda
(def first xs ys = (if (is-nil xs) 0 (head ys)))
(print (first (list 7) (list)))
```

### tail.attl

```lisp
#lang attalambda
(def second xs = (if (is-nil xs) 0 (head (tail xs))))
(print (second (list 7)))
```

### handled.attl

```lisp
#lang attalambda
(def describe xs = (if (is-nil xs) (error-to-string (head xs)) "ok"))
(print (describe (list)))
```

### revguard.attl

```lisp
#lang attalambda
(def ratio r = (if (is-err r) 0 (unwrap-ok r)))
(print (ratio (div 6 0)))
```

### process.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process 5))
(print (process (list 1 2 3)))
```

### untyped.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
```

### direct.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(process 5)
(process (list 1 2 3))
```

### swap.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (mult x 2)
      (len x)))
(print (process 5))
(print (process (list 1 2 3)))
```

### other.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process TRUE))
```

### listbool.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process (list TRUE FALSE)))
```

### unguardedDomain.attl

```lisp
#lang attalambda
(def f x = (if (is-list x) (head x) (mult x 2)))
(print (f (list)))
```

### calleeGap.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process (head (list 2))))
```

### guardscope.attl

```lisp
#lang attalambda
(define-syntax both (syntax-rules () ((_ xs e) (add (if (is-nil xs) 0 e) e))))
(def double xs = (both xs (head xs)))
(print (double (list 2)))
```

### shadow.attl

```lisp
#lang attalambda
(def first xs = (if (is-nil xs) 0 (let ((xs (list))) (head xs))))
(print (first (list 7)))
```

### different.attl

```lisp
#lang attalambda
(def ratio r s = (if (is-ok r) (unwrap-ok s) 0))
(print (ratio (div 6 2) (div 6 0)))
```

### closure.attl

```lisp
#lang attalambda
(def pick xs = (if (is-nil xs) (lambda (n) n) (lambda (n) (head xs))))
(print ((pick (list 7)) 0))
```

### mixed.attl

```lisp
#lang attalambda
(def pick xs = (if (is-nil xs) (head xs) (head xs)))
(print (pick (list 7)))
```

### specific.attl

```lisp
#lang attalambda
(def twice x = (if (is-list x) (if (is-nil x) 0 (mult (head x) 2)) (mult x 2)))
(print (twice (list TRUE FALSE)))
```

### specificRat.attl

```lisp
#lang attalambda
(def twice x = (if (is-list x) (if (is-nil x) 0 (mult (head x) 2)) (mult x 2)))
(print (twice (list 3)))
```

### pendingL.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(def triple x = (add (process x) (mult x 1)))
(print (triple 2))
```

### pendingR.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(def triple x = (add (mult x 1) (process x)))
(print (triple 2))
```

### unsafeCapture.attl

```lisp
#lang attalambda
(def combine y = (let ((f (lambda (x) (if (is-list x) (add (len x) (len y)) (mult x y))))) (f 2)))
(print (combine 3))
```

### ambig.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(def again x = (process x))
(print (again TRUE))
```

### alias.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(def other = process)
(print (other TRUE))
```

### unneeded.attl

```lisp
#lang attalambda
(def flag x = (if (is-list x) 1 0))
(print (flag TRUE))
```

### typeMismatch.attl

```lisp
#lang attalambda
(def f x = (if (is-list x) (is-nil x) (mult x 2)))
(print (f 5))
```

### guardedCond.attl

```lisp
#lang attalambda
(def first xs = (cond ((is-nil xs) 0) (else (head xs))))
(print (first (list 7)))
```

### recUse.attl

```lisp
#lang attalambda
(rec bad x = (let ((xs (bad x))) (if (is-nil xs) 0 (head xs))))
(print 1)
```

### withError.attl

```lisp
#lang attalambda
(def first xs = (if (is-nil xs) (error-to-string (head xs)) "ok"))
(print (first (list 7)))
```

### shared.attl

```lisp
#lang attalambda
(let ((r (read-line UNIT))) (print (if (is-ok r) (unwrap-ok r) NONE)))
```

### reads.attl

```lisp
#lang attalambda
(print (if (is-ok (read-line UNIT)) (unwrap-ok (read-line UNIT)) NONE))
```

### unselected.attl

```lisp
#lang attalambda
(rec loop x = (loop x))
(def f xs = (if (is-nil xs) (loop 0) (head xs)))
(print (f (list 9)))
```

### predicate.attl

```lisp
#lang attalambda
(def is-nil xs = FALSE)
(def first xs = (if (is-nil xs) 0 (head xs)))
(print (first (list)))
```

### shadowIf.attl

```lisp
#lang attalambda
(def if b a c = c)
(def first xs = (if (is-nil xs) 0 (head xs)))
(print (first (list)))
```

### partialIf.attl

```lisp
#lang attalambda
(def first xs = (let ((choose (if (is-nil xs)))) (choose 0 (head xs))))
(print (first (list 7)))
```

### curried.attl

```lisp
#lang attalambda
(def first xs = (((if (is-nil xs)) 0) (head xs)))
(print (first (list 7)))
```

### headAlias.attl

```lisp
#lang attalambda
(def h = head)
(def first xs = (if (is-nil xs) 0 (h xs)))
(print (first (list 7)))
```

### varAlias.attl

```lisp
#lang attalambda
(def first xs = (let ((ys xs)) (if (is-nil xs) 0 (head ys))))
(print (first (list 7)))
```

### predicateAlias.attl

```lisp
#lang attalambda
(def empty = is-nil)
(def first xs = (if (empty xs) 0 (head xs)))
(print (first (list 7)))
```

### dead.attl

```lisp
#lang attalambda
(def first xs = (if (is-nil xs) 0 (if (is-nil xs) (head xs) 1)))
(print (first (list 7)))
```

### rawFalse.attl

```lisp
#lang attalambda
(def f x = (if (is-list x) (len x) 0))
(print (f TRUE))
```

### same.attl

```lisp
#lang attalambda
(def f x = (if (is-list x) (len x) (len x)))
(print (f (list 1)))
```

### failResult.attl

```lisp
#lang attalambda
(def f r = (if (is-err r) (unwrap-ok r) 0))
(print (f (div 6 0)))
```

### handledResult.attl

```lisp
#lang attalambda
(def f r = (if (is-err r) (error-to-string (unwrap-ok r)) "ok"))
(print (f (div 6 0)))
```

### moreCalls.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process (list)))
(print (process (list TRUE)))
(print (process 5))
```

### string.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process "abc"))
```

### mixedInputs.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process (list 2 FALSE)))
```

### forwarded.attl

```lisp
#lang attalambda
(def triple x = (add (process x) x))
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (triple 2))
```

### badCall.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(print (process (unwrap-err (div 1 0))))
```

### nested.attl

```lisp
#lang attalambda
(def f x = (if (is-list x) (len x) (mult x 2)))
(print (f (f (list 7))))
```

### otherTag.attl

```lisp
#lang attalambda
(def f x = (if (is-list x) (len x) (if x 1 0)))
(print (f TRUE))
```

### laterIssue.attl

```lisp
#lang attalambda
(def f xs = (if (is-nil xs) (add TRUE 1) (head (tail xs))))
(print (f (list 1 7)))
```

### erase.attl

```lisp
#lang attalambda
(def first = (type-lambda (a) (lambda ((: xs (List a))) (if (is-nil xs) 0 (head xs)))))
(print ((type-apply first Rat) (list 7)))
```

### identity.attl

```lisp
#lang attalambda
(def seven = (type-lambda ((: F (-> * *))) 7))
(print (type-apply seven List))
```

### emptyTail.attl

```lisp
#lang attalambda
(def rest xs = (if (is-nil xs) (tail xs) xs))
(print (rest (list)))
```

### guardGap.attl

```lisp
#lang attalambda
(let ((xs (tail (list)))) (print (if (is-nil xs) 0 (head xs))))
```

### discarded.attl

```lisp
#lang attalambda
(define-syntax skip (syntax-rules () ((_ e) 1)))
(print (skip (head (list))))
```

### quoted.attl

```lisp
#lang attalambda
(print '(head xs))
```

### active.attl

```lisp
#lang attalambda
(def first xs = (if (is-nil xs) (list 0) (quasiquote ((unquote (head xs))))))
(print (first (list 7)))
```

### local.attl

```lisp
#lang attalambda
(let ((f (lambda (x) (if (is-list x) (len x) (mult x 2)))))
  (print (add (f 3) (f (list TRUE)))))
```

### asFunction.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(def apply f = (f 2))
(print (apply process))
```

### functionInput.attl

```lisp
#lang attalambda
(def process x =
  (if (is-list x)
      (len x)
      (mult x 2)))
(def unused = (lambda (u) (process (lambda (y) y))))
(print 1)
```

### typedBad.attl

```lisp
#lang attalambda
(def first (: xs Bool) = (if (is-nil xs) 0 (head xs)))
(print (first (list 7)))
```

### captured.attl

```lisp
#lang attalambda
(def pick xs = (if (is-nil xs) (lambda (y) 0) (lambda (y) (head y))))
(print ((pick (list 7)) (list)))
```

### macroGuard.attl

```lisp
#lang attalambda
(define-syntax split (syntax-rules () ((_ x) (if (is-list x) (len x) (mult x 2)))))
(def process x = (split x))
(print (process 5))
(print (process (list 1 2 3)))
```

### client.attl

```lisp
#lang attalambda
(module client (import (choices (rename process use))) (export)
  (print (use (list TRUE FALSE)))
  (print (use 5)))
```

### choices.attl

```lisp
#lang attalambda
(module choices (import) (export process)
  (def process x =
    (if (is-list x) (len x) (mult x 2))))
```
