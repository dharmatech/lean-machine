# A Lean for each set of imports

A Lean's imports are fixed when it's made, so a REPL that imports a
library needs a Lean made for that: the desktop's own modules and the
library, imported together. `Leans` (Eval/Leans.lean) keeps each one
by the libraries it adds, sorted, so every REPL that imports the same
set shares one. They're kept until the desktop quits: Lean gives none
of an import's memory back, and the desktop's own is one of them.

Lean finds a module along a search path: the desktop's library, Lean's
own, then, for an import of libraries, libs/'s folders, last, so that no
package there can stand in for a module of Lean's or the desktop's. The
desktop's own Lean is imported without them.

Imports go one at a time, each on a thread of its own, which no stop
reaches: a stop in the middle of an import could leave Lean's global
state half made. A REPL waiting for one polls its cancel token, so
Ctrl+C ends the wait at once, and the import finishes for whoever asks
next.

A REPL is like a Lean file being typed: imports may come only in its
first input. "First" can't mean "while the REPL has no Lean", since a
REPL [asks for its Lean](repl-asks-for-lean.md) as it opens. A REPL's
Lean is `fresh` instead until a command has been elaborated in it; an
empty line, which is how a REPL asks, keeps it fresh. A header that
fails keeps it fresh too, so a typo can be fixed.

A file's header is the same: Ctrl+R in the editor gets the Lean for
the libraries it imports from `Leans`, and the rest of the file is
elaborated there. Each import is one of three kinds. Built in: the
desktop's own Lean has it (Init, and the desktop's modules a REPL has:
`replImports` and what they import). Library: compiled by Lean, the
desktop's build, or libs/, imported once and shared, never reloaded.
Live: the desktop's own modules its Lean lacks, the apps among them,
whose source would be elaborated as the file is; that isn't built, so
they're refused (`beyond`, Eval/Leans.lean).

What it costs, measured 2026-11-21: Std's HashMap, half a second and
0.5 GB; SymLean, 2.5 s and 4.6 GB, and 1.1 s more for Tab's index. A
second set that also has SymLean in it costs as much again, 6 s and
5.2 GB: two Leans share none of what they imported.

Importing Mathlib broke a rule Lean keeps without saying: [one line of
imports per process](one-line-of-imports.md).

[↑ Lean inside the desktop](README.md)
