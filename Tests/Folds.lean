import Tests.Kit

/-! # `--test`: trace sections, folded

What Lean traces comes back in sections, each a line and the lines under
it, and the REPL shows each section that isn't inside another as its
first line and how many lines it hides (LeanMachine/Eval/Traces.lean).
Lean's own `trace.Meta.synthInstance` makes the sections here, so libs/
needn't be built for `#cas`'s. -/

namespace LeanMachine.Tests

def showFold (f : Fold) : String := s!"line {f.line + 1} and {f.lines} under it"

-- A trace in a REPL: what Lean said, its sections, and what the REPL shows.
def testFolds (c : Canvas) (svc : Services) : IO Unit := do
  IO.println "a trace in the REPL, folded:"
  let line := "set_option trace.Meta.synthInstance true in #synth Inhabited (Nat × Nat)"
  let (d, seen) ← typedInRepl svc start [line]
  for e in seen do
    if let .done _ _ (.evaluated said _) _ := e then
      for s in said do
        if let .info t fs := s then
          IO.println s!"  info of {(t.splitOn "\n").length} lines, sections: {fs.map showFold}"
          IO.println s!"  shown: {(Repl.folded t fs).quote}"
  let ts := ((winTitled d "REPL").map (·.texts)).getD []
  IO.println s!"  the REPL's last lines: {(ts.drop (ts.length - 3)).map (·.quote)}"
  render c d.view; shot c "repl-fold.png"

end LeanMachine.Tests
