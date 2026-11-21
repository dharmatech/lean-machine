import Tests.Kit
import Tests.Pictures

/-! # `--libs`: SymLean in the desktop's own process

A probe, not one of `--test`'s tests: the REPLs' Lean with SymLean's
`CAS` imported too, from libs/ (libs/README.md), as a REPL whose first
line is `import CAS` gets it (Eval/Leans.lean); SymLean's examples typed
into such a REPL; and what that costs. It needs libs/ built, and says
how to build it if it isn't. -/

namespace LeanMachine.Tests
open Lean Elab

-- What Lean said, its first two lines, and how many more there are; for
-- an info with trace sections, how many lines the REPL shows of it.
def briefOf (s : Said) : String :=
  let (kind, t, fs) := match s with
    | .info t fs => ("info", t, fs) | .warning t => ("warning", t, []) | .error t => ("error", t, [])
  let ls := t.splitOn "\n"
  s!"{kind}: {" / ".intercalate (ls.take 2)}" ++
    (if ls.length > 2 then s!" (+{ls.length - 2} lines)" else "") ++
    (if fs.isEmpty then "" else s!", {((folded t fs).splitOn "\n").length} shown")

-- SymLean's examples (its README's), and two lines that need the
-- desktop's own modules and Mathlib.
def symleanLines : List String :=
  ["import CAS",
   "#cas [derive x] (x ^ 3)",
   "#cas (gamma (5/2))",
   "#cas [roots x] (x ^ 5 - x - 1 = 0)",
   "example (x : ℝ) (hx : x ≠ 0) : x / x = 1 := by cas",
   "theorem integral_x_exp : ∫ x in (0 : ℝ)..1, x * Real.exp x = 1 := by cas",
   "example (x : ℝ) (h0 : 0 ≤ x) (h1 : x ≤ 1) : x * (1 - x) ≤ 1 / 4 := by cega",
   "(2 : ℚ) / 3 + 1",
   "(·.windows.map (·.title)) <$> world"]

-- A file that uses SymLean, as the editor would reload it.
def derivesSrc : String := "import CAS

#cas [derive x] (x ^ 3)

example (x : ℝ) (hx : x ≠ 0) : x / x = 1 := by cas
"

-- Every `lean` block of docs/explore/symlean.md, pasted into a new,
-- maximized REPL as the page says (it gets the Lean with CAS already
-- imported): what came back from each, the title and labels of each
-- plot it opened, and the desktop after them all, the last plot in
-- front (explore-symlean.png); then the plots alone, side by side, with
-- the pointer over the first (explore-symlean-plots.png).
def pasteSymleanPage (c : Canvas) (svc : Services) : IO Unit := do
  IO.println "the blocks of docs/explore/symlean.md, pasted into a REPL:"
  let page ← IO.FS.readFile (projectRoot / "docs" / "explore" / "symlean.md")
  let mut d := steps start [.tick ⟨10, 8, 30⟩, .press 120 200, maximizeKey]
  for b in leanBlocks page do
    let t ← IO.monoNanosNow
    let ids := d.now.windows.map (·.id)
    let (d', ended) ← pasteBlock svc d b
    d := d'
    IO.println s!"  {((b.splitOn "\n").headD "").quote} ({← msSince t} ms)"
    for e in ended do
      match e with
      | .done _ _ (.evaluated said _) _ => for s in said do IO.println s!"    {briefOf s}"
      | e => IO.println s!"    {e.showDone}"
    for w in d.now.windows.filter (!ids.contains ·.id) do
      IO.println s!"    {w.title.quote}: {w.texts}"
  IO.println s!"  windows: {d.now.windows.map (·.title)}"
  render c d.view; shot c "explore-symlean.png"
  let plots := d.now.windows.filter (·.origin.isNone) |>.zipIdx.map fun (w, i) =>
    { w with x := 10 + 635 * (i % 2).toFloat, y := 8 + 382 * (i / 2).toFloat,
             w := 625, h := 376 }
  let apart := { d with now := { d.now with windows := plots, focus := 0 } }
  match plots.head? with
  | some w =>
    let hovered := steps apart [.press (w.bodyX + 20) (w.bodyY + 20),
      .release (w.bodyX + 20) (w.bodyY + 20), .motion (w.bodyX + 400) (w.bodyY + 200)]
    IO.println s!"  the pointer over {w.title.quote}: \
      {((winTitled hovered w.title).map (·.texts)).getD []}"
    render c hovered.view; shot c "explore-symlean-plots.png"
  | none => IO.println "  no plots"

-- Imports CAS in this process, as the first REPL to ask for it would,
-- types `symleanLines` into a maximized REPL, which gets the same Lean,
-- and says what each line took and said. The REPL is drawn to
-- libs-symlean.png. Then a file that imports CAS, reloaded; the blocks
-- of docs/explore/symlean.md, pasted; a REPL in the desktop's own Lean,
-- after that import; and what a second Lean with CAS in it costs.
def probeLibs (c : Canvas) (svc : Services) (leans : Leans) : IO Unit := do
  let path ← libsPath projectRoot
  if path.isEmpty then
    IO.println "libs/ isn't built: run `lake exe cache get` and `lake build CAS` in libs/"
    return
  IO.println s!"libs/: {path.length} folders of compiled files"
  let rss0 ← rssMB
  -- A line already running when the import begins, which the import
  -- waits for: its linters run at its end, in the middle of the import.
  let busy ← IO.asTask do
    let o ← svc.eval "IO.sleep 400" none (← IO.CancelToken.new)
    return (o, ← IO.monoNanosNow)
  IO.sleep 50
  let t0 ← IO.monoNanosNow
  let importing ← leans.get [`CAS]
  -- Meanwhile, lines in a REPL in the desktop's own Lean, and Clock.lean
  -- reloaded there, again and again: they wait while the import runs
  -- (Eval/Repl.lean's gate). Before they did, Mathlib's linters, added
  -- for the whole process as it's imported, panicked in them.
  let clockSrc ← IO.FS.readFile (projectRoot / "LeanMachine/Apps/Clock.lean")
  let mut rounds := 0
  let mut longest := 0
  let mut last := ""
  while !(← IO.hasFinished importing) do
    let t ← IO.monoNanosNow
    let (_, seen) ← typedInRepl svc start ["def sq (n : Nat) := n * n", "sq 12"]
    let (o, _) ← svc.reload "LeanMachine/Apps/Clock.lean" clockSrc (← IO.CancelToken.new)
    rounds := rounds + 1
    longest := max longest (← msSince t)
    last := s!"{seen.map (·.showDone)}; {o.show}"
  let held ← IO.ofExcept (← IO.wait importing)
  IO.println s!"the REPLs' Lean with CAS: imported in {← msSince t0} ms, RSS {rss0} → {← rssMB} MB"
  let (busyDid, busyEnd) ← IO.ofExcept busy.get
  IO.println s!"  `IO.sleep 400`, running as it began: {busyDid.show}, \
    ended {(busyEnd - t0) / 1000000} ms in"
  IO.println s!"  meanwhile, in the desktop's own Lean: {rounds} rounds of two lines in a REPL \
    and Clock.lean reloaded, the longest {longest} ms; the last: {last}"
  let t1 ← IO.monoNanosNow
  let names := held.names.get
  IO.println s!"its name index: {names.size} namespaces in {← msSince t1} ms, RSS {← rssMB} MB"
  let env := Env.of held
  let line := "#cas [roots x] (x ^ 5 - x - 1 = 0)"
  let us ← usPer 100 fun i => do
    if (env.tokens (line ++ "".pushn ' ' (i % 2))).size == 0 then IO.println "no tokens"
  IO.println s!"highlighting `{line}`: {(env.tokens line).size} tokens, {us} µs"
  let mut d := steps start [.press 120 200, maximizeKey]
  for l in symleanLines do
    let t ← IO.monoNanosNow
    let (d', seen) ← typedInRepl svc d [l]
    d := d'
    IO.println s!"  {l} ({← msSince t} ms)"
    for e in seen do
      match e with
      | .done _ _ (.evaluated said _) _ => for s in said do IO.println s!"    {briefOf s}"
      | e => IO.println s!"    {e.showDone}"
  IO.println s!"RSS after the lines: {← rssMB} MB"
  IO.FS.createDirAll testOut
  render c d.view; shot c "libs-symlean.png"
  -- A file whose header imports CAS, reloaded as Ctrl+R in the editor
  -- would: in the Lean the REPL imported.
  let t3 ← IO.monoNanosNow
  let (o, _) ← svc.reload "Derive.lean" derivesSrc (← IO.CancelToken.new)
  IO.println s!"a file that imports CAS, reloaded: {← msSince t3} ms, RSS {← rssMB} MB"
  match o with
  | .reloaded said _ _ => for r in said do IO.println s!"  {r.line + 1}:{r.col + 1} {briefOf r.said}"
  | o => IO.println s!"  {o.show}"
  -- The same in an editor: Ctrl+R, then the cursor on `#cas`'s line,
  -- where what Lean said shows in a box, folded as in the REPL.
  let e ← editorNow svc (Editor.opened {} "Derive.lean" derivesSrc 0)
    [.key (.char 'r') { ctrl := true }, .key .home { ctrl := true }, .key .down {}, .key .down {}]
  IO.println s!"  in an editor, Ctrl+R: {e.note.quote}"
  render c (.group [.rect 0 0 ({} : Screen).w ({} : Screen).h 0 0x1a1b26, e.view 900 400])
  shot c "libs-editor.png"
  pasteSymleanPage c svc
  -- Mathlib's linters run in every Lean once CAS is imported: in the
  -- desktop's own, they find no state for Mathlib's extensions unless
  -- `withAllExtensions` gave it one (LeanMachine/Eval/Repl.lean).
  IO.println "another REPL, in the desktop's own Lean:"
  let (_, seen) ← typedInRepl svc start ["def sq (n : Nat) := n * n", "sq 12"]
  IO.println s!"  def sq (n : Nat) := n * n, sq 12 → {", ".intercalate (seen.map (·.showDone))}"
  let rss1 ← rssMB
  let t2 ← IO.monoNanosNow
  let _ ← IO.ofExcept (← IO.wait (← leans.get [`CAS, `Std.Data.HashMap]))
  IO.println s!"a second Lean with CAS, and Std's HashMap: {← msSince t2} ms, \
    RSS {rss1} → {← rssMB} MB"

end LeanMachine.Tests
