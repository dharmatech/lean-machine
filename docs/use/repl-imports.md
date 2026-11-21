# Importing libraries

A REPL's first input may start with imports, as a Lean file's header
does:

```lean
import Std.Data.HashMap
```

The REPL's Lean is then the desktop's own with that library added, and
the lines after it can use it:

```lean
(({} : Std.HashMap Nat String).insert 1 "one").size
```

- **Imports come first.** Only a REPL's first input may import, and it
  may hold several `import` lines (Shift+Enter, or a paste) and commands
  after them, as the top of a file does. After it, an `import` gets
  Lean's own error: it must be used in the beginning of the file. For
  other libraries, open another REPL.
- **The first import waits, the rest share.** The first REPL to import
  a set of libraries waits for it: half a second for Std's HashMap,
  about 3 s for SymLean. A REPL that imports the same set later shares
  that Lean and starts at once. While an import runs, lines in other
  REPLs and reloads in the editor wait for it, and it waits for the
  ones already running. The Lean stays until the desktop quits,
  since Lean gives none of an import's memory back: about 0.5 GB for
  Std's HashMap, 4.6 GB for SymLean, and the same again for any other
  set of libraries that includes it.
- **Ctrl+C stops the waiting,** not the import, which goes on and is
  kept: the same import again finds it.
- **A library that isn't there** is said, and the REPL stays as it was,
  so you can try again.
- **Where libraries come from:** Lean's own (`Std`, and `Lean` itself,
  for metaprogramming, at about 1.6 GB), and libs/, the desktop's Lake
  project for other people's libraries, once it's built
  ([libs/](../../libs/README.md)).
- **Not the desktop's own modules:** a REPL has those it starts with.
  `import LeanMachine.Apps.Clock` is refused.
- **Files too:** a file whose header imports libraries reloads with
  Ctrl+R in the Lean for them, the same one REPLs get ([Reloading an
  app](reloading.md)).

## SymLean

With libs/ built, a REPL that starts with

```lean
import CAS
```

has [SymLean](https://github.com/Robertboy18/SymLean), a computer
algebra system whose answers come with the theorem Lean checked:

```lean
#cas [derive x] (x ^ 3)
```

```lean
#cas [roots x] (x ^ 5 - x - 1 = 0)
```

```lean
example (x : ℝ) (hx : x ≠ 0) : x / x = 1 := by cas
```

The REPL has no shortcut for typing `ℝ` or `≠`: paste lines that use
them. What `#cas` says under its answer comes folded into one line,
`[CAS.Command.details] More details ▸ 49 lines`.

More to paste, with what each shows: [Algebra with proofs: SymLean in
the REPL](../explore/symlean.md).

A file may start with `import CAS` too: Derive.lean, in the desktop's
folder, does. Open it in the editor, press Ctrl+R, and put the cursor
on the `#cas` line to see the answer.

How it works: [A Lean for each set of imports](../design/lean/a-lean-for-each-set-of-imports.md)

[↑ The REPL](repl.md)
