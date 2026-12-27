# Optional static checking: audited built-in contracts

Version 0.12.0 has 136 public value bindings, with 113 complete and 23 partial contracts. The six additions are `make-symbol`, `symbol-name`, `symbol-eq`, `symbol-to-string`, `is-list` and `is-symbol`. Version 0.11.0 has the previous 130 bindings. The [catalog](../runner/static/contracts.rkt) excludes syntax and private scaffolding. Tests compare its entries with actual exports and resolved bindings. Every analysis validates the catalog before inference.

A [macro declaration](API.md#hygienic-macros) supplies syntax rules and has no term signature.
Each checker applies these contracts to the calls that survive expansion.
The [coverage rules](design/hygienic-macros.md#what-gets-checked) explain
how a report accounts for copied, discarded and generated expressions.

Complete contracts are trusted, audited input preconditions and normal result shapes; the checker does not re-infer library implementations or prove termination, resource availability, or external success. Existing runtime checks and algorithms are unchanged. `Result(a)` contains Ok of `a` or Err of Error; Error is not an unconstrained second parameter.

`a:data` restricts a quantified variable to canonical non-Error Rat, Bool, String, Char, Byte, Unit, `(Symbol)`, and recursively supported List, Option, Result, or Map shapes. Raw functions and Error payloads are outside this domain. A Result's fixed Err payload remains Error. Map also carries an audited key comparator returning Bool; its uncertainty taints the Map even while empty.

**A partial row alone never proves an output type.** Its displayed shape retains audited input obligations plus an explanatory result hint. After the known inputs are consumed, that hint cannot become another callable obligation or an inferred signature. Bare partial bindings, aliases and higher-order uses retain the gap.

Generic rendering and print use the restricted data contract. Direct Error rendering has the explicit `error-to-string` contract; broader overloads are not silently inferred. Lists are homogeneous, String is nominally distinct from List(Char), and zip returns two-element Lists, not a Pair. Flatten's arbitrary change in nesting is outside the finite type relationship.

The four complete I/O wrappers were traced through facade injection, pure wrappers, host branches, and canonical codec construction. Expected I/O failures return Result Err. TCP numeric validation can instead return Error before host dispatch, so those contracts remain partial. The HTTP parser and response renderer use Result Err for malformed requests or unsupported status values; the factories with an explicitly injected host retain an unsupported-protocol gap.

## Proofs for individual calls

The [occurrence checker](API.md#occurrence-typing) uses the same 136
entries as 0.12.0. All 23 partial entries remain partial. In this mode
the checker can combine the ordinary input contract with evidence from
an enclosing conditional to account for the possible Error at one use.

| Operator | Established input | Evidence and normal result |
| --- | --- | --- |
| `head` | `(List a)` | Nonempty gives `a`. Empty gives Error. |
| `tail` | `(List a)` | Nonempty gives `(List a)`, possibly empty. Empty gives Error. |
| `unwrap-ok` | `(Result a)` | Ok gives `a`. Err gives a wrong-variant Error. |

The proof belongs to the operator in that application. It cannot turn
`head` into a generally safe callback. A closure can still use the
same tested binding inside its arm. `unwrap-err` already has a complete
Error result. There is no new rule for numeric ranges or String access.

`is-list` distinguishes outer tags within the data domain. It cannot
establish a List's length or element type. A false result excludes List
but leaves ten other supported tags. For a [two-input definition](design/occurrence-typing.md#inferring-two-inputs)
the arms supply the requirements. A caller must satisfy a whole input.
Even a partial operation can constrain an input without proving its own
result. The [unguarded example](design/occurrence-examples.md#unguardeddomainattl)
requires a List in one arm but still cannot promise a head.

The [runtime comparison](../tests/static-occurrence-runtime-test.rkt)
checks all ten alternatives against List, mismatched calls and both
success and Error outcomes. These observations exercise the contracts.
They do not prove the library implementations.

## Constructors and data

[System Fω](API.md#system-f-omega) uses the same contracts as System F.
There are two separate questions. Is the type argument complete? Can
the operation handle values of that type? For example, `NIL` needs
an element type that satisfies the data restriction above.

| Expression | `--check=system-f-omega` | Why |
| --- | --- | --- |
| `(type-apply NIL Rat)` | FULL PASS | The empty list has type `(List Rat)`. |
| `(type-apply NIL List)` | FAIL | `List` has kind `(-> * *)`. The element type must have kind `*`. |
| `(type-apply NIL ((lambda (a) (List a)) Rat))` | FULL PASS | The element type reduces to `(List Rat)`. The result has type `(List (List Rat))`. |
| `(type-apply NIL (-> Rat Rat))` | PARTIAL | A function type has kind `*`, but functions fall outside this data contract. |

When only the kind of `F` is known, `(F Rat)` can be a complete type
without any proof that `print` supports it. Choosing a constructor can
also expose a new restriction. For example, choosing `List` for `F` in
`(F (-> Rat Rat))` reveals a list of functions. The [library tests](../tests/system-f-omega-library-test.rkt)
check these obligations in results and remaining arguments.

An unknown result can still leave a known input. Consider this
definition with each of the calls below, one at a time.

```lisp
(def first-in (: n Rat) =
  (type-lambda ((: F (-> * *))) (head (list n))))
```

| Call | Fω | Why |
| --- | --- | --- |
| `(type-apply (first-in 7) List)` | PARTIAL | `List` fits. The contract for `head` cannot prove that its input is nonempty. |
| `(type-apply (first-in 7) Rat)` | FAIL | `Rat` has kind `*`. The binder requires a constructor of kind `(-> * *)`. |

Both calls erase to `(first-in 7)`. The checker can reject the second
type argument even though it cannot prove the result of `head`.

## Built-in inventory

Implementation locators below name actual definitions, checked by `tests/static-contracts-test.rkt`. The focused tests cover valid and invalid runtime domains separately from static analysis; no user program is executed to infer its type. Additional static counterexamples are in `tests/static-*-test.rkt`. Focused and checkpoint commands/results are recorded in [PLAN.md](../PLAN.md).

| Public value | Status | Contract shape | Inputs | Implementation definitions | Runtime evidence | Partial reason |
| --- | --- | --- | ---: | --- | --- | --- |
| `EMPTY-STRING` | complete | `String` | 0 | [`EMPTY-STRING`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `FALSE` | complete | `Bool` | 0 | [`FALSE`](../core/typed-logic.rkt) | [typed-logic-test.rkt](../tests/typed-logic-test.rkt) | — |
| `HTTP-STATUS-BAD-REQUEST` | complete | `Rat` | 0 | [`HTTP-STATUS-BAD-REQUEST`](../effects/http-response.rkt) | [http-test.rkt](../tests/http-test.rkt) | — |
| `HTTP-STATUS-INTERNAL-SERVER-ERROR` | complete | `Rat` | 0 | [`HTTP-STATUS-INTERNAL-SERVER-ERROR`](../effects/http-response.rkt) | [http-test.rkt](../tests/http-test.rkt) | — |
| `HTTP-STATUS-NOT-FOUND` | complete | `Rat` | 0 | [`HTTP-STATUS-NOT-FOUND`](../effects/http-response.rkt) | [http-test.rkt](../tests/http-test.rkt) | — |
| `HTTP-STATUS-OK` | complete | `Rat` | 0 | [`HTTP-STATUS-OK`](../effects/http-response.rkt) | [http-test.rkt](../tests/http-test.rkt) | — |
| `NIL` | complete | `forall a:data. List(a)` | 0 | [`NIL`](../core/errors.rkt) | [lists-test.rkt](../tests/lists-test.rkt) | — |
| `NONE` | complete | `forall a:data. Option(a)` | 0 | [`NONE`](../core/option.rkt) | [option-test.rkt](../tests/option-test.rkt) | — |
| `TRUE` | complete | `Bool` | 0 | [`TRUE`](../core/typed-logic.rkt) | [typed-logic-test.rkt](../tests/typed-logic-test.rkt) | — |
| `UNIT` | complete | `Unit` | 0 | [`UNIT`](../core/unit.rkt) | [unit-test.rkt](../tests/unit-test.rkt) | — |
| `abs` | complete | `Rat -> Rat` | 1 | [`typed-rat-abs`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `add` | complete | `Rat -> Rat -> Rat` | 2 | [`typed-rat-add`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `all?` | complete | `forall a:data. (a -> Bool) -> List(a) -> Bool` | 2 | [`typed-all?`](../core/list-search.rkt) | [list-search-test.rkt](../tests/list-search-test.rkt) | — |
| `and` | complete | `Bool -> Bool -> Bool` | 2 | [`typed-and`](../core/typed-logic.rkt) | [typed-logic-test.rkt](../tests/typed-logic-test.rkt) | — |
| `any?` | complete | `forall a:data. (a -> Bool) -> List(a) -> Bool` | 2 | [`typed-any?`](../core/list-search.rkt) | [list-search-test.rkt](../tests/list-search-test.rkt) | — |
| `append` | complete | `forall a:data. List(a) -> List(a) -> List(a)` | 2 | [`typed-append`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | — |
| `bool-to-string` | complete | `Bool -> String` | 1 | [`typed-bool-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `byte-eq` | complete | `Byte -> Byte -> Bool` | 2 | [`typed-byte-equal`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `byte-gt` | complete | `Byte -> Byte -> Bool` | 2 | [`typed-byte-greater`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `byte-gte` | complete | `Byte -> Byte -> Bool` | 2 | [`typed-byte-greater-equal`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `byte-lt` | complete | `Byte -> Byte -> Bool` | 2 | [`typed-byte-less`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `byte-lte` | complete | `Byte -> Byte -> Bool` | 2 | [`typed-byte-less-equal`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `byte-to-string` | complete | `Byte -> String` | 1 | [`typed-byte-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `byte-value` | complete | `Byte -> Rat` | 1 | [`typed-byte-value`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `bytes-to-string` | complete | `List(Byte) -> String` | 1 | [`typed-bytes-to-string`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `char-eq` | complete | `Char -> Char -> Bool` | 2 | [`typed-char-equal`](../core/chars.rkt) | [chars-test.rkt](../tests/chars-test.rkt) | — |
| `char-gt` | complete | `Char -> Char -> Bool` | 2 | [`typed-char-greater`](../core/chars.rkt) | [chars-test.rkt](../tests/chars-test.rkt) | — |
| `char-gte` | complete | `Char -> Char -> Bool` | 2 | [`typed-char-greater-equal`](../core/chars.rkt) | [chars-test.rkt](../tests/chars-test.rkt) | — |
| `char-lt` | complete | `Char -> Char -> Bool` | 2 | [`typed-char-less`](../core/chars.rkt) | [chars-test.rkt](../tests/chars-test.rkt) | — |
| `char-lte` | complete | `Char -> Char -> Bool` | 2 | [`typed-char-less-equal`](../core/chars.rkt) | [chars-test.rkt](../tests/chars-test.rkt) | — |
| `char-to-string` | complete | `Char -> String` | 1 | [`typed-char-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `concat` | complete | `forall a:data. List(List(a)) -> List(a)` | 1 | [`typed-concat`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | — |
| `cons` | complete | `forall a:data. a -> List(a) -> List(a)` | 2 | [`typed-cons`](../core/lists.rkt) | [lists-test.rkt](../tests/lists-test.rkt) | — |
| `contains?` | complete | `forall a:data. (a -> a -> Bool) -> a -> List(a) -> Bool` | 3 | [`typed-contains?`](../core/list-search.rkt) | [list-search-test.rkt](../tests/list-search-test.rkt) | — |
| `div` | complete | `Rat -> Rat -> Result(Rat)` | 2 | [`typed-rat-div`](../core/typed-rat.rkt); [`raw-rat-div`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [result-test.rkt](../tests/result-test.rkt) | — |
| `drop` | **partial; output unproved** | `forall a:data. Rat -> List(a) -> List(a)` | 2 | [`typed-drop-rat`](../core/list-nat.rkt) | [list-nat-test.rkt](../tests/list-nat-test.rkt) | A negative or fractional count returns InvalidCount Error. |
| `drop-while` | complete | `forall a:data. (a -> Bool) -> List(a) -> List(a)` | 2 | [`typed-drop-while`](../core/list-search.rkt) | [list-search-test.rkt](../tests/list-search-test.rkt) | — |
| `eq` | complete | `Rat -> Rat -> Bool` | 2 | [`typed-rat-equal`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `error-to-string` | complete | `Error -> String` | 1 | [`typed-error-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt); [render-error-test.rkt](../tests/render-error-test.rkt) | — |
| `exit` | **partial; output unproved** | `forall a. Rat -> a` | 1 | [`language-exit`](../lang/expander.rkt); [`make-exit`](../effects/exit.rkt); [`raw-make-exit-request`](../effects/exit.rkt); [`perform-exit`](../runtime/host.rkt) | [exit-test.rkt](../tests/exit-test.rkt); [host-test.rkt](../tests/host-test.rkt) | Only status 0 or 1 is accepted; other Rat values return Error. Successful exit does not return. |
| `exp` | complete | `Rat -> Rat -> Result(Rat)` | 2 | [`typed-rat-exp`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `filter` | complete | `forall a:data. (a -> Bool) -> List(a) -> List(a)` | 2 | [`typed-filter`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | — |
| `find` | complete | `forall a:data. (a -> Bool) -> List(a) -> Option(a)` | 2 | [`typed-find`](../core/list-search.rkt) | [list-search-test.rkt](../tests/list-search-test.rkt) | — |
| `find-index` | complete | `forall a:data. (a -> Bool) -> List(a) -> Option(Rat)` | 2 | [`typed-find-index`](../core/list-search.rkt) | [list-search-test.rkt](../tests/list-search-test.rkt) | — |
| `flatten` | **partial; output unproved** | `forall a:data b:data. List(a) -> List(b)` | 1 | [`typed-flatten`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | Recursive flattening changes arbitrary List nesting; V1 cannot express the input/output relationship. |
| `floor` | complete | `Rat -> Rat` | 1 | [`typed-rat-floor`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `gt` | complete | `Rat -> Rat -> Bool` | 2 | [`typed-rat-greater`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `gte` | complete | `Rat -> Rat -> Bool` | 2 | [`typed-rat-greater-equal`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `head` | **partial; output unproved** | `forall a:data. List(a) -> a` | 1 | [`typed-head`](../core/lists.rkt) | [lists-test.rkt](../tests/lists-test.rkt) | An empty List returns Error; V1 has no nonempty refinement. |
| `host` | **partial; output unproved** | `forall a:data b. List(a) -> b` | 1 | [`host`](../runtime/host.rkt); [`dispatch-request`](../runtime/host.rkt); [`make-host-bridge`](../effects/protocol.rkt) | [host-test.rkt](../tests/host-test.rkt); [static-effects-test.rkt](../tests/static-effects-test.rkt) | Raw host uses an operation-dispatched request protocol; V1 establishes no result contract. |
| `if` | complete | `forall a. Bool -> a -> a -> a` | 3 | [`typed-if`](../core/typed-logic.rkt) | [typed-logic-test.rkt](../tests/typed-logic-test.rkt); [language-test.rkt](../tests/language-test.rkt) | — |
| `is-err` | complete | `forall a:data. Result(a) -> Bool` | 1 | [`typed-result-is-err`](../core/result.rkt) | [result-test.rkt](../tests/result-test.rkt) | — |
| `is-list` | complete | `forall a:data. a -> Bool` | 1 | [`typed-is-list`](../core/symbols.rkt) | [symbols-test.rkt](../tests/symbols-test.rkt) | — |
| `is-nil` | complete | `forall a:data. List(a) -> Bool` | 1 | [`typed-is-nil`](../core/lists.rkt) | [lists-test.rkt](../tests/lists-test.rkt) | — |
| `is-none` | complete | `forall a:data. Option(a) -> Bool` | 1 | [`typed-option-is-none`](../core/option.rkt) | [option-test.rkt](../tests/option-test.rkt) | — |
| `is-nonnegative-whole` | complete | `Rat -> Bool` | 1 | [`typed-rat-is-nonnegative-whole`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `is-ok` | complete | `forall a:data. Result(a) -> Bool` | 1 | [`typed-result-is-ok`](../core/result.rkt) | [result-test.rkt](../tests/result-test.rkt) | — |
| `is-some` | complete | `forall a:data. Option(a) -> Bool` | 1 | [`typed-option-is-some`](../core/option.rkt) | [option-test.rkt](../tests/option-test.rkt) | — |
| `is-symbol` | complete | `forall a:data. a -> Bool` | 1 | [`typed-is-symbol`](../core/symbols.rkt) | [symbols-test.rkt](../tests/symbols-test.rkt) | — |
| `is-whole` | complete | `Rat -> Bool` | 1 | [`typed-rat-is-whole`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `is-zero` | complete | `Rat -> Bool` | 1 | [`typed-rat-is-zero`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `len` | complete | `forall a:data. List(a) -> Rat` | 1 | [`typed-len-rat`](../core/list-nat.rkt) | [list-nat-test.rkt](../tests/list-nat-test.rkt) | — |
| `list-case` | complete | `forall a:data b. List(a) -> (a -> List(a) -> b) -> b -> b` | 3 | [`typed-list-case`](../core/lists.rkt) | [lists-test.rkt](../tests/lists-test.rkt) | — |
| `list-to-string` | complete | `forall a:data. List(a) -> String` | 1 | [`typed-list-to-string`](../core/to-string.rkt); [`raw-value-to-chars`](../core/render-value.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `lt` | complete | `Rat -> Rat -> Bool` | 2 | [`typed-rat-less`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `lte` | complete | `Rat -> Rat -> Bool` | 2 | [`typed-rat-less-equal`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `make-byte` | **partial; output unproved** | `Rat -> Byte` | 1 | [`typed-make-byte`](../core/byte.rkt); [`raw-make-checked-byte`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | Rat must be an integer from 0 through 255; InvalidByte may return Error. |
| `make-char` | **partial; output unproved** | `Rat -> Char` | 1 | [`typed-make-char-rat`](../core/chars.rkt); [`raw-make-checked-char-rat`](../core/chars.rkt) | [chars-test.rkt](../tests/chars-test.rkt) | Rat must be an integer from 0 through 255; InvalidCount or InvalidChar may return Error. |
| `make-err` | complete | `forall a:data. Error -> Result(a)` | 1 | [`typed-make-err`](../core/result.rkt) | [result-test.rkt](../tests/result-test.rkt) | — |
| `make-http-path-handler` | complete | `String -> Rat -> String -> Rat -> String -> String -> Result(String)` | 6 | [`make-http-path-handler`](../effects/http-server.rkt); [`render-http-response`](../effects/http-response.rkt) | [http-server-test.rkt](../tests/http-server-test.rkt) | — |
| `make-http-serve-one` | **partial; output unproved** | `forall a b. (a -> b) -> (String -> Result(String)) -> Rat -> Rat -> Result(Unit)` | 4 | [`make-http-serve-one`](../effects/http-server.rkt); [`raw-use-http-handler-result`](../effects/http-server.rkt); [`raw-make-tcp-read-request`](../effects/tcp.rkt) | [http-server-test.rkt](../tests/http-server-test.rkt) | The injected host protocol is outside V1; numeric listener/read limits can also return Error. |
| `make-http-server` | **partial; output unproved** | `forall a b. (a -> b) -> (String -> Result(String)) -> Rat -> Rat -> Result(Unit)` | 4 | [`make-http-server`](../effects/http-server.rkt); [`raw-use-http-handler-result`](../effects/http-server.rkt); [`raw-make-tcp-read-request`](../effects/tcp.rkt) | [http-server-test.rkt](../tests/http-server-test.rkt) | The injected host protocol is outside V1; numeric listener/read limits can also return Error. |
| `make-map` | complete | `forall a:data b:data. (a -> a -> Bool) -> Map(a, b)` | 1 | [`typed-make-map`](../core/map.rkt); [`raw-comparison-boolean`](../core/map.rkt) | [map-test.rkt](../tests/map-test.rkt) | — |
| `make-ok` | complete | `forall a:data. a -> Result(a)` | 1 | [`typed-make-ok`](../core/result.rkt) | [result-test.rkt](../tests/result-test.rkt) | — |
| `make-string` | complete | `List(Char) -> String` | 1 | [`typed-make-string`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `make-symbol` | complete | `String -> (Symbol)` | 1 | [`typed-make-symbol`](../core/symbols.rkt) | [symbols-test.rkt](../tests/symbols-test.rkt) | — |
| `map` | complete | `forall a:data b:data. (a -> b) -> List(a) -> List(b)` | 2 | [`typed-map`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | — |
| `map-contains?` | complete | `forall a:data b:data. Map(a, b) -> a -> Bool` | 2 | [`typed-map-contains?`](../core/map.rkt) | [map-test.rkt](../tests/map-test.rkt) | — |
| `map-empty?` | complete | `forall a:data b:data. Map(a, b) -> Bool` | 1 | [`typed-map-empty?`](../core/map.rkt) | [map-test.rkt](../tests/map-test.rkt) | — |
| `map-lookup` | complete | `forall a:data b:data. Map(a, b) -> a -> Option(b)` | 2 | [`typed-map-lookup`](../core/map.rkt) | [map-test.rkt](../tests/map-test.rkt) | — |
| `map-remove` | complete | `forall a:data b:data. Map(a, b) -> a -> Map(a, b)` | 2 | [`typed-map-remove`](../core/map.rkt) | [map-test.rkt](../tests/map-test.rkt) | — |
| `map-set` | complete | `forall a:data b:data. Map(a, b) -> a -> b -> Map(a, b)` | 3 | [`typed-map-set`](../core/map.rkt) | [map-test.rkt](../tests/map-test.rkt) | — |
| `map-size` | complete | `forall a:data b:data. Map(a, b) -> Rat` | 1 | [`typed-map-size`](../core/map.rkt) | [map-test.rkt](../tests/map-test.rkt) | — |
| `map-to-string` | complete | `forall a:data b:data. Map(a, b) -> String` | 1 | [`typed-map-to-string`](../core/to-string.rkt); [`raw-render-map`](../core/render-value.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `mult` | complete | `Rat -> Rat -> Rat` | 2 | [`typed-rat-mult`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `neg` | complete | `Rat -> Rat` | 1 | [`typed-rat-negate`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `not` | complete | `Bool -> Bool` | 1 | [`typed-not`](../core/typed-logic.rkt) | [typed-logic-test.rkt](../tests/typed-logic-test.rkt) | — |
| `nth` | **partial; output unproved** | `forall a:data. Rat -> List(a) -> Option(a)` | 2 | [`typed-nth-rat`](../core/list-nat.rkt) | [list-nat-test.rkt](../tests/list-nat-test.rkt) | A negative or fractional index returns InvalidCount Error. |
| `option-case` | complete | `forall a:data b. Option(a) -> (a -> b) -> b -> b` | 3 | [`typed-option-case`](../core/option.rkt) | [option-test.rkt](../tests/option-test.rkt) | — |
| `option-to-string` | complete | `forall a:data. Option(a) -> String` | 1 | [`typed-option-to-string`](../core/to-string.rkt); [`raw-value-to-chars`](../core/render-value.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `or` | complete | `Bool -> Bool -> Bool` | 2 | [`typed-or`](../core/typed-logic.rkt) | [typed-logic-test.rkt](../tests/typed-logic-test.rkt) | — |
| `parse-http-request` | complete | `String -> Result(String)` | 1 | [`parse-http-request`](../effects/http.rkt); [`raw-parse-http-request`](../effects/http.rkt) | [http-test.rkt](../tests/http-test.rkt) | — |
| `print` | complete | `forall a:data. a -> Result(Unit)` | 1 | [`language-print`](../lang/expander.rkt); [`make-print`](../effects/print.rkt); [`value-to-string`](../core/to-string.rkt); [`make-stdout`](../effects/stdout.rkt); [`perform-stdout`](../runtime/host.rkt) | [print-test.rkt](../tests/print-test.rkt); [to-string-test.rkt](../tests/to-string-test.rkt); [host-test.rkt](../tests/host-test.rkt) | — |
| `range` | **partial; output unproved** | `Rat -> Rat -> List(Rat)` | 2 | [`typed-range-rat`](../core/list-nat.rkt) | [list-nat-test.rkt](../tests/list-nat-test.rkt) | Fractional endpoints return InvalidCount Error. |
| `rat-to-string` | complete | `Rat -> String` | 1 | [`typed-rat-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `read-file` | complete | `String -> Result(List(Byte))` | 1 | [`read-file`](../lang/expander.rkt); [`make-read-file`](../effects/files.rkt); [`perform-read-file`](../runtime/host.rkt); [`bytes->object-byte-list`](../runtime/codec.rkt) | [files-test.rkt](../tests/files-test.rkt); [file-host-test.rkt](../tests/file-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | — |
| `read-line` | complete | `Unit -> Result(Option(String))` | 1 | [`language-read-line`](../lang/expander.rkt); [`make-read-line`](../effects/stdin.rkt); [`perform-read-line`](../runtime/host.rkt); [`bytes->object-string`](../runtime/codec.rkt); [`object-some`](../runtime/codec.rkt) | [stdin-test.rkt](../tests/stdin-test.rkt); [stdin-stream-test.rkt](../tests/stdin-stream-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | — |
| `recip` | complete | `Rat -> Result(Rat)` | 1 | [`typed-rat-recip`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `reduce` | complete | `forall a:data b:data. (b -> a -> b) -> b -> List(a) -> b` | 3 | [`typed-reduce`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | — |
| `render-http-response` | complete | `Rat -> String -> Result(String)` | 2 | [`render-http-response`](../effects/http-response.rkt); [`raw-unsupported-http-status-result`](../effects/http-response.rkt) | [http-test.rkt](../tests/http-test.rkt) | — |
| `repeat` | **partial; output unproved** | `forall a:data. Rat -> a -> List(a)` | 2 | [`typed-repeat-rat`](../core/list-nat.rkt) | [list-nat-test.rkt](../tests/list-nat-test.rkt) | A negative or fractional count returns InvalidCount Error. |
| `result-to-string` | complete | `forall a:data. Result(a) -> String` | 1 | [`typed-result-to-string`](../core/to-string.rkt); [`raw-value-to-chars`](../core/render-value.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `reverse` | complete | `forall a:data. List(a) -> List(a)` | 1 | [`typed-reverse`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | — |
| `some` | complete | `forall a:data. a -> Option(a)` | 1 | [`typed-make-some`](../core/option.rkt) | [option-test.rkt](../tests/option-test.rkt) | — |
| `stdout` | complete | `String -> Result(Unit)` | 1 | [`stdout`](../lang/expander.rkt); [`make-stdout`](../effects/stdout.rkt); [`perform-stdout`](../runtime/host.rkt); [`object-ok`](../runtime/codec.rkt) | [stdout-test.rkt](../tests/stdout-test.rkt); [host-test.rkt](../tests/host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | — |
| `string-append` | complete | `String -> String -> String` | 2 | [`typed-string-append`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `string-contains?` | complete | `String -> String -> Bool` | 2 | [`typed-string-contains?`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `string-empty?` | complete | `String -> Bool` | 1 | [`typed-string-empty?`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `string-eq` | complete | `String -> String -> Bool` | 2 | [`typed-string-equal`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `string-head` | **partial; output unproved** | `String -> Char` | 1 | [`typed-string-head`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | An empty String returns Error; V1 has no nonempty refinement. |
| `string-length` | complete | `String -> Rat` | 1 | [`typed-string-length-rat`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `string-prefix?` | complete | `String -> String -> Bool` | 2 | [`typed-string-prefix?`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | — |
| `string-tail` | **partial; output unproved** | `String -> String` | 1 | [`typed-string-tail`](../core/strings.rkt) | [strings-test.rkt](../tests/strings-test.rkt) | An empty String returns Error; V1 has no nonempty refinement. |
| `string-to-bytes` | complete | `String -> List(Byte)` | 1 | [`typed-string-to-bytes`](../core/byte.rkt) | [byte-test.rkt](../tests/byte-test.rkt) | — |
| `string-to-string` | complete | `String -> String` | 1 | [`typed-string-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `sub` | complete | `Rat -> Rat -> Rat` | 2 | [`typed-rat-sub`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `succ` | complete | `Rat -> Rat` | 1 | [`typed-rat-succ`](../core/typed-rat.rkt); [`raw-make-rat`](../core/rat.rkt) | [typed-rat-test.rkt](../tests/typed-rat-test.rkt); [rat-test.rkt](../tests/rat-test.rkt) | — |
| `symbol-eq` | complete | `(Symbol) -> (Symbol) -> Bool` | 2 | [`typed-symbol-eq`](../core/symbols.rkt) | [symbols-test.rkt](../tests/symbols-test.rkt) | — |
| `symbol-name` | complete | `(Symbol) -> String` | 1 | [`typed-symbol-name`](../core/symbols.rkt) | [symbols-test.rkt](../tests/symbols-test.rkt) | — |
| `symbol-to-string` | complete | `(Symbol) -> String` | 1 | [`typed-symbol-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `tail` | **partial; output unproved** | `forall a:data. List(a) -> List(a)` | 1 | [`typed-tail`](../core/lists.rkt) | [lists-test.rkt](../tests/lists-test.rkt) | An empty List returns Error; V1 has no nonempty refinement. |
| `take` | **partial; output unproved** | `forall a:data. Rat -> List(a) -> List(a)` | 2 | [`typed-take-rat`](../core/list-nat.rkt) | [list-nat-test.rkt](../tests/list-nat-test.rkt) | A negative or fractional count returns InvalidCount Error. |
| `take-while` | complete | `forall a:data. (a -> Bool) -> List(a) -> List(a)` | 2 | [`typed-take-while`](../core/list-search.rkt) | [list-search-test.rkt](../tests/list-search-test.rkt) | — |
| `tcp-accept` | **partial; output unproved** | `Rat -> Result(Rat)` | 1 | [`tcp-accept`](../lang/expander.rkt); [`make-tcp-accept`](../effects/tcp.rkt); [`raw-make-tcp-accept-request`](../effects/tcp.rkt); [`perform-tcp-accept`](../runtime/host.rkt); [`object-rat->exact`](../runtime/codec.rkt) | [tcp-test.rkt](../tests/tcp-test.rkt); [tcp-host-test.rkt](../tests/tcp-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error. |
| `tcp-close` | **partial; output unproved** | `Rat -> Result(Unit)` | 1 | [`tcp-close`](../lang/expander.rkt); [`make-tcp-close`](../effects/tcp.rkt); [`raw-make-tcp-close-request`](../effects/tcp.rkt); [`perform-tcp-close`](../runtime/host.rkt); [`object-rat->exact`](../runtime/codec.rkt) | [tcp-test.rkt](../tests/tcp-test.rkt); [tcp-host-test.rkt](../tests/tcp-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error. |
| `tcp-connect` | **partial; output unproved** | `String -> Rat -> Result(Rat)` | 2 | [`tcp-connect`](../lang/expander.rkt); [`make-tcp-connect`](../effects/tcp.rkt); [`raw-make-tcp-connect-request`](../effects/tcp.rkt); [`perform-tcp-connect`](../runtime/host.rkt); [`object-rat->exact`](../runtime/codec.rkt) | [tcp-test.rkt](../tests/tcp-test.rkt); [tcp-host-test.rkt](../tests/tcp-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error. |
| `tcp-listen` | **partial; output unproved** | `String -> Rat -> Rat -> Result(List(Rat))` | 3 | [`tcp-listen`](../lang/expander.rkt); [`make-tcp-listen`](../effects/tcp.rkt); [`raw-make-tcp-listen-request`](../effects/tcp.rkt); [`perform-tcp-listen`](../runtime/host.rkt); [`object-rat->exact`](../runtime/codec.rkt) | [tcp-test.rkt](../tests/tcp-test.rkt); [tcp-host-test.rkt](../tests/tcp-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error. |
| `tcp-read` | **partial; output unproved** | `Rat -> Rat -> Result(List(Byte))` | 2 | [`tcp-read`](../lang/expander.rkt); [`make-tcp-read`](../effects/tcp.rkt); [`raw-make-tcp-read-request`](../effects/tcp.rkt); [`perform-tcp-read`](../runtime/host.rkt); [`object-rat->exact`](../runtime/codec.rkt) | [tcp-test.rkt](../tests/tcp-test.rkt); [tcp-host-test.rkt](../tests/tcp-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error. |
| `tcp-write` | **partial; output unproved** | `Rat -> List(Byte) -> Result(Unit)` | 2 | [`tcp-write`](../lang/expander.rkt); [`make-tcp-write`](../effects/tcp.rkt); [`raw-make-tcp-write-request`](../effects/tcp.rkt); [`perform-tcp-write`](../runtime/host.rkt); [`object-rat->exact`](../runtime/codec.rkt) | [tcp-test.rkt](../tests/tcp-test.rkt); [tcp-host-test.rkt](../tests/tcp-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | Numeric fields require nonnegative integers; the pure wrapper may return InvalidCount Error. |
| `unit-to-string` | complete | `Unit -> String` | 1 | [`typed-unit-to-string`](../core/to-string.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `unwrap-err` | complete | `forall a:data. Result(a) -> Error` | 1 | [`typed-result-unwrap-err`](../core/result.rkt); [`raw-result-unwrap-err`](../core/result.rkt) | [result-test.rkt](../tests/result-test.rkt) | — |
| `unwrap-ok` | **partial; output unproved** | `forall a:data. Result(a) -> a` | 1 | [`typed-result-unwrap-ok`](../core/result.rkt); [`raw-result-unwrap-ok`](../core/result.rkt) | [result-test.rkt](../tests/result-test.rkt) | WrongResultVariant may return Error; V1 does not refine Result variants. |
| `value-to-string` | complete | `forall a:data. a -> String` | 1 | [`value-to-string`](../core/to-string.rkt); [`raw-value-to-chars`](../core/render-value.rkt) | [to-string-test.rkt](../tests/to-string-test.rkt) | — |
| `write-file` | complete | `String -> List(Byte) -> Result(Unit)` | 2 | [`write-file`](../lang/expander.rkt); [`make-write-file`](../effects/files.rkt); [`perform-write-file`](../runtime/host.rkt); [`object-byte-list->bytes`](../runtime/codec.rkt); [`object-ok`](../runtime/codec.rkt) | [files-test.rkt](../tests/files-test.rkt); [file-host-test.rkt](../tests/file-host-test.rkt); [codec-test.rkt](../tests/codec-test.rkt) | — |
| `xor` | complete | `Bool -> Bool -> Bool` | 2 | [`typed-xor`](../core/typed-logic.rkt) | [typed-logic-test.rkt](../tests/typed-logic-test.rkt) | — |
| `zip` | complete | `forall a:data. List(a) -> List(a) -> List(List(a))` | 2 | [`typed-zip`](../core/list-transform.rkt); [`raw-zip-step`](../core/list-transform.rkt) | [list-transform-test.rkt](../tests/list-transform-test.rkt) | — |
