import Tests.Reload.Kit

/-! # `--test`: imports

A REPL's first input may import libraries, as a file's header does, and
the REPL's Lean is then the one for them, shared by every REPL that
imports the same (LeanMachine/Eval/Line.lean, LeanMachine/Eval/Leans.lean).
So may a file's header, reloaded in the editor (Eval/Reload.lean). Lean's
own Std stands in for a library here, so libs/ needn't be built. -/

namespace LeanMachine.Tests

-- What came back from a REPL's runs.
def showSeen (seen : List Event) : String := ", ".intercalate (seen.map (·.showDone))

-- An app whose file imports Std's HashMap: how often each word was typed.
def wordsSrc : String := "import Std.Data.HashMap

/-! # Words: how often each word typed so far comes -/

namespace Words
open LeanMachine

def counts (s : String) : Std.HashMap String Nat :=
  (s.splitOn \" \").foldl (init := {}) fun m w =>
    if w.isEmpty then m else m.insert w (m.getD w 0 + 1)

def words : App :=
  App.of \"Words\" \"the cat and the hat and the bat\"
    (fun s e => match e with | .text t => some (s ++ t) | _ => none)
    (fun s _ _ => .mono 12 20 14 0xc0caf5
      s!\"{(counts s).size} words; the: {(counts s).getD \"the\" 0}\")

end Words
"

-- Files whose headers import: Std's HashMap, in the Lean the REPLs
-- above imported, so no import waits; one that can't be had; and one of
-- the apps, which only approach A's live reload could give.
def reloadImports (svc : Services) : IO Unit := do
  IO.println "a file that imports Std's HashMap, reloaded twice:"
  for _ in [0:2] do
    let (o, apps, ms) ← reloadNow svc "Words.lean" wordsSrc
    IO.println s!"  {ms} ms: {o.show}"
    for (n, app) in apps do
      IO.println s!"  {n} shows {(app.view 300 100).texts}"
    if let .reloaded _ env _ := o then
      IO.println s!"  the editor's Lean completes Std.HashMap.ins to {(env.complete "Std.HashMap.ins").toList.take 3}, …"
  IO.println "files whose headers import what can't be had:"
  for header in ["import No.Such.Library", "import LeanMachine.Apps.Clock"] do
    let (o, _, _) ← reloadNow svc "Words.lean" s!"{header}\n\ndef x := 1\n"
    IO.println s!"  {header}: {o.show}"

-- A line cut off, which the import after it waits a second for; REPLs
-- whose first lines import: stopped while the import goes on, then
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
  -- A line cut off never counts itself out of the commands running
  -- (Eval/Repl.lean's gate): the import below waits a second for it, not
  -- forever.
  IO.println "a line in a REPL, cut off by Ctrl+C 100 ms in:"
  let (d0, runs0) ← feed svc start {} [.press 120 200, .text "Busy.alloc 2000", .key .enter {}]
  IO.sleep 100
  let (d0, runs0) ← feed svc d0 runs0 [ctrlC]
  let (_, _, seen0) ← settle svc d0 runs0
  IO.println s!"  {showSeen seen0}"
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
  reloadImports svc

end LeanMachine.Tests
