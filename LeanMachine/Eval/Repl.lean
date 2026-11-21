import LeanMachine.Eval.Safepoints
import LeanMachine.Eval.Names
import LeanMachine.Eval.Traces

/-! # A REPL's Lean

What a REPL's Lean is (`Held`), and how commands are elaborated in it,
on the calling thread (`runCommands`), and what they said (`saidOf`).
`Env.of` makes the `Env` a REPL keeps, which carries the line's
tokenizer and completion. Where a REPL's Lean comes from is
Eval/Leans.lean, and how a line is evaluated, Eval/Line.lean. -/

namespace LeanMachine
open Lean Elab

-- The Lean this program was built with, read while it was compiled: the
-- .olean files it imports must come from the Lean linked into it.
elab "buildSysroot%" : term => do
  return mkStrLit (← getBuildDir).toString

def sysroot : System.FilePath := buildSysroot%

-- What the REPL's Lean imports: the desktop's pure modules, and what
-- code in a run can reach, but not its apps (LeanMachine/Apps/, nor
-- View and Desktop, which import them). An app's file is reloaded in this
-- Lean, and its declarations would clash with themselves here if it had
-- them already. Boids' simulation is here (Flock imports the rest of
-- it), compiled: a reloaded Boids.lean, which is interpreted, steps its
-- flock as fast as the menu's Boids does. The simulation's files can't
-- be reloaded. So are the widgets, which a reloaded app can then use.
def replImports : Array Name :=
  #[`Init, `LeanMachine.Ambient, `LeanMachine.Text, `LeanMachine.Slider,
    `LeanMachine.Apps.Boids.Flock]

-- The run on this thread is wrapping up after Lean saw its stop: no
-- safepoint cuts it off from here on (runs.cpp).
@[extern "sv_finishing"] opaque finishing : IO Unit

-- What a REPL's `LeanState` is: Lean's command state, and the index.
-- `fresh`: no command has been elaborated in it yet, as at the top of a
-- file, where imports may still come (Eval/Line.lean).
structure Held where
  cmd : Command.State
  names : Task NameIndex
  fresh : Bool := true
  deriving Nonempty

private unsafe def LeanState.ofHeldImpl (h : Held) : LeanState := unsafeCast h
@[implemented_by LeanState.ofHeldImpl] opaque LeanState.ofHeld (h : Held) : LeanState
private unsafe def LeanState.heldImpl (s : LeanState) : Held := unsafeCast s
@[implemented_by LeanState.heldImpl] opaque LeanState.held (s : LeanState) : Held

-- A REPL's Lean, with its tokenizer and completion.
def Env.of (h : Held) : Env :=
  let table := Parser.getTokenTable h.cmd.env
  { state := .ofHeld h, tokens := lexLine h.cmd table, tokensFrom := lexFrom h.cmd table,
    complete := completeIn h.cmd h.names table }

-- `env` with a state for every environment extension there is now.
-- Lean keeps one list of extensions for the whole process, and an import
-- can add to it: Mathlib's do, and its linters, which every command runs,
-- read them. A Lean imported before that has no state for them, and Lean
-- panics when a linter reads one ("invalid environment extension has
-- been accessed"), as Lean assumes one line of imports per process. Lean
-- grows an environment's states itself after each import, with a private
-- function: this is that function, called by its compiled name, which
-- holds for the Lean the desktop is built with (lean-toolchain).
@[extern "l___private_Lean_Environment_0__Lean_ensureExtensionsArraySize___boxed"]
opaque withAllExtensions (env : Environment) : IO Environment

-- Parses and elaborates the commands in `ictx` one at a time, on this
-- thread, from `ps` on, and returns the state after them, what they
-- said, and whether a stop came (`cancel` set): then no command after
-- the one it came in is elaborated. Each command starts with an empty
-- message log (`elabCommandTopLevel` clears it), so what a command said
-- is taken before the next one starts.
partial def elabCommands (ictx : Parser.InputContext) (ps : Parser.ModuleParserState)
    (cancel : IO.CancelToken) (s : Command.State) (said : Array Message := #[]) :
    IO (Command.State × Array Message × Bool) := do
  let s := { s with env := ← withAllExtensions s.env }
  let scope := s.scopes.head!
  let (cmd, ps', parsed) := Parser.parseCommand ictx
    { env := s.env, options := scope.opts, currNamespace := scope.currNamespace,
      openDecls := scope.openDecls } ps {}
  let ctx : Command.Context :=
    { fileName := ictx.fileName, fileMap := ictx.fileMap, cmdPos := ps.pos,
      snap? := none, cancelTk? := some cancel }
  let r ← (((Command.elabCommandTopLevel cmd) ctx).run s).toIO'
  -- Lean saw the stop, and the code on the way unwound: what's left to
  -- do is this module's, and no safepoint cuts it off.
  if ← cancel.isSet then
    finishing
    let s := match r with | .ok ((), s) => s | .error _ => s
    return (s, said ++ parsed.toArray ++ s.messages.toArray, true)
  let s ← match r with
    | .ok ((), s) => pure s
    | .error e => throw (IO.userError (← e.toMessageData.toString))
  let said := said ++ parsed.toArray ++ s.messages.toArray
  if Parser.isTerminalCommand cmd then return ({ s with messages := {} }, said, false)
  else elabCommands ictx ps' cancel s said

def runCommands (s : Command.State) (src : String) (cancel : IO.CancelToken) :
    IO (Command.State × Array Message × Bool) :=
  elabCommands (Parser.mkInputContext src "<repl>") {} cancel s

-- What Lean said, in the order it said it, with the trace sections of
-- each info (Eval/Traces.lean). `shift` is how many characters were put
-- in front of the first line. Where a source of several lines
-- (`several`) went wrong, the line is said too.
def saidOf (msgs : Array Message) (shift : Nat) (several : Bool) : IO (List Said) :=
  msgs.toList.mapM fun m => do
    let (text, folds) ← textOf m.data
    let col := if m.pos.line == 1 then m.pos.column - shift else m.pos.column
    let at_ := if several then s!"line {m.pos.line}, col {col}: "
      else if m.pos.column > shift then s!"col {col}: " else ""
    return match m.severity with
      | .information => .info text folds
      | .warning => .warning s!"{at_}{text}"
      | .error => .error s!"{at_}{text}"

end LeanMachine
