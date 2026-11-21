# Libraries

Libraries for the desktop's REPLs to import, built apart from the
desktop. Building or running Lean Machine never reads this folder: only
Lake, run in it, downloads and builds anything. Without it the desktop
works as before.

It holds three small files, not the libraries' code:

- [lakefile.toml](lakefile.toml): which libraries, at which release
- [lake-manifest.json](lake-manifest.json): the exact commit of each, and
  of every package they use
- [lean-toolchain](lean-toolchain): the desktop's own Lean, since a
  library's compiled files only work with the Lean that built them

A REPL whose first input is `import CAS` has SymLean:
[Importing libraries](../docs/use/repl-imports.md).

## SymLean

[SymLean](https://github.com/Robertboy18/SymLean) is a computer algebra
system: derivatives, integrals, limits, series, roots, Gröbner bases and
more, where each answer comes with a theorem that Lean's kernel checks.
Its library is `CAS`:

```lean
import CAS

#cas [derive x] (x ^ 3)    -- 3*x^2
```

It's built on Mathlib, which makes it large.

## Building it

```sh
cd libs
lake exe cache get
lake build CAS
```

`lake exe cache get` fetches the packages, at the commits the manifest
names, and Mathlib's prebuilt files; a second copy of `libs/` unpacks
those from `~/.cache/mathlib` without downloading them again. The build
compiles FloatLib and SymLean.

## What it costs

Measured 2026-11-21 on a 16-core machine with 61 GB of memory. The last
rows are `lake env lean` on a file with `import CAS` and one example from
SymLean's README, a run each; the examples' times are what each adds to
the import.

| What | Cost |
| --- | --- |
| Download | 458 MB of Mathlib's files, kept in `~/.cache/mathlib`, and the packages' git clones (Mathlib's is 44 MB) |
| On disk | 9.8 GB in `libs/.lake`: Mathlib 6.8 GB, SymLean 2.0 GB, FloatLib 0.4 GB |
| Build | 12½ minutes for 805 modules; one Lean process peaks at 7.2 GB |
| `import CAS` | 3.7 s and 4.75 GB of memory (4.9 s the first time) |
| `#cas [derive x] (x ^ 3)` | 0.2 s |
| `#cas [roots x] (x ^ 5 - x - 1 = 0)` | 0.4 s |
| `∫ x in (0 : ℝ)..1, x * Real.exp x = 1 := by cas` | 0.6 s |

## In the desktop

`.lake/build/bin/desktop --libs` imports `CAS` in the desktop's own
process, as a REPL whose first line is `import CAS` does, and types
SymLean's examples into such a REPL. It draws that REPL to
`.lake/test/libs-symlean.png`, reloads a file that imports `CAS`
(`libs-editor.png`), pastes the blocks of the [SymLean
worksheet](../docs/explore/symlean.md) into a REPL
(`explore-symlean.png`; the plots of SymLean's expressions it opens,
side by side, in `explore-symlean-plots.png`), and checks that lines in a REPL and a reload
in the desktop's own Lean wait for the import rather than panic, and
that a REPL there still works after Mathlib is in the process (run it with
`LEAN_ABORT_ON_PANIC=1`: [One line of imports per
process](../docs/design/lean/one-line-of-imports.md)). Measured the
same day:

| What | Cost |
| --- | --- |
| The REPLs' Lean with `CAS` | 2.7 s, and 4.6 GB more memory (483 → 5,115 MB) |
| Its name index, for Tab | 1.1 s more |
| `#cas [derive x] (x ^ 3)` | 0.19 s |
| `#cas [roots x] (x ^ 5 - x - 1 = 0)` | 0.28 s |
| `∫ x in (0 : ℝ)..1, x * Real.exp x = 1 := by cas` | 0.54 s |
| A second Lean with `CAS` in it (and Std's HashMap) | 6 s, and 5.2 GB more |

That's as fast as `lake env lean`, and the desktop's own modules still
work beside Mathlib in that Lean: `world` answers as usual.

[↑ Lean Machine](../README.md)
