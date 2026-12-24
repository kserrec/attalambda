# Symbols and quotation

This guide describes the `milestone-lisp-data` candidate. The
[amendments](../specifications/README.md#lisp-data-amendments-2026-12-23)
define the rules. The published 0.11.0 command has the
[earlier behavior](lisp.md#compatibility-across-versions).

`(add 1 2)` computes 3. `(quote (add 1 2))` builds a List containing a
name and two numbers. `(quasiquote (add 1 (unquote (add 1 1))))` builds
that same List. Only the inner addition is live. Running any of the three
programs requires no static check.

## Symbol operations

A symbol is a name as data. It has no scope or reference to a binding.
Here `s` means `(make-symbol "x")`. These are ordinary curried functions.
For example, `(symbol-name s)` contributes three source expressions and
`(symbol-eq s (make-symbol "x"))` contributes six. The contracts are
complete for the indicated inputs in all three systems.

| Call | Accepts | Pure operation | Result | Near miss |
| --- | --- | --- | --- | --- |
| `(make-symbol "x")` | String | Put the String's Char List under tag 12 | Symbol displayed as `SYMBOL("x")` | `(make-symbol s)` expects STRING |
| `(symbol-name s)` | Symbol | Put the same List under the String tag | String `"x"` | `(symbol-name "x")` expects SYMBOL |
| `(symbol-eq s (make-symbol "x"))` | Two Symbols | Compare the two name payloads with String equality | `TRUE` | A Symbol named `X` gives `FALSE`. A String in slot 2 is a type error. |
| `(symbol-to-string s)` | Symbol | Surround the escaped String display with `SYMBOL(` and `)` | String containing `SYMBOL("x")` | `(symbol-to-string "x")` expects SYMBOL |
| `(is-symbol s)` | Any supported data | Test just the outer tag | `TRUE` | `(is-symbol "x")` gives `FALSE` |
| `(is-list (list 1))` | Any supported data | Test just the outer tag | `TRUE`, also for NIL | `(is-list "x")` gives `FALSE` |

The first four functions use the [shared checker](../../core/typecheck.rkt).
Each demands the appropriate tag as its argument is needed. The first
two share the payload. Equality can stop on the first differing byte.
Rendering traverses the bytes as demanded. A wrong established input
fails every checker. At runtime, `(symbol-eq s "x")` gives
`ERROR(symbol-eq(arg2 expected SYMBOL got STRING))`. An incoming Error
keeps its root and gains the function's argument frame. A failure at
argument 1 of `symbol-eq` absorbs argument 2 without demanding it.

The predicates accept any [catalog data](../static-checking-contracts.md)
including Symbols. They propagate an incoming Error unchanged. They
don't inspect contents, call their argument as a user function or prove
that a branch is safe. They let a program choose a branch with `if`
without introducing a callback for every existing tag. A checker still
examines both branches. A function, an explicit universal, an unconstrained
rigid type variable or Error cannot establish the data restriction.
Keep [raw functions](../raw-function-printing-contract.md) outside this
runtime contract.

### Names and display

Take the identifier text **after** the restricted reader handles escaping.
Encode it as UTF-8, exactly as for an existing String literal. Preserve
case and every byte. A computed name may use any finite String, even when
its bytes are invalid UTF-8. For every such String `n`,
`(string-eq n (symbol-name (make-symbol n)))` gives `TRUE`.
No lookup or interning is needed.

```lisp
#lang attalambda
(print (quote (x |09| || |a b| λx)))
```

```text
[SYMBOL("x"), SYMBOL("09"), SYMBOL(""), SYMBOL("a b"), SYMBOL("\xCE\xBBx")]
```

Use the [String display escapes](../API.md#value-rendering-and-printing)
inside the wrapper, even in another container. Quote and backslash become
`\"` and `\\`. Use `\n`, `\t`, `\r` for newline, tab and return. Other
printable ASCII bytes, including a vertical bar, appear literally.
Every remaining byte uses exactly two uppercase hex digits, as in
`\x00`, `\x7F` and `\xFF`. Reading each escape as one byte makes the
display unambiguous. Printing `(symbol-to-string s)` displays the String
`"SYMBOL(\"x\")"`. Printing `s` itself displays `SYMBOL("x")`.
Ordinary List output keeps its brackets. This milestone adds no datum
reader, serializer or evaluator. Use `symbol-name` for lossless recovery.

### The type position

Write `(Symbol)` wherever a type is expected, including `(List (Symbol))`
and `(type-apply NIL (Symbol))`. The parentheses distinguish a new
zero-argument type constructor from an existing variable.

```lisp
#lang attalambda
(def keep =
  (type-lambda (Symbol)
    (lambda ((: x Symbol) (: y (Symbol))) x)))
(print ((type-apply keep Rat) 7 (quote x)))
```

All three checks must pass and execution must print `7`. The binder
names a variable. The second argument has the concrete type. The
System F signature can print as `(forall (a) (-> a (-> (Symbol) a)))`.
Replacing `(quote x)` with `"x"` preserves execution and both inference
passes but fails System F. Replacing `(Symbol)` with `(Symbol Rat)`
is invalid source. In a term, `Symbol` still needs a value binding.

## Reading and expansion

Read once with the existing restrictions. Treat apostrophe, backquote,
comma and comma-at exactly like the corresponding long forms. Resolve
the head by its binding before interpreting it. A local parameter, a
visible sequential `let` binding, a module definition even later in the
file, or a previous shell binding wins. A shadowed head in live code is
an ordinary call with live arguments. In a template it is an ordinary
data element. Generated constructors always keep their library bindings.

| Source form | Scope and expansion | Rejection |
| --- | --- | --- |
| `(quote d)` | Walk a datum with no live subexpressions, including under another `quote` or a comma. | Unsupported datum or wrong arity |
| `(quasiquote t)` | Enter a template at depth 1. A nested template retains its marker and visits its operand one level deeper. | Malformed marker or unsupported datum |
| `(unquote e)` | At depth 1 insert the ordinary expression, even at the root. At greater depth retain the marker and visit its operand one level shallower. | No enclosing template or wrong arity |
| `(unquote-splicing e)` | As for unquote, but an active splice contributes the elements of a List in a template List. | Also reject an active splice at the root or in a marker's operand slot. |

Each recognized marker takes exactly one operand. With no shadowing,
`(quote)`, `(quote x y)`, `(unquote 1)`, `(quasiquote ((unquote)))`
and `(quasiquote (unquote-splicing (list 1)))` are invalid in every mode.
In contrast, `(quote (unquote))` is a one-element List containing the
symbol `unquote` and passes all three checks.

A bare name in data is always a symbol. In templates only the three
template markers affect depth. An inner `quote` is just a name there.
Process an active escape's operand as an ordinary term in the surrounding
lexical environment. Never promote it to a definition or clause marker.
No pass may re-read data as source.

| Datum after reading | Hand construction | Example |
| --- | --- | --- |
| Identifier | `make-symbol` on its name | `'TRUE` becomes `(make-symbol "TRUE")`, `'NIL` becomes `(make-symbol "NIL")` |
| Exact Rat, String or ASCII Char | Same canonical literal | `'3/2`, `'"x"`, `'#\A` become `3/2`, `"x"`, `#\A` |
| Empty List | `NIL` | `'()` becomes `(list)` |
| Finite proper List | Recur on each element and use `list` | `''x` becomes `(list (make-symbol "quote") (make-symbol "x"))` |

Check this grammar on the reader's result. For example the existing
reader turns `(x . (y))` into `(x y)`. Reject the improper tail in
`'(x . y)`, vectors, host Booleans, inexact numbers, non-ASCII Char
literals and other unsupported data. The reader already rejects cyclic
graph notation, nested language declarations and reader extensions.
Report invalid source at the offending location in every mode (file
status 65), before any program effects. Retain the existing shell
recovery rules.

### Templates by hand

Build from the right. Start with `NIL`. For an ordinary element use
`(cons value rest)`. For an active splice use `(append e rest)`, even
at the end, so a final non-List cannot slip through. Each insertion
occurs exactly once. These are expansions of the two
[opening examples](lisp.md#1-look-at-an-expression-without-running-it)
with distinct names for the results.

```lisp
#lang attalambda
(def first = (list (make-symbol "if-zero") 0 (make-symbol "tmp") 9))
(def tmp = 7)
(def second =
  (cons (make-symbol "if-zero")
    (cons 0 (cons tmp (append (list 9) (type-apply NIL Rat))))))
(print (len first))
(print (len second))
```

Both lengths are 4 and the last element of both Lists is 9. The two
prints together produce `44`. All three checkers must reject each example
because the Lists mix a Symbol and a Rat. The hand-written type argument
lets System F check the tail independently. It erases to `NIL`.
Inspecting or printing the Lists never calls `if-zero`.

| Template | Equivalent construction | Printed result |
| --- | --- | --- |
| `(quasiquote (unquote (add 1 2)))` | `(add 1 2)` | `3` |
| `(quasiquote (1 (unquote (add 1 1)) 3))` | `(list 1 (add 1 1) 3)` | `[1, 2, 3]` |
| `(quasiquote (1 (unquote-splicing (list 2)) 3))` | `(cons 1 (append (list 2) (list 3)))` | `[1, 2, 3]` |
| `(quasiquote ((unquote-splicing (list 1)) (unquote-splicing (list 2))))` | `(append (list 1) (append (list 2) (type-apply NIL Rat)))` | `[1, 2]` |
| `(quasiquote ((unquote-splicing (type-apply NIL Rat)) 2))` | `(append (type-apply NIL Rat) (list 2))` | `[2]` |
| `(quasiquote (quasiquote (unquote x)))` | `(list (make-symbol "quasiquote") (list (make-symbol "unquote") (make-symbol "x")))` | `[SYMBOL("quasiquote"), [SYMBOL("unquote"), SYMBOL("x")]]` |

The first five pass all three checks. The last has no live reference to
`x` but fails all three because the outer List mixes a Symbol and a List.
Replacing `x` there with `(unquote 7)` makes 7 live and replaces only
`(make-symbol "x")` with 7 in the construction. With a local value named
`unquote`, `(quasiquote ((unquote x)))` instead gives the same data as
`(quote ((unquote x)))` and passes all three checks.

### Demand and failures

- An unused template or unselected branch demands nothing. An active
  insertion shares a referenced binding just as an ordinary argument
  would. Two separately written calls remain separate. Adapt the
  [two reads](lisp.md#sharing-at-runtime) by putting two insertions in a
  template and printing that List, then printing the next read. A shared
  binding yields first, first, second. Separate reads yield first, second,
  third. Skipping the template leaves first for the final read. The
  inserted Results have one common type. All three checks pass and
  consume no input.
- In `(quasiquote ((unquote-splicing 1) 2))` all three checkers reject
  the Rat operand. Running `(append 1 (list 2))` and the template gives
  `ERROR(append(arg1 expected LIST got RAT))`. Nothing demands the suffix
  on this failure. A preceding ordinary element adds the existing
  `cons(arg2 expected LIST)` frame.
- Use `(head (type-apply NIL (List Rat)))` instead of 1. All checks
  are partial because `head` can fail. The runtime Error starts with
  `EMPTY-LIST` and retains `head(result)` followed by
  `append(arg1 expected LIST)`. For an ordinary insertion of
  `(head NIL)`, `(cons (head NIL) NIL)` propagates that Error unchanged
  and skips the tail. A Result Err remains ordinary data.
- In `(def tree = 'tree)` there is no dependency and all checks pass.
  In `(def tree = (quasiquote ((unquote tree))))` the term is live,
  so reject the cycle just as for `(def tree = (list tree))`. Do the
  same for a splice or a live type wrapper. Keep the
  [shadowed case](lisp.md#compatibility-across-versions) invalid too.

## What the checkers see

A written `quote` or `quasiquote` in term position contributes **one**
expression. Its inert contents and the structural escape markers add
none. Count every active operand as ordinary source, including unused
ones. Each printed example below has two additional expressions for
the call and the reference to `print`. No synthetic constructor adds
coverage. Retain the smallest offending span, including an incompatible
literal inside a quoted List. An error in an insertion points to the
live source.

Use the existing homogeneous `list` rule at each level. Each ordinary
element contributes its type and each splice must supply a List of that
element type. In System F derive the inputs independently. Only a
nonempty construction with a unique supported element type can supply
that type to **generated** constructors and the final generated `NIL`.
The explicitly typed tail in the multiple-splice expansion above shows
that instance. Never use a sibling to specialize a user-written `NIL`.
An unresolved type leaves a gap. Always report independent conflicts,
even next to a gap.

The distinction is visible in 0.11.0. Printing `(list 1 2)` and
`(cons 1 (cons 2 NIL))` gives the same output. System F fully checks the
first and leaves the second partial. Both inference modes pass both.

| Expression inside `print` | Run | Simple | HM | System F | Source expressions in inference / F |
| --- | --- | --- | --- | --- | --- |
| `'(1 2)` | `[1, 2]` | Pass | Pass | Pass | 3 / 3 |
| `'(x y)` | `[SYMBOL("x"), SYMBOL("y")]` | Pass | Pass | Pass | 3 / 3 |
| `'()` | `[]` | Pass | Pass | Partial | 3 / 3 |
| `'((1) (2))` | `[[1], [2]]` | Pass | Pass | Pass | 3 / 3 |
| `'(add 1 2)` | `[SYMBOL("add"), 1, 2]` | Fail | Fail | Fail | 3 / 3 |
| `'(type-apply id Missing)` | Three Symbols | Pass | Pass | Pass | 3 / 3 |
| `(quasiquote ((unquote (type-apply (type-lambda (a) 1) Rat))))` | `[1]` | Pass | Pass | Pass | 4 / 6 |
| `(quasiquote ((unquote-splicing NIL) 2))` | `[2]` | Pass | Pass | Partial | 4 / 4 |
| `(quasiquote ((unquote-splicing 1) 2))` | Error from `append` | Fail | Fail | Fail | 4 / 4 |

Only the row with live type syntax gets `Input: erased` in the two older
modes. Inert `(type-apply id Missing)` constructs the same List as
`(list (make-symbol "type-apply") (make-symbol "id") (make-symbol "Missing"))`.
It imposes no arity, binding or type obligations. An active escape uses
all ordinary rules, including rejection of malformed annotations in
every mode. No checker runs an insertion.

## Walking a mixed tree

Save this as `walk.attl`. Start with the outer List. For each nested
List, `map` calls `replace` on its elements. For a symbol, compare its
name with `x`. Return `y` on a match and preserve everything else,
including the String `"x"`.

```lisp
#lang attalambda
(rec replace node =
  (if (is-list node)
      (map replace node)
      (if (is-symbol node)
          (if (symbol-eq node 'x) 'y node)
          node)))
(def original = '(add x (mult x 2) "x" ()))
(print (replace original))
```

```text
[SYMBOL("add"), SYMBOL("y"), [SYMBOL("mult"), SYMBOL("y"), 2], "x", []]
```

From a [prepared source checkout](../../README.md#run-it-from-source),
run the file and compare the reports. Each check exits 1.

```sh
racket runner/attalambda.rkt walk.attl
racket runner/attalambda.rkt --check=simple walk.attl
racket runner/attalambda.rkt --check=hm walk.attl
racket runner/attalambda.rkt --check=system-f walk.attl
```

To build the same input by hand, replace the initializer of `original`
with this expression. Keep the walker exactly as written.

```lisp
(list (make-symbol "add") (make-symbol "x")
      (list (make-symbol "mult") (make-symbol "x") 2)
      "x" (list))
```

Compare every element with `'(add y (mult y 2) "x" ())`. Print the
original again to check it still contains both `x` symbols. Also try
`'x`, a tree with no matches and `'(stdout "quiet")`. Only the first
changes. The last must never write `quiet` as a side effect.

All three report **FAIL** at line 8, column 32 (counting from zero).
The inner List starts with two Symbols and ends with the Rat `2`.
A List needs one element type.

- **Simple** also sees `node` used as a List by `map` and as a Symbol
  by `symbol-eq`. The predicates select a branch at runtime. They do
  not change the parameter's type within a branch.
- **Hindley–Milner** can give different uses of a definition different
  types. Inside this recursive function, the parameter still has one type.
- **System F** lacks annotations for the recursive name and its parameter.
  Those gaps do not hide the conflict it can establish in `original`.

For a version all three can check, give the transformation a flat List
of Symbols.

```lisp
#lang attalambda
(def replace (: name (Symbol)) =
  (if (symbol-eq name 'x) 'y name))
(print (map replace '(x z)))
```

This must print `[SYMBOL("y"), SYMBOL("z")]`. The same rule works
with `(list (make-symbol "x") (make-symbol "z"))`.
