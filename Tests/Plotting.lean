import Tests.Pictures

/-! # `--test`: plotting

Every `lean` block of docs/explore/plotting.md, read from the page and
pasted into the REPL as the page says. It prints what came back from
each, and for each plot it opened, its title and the labels its picture
shows: the x ticks, the y ticks, then the legend. It draws the desktop
after them all (`plotting.png`), and again with the plots moved apart
and made smaller (`plotting-apart.png`). Then how long a plot's view
takes, from the samples it keeps and when it has to sample again, and
what an undo takes back. -/

namespace LeanMachine.Tests

def testPlotting (c : Canvas) (svc : Services) : IO Unit := do
  IO.println "plotting, pasted from docs/explore/plotting.md:"
  let page ← IO.FS.readFile (projectRoot / "docs" / "explore" / "plotting.md")
  let mut d := steps start [.tick ⟨10, 8, 30⟩]
  for b in leanBlocks page do
    let ids := d.now.windows.map (·.id)
    let (d', ended) ← pasteBlock svc d b
    d := d'
    IO.println s!"  {((b.splitOn "\n").headD "").quote}: {ended.map (·.showDone)}"
    for w in d.now.windows.filter (!ids.contains ·.id) do
      IO.println s!"    {w.title.quote} {w.bodyW}×{w.bodyH}: {w.texts}"
  IO.println s!"  windows: {d.now.windows.map (·.title)}; focus on {focused d}"
  render c d.view; shot c "plotting.png"
  let plots := d.now.windows.filter (·.origin.isNone)
  let apart := plots.zipIdx.map fun (w, i) =>
    { w with x := 5 + 425 * (i % 3).toFloat, y := 10 + 385 * (i / 3).toFloat, w := 420, h := 365 }
  render c { d with now := { d.now with windows := apart } }.view; shot c "plotting-apart.png"
  if let some w := plots.getLast? then
    let sink ← IO.mkRef 0
    let kept ← usPer 20 fun i =>
      sink.modify (· + (w.app.view w.bodyW (w.bodyH - (i % 2).toFloat)).texts.length)
    let again ← usPer 20 fun i =>
      sink.modify (· + (w.app.view (w.bodyW - 1 - (i % 2).toFloat) w.bodyH).texts.length)
    IO.println s!"  {w.title.quote}'s view: {kept.round} µs from its samples, \
      {again.round} µs sampling again"
  IO.println s!"  undo: windows {(d.step undoKey).now.windows.map (·.title)}"

end LeanMachine.Tests
