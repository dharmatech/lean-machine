# The REPL

The REPL evaluates Lean in the desktop's own process: Init and the
desktop's modules but its apps, and the libraries its first input
imports, if any ([Importing libraries](repl-imports.md)), with
`LeanMachine` open (the apps are
values in `(← world).catalog`, by the name of their declaration:
``do launch ((← world).catalog.lookup `LeanMachine.clock).get!`` opens a
clock). A line is Lean commands
(`def sq (n : Nat) := n * n`, `#eval`, `namespace`, `open`) or a term,
evaluated as `#eval` would (`sq 12`); what Lean says comes back under
it, errors in red.

A trace comes back folded: each section, with all that's under it, is
one line that says how many it hides. Lean's own
(`set_option trace.Meta.synthInstance true in #synth Inhabited (Nat × Nat)`)
ends `[Meta.synthInstance] ✅️ Inhabited (Nat × Nat) ▸ 15 lines`. A section
can't be opened yet, and a copy brings the folded lines.

Click in the REPL and type; Left, Right, Home, End, Backspace
and Delete edit the line, and Up and Down go back and forth through
earlier lines. A click in the line puts the cursor there, and a click
below it, at its end.

A middle click pastes what you last selected, here or in another
program: on the line, where the click lands; anywhere else in the REPL,
at the cursor. Ctrl+V pastes what you copied elsewhere, lines and all: a `def` with a
`where`, a `structure`, a few commands and an `#eval`. Shift+Enter
starts a new line yourself, indented like the one above (two more after
`:=`). In a line of several, Home and End go to the start and end of
the cursor's own line, and Up and Down move between them; from the
first or the last, they go through earlier lines as usual. Enter
evaluates all of it, and an error says which line it's on (`line 2,
col 2`).

Drag over what the REPL shows to select it, and Ctrl+C (or
Ctrl+Shift+C) copies it, for a paste here or in any other program. A
line that wraps comes out as one line. Part of a line entered comes
as you wrote it, so it pastes back as it was; a stretch past one entry
brings the `> ` prompts along, so it reads as the REPL showed it.
Copying ends the selection, and with nothing selected Ctrl+C stops a
run or clears the line, as before.

The wheel scrolls back through what the REPL showed before, and so do
PageUp and PageDown (Shift+PageUp too, as in a terminal). A drag above
or below the rows scrolls as it selects. What a run brings when it ends
doesn't move the view; typing brings it back to the line.

Each REPL has its own Lean, kept in its state, so undo takes back
definitions too. In a REPL, `world` is the desktop as it was when Enter
was pressed (`(·.windows.map (·.title)) <$> world`), and `launch app`
opens an app made there in a new window.

More:

- [Stopping a line](repl-stopping.md)
- [Colours and Tab](repl-colours.md)
- [Importing libraries](repl-imports.md)

How it works: [Lean inside the desktop](../design/lean/README.md)

[↑ Use](README.md)
