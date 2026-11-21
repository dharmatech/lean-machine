# One line of imports per process

Lean keeps one list of environment extensions for the whole process,
and an import can add to it: the `initialize` declarations of the
modules it imports run, once each, and Mathlib's register extensions
and linters. An environment has a state for each extension there was
when it was made. Lean grows an environment's states after each import,
so a process that imports once, as `lean` does, never sees one without.

The desktop imports more than once: the desktop's own Lean at the start,
and later a Lean for each [set of imports](a-lean-for-each-set-of-imports.md).
Once one has Mathlib, Mathlib's linters run after every command in every
Lean, and in the desktop's own they read extensions it has no state for.
Lean panics, "invalid environment extension has been accessed", for
each.

`withAllExtensions` (Eval/Repl.lean) gives an environment a state for
every extension there is now, before each command: what Lean itself
does after an import, with the same function. That function is private
to Lean, so the desktop calls it by its compiled name,
`l___private_Lean_Environment_0__Lean_ensureExtensionsArraySize___boxed`,
which holds for the Lean the desktop is built with and may change in
another. A public way to do it would be a small change to propose to
Lean.

`desktop --libs` checks it: with `LEAN_ABORT_ON_PANIC=1`, a panic stops
the run.

[↑ Lean inside the desktop](README.md)
