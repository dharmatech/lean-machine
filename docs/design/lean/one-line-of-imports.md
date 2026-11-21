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
another. It's called only once a library has been imported, so a
desktop that imports none never does. A public way to do it would be a
small change to propose to Lean.

That covers commands after an import, not during one. An import adds
its linters and extensions while it runs, so a command running then, in
any Lean, could meet a linter added after the command began, and Lean
panicked the same way: a reload of Clock.lean did, while SymLean was
being imported. So imports and commands take turns, process-wide (the
gate in Eval/Repl.lean): an import keeps new commands from starting and
waits for the ones running, a REPL's input or a reloaded file as a
whole, and they wait while it runs. A stop still ends a wait. A run cut
off at a safepoint never counts itself out, as Lean code past the cut
doesn't run, so an import counts a run stopped a second ago as over: by
then it has been cut off.

`desktop --libs` checks both: lines in a REPL and Clock.lean reloaded
while SymLean is imported, and a line already running when it begins.
With `LEAN_ABORT_ON_PANIC=1`, a panic stops the run.

[↑ Lean inside the desktop](README.md)
