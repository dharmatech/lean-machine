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
-- Each must be compiled into the desktop, or the REPLs interpret it: one
-- that no app imports is imported by Main.lean.
def replImports : Array Name :=
  #[`Init, `LeanMachine.Ambient, `LeanMachine.Text, `LeanMachine.Slider, `LeanMachine.Plot,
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
-- holds for the Lean the desktop is built with (lean-toolchain). It's
-- called only once a library has been imported (`Gate.libraries`).
@[extern "l___private_Lean_Environment_0__Lean_ensureExtensionsArraySize___boxed"]
opaque withAllExtensions (env : Environment) : IO Environment

/-! ## Imports apart from commands

Lean assumes a process imports before it elaborates. An import runs its
modules' initializers, which add linters and environment extensions for
the whole process; a command running meanwhile in another Lean can meet
a linter that reads an extension its environment has no state for, and
Lean panics. So the desktop keeps the two apart, process-wide: an import
keeps new commands from starting and waits for the ones running, and
commands wait while an import is pending or running. The commands of a
REPL's input or of a file reloaded go together: no import starts in the
middle of them. -/

-- The inputs whose commands are running, each by a number of its own
-- with its run's cancel token; whether an import is pending or running;
-- and whether a library has been imported beyond the desktop's own Lean.
structure Gate where
  commands : List (Nat × IO.CancelToken) := []
  next : Nat := 0
  importing : Bool := false
  libraries : Bool := false

instance : Inhabited Gate := ⟨{}⟩

initialize gate : IO.Ref Gate ← IO.mkRef {}

-- Counts an input's commands in once no import is pending or running:
-- their number, or none if `cancel` is set first.
partial def enterCommand (cancel : IO.CancelToken) : IO (Option Nat) := do
  let n? ← gate.modifyGet fun g =>
    if g.importing then (none, g)
    else (some g.next, { g with commands := (g.next, cancel) :: g.commands, next := g.next + 1 })
  if n?.isSome then return n?
  if ← cancel.isSet then return none
  IO.sleep 10
  enterCommand cancel

def leaveCommand (n : Nat) : IO Unit :=
  gate.modify fun g => { g with commands := g.commands.filter (·.1 != n) }

-- Runs `act`, an import (`libraries`: of libraries beyond the desktop's
-- own Lean), with no command running: it keeps new ones from starting
-- and waits for those running. Commands whose run has been stopped for
-- a second don't count: they've ended, or they were cut off (Runs.lean)
-- before they could count themselves out; a run is cut off within
-- 550 ms of a stop, at its next safepoint (runs.cpp).
def asImport {α : Type} (libraries : Bool) (act : IO α) : IO α := do
  while !(← gate.modifyGet fun g =>
      if g.importing then (false, g) else (true, { g with importing := true })) do
    IO.sleep 10
  let mut stoppedAt : List (Nat × Nat) := []   -- when each was first seen stopped, in ms
  repeat
    let now ← IO.monoMsNow
    let mut running := false
    let mut seen := []
    for (n, c) in (← gate.get).commands do
      if ← c.isSet then
        let at_ := (stoppedAt.lookup n).getD now
        seen := (n, at_) :: seen
        if now - at_ < 1000 then running := true
      else running := true
    stoppedAt := seen
    if !running then break
    IO.sleep 10
  -- The commands left are over: forget them.
  let over := stoppedAt.map (·.1)
  gate.modify fun g => { g with libraries := g.libraries || libraries,
                                commands := g.commands.filter (!over.contains ·.1) }
  tryFinally act (gate.modify fun g => { g with importing := false })

-- One command from `ps` on, on this thread: the state after it, what it
-- said, where the next one starts (none after the last, or after a
-- stop), and whether a stop came (`cancel` set). It starts with an empty
-- message log (`elabCommandTopLevel` clears it), so what it said is
-- taken before the next starts.
def elabOne (ictx : Parser.InputContext) (ps : Parser.ModuleParserState)
    (cancel : IO.CancelToken) (s : Command.State) :
    IO (Command.State × Array Message × Option Parser.ModuleParserState × Bool) := do
  let s ← if (← gate.get).libraries then pure { s with env := ← withAllExtensions s.env }
    else pure s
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
    return (s, parsed.toArray ++ s.messages.toArray, none, true)
  let s ← match r with
    | .ok ((), s) => pure s
    | .error e => throw (IO.userError (← e.toMessageData.toString))
  let said := parsed.toArray ++ s.messages.toArray
  if Parser.isTerminalCommand cmd then return ({ s with messages := {} }, said, none, false)
  else return (s, said, some ps', false)

-- The commands in `ictx` from `ps` on, one at a time: the state after
-- them, what they said, and whether a stop came.
partial def elabFrom (ictx : Parser.InputContext) (ps : Parser.ModuleParserState)
    (cancel : IO.CancelToken) (s : Command.State) (said : Array Message) :
    IO (Command.State × Array Message × Bool) := do
  let (s, more, next, stopped) ← elabOne ictx ps cancel s
  match next with
  | some ps' => elabFrom ictx ps' cancel s (said ++ more)
  | none => return (s, said ++ more, stopped)

-- Parses and elaborates the commands in `ictx` one at a time, on this
-- thread, from `ps` on, once no import runs, and no import starts till
-- they're done (`gated`; an import's own command isn't), and returns the
-- state after them, what they said, and whether a stop came (`cancel`
-- set): then no command after the one it came in is elaborated.
def elabCommands (ictx : Parser.InputContext) (ps : Parser.ModuleParserState)
    (cancel : IO.CancelToken) (s : Command.State) (gated : Bool := true) :
    IO (Command.State × Array Message × Bool) := do
  if !gated then return ← elabFrom ictx ps cancel s #[]
  let some n ← enterCommand cancel | finishing; return (s, #[], true)
  tryFinally (elabFrom ictx ps cancel s #[]) (leaveCommand n)

def runCommands (s : Command.State) (src : String) (cancel : IO.CancelToken)
    (gated : Bool := true) : IO (Command.State × Array Message × Bool) :=
  elabCommands (Parser.mkInputContext src "<repl>") {} cancel s gated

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
