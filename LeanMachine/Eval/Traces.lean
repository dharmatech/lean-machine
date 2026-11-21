import Lean
import LeanMachine.App

/-! # What Lean said, with its trace sections

Lean prints a message as text, trace sections and all: `#cas`'s answer
comes with "[CAS.Command.details] More details" and 49 lines under it,
and `set_option trace.Meta.synthInstance true in` makes a section for
each step it traces. `textOf` prints a message as Lean does, and says
where each section starts and how many lines are its (`Fold`), so a
view can fold it. Before printing, it puts a mark in front of each
section's header; a line with the mark is a section's first, and the
lines after it that are indented deeper are its. -/

namespace LeanMachine
open Lean

-- A character no message has: one of the last of Unicode's, for private use.
def foldMark : Char := Char.ofNat 0x10FFFD

-- `m` with the mark in front of each trace section's header. A section
-- without a class is no section: it holds the traces Lean gathered for
-- one place in the source, each a section. What a lazy part will print
-- isn't looked into: its sections aren't marked.
partial def marked : MessageData → MessageData
  | .withContext c m => .withContext c (marked m)
  | .withNamingContext c m => .withNamingContext c (marked m)
  | .tagged t m => .tagged t (marked m)
  | .nest n m => .nest n (marked m)
  | .group m => .group (marked m)
  | .compose a b => .compose (marked a) (marked b)
  | .ofWidget w m => .ofWidget w (marked m)
  | .ofOriginatingSyntax s m => .ofOriginatingSyntax s (marked m)
  | .trace d h cs =>
    let h := if d.cls.isAnonymous then h else .compose (.ofFormat (toString foldMark)) h
    .trace d h (cs.map marked)
  | m => m

def indentOf (l : String) : Nat := (l.toList.takeWhile (· == ' ')).length

-- Where the section whose first line is the `i`th of `lines` ends: past
-- the last line before one indented no deeper than its first, blank
-- lines aside.
def sectionEnd (lines : Array String) (i : Nat) : Nat := Id.run do
  let k := indentOf lines[i]!
  let mut last := i
  for j in [i + 1:lines.size] do
    let l := lines[j]!
    if l.trimAscii.isEmpty then continue
    if indentOf l ≤ k then break
    last := j
  return last + 1

-- The sections in text whose lines are `lines`, where a section's first
-- line has the mark, in order.
def foldsIn (lines : Array String) : List Fold :=
  (List.range lines.size).filterMap fun i =>
    if lines[i]!.contains foldMark then
      some { line := i, lines := sectionEnd lines i - i - 1 }
    else none

#guard foldsIn #["a", s!"[x] {foldMark}h", "  b", "", s!"  [y] {foldMark}g", "    c", "", "d"] ==
  [{ line := 1, lines := 4 }, { line := 4, lines := 1 }]

-- `m` as Lean prints it, trimmed, and its trace sections.
def textOf (m : MessageData) : IO (String × List Fold) := do
  let text := (← (marked m).toString).trimAscii.toString
  let lines := (text.splitOn "\n").toArray
  let unmarked := text.replace (toString foldMark) ""
  return (unmarked, foldsIn lines)

end LeanMachine
