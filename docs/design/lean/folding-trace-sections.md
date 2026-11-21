# Folding trace sections

Lean's message isn't text: it's a tree (`MessageData`) that Lean prints
when it's shown. A trace section is a node of it, `.trace`, with a class
(`Meta.synthInstance`, `CAS.Command.details`), a header, and children,
which may be sections too. `#cas` puts one after its answer, "More
details", with three levels of sections under it: 49 lines, printed.
`set_option trace.… true in` gives a node with no class whose children
are the sections traced at one place.

The tree doesn't leave Eval: some of its parts are printed only when
shown (`ofLazy`), in that Lean's environment. So Eval prints it, and
says where its sections are, as `Fold`s (a section's first line and
how many lines under it are its), beside the text of a `Said.info`.
The text is all of what Lean printed, and a view chooses what to fold:
the REPL, and the editor's box for a line, fold each section that
isn't inside another into its first line and `▸ 49 lines` (`folded`,
App.lean). Unfolding one would need only the text and the
folds it has.

Where the sections are in the text, Lean's printer doesn't say, and
copying it to find out would be a copy to keep up with Lean.
`textOf` (Eval/Traces.lean) puts a mark in front of each section's
header instead, a character no message has (U+10FFFD, for private use),
lets Lean print the tree as it always does, and reads the marks back:
a line with one is a section's first, and the lines after it that are
indented deeper are its. A section inside a part that's printed only
when shown isn't marked, and comes unfolded.

Lean's printer has `maxTraceChildren` (50) to cut a section with more
children short, but in the Lean the desktop is built with (v4.36.0) it
prints the children before it cuts the list, so the cut never shows.

[↑ Lean inside the desktop](README.md)
