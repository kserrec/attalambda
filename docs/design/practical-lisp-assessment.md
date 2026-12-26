# What can a Lisp library author do today?

The [interpreter and scope utility](practical-lisp.md) run entirely
as AttaLambda programs. They pass functions, build and inspect trees,
and handle a stream one line at a time. The examples below explore
where those techniques carry over and where they stop.

These small clients use the [same Linux build and measurement method](practical-lisp-measurements.md)
as the two programs. The source launcher at `5444fd3` gave identical
output, diagnostics and exit statuses. The [tests](../../tests/practical-lisp-test.rkt)
run the macro, its hand expansion and the argument examples directly
from this page. Save each block under the filename above it.

## Share a binding form between files

What will `(total start 3 5)` mean if both the macro and its caller
bind `start`, and the caller even replaces `add`?

**`rules.attl`**

```lisp
#lang attalambda
(module rules (import) (export total)
  (define-syntax total
    (syntax-rules ()
      ((_ item ...)
       (let ((start 0)) (reduce add start (list item ...)))))))
```

**`client.attl`**

```lisp
#lang attalambda
(module client (import (rules total)) (export)
  (def start = 7)
  (def add x y = x)
  (print (list (total) (total start 3 5))))
```

Run `attalambda --program client.attl rules.attl`. The result is
`[0, 15]`. The repeated pattern `item ...` accepts zero or more
expressions. The `start` in the second call still means 7. The
macro's own `start` means 0 and its `add` still means addition.
This separation of bindings is **hygiene**.

Here is the hand expansion. Give the introduced name and the
caller's function fresh names so every reference is unambiguous.
Run it with `attalambda --program hand.attl` for the same answer.

**`hand.attl`**

```lisp
#lang attalambda
(module client (import) (export)
  (def start = 7)
  (def keep-first x y = x)
  (print (list (let ((initial 0)) (reduce add initial (list)))
               (let ((initial 0)) (reduce add initial (list start 3 5))))))
```

To explore the exported form, start `attalambda --repl --no-history`
in the directory containing the files. The library alone exports
`total`. Loading the client would export nothing.

```text
:load-program "rules.attl"
:names
(total)
(let ((start 7) (add (lambda (x y) x))) (total start 3 5))
:quit
```

The shell lists `total`, then shows `=> 0` and `=> 15`.

### Debug one expansion

Add a check flag before `--program`. Simple and Hindley–Milner
(`--check=simple` and `--check=hm`) fully check both clients. The
default `--check` matches Hindley–Milner. The macro report counts
10 surviving source expressions across two expansions. The hand
expansion has 22 source expressions. Both define two functions or
values.

System F and Fω (`--check=system-f` and `--check=system-f-omega`)
return partial reports for both clients. They need types for the
two parameters on line 4 and type arguments for `print` and the
empty List. In the macro version, the last diagnostic points to
`rules.attl:6:42` in expansion 1, the empty call. In the hand
expansion it points directly to `hand.attl:5:54`.

Change just the `3` to `TRUE` in the macro client. All four checks
now fail in **expansion 2**. Its call starts at line 5, column 23,
with arguments at columns 30, 36 and 41. Compare where each report
finds the mismatch.

| Checkers | Conflict location | What disagrees |
| --- | --- | --- |
| Simple and HM | `rules.attl:6:42` | The generated `cons` puts `TRUE` before a tail containing `5`. The head requires Bool elements, but the tail has Rat elements. |
| System F and Fω | `client.attl:5:36` | The first item, `start`, has type Rat. The second, `TRUE`, has type Bool. |

Both point to the same requirement. Every element of a List must
have the same static type. Replacing `3` with the unbound name
`missing` instead stops expansion at column 36 with the call,
definition and rule locations. Neither diagnosis requires running
the program.

## Read, transform and write data

[Quotation](lisp-data.md) constructs data in source. The utility's
[parser](practical-lisp.md#reading-a-line) reads a smaller format
from a String. A display value need not be readable in that format.
For these two clients, supply `lambda-line.attl` from the
[examples](../../examples/lambda-line.attl) after the entry file
with `--program`.

**`render.attl`**

```lisp
#lang attalambda
(module render (import (lambda-line parse-line)) (export)
  (def reject u = 'malformed)
  (def read-back text = (parse-line text reject reject (lambda (x) x)))
  (print (read-back (value-to-string 'x))))
```

This prints `SYMBOL("malformed")`. The display of the Symbol
`x` is `SYMBOL("x")`, while the parser expects just `x`.
For data in the parser's domain we can transform the tree into
text with `map` and `reduce`, then parse that text again.

**`write.attl`**

```lisp
#lang attalambda
(module write (import (lambda-line parse-line)) (export)
  (def join words =
    (list-case words
      (lambda (first rest)
        (reduce (lambda (text word)
                  (string-append text (string-append " " word)))
                first rest))
      ""))
  (rec write-term tree =
    (cond
      ((is-symbol tree) (symbol-name tree))
      ((is-list tree)
       (string-append "(" (string-append (join (map write-term tree)) ")")))
      (else (rat-to-string tree))))
  (def reject u = (exit 1))
  (def round-trip tree =
    (print (parse-line (write-term tree) reject reject (lambda (x) x))))
  (round-trip 'x)
  (round-trip '())
  (round-trip '((lambda (x) x) 7)))
```

The three adjacent results are `SYMBOL("x")`, `[]` and
`[[SYMBOL("lambda"), [SYMBOL("x")], SYMBOL("x")], 7]`.
This writer assumes parser-compatible names, nonnegative integers
and proper Lists of such data. It cannot preserve original spaces
or leading zeros. Strings, arbitrary Symbols and fractions would
need a wider format with explicit rules for escaping and numbers.

## Pass functions and vary the argument count

Run the remaining files singly, for example `attalambda spread.attl`.
The macro handles a variable number of expressions in source.
For an existing List of values, `(reduce add 0 '(7 3 5))` returns
15. It works for any finite count of Rats, including zero.

What if the function takes its arguments one at a time?
`(print (apply add '(1 2)))` fails with unknown name `apply`.
We can define the operation by repeated unary application.

**`spread.attl`**

```lisp
#lang attalambda
(rec apply-list f xs =
  (list-case xs (lambda (x rest) (apply-list (f x) rest)) f))
(print (list (apply-list add '(1 2))
             ((apply-list add '(3)) 4)
             ((apply-list add NIL) 5 6)
             (reduce add 0 '(1 2 3 4))))
```

The result is `[3, 7, 11, 10]`. Two arguments finish `add`,
one leaves a function waiting for one more, and zero leave
`add` itself. The caller must know how many arguments make sense.
A numeric result cannot accept an extra argument.

This also changes when effects happen.

**`demand.attl`**

```lisp
#lang attalambda
(rec apply-list f xs =
  (list-case xs (lambda (x rest) (apply-list (f x) rest)) f))
(def ignore x = 42)
(print (ignore (stdout "D")))
(print (apply-list ignore (list (stdout "L"))))
```

The output is `42L42`. The direct call never needs its argument,
so `D` never appears. Constructing a typed List demands enough of
its element to check the tag. That runs the second write, producing
`L` even though `ignore` still returns 42. Use direct calls when
arguments must remain suspended. The List helper is useful for
values that are already available.

## Compose recursive helpers

The [interpreter](../../examples/lambda-interpreter.attl) uses a
recursive evaluator and passes functions to its helpers. A pair
of definitions that call one another encounters a different rule.

**`cycle.attl`**

```lisp
#lang attalambda
(def even-n n = (if (is-zero n) TRUE (odd-n (sub n 1))))
(def odd-n n = (if (is-zero n) FALSE (even-n (sub n 1))))
(print (even-n 4))
```

The loader rejects the cycle at line 2, column 5. Only self
recursion via `rec` is permitted. Here the two cases differ by
one bit of state. Thread that state through a single function
and specialize it twice by partial application.

**`parity.attl`**

```lisp
#lang attalambda
(rec parity even n =
  (if (is-zero n) even (parity (not even) (sub n 1))))
(def even-n = (parity TRUE))
(def odd-n = (parity FALSE))
(print (list (even-n 4) (odd-n 4) (odd-n 3)))
```

This prints `[TRUE, FALSE, TRUE]`. The example assumes nonnegative
integers. Each step toggles the answer to use at zero. This solves
the example without general mutual recursion.

## Measured costs

Each row is one fresh Linux process, including startup. The
rejected examples exit 65 before execution. Times include different
amounts of work and cannot isolate the cost of macro expansion or
a single call. Peak resident memory covers the whole process.

| Input | Seconds | Peak KiB |
| --- | ---: | ---: |
| Display then parse | 3.1792 | 219,104 |
| Write then parse three trees | 3.8553 | 217,444 |
| Unknown `apply` | 1.0574 | 163,820 |
| Three applications and one reduction | 1.8445 | 179,264 |
| Direct and List demand | 1.2041 | 182,524 |
| Rejected cycle | 0.9528 | 164,028 |
| Three parity calls | 1.1824 | 180,152 |
| Print the reduction of 7, 3 and 5 | 1.2097 | 189,344 |
| Macro client | 1.4690 | 195,548 |
| Hand expansion | 1.2811 | 195,276 |
| Check `TRUE` with Hindley–Milner | 0.9435 | 170,956 |
| Unbound `missing` | 0.9590 | 206,096 |

## Recommendation

Keep the existing language for both programs. A library writer for
the parser's format would be useful if another client needs to save
terms. Specify its input domain and test round trips first. A general
`apply` would need an explicit demand contract. Mutually recursive
definitions would need rules for allowed cycles, checking and
initialization. Neither program requires those changes. The
[stream measurements](practical-lisp-measurements.md#processing-a-stream)
give a more immediate limit on practical use.
