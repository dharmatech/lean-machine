import Tests.Kit

/-! # `--libs`: SymLean in the desktop's own process

A probe, not one of `--test`'s tests: the REPLs' Lean with SymLean's
`CAS` imported too, from libs/ (libs/README.md), SymLean's examples
typed into a REPL, and what that costs. It needs libs/ built, and says
how to build it if it isn't. -/

namespace LeanMachine.Tests
open Lean Elab

-- The folders of compiled files that libs/ built, one per package, which
-- `lake env` puts on Lean's search path; none if libs/ isn't built.
def libsPath : IO (List System.FilePath) := do
  let pkgs := projectRoot / "libs" / ".lake" / "packages"
  unless ← pkgs.isDir do return []
  (← pkgs.readDir).toList.filterMapM fun e => do
    let lib := e.path / ".lake" / "build" / "lib" / "lean"
    return if ← lib.isDir then some lib else none

-- The REPLs' Lean, made as `importBase` makes it, with `extra` imported
-- too, from the search path with `path` added.
unsafe def importWith (extra : Array Name) (path : List System.FilePath) : IO Held := do
  initSearchPath sysroot ([(← IO.appDir) / ".." / "lib" / "lean"] ++ path)
  enableInitializersExecution
  let env ← importModules ((replImports ++ extra).map ({ module := · })) {}
    (trustLevel := 1024) (loadExts := true)
  let opts := Elab.async.set {} false
  let s := { Command.mkState (withSafepoints env) {} opts with infoState.enabled := false }
  let cmd := (← runCommands s "open LeanMachine" (← IO.CancelToken.new)).1
  return { cmd, names := Task.spawn fun _ => nameIndex env }

-- What Lean said, its first two lines, and how many more there are.
def briefOf (s : Said) : String :=
  let (kind, t) := match s with
    | .info t => ("info", t) | .warning t => ("warning", t) | .error t => ("error", t)
  let ls := t.splitOn "\n"
  s!"{kind}: {" / ".intercalate (ls.take 2)}" ++
    (if ls.length > 2 then s!" (+{ls.length - 2} lines)" else "")

-- SymLean's examples (its README's), and two lines that need the
-- desktop's own modules and Mathlib.
def symleanLines : List String :=
  ["#cas [derive x] (x ^ 3)",
   "#cas (gamma (5/2))",
   "#cas [roots x] (x ^ 5 - x - 1 = 0)",
   "example (x : ℝ) (hx : x ≠ 0) : x / x = 1 := by cas",
   "theorem integral_x_exp : ∫ x in (0 : ℝ)..1, x * Real.exp x = 1 := by cas",
   "example (x : ℝ) (h0 : 0 ≤ x) (h1 : x ≤ 1) : x * (1 - x) ≤ 1 / 4 := by cega",
   "(2 : ℚ) / 3 + 1",
   "(·.windows.map (·.title)) <$> world"]

-- Imports CAS in this process, types `symleanLines` into a maximized
-- REPL that evaluates in that Lean, and says what each line took and
-- said. The REPL is drawn to libs-symlean.png.
def probeLibs (c : Canvas) (svc : Services) : IO Unit := do
  let path ← libsPath
  if path.isEmpty then
    IO.println "libs/ isn't built: run `lake exe cache get` and `lake build CAS` in libs/"
    return
  IO.println s!"libs/: {path.length} folders of compiled files"
  let rss0 ← rssMB
  let t0 ← IO.monoNanosNow
  let base ← IO.asTask (prio := .dedicated) (unsafe importWith #[`CAS] path)
  let held ← IO.ofExcept (← IO.wait base)
  IO.println s!"the REPLs' Lean with CAS: imported in {← msSince t0} ms, RSS {rss0} → {← rssMB} MB"
  let t1 ← IO.monoNanosNow
  let names := held.names.get
  IO.println s!"its name index: {names.size} namespaces in {← msSince t1} ms, RSS {← rssMB} MB"
  let env := Env.of held
  let line := "#cas [roots x] (x ^ 5 - x - 1 = 0)"
  let us ← usPer 100 fun i => do
    if (env.tokens (line ++ "".pushn ' ' (i % 2))).size == 0 then IO.println "no tokens"
  IO.println s!"highlighting `{line}`: {(env.tokens line).size} tokens, {us} µs"
  let svc := { svc with eval := LeanMachine.eval base }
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

end LeanMachine.Tests
