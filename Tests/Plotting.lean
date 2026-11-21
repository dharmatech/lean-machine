import Tests.Pictures

/-! # `--test`: plotting

Every `lean` block of docs/explore/plotting.md, read from the page and
pasted into the REPL as the page says. It prints what came back from
each, and for each plot it opened, its title and the labels its picture
shows: the x ticks, the y ticks, then the legend. It draws the desktop
after them all (`plotting.png`), and again with the plots moved apart
and made smaller, six to a picture (`plotting-apart.png`,
`plotting-apart-2.png`). Then how long a plot's view
takes, from the samples it keeps and when it has to sample again. The
last plot is then moved about, saying what it shows after each move:
the pointer over it (`plot-hover.png`), a drag (`plot-pan.png`), the
wheel in at the middle and out over the x labels (`plot-zoom.png`),
Home, and undo after the drag and after the zooms, which the drag's
step takes back too. Last, what an undo takes back of the pastes. -/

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
  -- Six to a picture: plotting-apart.png, then plotting-apart-2.png.
  for k in List.range ((plots.length + 5) / 6) do
    let page := (plots.drop (6 * k)).take 6
    let apart := page.zipIdx.map fun (w, i) =>
      { w with x := 5 + 425 * (i % 3).toFloat, y := 10 + 385 * (i / 3).toFloat,
               w := 420, h := 365 }
    render c { d with now := { d.now with windows := apart } }.view
    shot c (if k == 0 then "plotting-apart.png" else s!"plotting-apart-{k + 1}.png")
  if let some w := plots.getLast? then
    let sink ← IO.mkRef 0
    let kept ← usPer 20 fun i =>
      sink.modify (· + (w.app.view w.bodyW (w.bodyH - (i % 2).toFloat)).texts.length)
    let again ← usPer 20 fun i =>
      sink.modify (· + (w.app.view (w.bodyW - 1 - (i % 2).toFloat) w.bodyH).texts.length)
    IO.println s!"  {w.title.quote}'s view: {kept.round} µs from its samples, \
      {again.round} µs sampling again"
    -- The view moved about, from the middle of the plot.
    let (cx, cy) := (w.bodyX + 280, w.bodyY + 190)
    let shows (d : Desktop) : String :=
      ((winTitled d w.title).map (s!"{·.texts}")).getD "no window"
    let hovered := steps d [.motion cx cy]
    IO.println s!"  the pointer over the middle: {shows hovered}"
    render c hovered.view; shot c "plot-hover.png"
    let panned := steps hovered (dragBy cx cy 100 50)
    IO.println s!"  dragged right 100 and down 50: {shows panned}"
    render c panned.view; shot c "plot-pan.png"
    let zoomed := steps panned [.wheel cx cy 3]
    IO.println s!"  the wheel 3 steps in at the middle: {shows zoomed}"
    let zoomed := steps zoomed [.wheel cx (w.bodyY + w.bodyH - 10) (-2)]
    IO.println s!"  and 2 out over the x labels: {shows zoomed}"
    render c zoomed.view; shot c "plot-zoom.png"
    IO.println s!"  Home: {shows (steps zoomed [.key .home {}])}"
    IO.println s!"  undo after the drag: {shows (panned.step undoKey)}"
    IO.println s!"  undo after the zooms: {shows (zoomed.step undoKey)}"
  IO.println s!"  undo: windows {(d.step undoKey).now.windows.map (·.title)}"

end LeanMachine.Tests
