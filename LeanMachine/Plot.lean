import LeanMachine.Ambient

/-! # Plots: functions of x, drawn as lines in a window of their own

`plot [f, g] (-2, 2)` opens a window that draws `f` and `g` from x = −2
to 2: axes, ticks at round values with their labels, a y range fitted
to the functions, a colour for each, and a legend. Anything with a
`ToCurve` instance can be in the list: a `Float → Float`, a label and
one (`("x²", fun x => x * x)`), or a `Plot.Curve`; another library's
expressions plug in with an instance of their own.

A plot is an app. It samples its functions once per pixel when its
window opens or changes size (`Plot.sampled`), keeps the samples in its
state, and draws from them (`Plot.draw`), a pure function, so a frame
doesn't call the functions again. A line is broken where a function has
no value (NaN, an infinity) and where it jumps across the plot against
the way it was going, as `tan` and `1/x` do at an asymptote. -/

namespace LeanMachine

namespace Plot

-- A function to plot, and what the legend calls it ("": nothing).
structure Curve where
  f : Float → Float
  label : String := ""

end Plot

-- What `plot` can draw: a function of x, with a label.
class ToCurve (α : Type) where
  toCurve : α → Plot.Curve

-- Default instances: in `plot [fun x => x * x]` and
-- `plot [("x²", fun x => x * x)]` nothing else says that x is a `Float`.
@[default_instance] instance : ToCurve (Float → Float) := ⟨fun f => { f }⟩
@[default_instance] instance : ToCurve (String × (Float → Float)) :=
  ⟨fun (label, f) => { f, label }⟩
instance : ToCurve Plot.Curve := ⟨id⟩

-- A plot's state: its curves, the x range, and each curve's samples,
-- `n` of them from `x0` to `x1`, for a window `n` pixels wide.
structure Plot where
  curves : List Plot.Curve
  x0 : Float
  x1 : Float
  samples : Array FloatArray := #[]

namespace Plot

-- The curves' colours, in turn: the desktop's own (docs/explore/pictures.md).
def colours : Array UInt32 :=
  #[0x7aa2f7, 0x9ece6a, 0xf7768e, 0xe0af68, 0xbb9af7, 0x7dcfff, 0xff9e64]

def colour (i : Nat) : UInt32 := colours[i % colours.size]!

-- `n` evenly spaced values from `a` to `b`, both included.
def evenly (a b : Float) (n : Nat) : Array Float :=
  (Array.range n).map fun i => a + (b - a) * i.toFloat / (max 1 (n - 1)).toFloat

-- The plot with its curves sampled at `n` points.
def sampled (p : Plot) (n : Nat) : Plot :=
  let xs := evenly p.x0 p.x1 n
  { p with samples := p.curves.toArray.map fun c => ⟨xs.map c.f⟩ }

/-! ## Ticks -/

-- A round step for ticks, 1, 2 or 5 × 10ᵉ, the smallest at least
-- `raw`: as m and e.
def step (raw : Float) : Nat × Int :=
  if !(raw.isFinite && raw > 0) then (1, 0) else
  let e := raw.log10.floor
  let m := raw / (10 : Float) ^ e
  let ε := 1e-9
  let e := e.toInt64.toInt
  if m ≤ 1 + ε then (1, e) else if m ≤ 2 + ε then (2, e) else if m ≤ 5 + ε then (5, e)
  else (1, e + 1)

def stepSize : Nat × Int → Float
  | (m, e) => m.toFloat * (10 : Float) ^ (Float.ofInt e)

-- The label of tick k at a step of m × 10ᵉ, worked out in integers so
-- that 0.1 + 0.2 never shows as 0.30000000000000004. As decimals with
-- as many places as the step needs; with an exponent for very big and
-- very small steps.
def tickLabel (k : Int) : Nat × Int → String
  | (m, e) =>
    let n := k * m
    let sign := if n < 0 then "−" else ""
    let digits := toString n.natAbs
    if e ≥ 6 || e ≤ -5 then
      if n == 0 then "0" else s!"{sign}{digits}e{e}"
    else if e ≥ 0 then
      if n == 0 then "0" else sign ++ digits ++ "".pushn '0' e.toNat
    else
      let d := e.natAbs
      let padded := "".pushn '0' (d + 1 - min (d + 1) digits.length) ++ digits
      let whole := padded.dropEnd d |>.toString
      let frac := padded.takeEnd d |>.toString
      (if n == 0 then "" else sign) ++ whole ++ "." ++ frac

#guard tickLabel 3 (1, -1) == "0.3"
#guard tickLabel (-4) (5, -1) == "−2.0"
#guard tickLabel 0 (2, -2) == "0.00"
#guard tickLabel 7 (2, 1) == "140"
#guard tickLabel (-1) (5, -3) == "−0.005"
#guard tickLabel 3 (1, 6) == "3e6"
#guard step 0.2 == (2, -1)
#guard step 0.21 == (5, -1)
#guard step 7 == (1, 1)
#guard step 1 == (1, 0)

-- The ticks from `lo` to `hi`, about `want` of them: where each is, and
-- its label.
def ticks (lo hi : Float) (want : Float) : List (Float × String) :=
  let s := step ((hi - lo) / max 1 want)
  let size := stepSize s
  let k0 := (lo / size).ceil.toInt64.toInt
  let k1 := (hi / size).floor.toInt64.toInt
  (List.range (k1 - k0 + 1).toNat).map fun i =>
    let k := k0 + Int.ofNat i
    (Float.ofInt k * size, tickLabel k s)

#guard (ticks (-2) 2 4).map (·.2) == ["−2", "−1", "0", "1", "2"]
#guard (ticks 0 1 5).map (·.2) == ["0.0", "0.2", "0.4", "0.6", "0.8", "1.0"]

/-! ## The y range -/

-- A y range for these values, NaN and infinities left out. It is the
-- values' whole range, but no further than one spread (the middle 90%
-- of them) past that middle 90%: so x³ is seen whole, and `tan` and
-- `1/x`, whose few big values near an asymptote are nearly all of their
-- range, keep the shape of the rest. Padded by 5% each way.
def fit (ys : Array Float) : Float × Float :=
  let fin := (ys.filter (·.isFinite)).qsort (· < ·)
  if fin.isEmpty then (-1, 1) else
  let at_ (q : Float) := fin[(q * (fin.size - 1).toFloat).round.toUInt64.toNat]!
  let (q5, q95) := (at_ 0.05, at_ 0.95)
  let spread := q95 - q5
  let lo := max fin[0]! (q5 - spread)
  let hi := min fin.back! (q95 + spread)
  let (lo, hi) := if hi - lo ≤ 1e-9 * max 1 (max lo.abs hi.abs) then (lo - 1, hi + 1)
    else let pad := 0.05 * (hi - lo); (lo - pad, hi + pad)
  if (hi - lo).isFinite then (lo, hi) else (-1, 1)

#guard fit #[0, 1] == (-0.05, 1.05)
#guard fit #[3, 3, 3] == (2, 4)
#guard fit #[] == (-1, 1)

/-! ## Drawing -/

def gridRgb : UInt32 := 0x292e42
def axisRgb : UInt32 := 0x565f89
def labelRgb : UInt32 := 0x737aa2
def areaRgb : UInt32 := 0x16161e
def textRgb : UInt32 := 0xc0caf5
def legendRgb : UInt32 := 0x1f2335
def edgeRgb : UInt32 := 0x414868

def labelSize : Float := 11
def legendSize : Float := 12

-- The middle of the pixel a coordinate falls in, for a crisp 1-pixel line.
def crisp (v : Float) : Float := v.floor + 0.5

-- The part of the segment from (xa, ya) to (xb, yb) between the heights
-- `top` and `bottom`, if any.
def clipY (xa ya xb yb top bottom : Float) : Option (Float × Float × Float × Float) :=
  if (ya < top && yb < top) || (ya > bottom && yb > bottom) then none else
  let onto (xa ya xb yb : Float) : Float × Float :=
    let edge := if ya < top then top else if ya > bottom then bottom else ya
    if edge == ya then (xa, ya) else (xa + (edge - ya) / (yb - ya) * (xb - xa), edge)
  let (xa', ya') := onto xa ya xb yb
  let (xb', yb') := onto xb yb xa ya
  some (xa', ya', xb', yb')

-- Which way a segment goes: 1 up the page's y, -1 down, 0 flat or unknown.
def direction (a b : Float) : Int :=
  if !(a.isFinite && b.isFinite) then 0 else if b > a then 1 else if b < a then -1 else 0

-- The lines of one curve's samples, `ys` at screen heights, `xs` across,
-- inside the box from `top` to `bottom`. Broken where a height isn't a
-- number, and at a jump of over half the box's height that goes against
-- the segments on both sides of it.
def segments (xs ys : Array Float) (top bottom : Float) (rgb : UInt32) : List Picture :=
  let n := ys.size
  let dir (i : Nat) : Int := if i + 1 < n then direction ys[i]! ys[i + 1]! else 0
  (List.range (n - 1)).filterMap fun i =>
    let (ya, yb) := (ys[i]!, ys[i + 1]!)
    if !(ya.isFinite && yb.isFinite) then none else
    let d := dir i
    let jump := (yb - ya).abs > (bottom - top) / 2 &&
      (i == 0 || dir (i - 1) != d) && dir (i + 1) != d
    if jump then none else
    (clipY xs[i]! ya xs[i + 1]! yb (top - 2) (bottom + 2)).map fun (x1, y1, x2, y2) =>
      .line x1 y1 x2 y2 2 rgb

-- Where the legend goes: the corner of the box (x, y, w, h) where a
-- `bw` by `bh` legend covers the fewest points of the curves.
def legendCorner (x y w h bw bh : Float) (points : Array (Float × Float)) : Float × Float :=
  let corners := [(x + w - bw - 8, y + 8), (x + 8, y + 8),
                  (x + w - bw - 8, y + h - bh - 8), (x + 8, y + h - bh - 8)]
  let covered (c : Float × Float) : Nat :=
    points.foldl (init := 0) fun k (px, py) =>
      if c.1 ≤ px && px ≤ c.1 + bw && c.2 ≤ py && py ≤ c.2 + bh then k + 1 else k
  corners.foldl (init := corners.head!) fun best c =>
    if covered c < covered best then c else best

-- A label cut to `chars` characters, with … at the end if it was longer.
def cut (s : String) (chars : Nat) : String :=
  if s.length ≤ chars then s else (s.take (chars - 1)).toString ++ "…"

-- The plot at a width and height, from its samples.
def draw (p : Plot) (w h : Float) : Picture :=
  let n := (p.samples[0]?.map (·.size)).getD 0
  let (y0, y1) := fit (p.samples.foldl (init := #[]) fun all s => all ++ s.data)
  let advance := monoAdvance labelSize
  -- The box the curves are drawn in, inside room for the ticks' labels.
  let (top, bottom) := (10.0, h - 24)
  let yTicks := ticks y0 y1 ((bottom - top) / 40)
  let widest := yTicks.foldl (init := 1) fun k (_, s) => max k s.length
  let (left, right) := (widest.toFloat * advance + 12, w - 16)
  let (bw, bh) := (max 1 (right - left), max 1 (bottom - top))
  let px (x : Float) := left + (x - p.x0) / (p.x1 - p.x0) * bw
  let py (y : Float) := bottom - (y - y0) / (y1 - y0) * bh
  let xTicks := ticks p.x0 p.x1 (bw / 80)
  let xs := (evenly p.x0 p.x1 n).map px
  let heights := p.samples.map fun s => s.data.map py
  let grid :=
    xTicks.map (fun (x, _) => .line (crisp (px x)) top (crisp (px x)) bottom 1 gridRgb) ++
    yTicks.map (fun (y, _) => .line left (crisp (py y)) right (crisp (py y)) 1 gridRgb)
  let axes :=
    (if p.x0 ≤ 0 && 0 ≤ p.x1 then [.line (crisp (px 0)) top (crisp (px 0)) bottom 1 axisRgb]
     else []) ++
    (if y0 ≤ 0 && 0 ≤ y1 then [.line left (crisp (py 0)) right (crisp (py 0)) 1 axisRgb]
     else [])
  let labels :=
    xTicks.map (fun (x, s) =>
      .mono (px x - s.length.toFloat * advance / 2) (bottom + 16) labelSize labelRgb s) ++
    yTicks.map (fun (y, s) =>
      .mono (left - 6 - s.length.toFloat * advance) (py y + 4) labelSize labelRgb s)
  let lines := (heights.toList.zipIdx).flatMap fun (ys, i) =>
    segments xs ys top bottom (colour i)
  -- The legend: a short line in each curve's colour, and its label.
  let chars := ((bw - 60) / monoAdvance legendSize).toUInt64.toNat
  let named : List (String × Nat) := p.curves.zipIdx.filterMap fun (c, i) =>
    if c.label == "" then none else some (cut c.label chars, i)
  let longest := named.foldl (fun k (l : String × Nat) => max k l.1.length) 0
  let lw := 40 + longest.toFloat * monoAdvance legendSize
  let lh := 8 + 18 * named.length.toFloat
  let points := heights.foldl (init := #[]) fun all ys => all ++ xs.zip ys
  let (lx, ly) := legendCorner left top bw bh lw lh points
  let legend : List Picture := if named.isEmpty then [] else
    [.rect lx ly lw lh 4 edgeRgb, .rect (lx + 1) (ly + 1) (lw - 2) (lh - 2) 3 legendRgb] ++
    named.zipIdx.flatMap fun ((s, i), row) =>
      let y := ly + 13 + 18 * row.toFloat
      [.line (lx + 8) y (lx + 26) y 2 (colour i),
       .mono (lx + 32) (y + 4) legendSize textRgb s]
  .group ([.rect left top bw bh 0 areaRgb] ++ grid ++ axes ++ labels ++
    [.clip left top bw bh (.group (lines ++ legend))])

-- The number of samples for a window `w` wide: one per pixel across it,
-- more than the curves' box is wide.
def samplesFor (w : Float) : Nat := max 2 (w.toUInt64.toNat + 1)

-- The plot drawn at a size, from its samples if they are for that width.
def view (p : Plot) (w h : Float) : Picture :=
  let n := samplesFor w
  if (p.samples[0]?.map (·.size)) == some n then p.draw w h else (p.sampled n).draw w h

-- An x range to plot over: from left to right, and not empty.
def range (xs : Float × Float) : Float × Float :=
  let (a, b) := xs
  if !(a.isFinite && b.isFinite) then (-5, 5)
  else if a < b then (a, b) else if b < a then (b, a) else (a - 1, a + 1)

#guard range (2, -2) == (-2, 2)
#guard range (1, 1) == (0, 2)

-- A plot as an app: it samples its curves again when its width changes.
def app (p : Plot) (title : String) : App :=
  App.of title p (fun p e => match e with
    | .resize w _ =>
      let n := samplesFor w
      if (p.samples[0]?.map (·.size)) == some n then none else some (p.sampled n)
    | _ => none)
    view (size := (560, 380))

end Plot

-- Opens a window that plots each of `fs` from x = `xs.1` to `xs.2`. Its
-- title is `title`, or the curves' labels.
def plot {α : Type} [ToCurve α] (fs : List α) (xs : Float × Float := (-5, 5))
    (title : String := "") : IO Unit :=
  let curves := fs.map ToCurve.toCurve
  let labels := curves.map (·.label) |>.filter (· != "")
  let title := if title != "" then title else if labels.isEmpty then "Plot"
    else ", ".intercalate labels
  let (x0, x1) := Plot.range xs
  launch (Plot.app { curves, x0, x1 } title)

end LeanMachine
