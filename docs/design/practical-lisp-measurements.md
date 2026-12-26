# Practical Lisp measurements

These are observations from [I6](../../PLAN.md#phase-i6--run-the-utility-and-measure-practical-use)
on 2026-12-26 UTC. The programs use the [public modules](practical-lisp.md#five-modules)
in the checkout. The executable was the [reviewed Linux build](../../PLAN.md#review-of-system-f-omega)
from `d3b10b7` with corrected Racket CS 9.3. Its version string still
reads `AttaLambda 0.11.0`. The published binary with that number
predates modules.

The host ran Linux 6.17.0-35-generic on an Intel Core i5-8350U, x86-64.
A Python 3.12.3 driver used pipes, a monotonic clock and Linux `wait4`.
Each row represents one fresh process. Total time includes startup
and exit. Peak resident memory (RSS) covers the entire child process,
including expansion and the runtime. Other work ran on the machine,
including a separate memory experiment during part of this run.
Small timing differences are inconclusive.

## Direct and interpreted calls

Each client signaled readiness before reading input. **Ready** runs
from launch to the first `ready` line. **Work** runs from there to
end of output, including input, evaluation and writing the answers.
The driver sent `a\nb\n` sixteen times and closed the pipe. Every
process returned all 32 lines exactly and exited 0.

| Case | Ready (s) | Work (s) | Total (s) | Peak RSS (KiB) |
| --- | ---: | ---: | ---: | ---: |
| depth 1 direct | 2.1202 | 1.9651 | 4.0854 | 207,108 |
| depth 1 guest | 7.4440 | 2.5491 | 9.9933 | 218,820 |
| depth 4 direct | 1.7987 | 1.9406 | 3.7394 | 205,920 |
| depth 4 guest | 8.3464 | 5.6484 | 13.9948 | 252,656 |
| depth 12 direct | 1.5334 | 1.2879 | 2.8214 | 217,472 |
| depth 12 guest | 10.0254 | 10.5517 | 20.5771 | 257,452 |
| uses 1 direct | 1.5722 | 1.6051 | 3.1773 | 219,684 |
| uses 1 guest | 8.7045 | 11.0957 | 19.8003 | 238,336 |
| uses 4 direct | 1.5800 | 1.3809 | 2.9610 | 219,564 |
| uses 4 guest | 7.4301 | 13.0119 | 20.4421 | 257,508 |
| uses 12 direct | 1.6377 | 1.4726 | 3.1104 | 219,604 |
| uses 12 guest | 8.4489 | 10.9669 | 19.4159 | 257,696 |

The interpreter walks the syntax and checks scope on every call.
Deeper terms took more time in this series. The second series held
the call count and tree shape fixed. Using a shared binding more often
showed no consistent increase. The [marker experiment](practical-lisp.md#how-often-does-an-argument-run)
directly tests how many times an argument starts.

### Reproducing the inputs

Here is the direct client at depth one. Supply this entry alone to
`--program`.

```lisp
#lang attalambda
(module bench
  (import)
  (export)
  (def work line = ((lambda (x) x) line))
  (rec run u =
    (let ((input (read-line u)))
      (if (is-ok input)
          (option-case (unwrap-ok input)
            (lambda (line)
              (if (is-ok (stdout (string-append (work line) "\n"))) (run UNIT) (exit 1)))
            UNIT)
          (exit 1))))
  (stdout "ready\n")
  (run UNIT))
```

* **Depth** starts with `line` and wraps it in the identity call
  `((lambda (x) x) line)` once, four times or twelve times. Each
  wrapping takes the preceding expression as its argument.
* **Uses** starts with `line`, applies `f` one, four or twelve times
  and then applies `i` enough times to make sixteen calls. Put that
  expression in place of `line` in the body below. Both functions
  return their argument. The operand bound to `f` itself takes a call
  to obtain.

```lisp
(((lambda (f) (lambda (i) line)) ((lambda (g) g) (lambda (z) z))) (lambda (q) q))
```

For each **guest** client use `(import (lambda-interpreter interpret))`
and supply `examples/lambda-interpreter.attl` and `examples/lambda-terms.attl`
after the entry. Replace the input leaf with `(unquote line)` and pass
the entire expression to `interpret` inside one `quasiquote`. For example,
depth one becomes the following definition.

```lisp
(def work line = (interpret (quasiquote ((lambda (x) x) (unquote line)))))
```

## Processing a stream

To isolate startup, we ran `--version` and then the [scope utility](practical-lisp.md#check-terms-from-standard-input)
with immediate EOF. The first measures just starting the command and
printing its version. The second also reads and expands three files
and runs the entry through its first read.

Each batch used a new process with the same three files. The driver
first sent `7\n`. **Ready** includes the first `closed\n` reply.
It then sent `(lambda (x) x)\n` the stated number of times and closed
the input pipe. **Work** measures that batch through end of output.
Every completed run returned exactly one `closed\n` per line and
exited 0.

| Case | Ready (s) | Work (s) | Total (s) | Peak RSS (KiB) |
| --- | ---: | ---: | ---: | ---: |
| version | — | — | 1.0969 | 151,940 |
| empty | — | — | 8.0621 | 231,360 |
| batch 1 | 5.7462 | 0.2027 | 5.9490 | 252,120 |
| batch 64 | 6.1441 | 9.2982 | 15.4424 | 231,544 |
| batch 512 | 8.6376 | 93.3507 | 101.9884 | 252,132 |
| batch 2048 | 4.5598 | 251.6947 | 256.2552 | 252,420 |

The first 2,048-line attempt hit the driver's 240-second deadline.
The row records a fresh run with a 900-second deadline and identical
input. The completed run averaged about eight replies per second
after its first reply. Startup varied enough that the shortest run
is a poor predictor of sustained throughput.

### Can earlier lines be released?

Peak RSS alone cannot answer this. We also ran the same utility
from source on corrected Racket CS 9.3 with two test ports. The input
port provided one copy of `(lambda (x) x)\n` at a time. The output
port checked and discarded each `closed\n`. Before supplying the next
line or EOF, the driver checked that the reply count matched the line
count, requested three major garbage collections and sampled Racket's
`current-memory-use` at these checkpoints. No input or output history
was retained by the ports.

| Completed lines | Racket memory after collection (bytes) |
| ---: | ---: |
| 0 | 96,507,344 |
| 1 | 96,659,368 |
| 8 | 96,698,760 |
| 64 | 96,688,424 |
| 128 | 96,682,464 |
| 256 | 96,734,432 |
| 512 | 96,802,168 |
| 1,024 | 96,932,984 |
| 2,048 | 97,214,984 |

The last checkpoint came 312.39 seconds after starting `run-program`.
Live memory rose by 526,560 bytes from 64 through 2,048 replies.
This measures Racket-managed memory, including the test driver.

To identify the input values themselves, a disposable copy of the
host recorded a weak reference to each value returned by
`bytes->object-string` for 256 lines. A weak reference lets us check
whether an object survives collection without keeping it alive. As a
control the test also held every sixteenth value strongly. Before
the next read it requested three major collections.

| Lines | Kept deliberately | Still reachable |
| ---: | ---: | ---: |
| 16 | 1 | 1 |
| 64 | 4 | 4 |
| 128 | 8 | 8 |
| 256 | 16 | 16 |
| 256 after releasing controls | 0 | 0 |

The input Strings were collectible while the utility was still running.
That leaves a different question. What else stays live between lines?

### What stays live between lines?

The [utility](../../examples/lambda-check.attl) keeps a chain of
functions reachable through its top-level `run` binding. The
chain grows even on empty lines. Dropping the parser and all output
from the loop reproduced it.

On 2026-12-26 UTC we repeated the source experiment at `6d17d31`
on corrected Racket CS 9.3. Each row used a fresh process and the
same counting ports. After three major collections, we sampled
`current-memory-use` and the underlying Chez Scheme `object-counts`.
Each change below is from **128 completed lines** to the last
checkpoint, just before the port returned EOF.

| Loop | Last line | Additional live promises | Change in Racket memory (bytes) |
| --- | ---: | ---: | ---: |
| Utility, `(lambda (x) x)` | 2,048 | 1,920 | +536,896 |
| Same input, utility with explicit self-application | 2,048 | 0 | +44,456 |
| Utility, empty lines | 4,096 | 3,968 | +1,042,384 |
| Read only, `rec`, empty lines | 8,192 | 8,064 | +1,769,312 |
| Read only, named fixed point | 2,048 | 1,920 | +432,912 |
| Read only, inline fixed point | 2,048 | 0 | +24,472 |
| Read only, explicit self-application | 4,096 | 0 | +20,496 |
| Racket driver reading and writing the same bytes as the first row | 32,768 | 0 | −23,768 |

A **promise** stores a delayed computation and remembers its answer
when forced. In every row, the changes in the counts of lazy functions
and pairs each matched the change in composable promises exactly.
The byte column measures Racket-managed memory after collection,
including the driver. It cannot assign a precise size to one call.

The two fixed-point rows isolate the effect of naming the loop. Both
read empty lines and discard them. This is the inline version.

```lisp
#lang attalambda
(module self
  (import)
  (export)
  (def fix f = ((lambda (s) (f (s s))) (lambda (s) (f (s s)))))
  (def step next u =
    (let ((input (read-line u)))
      (if (is-ok input)
          (option-case (unwrap-ok input)
            (lambda (line) (next UNIT))
            UNIT)
          (exit 1))))
  ((fix step) UNIT))
```

For the named version replace the final line with these two lines.

```lisp
  (def loop = (fix step))
  (loop UNIT))
```

The [expansion of `rec`](../../lang/expander.rkt#L709) names the
result of applying the [fixed-point function](../../core/fix.rkt).
In the example, `loop` holds the first function returned by `step`.
It captures a delayed `(s s)` as `next`. Once called, that promise
remembers the next function, which captures another promise. Keeping
the first function reachable keeps the whole chain reachable. Calling
`(fix step)` directly lets earlier links go. In the self-application
control, `step` calls `(next next UNIT)` and the entry calls
`(step step UNIT)`, without `fix`.

### What changes with explicit self-application?

The second row used a temporary copy of the full utility. To repeat
it, make three substitutions in [the entry](../../examples/lambda-check.attl).

| Place | Original | Control |
| --- | --- | --- |
| Definition | `(rec run u =` | `(def run next u =` |
| Continue after a successful line | `(run UNIT)` | `(next next UNIT)` |
| Start | `(run UNIT)` | `(run run UNIT)` |

Both versions replied `closed` exactly 2,048 times and exited 0.
The control passes the same function to itself on every iteration.
It avoids the chain but adds a [self-application typing problem](practical-lisp.md#direct-programs-and-quoted-data).
Simple reports two additional unproved regions and HM one. All four
verdicts stayed the same.

The example still uses the ordinary `rec` form. Allow for memory growth
on long streams. These finite runs give no constant-space or termination
guarantee.

## Can we change the fixed point for every program?

We tried delaying each recursive call under an extra unary lambda.
In the named loop above, replace **both** occurrences of `(s s)`
inside `fix` with `(lambda (x) ((s s) x))`. Keep the binding of
`loop` and the input the same. In a separate run on corrected Racket
CS 9.3 at `978091a`, we collected garbage three times at each sample.

| Named read loop | Live bytes at 128 lines | At 2,048 lines | Change in live composable promises |
| --- | ---: | ---: | ---: |
| Original | 94,806,256 | 95,217,824 | +1,920 |
| Extra lambda | 94,741,016 | 94,746,632 | 0 |

The extra lambda can save space here because each call reconstructs
the next step. That also changes what repeated calls share. Try this
file with each version of `fix`.

```lisp
#lang attalambda
(def fix f = ((lambda (s) (f (s s))) (lambda (s) (f (s s)))))
(def step next =
  (if (is-ok (stdout "!"))
      (lambda (n) (if (eq n 0) 7 (next (sub n 1))))
      (exit 1)))
(def loop = (fix step))
(print (loop 1))
(print (loop 1))
```

The original prints `!!77`. So does replacing the definition of
`loop` with `(rec loop = (step loop))`. The first descent needs two
steps and the second reuses both. With the extra lambda we saw
`!!7!7`. The second descent repeats a write. See the
[regression test](../../tests/interactive-session-test.rkt) for a
third call that reaches a new depth.

Keep the existing rule for `rec`. A narrower change would need to
preserve sharing, including under partial application, and demonstrate
its benefit on the full utility. This experiment rules out one general
rewrite. It leaves open whether a different implementation can retain
less memory with the same observable behavior.
