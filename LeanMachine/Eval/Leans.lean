import LeanMachine.Eval.Repl

/-! # The Leans a REPL can start from

Every REPL's Lean starts from one made by importing: the desktop's own
(`replImports`), or that and the libraries a REPL's first input imports
(Eval/Line.lean), or a file's header (Eval/Reload.lean). `Leans` keeps
each, by the libraries it adds, for as long as the desktop runs, so
REPLs and files that import the same libraries share one: a Lean with
Mathlib in it takes gigabytes, and Lean gives none of an import's
memory back. Imports go one at a time, each on a thread of its
own, which no stop reaches: a REPL stopped while it waits for one only
stops waiting.

Libraries come from Lean's own library, the desktop's, and libs/, the
desktop's own Lake project for libraries (libs/README.md). -/

namespace LeanMachine
open Lean Elab

-- The folders of compiled files that libs/ built, one per package, as
-- `lake env` puts them on Lean's search path; none if libs/ isn't built.
-- `root` is the desktop's folder.
def libsPath (root : System.FilePath) : IO (List System.FilePath) := do
  let pkgs := root / "libs" / ".lake" / "packages"
  unless ← pkgs.isDir do return []
  (← pkgs.readDir).toList.filterMapM fun e => do
    let lib := e.path / ".lake" / "build" / "lib" / "lean"
    return if ← lib.isDir then some lib else none

-- A Lean that imports `replImports` and `libs`, with `LeanMachine` open,
-- with no command running meanwhile (`asImport`, Eval/Repl.lean).
-- `Elab.async` off keeps elaboration on the calling thread; no info
-- trees are kept, as nothing reads them. Each import turns running
-- initializers off again, and Lean runs a module's only once anyway.
unsafe def importWith (libs : List Name) : IO Held := asImport (!libs.isEmpty) do
  enableInitializersExecution
  let env ← importModules ((replImports ++ libs.toArray).map ({ module := · })) {}
    (trustLevel := 1024) (loadExts := true)
  let opts := Elab.async.set {} false
  let s := { Command.mkState (withSafepoints env) {} opts with infoState.enabled := false }
  let cmd := (← runCommands s "open LeanMachine" (← IO.CancelToken.new) (gated := false)).1
  return { cmd, names := Task.spawn fun _ => nameIndex env }

-- The Lean for `libs`, from the search path as it is now: the desktop's
-- library, Lean's own, and, for libraries, libs/ (built since the
-- desktop started, maybe), last, so that none of its packages stands in
-- for a module of Lean's or the desktop's. A library that isn't there is
-- said plainly, before Lean tries.
unsafe def importFor (root : System.FilePath) (libs : List Name) : IO Held := do
  let fromLibs ← if libs.isEmpty then pure [] else libsPath root
  initSearchPath sysroot [(← IO.appDir) / ".." / "lib" / "lean"]
  searchPathRef.modify (· ++ fromLibs)
  for m in libs do
    let file ← try pure (some (← findOLean m)) catch _ => pure none
    let found ← match file with
      | some f => f.pathExists
      | none => pure false
    unless found do
      throw <| IO.userError <| s!"there's no compiled {m} in Lean's library, the desktop's, \
        or libs/" ++ (if fromLibs.isEmpty then
          " (libs/ isn't built: libs/README.md says how)" else "")
  importWith libs

-- The imported Leans, by the libraries each adds to the desktop's own
-- (sorted, no repeats; `[]` for the desktop's own), and the last import
-- started, which the next one waits for.
structure Leans where
  root : System.FilePath     -- the desktop's folder, where libs/ is
  state : IO.Ref (List (List Name × Task (Except IO.Error Held)) × Task Unit)

-- The Lean for `libs`: the one made already, or one an import makes now.
def Leans.get (l : Leans) (libs : List Name) : IO (Task (Except IO.Error Held)) := do
  let p ← IO.Promise.new
  let (found, before) ← l.state.modifyGet fun (table, last) =>
    match table.lookup libs with
    | some t => ((some t, last), (table, last))
    | none => ((none, last), ((libs, p.result!) :: table, p.result!.map fun _ => ()))
  if let some t := found then return t
  let _ ← IO.asTask (prio := .dedicated) do
    let _ ← IO.wait before
    p.resolve (← (unsafe importFor l.root libs).toBaseIO)
  return p.result!

-- Forgets the Lean for `libs`, whose import failed, so that the next
-- REPL that asks for it tries again: libs/ may be built by then.
def Leans.forget (l : Leans) (libs : List Name) : IO Unit :=
  l.state.modify fun (table, last) => (table.filter (·.1 != libs), last)

-- The desktop's own Lean.
def Leans.base (l : Leans) : IO (Task (Except IO.Error Held)) := l.get []

-- Starts importing the desktop's own Lean. `root` is the desktop's folder.
def Leans.start (root : System.FilePath) : IO Leans := do
  let l : Leans := { root, state := ← IO.mkRef ([], .pure ()) }
  let _ ← l.base
  return l

-- `t`'s value once it's there, or none if `cancel` is set first.
partial def waitOrStop {α : Type} (t : Task α) (cancel : IO.CancelToken) : IO (Option α) := do
  if ← IO.hasFinished t then return some t.get
  if ← cancel.isSet then return none
  IO.sleep 20
  waitOrStop t cancel

-- What a header's imports ask for beyond `h`, the desktop's own Lean:
-- the desktop's own modules it lacks, in the order imported (the apps
-- among them: approach A's to make live, not a library's to import),
-- and the libraries, sorted, no repeats.
def beyond (h : Held) (imports : Array Import) : List Name × List Name := Id.run do
  let have_ := h.cmd.env.header.moduleNames
  let mut own : Array Name := #[]
  let mut libs : Array Name := #[]
  for i in imports do
    let m := i.module
    if have_.contains m || own.contains m || libs.contains m then continue
    if [`LeanMachine, `Tests, `Main].contains m.getRoot then own := own.push m
    else libs := libs.push m
  return (own.toList, (libs.qsort (·.toString < ·.toString)).toList)

-- The Lean for a header that imports `libs` beyond `h`, the desktop's own
-- (`h` itself for none), once it's there, or none if `cancel` is set
-- first. An import that failed is forgotten, so that the next to ask
-- tries again: libs/ may be built by then.
def Leans.waitFor (l : Leans) (h : Held) (libs : List Name) (cancel : IO.CancelToken) :
    IO (Option (Except IO.Error Held)) := do
  if libs.isEmpty then return some (.ok h)
  let r ← waitOrStop (← l.get libs) cancel
  if let some (.error _) := r then l.forget libs
  return r

end LeanMachine
