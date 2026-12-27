# Comparing checks without running a program

The question behind this tool is what changed when we edited one
expression. The answer needs three different pieces of evidence.

1. What expression did we write, and what did a macro substitute?
2. Which term did the inference systems see after erasure?
3. What did each system establish here and in the program as a whole?

This is the design for Phase T2. The commands below are proposed.

## Scope

Use a checkout with corrected Racket CS 9.3. The tool belongs in
`tooling/` and has its own terminal entry point. It reads a saved file
or an explicitly supplied, closed program. A learner at a Racket prompt
can keep one snapshot and ask about several locations. The AttaLambda
prompt continues to own its running session and its program input.
The 0.12.0 executable, source grammar, module graph, contracts, type
rules, interactive commands and runtime stay as they are.

```sh
racket tooling/learn.rkt example.attl
racket tooling/learn.rkt --at 5 36 --program client.attl rules.attl
racket tooling/learn.rkt --at 6 42 --in rules.attl --program client.attl rules.attl
```

Use the printed start of an expression or macro call, with lines
from one and columns from zero. Match the path exactly as supplied.
Default to the first file. A selector never opens another path.
Report every matching occurrence, including repeated substitutions.
An erased form has no judgment of its own in inference. A discarded
argument has no surviving judgment. Neither one counts as a success.

## Where the evidence comes from

- Use the launcher's file inspection and program loader. Read each
  file once. Keep the spelling and coordinates from that same snapshot.
  Keep the restricted reader and the existing source diagnostics.
- Request one validated analysis view from the existing expander.
  Use the recorded call, rule, parent and emitted occurrences for each
  macro step. A nested rule can rewrite that intermediate result again.
  Do not rematch syntax or resolve bindings from printed names.
- Use the checkers' erasure. Show each definition once, along with the
  top-level expressions. Label bindings with distinct numbers and use
  those same numbers at references. Show curried applications and unary
  lambdas, the application behind each sequential `let`, the fixed-point
  function behind `rec`, and List construction behind quotation. Keep
  public operations and literal encodings as readable abbreviations.
  This view describes lowering. It promises no evaluation trace or
  termination result. Never demand a term to explain it.
- Run the same four analyses and coverage checks on that view. Retain
  their expression IDs, types, proofs, conflicts and gaps. A local
  result can be known even when the enclosing call fails. Distinguish
  the selected occurrence from the whole-program verdict. Keep conflicts
  and gaps visible together. Use the ordinary checker for the complete
  report and for enforcing a passing exit status.
- Produce a complete explanation before writing it. Escape control
  characters in names and paths. Exit 0 for a completed comparison,
  including disagreements, 64 for incorrect usage or an unknown location,
  65 for invalid source, 66 for unavailable input, 70 for an internal
  or output error and 130 for interruption. Never read standard input,
  write history or instantiate the program.

## Acceptance exercises

Start with [the macro client](practical-lisp-assessment.md#debug-one-expansion).
Changing `3` to `TRUE` leaves the file readable. All four checks
fail. At `client.attl:5:36`, follow the argument into expansion 2 and
distinguish the caller's `start` from the template's `start`. The
inference checks find the conflict at `rules.attl:6:42`. The explicit
systems find it at the argument itself. The other expansion has a
separate empty List obligation. A second use of the same template
must never overwrite the first one's evidence.

In [one computation, four checks](../../PLAN.md#one-computation-four-checks),
choosing the universal type lets System F and Fω check the term fully.
Choosing `Rat` makes both reject the second `x`. Simple and HM leave
the self-application unproved in both files. The two files must yield
identical erased terms. Running them separately prints `42`.

Also cover typed and untyped files, aliasing across modules, nested,
duplicated and discarded macro arguments, quotation and splicing,
constructor kinds, invalid source, effectful and divergent bodies,
and snapshot reuse after a file changes. Compare verdicts with
`--check`. Check that both the terminal and programmatic paths work
without registering the checkout as a package.
