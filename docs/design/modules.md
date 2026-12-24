# Modules and libraries

The candidate on `milestone-lisp-modules` implements this design.
The published 0.11.0 command predates modules.

The [third Lisp milestone](../../PLAN.md#lisp-milestone-3--modules-and-libraries)
lets two clients use one definition or one macro. The caller chooses
the files. The program says which **names** it needs from those files.

## Choosing sources

A caller supplies the entry file first and every library explicitly.
Library order on the command line does not matter. Paths are relative
to the caller's working directory unless absolute. A path beginning
with a dash needs a directory prefix such as `./`.

```sh
attalambda --program main.attl left.attl right.attl numbers.attl
attalambda --check --program main.attl left.attl right.attl numbers.attl
attalambda --check=simple --program main.attl left.attl right.attl numbers.attl
attalambda --check=system-f --program main.attl left.attl right.attl numbers.attl
```

Plain `--check` still means `--check=hm`. A single entry with no
imports is also a program. Without `--program` the command retains its
ordinary one-file grammar. For example, this still prints `5`.

```lisp
#lang attalambda
(def import x = (add x 1))
(print (import 4))
```

Check every supplied path using the [source restrictions](../../runner/source-file.rkt).
Reject dotenv path components, including names ending in `.env` or
containing `.env.`, before opening a file. Check resolved parent
paths as well. Require a regular file with a lowercase `.attl`
extension, no final symlink, the exact language declaration and UTF-8.
Reject repeated filesystem identities, including hard links and paths
through different names for one directory. Capture each file once,
in argument order. Use the captured text even if a path is replaced.
There is no claim of atomic capture across a changing filesystem.

The complete set of snapshots is the input to one invocation. Neither
the language nor the checker can grow it. No directory search, inferred
filename, package lookup, source-provided transformer or Racket module
path is available. An import cannot read anything. Program effects
retain their existing authority when explicitly demanded during execution.

## Four files

Save this library as `numbers.attl`. Its module name is `numbers`.
Only `if-zero` is visible to clients.

```lisp
#lang attalambda
(module numbers
  (import)
  (export if-zero)
  (def zero? (: n Rat) = (eq n 0))
  (define-syntax if-zero
    (syntax-rules ()
      ((_ test yes no)
       (let ((tmp test)) (if (zero? tmp) yes no))))))
```

In `left.attl`, the local `zero?` and `tmp` test both sides of hygiene.
The template retains the library's helper and the supplied `tmp`
retains its caller's value.

```lisp
#lang attalambda
(module left
  (import (numbers if-zero))
  (export first)
  (def first =
    (let ((tmp 7) (zero? (lambda ((: n Rat)) FALSE)))
      (if-zero 0 tmp 9))))
```

In `right.attl`, give the imported macro a local name.

```lisp
#lang attalambda
(module right
  (import (numbers (rename if-zero choose)))
  (export second)
  (def zero? (: n Rat) = TRUE)
  (def second = (choose 1 4 8)))
```

In `main.attl`, import both results. The program prints `[7, 8]`
and must pass all three checkers.

```lisp
#lang attalambda
(module main
  (import (left first) (right second))
  (export answers)
  (def answers = (list first second))
  (print answers))
```

## Declarations and scope

Each file in program mode contains exactly one form.

```lisp
(module name
  (import (library item ...) ...)
  (export name ...)
  body ...)
```

- Module names and binding names are identifiers. Each import group names
  one module and selects one or more bindings. An item is an identifier
  or `(rename original local)`. The latter introduces only `local`.
  Values and macros use the same rules. Renaming preserves identity,
  including when matching a literal in a macro pattern. Quoted names
  keep their written spelling.
- Both header clauses are required, even when empty. Each module has
  one name, independent of its file name. Each dependency occurs once
  per importer. A binding can be selected once per dependency. Repeated
  exports, repeated local names and conflicts between imports and
  definitions are errors. Private names can coincide across modules.
- Export only local `def`, `rec` and `define-syntax` bindings. A name must
  be defined, even in the entry file. No re-export of imports. Use an
  ordinary local definition to expose a client value. Private names do
  not enter clients' scopes. Public language bindings stay available.
- In a module header and its top-level declarations, reserve `def`, `rec`,
  `define-syntax` and the language hooks `#%app`, `#%datum`, `#%top` and
  `#%module-begin` against definition or import as a local binding.
  The existing rules for macro names still apply. Header words including
  `import` have no special meaning inside expressions. An ordinary
  binding with that name still works. A generated form cannot change
  the header, add a declaration or select a file.
- Libraries contain only definitions and macro declarations. Only the
  entry may also contain expressions. Collect declarations throughout
  each module, preserving forward references, ordinary local shadowing
  and the existing recursive-definition restrictions.

## Linking and demand

Resolve the entry's imports depth first in header order, visiting each
module once. Require every supplied module to be reachable. In the
example, finish `numbers`, then `left`, then `right`, then `main`.
Both paths to `numbers` refer to the same bindings. An edge from
`numbers` back to `left` closes a cycle. Reject it at that import,
even if no value would demand it. Reject missing modules, unexported
names, ambiguous imports and extra inputs before evaluation.

Give each file a distinct lexical scope. Link imports directly to their
defining identities. Expand the resulting unit in dependency order
using the existing [macro limits](hygienic-macros.md#limits-and-failures)
once across the program. A template can refer to its private helpers,
including other macros. Caller syntax keeps its own scope. Expand the
whole program before running any expression. A late syntax error must
prevent even the first print.

Each run has fresh bindings. Retain one lazy definition per identity.
Only entry expressions demand results, in order, without automatic
echo. The [shared input example](lisp.md#sharing-at-runtime) must produce
`first`, `first`, `second` inside the three Results. Omitting the first
two prints leaves `first` for the last read. Executing another run starts
again with fresh suspensions. Linking adds no runtime data or primitive.

## Checking and diagnostics

Check one program with one checker state. Count every definition in
every reachable module once, including private and unused definitions.
Header forms add no judgments. Preserve source IDs, macro provenance,
coverage and type erasure as in single files. The
[three identity variants](lisp.md#sharing-during-checking) keep their
verdicts even if the imports are reversed. In particular, `simple`
must see both clients constrain one type, HM can generalize `id`,
and System F requires explicit polymorphism for a full pass.

Show the entry and dependency edges with file names in the report.
Disambiguate definitions by their source. Preserve the original file,
one-based line and zero-based column for problems, including a macro's
definition, selected rule and caller. Escape untrusted names and paths.
A type error in unused code fails checking and causes no execution.
Checking never instantiates a program, consumes program input, or reads
history. The run path never invokes a type checker.

Use the existing statuses. Invalid command shape is 64, invalid source
or graph is 65, and refused or unavailable input is 66. Diagnostics
for path failures identify the supplied path. Invalid declarations and
edges identify their source. Internal and report failures are 70,
interruption is 130. Completed checks return 0, 1 or 2 for full pass,
conflict or partial, with conflicts taking precedence.

## Interactive loading

```text
:load-program "main.attl" "left.attl" "right.attl" "numbers.attl"
answers
:names
:reset
```

Require one or more quoted paths in the same order as the command.
Keep `:load "file.attl"` for ordinary files. The program starts from
the public language without prior shell bindings. Run its expressions,
then publish only the entry's exports to the prompt, including macros.
Private definitions remain available through captured references.
Replace matching names together on success. Other previous names
survive. Old closures and macros keep the bindings they captured.
Errors or interruption before publication discard the new bindings.
Effects already performed cannot be undone. Reset clears the session.
Use the ordinary shell diagnostic, recovery, history and status rules.
