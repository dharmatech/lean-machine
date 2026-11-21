import Tests.Kit

/-! # `--test`: imports

A REPL's first input may import libraries, as a file's header does, and
the REPL's Lean is then the one for them, shared by every REPL that
imports the same (LeanMachine/Eval/Line.lean, LeanMachine/Eval/Leans.lean).
Lean's own Std stands in for a library here, so libs/ needn't be built. -/

namespace LeanMachine.Tests

-- What came back from a REPL's runs.
def showSeen (seen : List Event) : String := ", ".intercalate (seen.map (·.showDone))

-- REPLs whose first lines import: stopped while the import goes on, then
-- importing it again, using it, and importing after the first input;
-- another REPL sharing the Lean; and imports that can't be had.
def testImports (c : Canvas) (svc : Services) : IO Unit := do
  let ctrlC := Event.key (.char 'c') { ctrl := true }
  let rss0 ← rssMB
  -- Each line typed into the desktop's REPL and waited for.
  let typed (d : Desktop) (ls : List String) : IO Desktop := ls.foldlM (init := d) fun d l => do
    let t0 ← IO.monoNanosNow
    let (d, seen) ← typedInRepl svc d [l]
    IO.println s!"  {l} → {showSeen seen} ({← msSince t0} ms)"
    return d
  IO.println "a REPL's first line imports Std's HashMap, and Ctrl+C comes 50 ms in:"
  let (d, runs) ← feed svc start {}
    [.press 120 200, .text "import Std.Data.HashMap", .key .enter {}]
  IO.sleep 50
  let (d, runs) ← feed svc d runs [ctrlC]
  let (d, _, seen) ← settle svc d runs
  IO.println s!"  {showSeen seen}"
  IO.println "the same line again, a HashMap, then an import after the first input:"
  let _ ← typed d ["import Std.Data.HashMap",
    "(({} : Std.HashMap Nat String).insert 1 \"one\").size", "import Std.Data.HashSet"]
  IO.println "another REPL imports it too, and gets the same Lean:"
  let _ ← typed start ["import Std.Data.HashMap", "(({} : Std.HashMap Nat Nat).insert 2 3).size"]
  IO.println "imports that can't be had, then one that can, in the same REPL:"
  let d ← typed start ["import No.Such.Library", "import LeanMachine.Apps.Clock",
    "import Std.Data.HashMap", "#check @Std.HashMap.insert"]
  IO.println s!"RSS: {rss0} → {← rssMB} MB"
  render c d.view; shot c "imports.png"

end LeanMachine.Tests
