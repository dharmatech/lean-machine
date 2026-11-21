import LeanMachine.Eval.Leans

/-! # Evaluating a line

`eval` evaluates what a REPL was given, in its Lean, on the calling
thread. A REPL is like a Lean file being typed: its first input may start
with imports, as a file's header does, and its Lean is then the one for
them (Eval/Leans.lean), shared with every REPL that imported the same.
After that, Lean's own rule holds: an `import` is an error. -/

namespace LeanMachine
open Lean Elab

-- What a stop left Lean saying, without the stop itself.
def withoutStop (said : List Said) : List Said :=
  said.filter fun | .error e => !(e.splitOn stopDetails).length > 1 | _ => true

-- A fresh REPL's input that starts with imports: its Lean is the one for
-- them, and the rest of the input is elaborated in it, as a file's
-- commands are after its header. None if it doesn't start with imports.
-- If the imports can't be had, the REPL keeps its Lean, still fresh.
def evalHeader (leans : Leans) (h : Held) (src : String) (cancel : IO.CancelToken) :
    IO (Option Outcome) := do
  let ictx := Parser.mkInputContext src "<repl>"
  let (header, ps, parsed) ← Parser.parseHeader ictx
  let imports := Elab.headerToImports header false
  if imports.isEmpty then return none
  let several := src.contains '\n'
  let refused (said : List Said) : Option Outcome := some (.evaluated said (Env.of h))
  if parsed.hasErrors then return refused (← saidOf parsed.toArray 0 several)
  let (own, libs) := beyond h imports
  if let m :: _ := own then
    return refused [.error s!"{m} is one of the desktop's own modules, and a REPL has only \
      those it starts with"]
  let h' ← match ← leans.waitFor h libs cancel with
    | none => return some (.stopped [] true)
    | some (.error e) => return refused [.error (toString e)]
    | some (.ok h') => pure h'
  let (s, msgs, stopped) ← elabCommands ictx ps cancel h'.cmd
  let said ← saidOf msgs 0 several
  if stopped then return some (.stopped (withoutStop said) true)
  return some (.evaluated said (Env.of { h' with cmd := { s with traceState := {} }, fresh := false }))

-- Evaluates a line in `env` (`none`: the desktop's own Lean). A fresh
-- Lean's input may start with imports (`evalHeader`). A line that is a
-- term is evaluated as `#eval` would; anything else is elaborated as
-- commands. Once `cancel` is set, the line stops cleanly if Lean sees it:
-- what Lean said, without the interruption itself. An empty line (what a
-- new REPL asks, to get its Lean) leaves the Lean fresh.
def eval (leans : Leans) (src : String) (env : Option Env) (cancel : IO.CancelToken) :
    IO Outcome := do
  let h ← match env with
    | some e => pure e.state.held
    | none => IO.ofExcept (← IO.wait (← leans.base))
  if h.fresh then
    if let some o ← evalHeader leans h src cancel then return o
  let s := h.cmd
  let isTerm := (Parser.runParserCategory s.env `term src).isOk
  let pre := if isTerm then "#eval " else ""
  let (s, msgs, stopped) ← runCommands s (pre ++ src) cancel
  let said ← saidOf msgs pre.length (src.contains '\n')
  if stopped then return .stopped (withoutStop said) true
  return .evaluated said (Env.of { h with cmd := { s with traceState := {} },
                                          fresh := h.fresh && src.trimAscii.isEmpty })

end LeanMachine
