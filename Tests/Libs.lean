import Tests.Kit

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
    (if fs.isEmpty then "" else s!", {((Repl.folded t fs).splitOn "\n").length} shown")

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

-- Imports CAS in this process, as the first REPL to ask for it would,
-- types `symleanLines` into a maximized REPL, which gets the same Lean,
-- and says what each line took and said. The REPL is drawn to
-- libs-symlean.png. Then a REPL in the desktop's own Lean, after that
-- import, and what a second Lean with CAS in it costs.
def probeLibs (c : Canvas) (svc : Services) (leans : Leans) : IO Unit := do
  let path ← libsPath projectRoot
  if path.isEmpty then
    IO.println "libs/ isn't built: run `lake exe cache get` and `lake build CAS` in libs/"
    return
  IO.println s!"libs/: {path.length} folders of compiled files"
  let rss0 ← rssMB
  let t0 ← IO.monoNanosNow
  let held ← IO.ofExcept (← IO.wait (← leans.get [`CAS]))
  IO.println s!"the REPLs' Lean with CAS: imported in {← msSince t0} ms, RSS {rss0} → {← rssMB} MB"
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
