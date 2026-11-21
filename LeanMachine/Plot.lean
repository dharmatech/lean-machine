import LeanMachine.Ambient
import LeanMachine.Slider

/-! # Plots: functions of x, drawn as lines in a window of their own

`plot [f, g] (-2, 2)` opens a window that draws `f` and `g` from x = −2
to 2: axes, ticks at round values with their labels, a y range fitted
to the functions, a colour for each, and a legend. Anything with a
`ToCurve` instance can be in the list: a `Float → Float`, a label and
one (`("x²", fun x => x * x)`), or a `Plot.Curve`; another library's
expressions plug in with an instance of their own.

A plot is an app. It samples its functions once per pixel when its
window opens or changes size, or its view moves (`Plot.sampled`), keeps
the samples in its state, and draws from them (`Plot.draw`), a pure
function, so a frame doesn't call the functions again. A line is broken
where a function has no value (NaN, an infinity) and where it jumps
across the plot against the way it was going, as `tan` and `1/x` do at
an asymptote.

Dragging pans the view, the wheel zooms it about the pointer (over the
tick labels of one axis, that axis only), and Home puts it back. The
view is in the app's state, so undo takes back a drag. While the
pointer is over the curves, a readout says x there and each function's
value.

Marks go over the curves (`Plot.Mark`): a dot with a label, a dot at
each root of a curve in the view, found anew as the view moves, and the
area between a curve and y = 0 over a stretch, shaded, with its size in
the legend.

Sliders under the plot set named parameters, which a curve can read: a
curve given as `fun p x => p "a" * x` is redrawn as "a"'s slider is
dragged, against axes that stay put. A drag is a step undo takes back,
like a pan. -/

namespace LeanMachine

namespace Plot

-- A function to plot, and what the legend calls it ("": nothing).
-- `family` is the function for the sliders' values, each by its name;
-- `f` is what a curve that reads no slider is.
structure Curve where
  f : Float → Float
  label : String := ""
  family : (String → Float) → Float → Float := fun _ => f

-- A drag that pans the view: where it was pressed, and the view and
-- the curves' box then.
structure Grab where
  px : Float
  py : Float
  x0 : Float
  x1 : Float
  y0 : Float
  y1 : Float
  w : Float
  h : Float

-- Something drawn over a plot's curves. A curve is named by where it is
-- in `plot`'s list, from 0.
inductive Mark where
  -- A dot at (x, y), with a label beside it ("": none).
  | dot (x y : Float) (label : String := "")
  -- A dot, labelled with x, wherever `curve` crosses 0 in the view.
  | roots (curve : Nat := 0)
  -- The area between `curve` and y = 0, from x = `a` to `b`, shaded in
  -- the curve's colour, and in the legend as `label`; "": the area,
  -- worked out from the curve.
  | area (a b : Float) (curve : Nat := 0) (label : String := "")

end Plot

-- What `plot` can draw: a function of x, with a label.
class ToCurve (α : Type) where
  toCurve : α → Plot.Curve

-- Default instances: in `plot [fun x => x * x]` and
-- `plot [("x²", fun x => x * x)]` nothing else says that x is a `Float`.
-- Lean tries these before the ones for curves that read the sliders.
@[default_instance high] instance : ToCurve (Float → Float) := ⟨fun f => { f }⟩
@[default_instance high] instance : ToCurve (String × (Float → Float)) :=
  ⟨fun (label, f) => { f, label }⟩
instance : ToCurve Plot.Curve := ⟨id⟩
-- A curve that reads the sliders: `fun p x => p "a" * x`, where `p` is
-- the parameters' values by name.
@[default_instance] instance : ToCurve ((String → Float) → Float → Float) :=
  ⟨fun family => { f := family fun _ => 0, family }⟩
@[default_instance] instance : ToCurve (String × ((String → Float) → Float → Float)) :=
  ⟨fun (label, family) => { f := family fun _ => 0, label, family }⟩

-- A curve from anything `plot` can draw, to put different kinds in one
-- list: `plot [Plot.curve f, Plot.curve ("tangent", fun p x => …)]`.
def Plot.curve {α : Type} [ToCurve α] (a : α) : Plot.Curve := ToCurve.toCurve a

-- A plot's state: its curves, the view (x from `x0` to `x1`, and y), and
-- each curve's samples, `n` of them from `x0` to `x1`, for a window `n`
-- pixels wide.
structure Plot where
  curves : List Plot.Curve
  x0 : Float
  x1 : Float
  -- The x range it opened with, which Home goes back to.
  home : Float × Float := (x0, x1)
  -- The y range, once a drag or the wheel moved it; `none`: fitted to
  -- the samples.
  y : Option (Float × Float) := none
  samples : Array FloatArray := #[]
  -- The window's body, as the last resize said.
  size : Float × Float := (0, 0)
  grab : Option Plot.Grab := none
  -- Where the pointer is in the window, while it's over the curves.
  hover : Option (Float × Float) := none
  marks : List Plot.Mark := []
  -- Where the curves that have a `roots` mark cross 0 in the view: each
  -- curve's place in the list, and x. Found with the samples.
  zeros : List (Nat × Float) := []
  -- The sliders, each with its parameter's name, in order down the
  -- window.
  params : Array (String × Slider) := #[]
  -- `marks` with their labels worked out for the sliders as they are.
  shown : List Plot.Mark := []
  -- The y range that fits the curves, with the sliders where they are,
  -- and each also at both ends of its track: shown until a drag or the
  -- wheel moves the view.
  fitted : Float × Float := (-1, 1)

namespace Plot

-- The curves' colours, in turn: the desktop's own (docs/explore/pictures.md).
def colours : Array UInt32 :=
  #[0x7aa2f7, 0x9ece6a, 0xf7768e, 0xe0af68, 0xbb9af7, 0x7dcfff, 0xff9e64]

def colour (i : Nat) : UInt32 := colours[i % colours.size]!

-- `n` evenly spaced values from `a` to `b`, both included.
def evenly (a b : Float) (n : Nat) : Array Float :=
  (Array.range n).map fun i => a + (b - a) * i.toFloat / (max 1 (n - 1)).toFloat

-- Where `f` is 0 between `a` and `b`, where it changes sign: halved
-- 60 times, past what a Float can tell apart.
def bisect (f : Float → Float) (a b : Float) : Float := Id.run do
  let mut lo := a
  let mut hi := b
  let below := f a < 0
  for _ in [0:60] do
    let mid := (lo + hi) / 2
    let fm := f mid
    if fm == 0 then return mid
    if (fm < 0) == below then lo := mid else hi := mid
  return (lo + hi) / 2

-- Where `f`, sampled as `ys` at `xs`, crosses 0: at a sample that is 0
-- (the first of a run), and between two samples of opposite signs,
-- found by halving. A change of sign where `f` jumps over 0 instead, as
-- 1/x does, isn't one: there `f` is bigger halfway than at the ends.
def crossings (f : Float → Float) (xs ys : Array Float) : List Float :=
  (List.range ys.size).filterMap fun j =>
    let ya := ys[j]!
    if ya == 0 then if j == 0 || ys[j - 1]! != 0 then some xs[j]! else none
    else if j + 1 == ys.size then none
    else
      let yb := ys[j + 1]!
      if !(ya.isFinite && yb.isFinite) || yb == 0 || (ya < 0) == (yb < 0) then none else
      let r := bisect f xs[j]! xs[j + 1]!
      if (f r).abs ≤ max ya.abs yb.abs then some r else none

#guard crossings (· - 0.25) #[0, 0.5, 1] #[-0.25, 0.25, 0.75] == [0.25]
#guard crossings (1 / ·) #[-1, 1] #[-1, 1] == []
#guard crossings (fun _ => 0) #[0, 1] #[0, 0] == [0]


/-! ## Numbers -/

-- The integer `n` with a decimal point `places` from its end, as
-- `decimal 1234 2` is "12.34". A minus is "−", and zero has none.
def decimal (n : Int) (places : Nat) : String :=
  let sign := if n < 0 then "−" else ""
  let digits := toString n.natAbs
  if places == 0 then sign ++ digits else
  let padded := "".pushn '0' (places + 1 - min (places + 1) digits.length) ++ digits
  sign ++ (padded.dropEnd places).toString ++ "." ++ (padded.takeEnd places).toString

-- n × 10ᵉ with one digit before the point and an exponent: "1.5e7".
def scientific (n : Int) (e : Int) : String :=
  if n == 0 then "0" else
  let digits := toString n.natAbs
  let rest := ((digits.drop 1).toString.dropEndWhile '0').toString
  let mantissa := (digits.take 1).toString ++ (if rest.isEmpty then "" else "." ++ rest)
  let power := e + digits.length - 1
  (if n < 0 then "−" else "") ++ mantissa ++ "e" ++ (if power < 0 then "−" else "") ++
    toString power.natAbs

-- `v` with `places` decimals; ∞, −∞, NaN as such.
def fixed (v : Float) (places : Nat) : String :=
  if v.isNaN then "NaN" else if v.isInf then (if v > 0 then "∞" else "−∞") else
  let scaled := (v * (10 : Float) ^ places.toFloat).round
  -- Past 2⁵³ a Float holds no fractions, and past Int64 no conversion.
  if scaled.abs ≥ 9e15 then toString v else decimal scaled.toInt64.toInt places

#guard decimal 1234 2 == "12.34"
#guard decimal (-5) 3 == "−0.005"
#guard decimal 0 1 == "0.0"
#guard scientific 15 6 == "1.5e7"
#guard scientific (-20) 6 == "−2e7"
#guard scientific 10000000001 (-7) == "1.0000000001e3"
#guard fixed 0.94319 3 == "0.943"
#guard fixed (-0.0001) 2 == "0.00"
#guard fixed (1 / 0) 2 == "∞"

-- `v` with up to 4 decimals, and none it doesn't need: "3.1416", "2".
def short (v : Float) : String :=
  let s := fixed v 4
  if s.contains '.' then ((s.dropEndWhile '0').toString.dropEndWhile '.').toString else s

#guard short 3.14159265 == "3.1416"
#guard short 2.00001 == "2"
#guard short (-0.5) == "−0.5"

-- The integral of `f` from `a` to `b`, by Simpson's rule on `n` (even)
-- strips.
def integral (f : Float → Float) (a b : Float) (n : Nat := 1000) : Float :=
  let h := (b - a) / n.toFloat
  let sum := (List.range (n + 1)).foldl (init := 0) fun sum i =>
    let w : Float := if i == 0 || i == n then 1 else if i % 2 == 1 then 4 else 2
    sum + w * f (a + h * i.toFloat)
  sum * h / 3

#guard (integral (fun x => x * x) 0 1 - 1 / 3).abs < 1e-12

-- A mark with its label worked out: an area's, if it has none, is the
-- area, from the curve.
def Mark.labelled (fs : List (Float → Float)) : Mark → Mark
  | .area a b i "" => match fs[i]? with
    | some f => .area a b i s!"∫ {short a}..{short b} = {short (integral f a b)}"
    | none => .area a b i ""
  | m => m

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

/-! ## Sampling -/

-- A parameter's value: its slider's, by name; 0 if there's none.
def value (p : Plot) (name : String) : Float :=
  ((p.params.find? (·.1 == name)).map (·.2.value)).getD 0

-- The curves' functions for the sliders as they are.
def funcs (p : Plot) : List (Float → Float) := p.curves.map (·.family p.value)

-- The plot with its curves sampled at `n` points, their roots found,
-- and its marks' labels worked out.
def sampled (p : Plot) (n : Nat) : Plot :=
  let xs := evenly p.x0 p.x1 n
  let fs := p.funcs
  let samples : Array FloatArray := fs.toArray.map fun f => ⟨xs.map f⟩
  let zeros := p.marks.flatMap fun
    | .roots i => match fs[i]?, samples[i]? with
      | some f, some ys => (crossings f xs ys.data).map (i, ·)
      | _, _ => []
    | _ => []
  -- Fitted again only while the view is: the y range doesn't move under a
  -- slider being dragged.
  let fitted := if p.y.isSome then p.fitted else
    let few := evenly p.x0 p.x1 200
    let ends := p.params.toList.flatMap fun (name, s) => [s.lo, s.hi].map fun v =>
      p.curves.toArray.map fun c => few.map (c.family fun n => if n == name then v else p.value n)
    fit (samples.foldl (fun all s => all ++ s.data) #[] ++
      ends.foldl (fun all cs => cs.foldl (· ++ ·) all) #[])
  { p with samples, zeros, fitted, shown := p.marks.map (·.labelled fs) }

-- How many samples each curve has.
def count (p : Plot) : Nat := (p.samples[0]?.map (·.size)).getD 0

-- The number of samples for a window `w` wide: one per pixel across it,
-- more than the curves' box is wide.
def samplesFor (w : Float) : Nat := max 2 (w.toUInt64.toNat + 1)

-- The plot sampled again for its window, after its view moved.
def resampled (p : Plot) : Plot := p.sampled (samplesFor p.size.1)

/-! ## Ticks -/

-- A round step for ticks, 1, 2 or 5 × 10ᵉ, the smallest at least
-- `raw`: as m and e.
def roundStep (raw : Float) : Nat × Int :=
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
-- that 0.1 + 0.2 never shows as 0.30000000000000004: with as many
-- decimals as the step needs, or for very big and very small steps
-- with an exponent.
def tickLabel (k : Int) : Nat × Int → String
  | (m, e) =>
    let n := k * m
    if e ≥ 6 || e ≤ -7 then scientific n e
    else if e ≥ 0 then decimal (n * 10 ^ e.toNat) 0
    else decimal n e.natAbs

#guard tickLabel 3 (1, -1) == "0.3"
#guard tickLabel (-4) (5, -1) == "−2.0"
#guard tickLabel 0 (2, -2) == "0.00"
#guard tickLabel 7 (2, 1) == "140"
#guard tickLabel (-1) (5, -3) == "−0.005"
#guard tickLabel 3 (1, 6) == "3e6"
#guard tickLabel 3 (5, 6) == "1.5e7"
#guard tickLabel 1 (1, -7) == "1e−7"
#guard roundStep 0.2 == (2, -1)
#guard roundStep 0.21 == (5, -1)
#guard roundStep 7 == (1, 1)
#guard roundStep 1 == (1, 0)

-- The step for about `want` ticks from `lo` to `hi`.
def spacing (lo hi want : Float) : Nat × Int := roundStep ((hi - lo) / max 1 want)

-- The ticks from `lo` to `hi`, about `want` of them: where each is, and
-- its label.
def ticks (lo hi : Float) (want : Float) : List (Float × String) :=
  let s := spacing lo hi want
  let size := stepSize s
  let k0 := (lo / size).ceil.toInt64.toInt
  let k1 := (hi / size).floor.toInt64.toInt
  (List.range (k1 - k0 + 1).toNat).map fun i =>
    let k := k0 + Int.ofNat i
    (Float.ofInt k * size, tickLabel k s)

#guard (ticks (-2) 2 4).map (·.2) == ["−2", "−1", "0", "1", "2"]
#guard (ticks 0 1 5).map (·.2) == ["0.0", "0.2", "0.4", "0.6", "0.8", "1.0"]

/-! ## Ranges -/


-- An x range to plot over: from left to right, and not empty.
def range (xs : Float × Float) : Float × Float :=
  let (a, b) := xs
  if !(a.isFinite && b.isFinite) then (-5, 5)
  else if a < b then (a, b) else if b < a then (b, a) else (a - 1, a + 1)

#guard range (2, -2) == (-2, 2)
#guard range (1, 1) == (0, 2)

-- Whether a range is one a view can have: neither so small that a
-- Float can't tell its ends apart, nor so big that it overflows.
def usable (lo hi : Float) : Bool :=
  (hi - lo).isFinite && hi - lo > 1e-9 * max 1e-300 (max lo.abs hi.abs) && hi - lo < 1e15

-- The y range the plot shows.
def yRange (p : Plot) : Float × Float := p.y.getD p.fitted

/-! ## Layout -/

def labelSize : Float := 11
def legendSize : Float := 12

-- Where a plot's parts go in a window: the box the curves are drawn
-- in, inside room for the ticks' labels; the view; and the ticks, with
-- the exponent of their steps.
structure Layout where
  box : Rect
  x0 : Float
  x1 : Float
  y0 : Float
  y1 : Float
  xTicks : List (Float × String)
  yTicks : List (Float × String)
  xe : Int
  ye : Int

-- How tall the sliders' rows under the plot are, all together.
def strip (p : Plot) : Float := if p.params.isEmpty then 0 else 6 + 28 * p.params.size.toFloat

-- Where the `k`th slider's label and track go, in a window w by h.
def sliderRow (p : Plot) (w h : Float) (k : Nat) : Float × Rect :=
  let names := p.params.foldl (fun n (name, _) => max n name.length) 0
  let labelW := (names + 10).toFloat * monoAdvance legendSize
  let y := h - p.strip + 4 + 28 * k.toFloat
  (y, ⟨12 + labelW, y, max 20 (w - 36 - labelW), Slider.height⟩)

def layout (p : Plot) (w h : Float) : Layout :=
  let (y0, y1) := p.yRange
  let (top, bottom) := (10.0, h - 24 - p.strip)
  let yWant := (bottom - top) / 40
  let yTicks := ticks y0 y1 yWant
  let widest := yTicks.foldl (init := 1) fun k (_, s) => max k s.length
  let left := widest.toFloat * monoAdvance labelSize + 12
  let box : Rect := ⟨left, top, max 1 (w - 16 - left), max 1 (bottom - top)⟩
  { box, x0 := p.x0, x1 := p.x1, y0, y1, yTicks,
    xTicks := ticks p.x0 p.x1 (box.w / 80),
    xe := (spacing p.x0 p.x1 (box.w / 80)).2, ye := (spacing y0 y1 yWant).2 }

namespace Layout

-- From x and y to the window, and back.
def px (l : Layout) (x : Float) : Float := l.box.x + (x - l.x0) / (l.x1 - l.x0) * l.box.w
def py (l : Layout) (y : Float) : Float :=
  l.box.y + l.box.h - (y - l.y0) / (l.y1 - l.y0) * l.box.h
def xAt (l : Layout) (px : Float) : Float := l.x0 + (px - l.box.x) / l.box.w * (l.x1 - l.x0)
def yAt (l : Layout) (py : Float) : Float :=
  l.y0 + (l.box.y + l.box.h - py) / l.box.h * (l.y1 - l.y0)

end Layout

/-! ## Drawing -/

def gridRgb : UInt32 := 0x292e42
def axisRgb : UInt32 := 0x565f89
def labelRgb : UInt32 := 0x737aa2
def areaRgb : UInt32 := 0x16161e
def textRgb : UInt32 := 0xc0caf5
def legendRgb : UInt32 := 0x1f2335
def edgeRgb : UInt32 := 0x414868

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

-- What a row of the legend or the readout shows before its text: a
-- curve's line, an area's colour, or nothing.
inductive Swatch where
  | blank
  | line (rgb : UInt32)
  | box (rgb : UInt32)

-- A box of rows at (x, y), each a swatch and text: the legend, and the
-- readout.
def table (x y : Float) (rows : List (Swatch × String)) : Picture :=
  let (w, h) := tableSize rows
  .group <| [.rect x y w h 4 edgeRgb, .rect (x + 1) (y + 1) (w - 2) (h - 2) 3 legendRgb] ++
    rows.zipIdx.flatMap fun ((swatch, s), row) =>
      let ry := y + 13 + 18 * row.toFloat
      (match swatch with
       | .blank => []
       | .line rgb => [Picture.line (x + 8) ry (x + 26) ry 2 rgb]
       | .box rgb => [Picture.rect (x + 8) (ry - 5) 18 10 2 rgb]) ++
        [.mono (x + 32) (ry + 4) legendSize textRgb s]
where
  tableSize (rows : List (Swatch × String)) : Float × Float :=
    let longest := rows.foldl (fun k (r : Swatch × String) => max k r.2.length) 0
    (40 + longest.toFloat * monoAdvance legendSize, 8 + 18 * rows.length.toFloat)

-- `t` of the colour `rgb` over `bg`, as if `rgb` were drawn see-through.
def blend (rgb bg : UInt32) (t : Float) : UInt32 :=
  let mix (shift : UInt32) : UInt32 :=
    let (a, b) := (((rgb >>> shift) &&& 0xff).toFloat, ((bg >>> shift) &&& 0xff).toFloat)
    (a * t + b * (1 - t)).round.toUInt32 <<< shift
  mix 16 ||| mix 8 ||| mix 0

#guard blend 0xffffff 0x000000 0.5 == 0x808080

-- What the readout says with the pointer at (hx, hy) in the window: x
-- there, and each function's value, beside the pointer, with a line
-- down the plot there and a dot on each curve.
def readout (p : Plot) (l : Layout) (hx hy : Float) : List Picture :=
  let b := l.box
  let x := l.xAt hx
  let places (e : Int) : Nat := (2 - e).toNat
  let values := (p.curves.zip p.funcs).zipIdx.map fun ((c, f), i) => (c.label, f x, i)
  let dots := values.filterMap fun (_, v, i) =>
    let y := l.py v
    if y.isFinite && b.y ≤ y && y ≤ b.y + b.h then some (Picture.circle hx y 4 (colour i))
    else none
  let rows : List (Swatch × String) :=
    (.blank, s!"x = {fixed x (places l.xe)}") :: values.map fun (label, v, i) =>
      (.line (colour i), (if label == "" then "y" else cut label 24) ++ " = " ++
        fixed v (places l.ye))
  let (tw, th) := table.tableSize rows
  let tx := if hx + 16 + tw ≤ b.x + b.w then hx + 16 else hx - 16 - tw
  let ty := if hy + 16 + th ≤ b.y + b.h then hy + 16 else max b.y (hy - 16 - th)
  [.line (crisp hx) b.y (crisp hx) (b.y + b.h) 1 edgeRgb] ++ dots ++ [table tx ty rows]

-- The plot at a width and height, from its samples.
def draw (p : Plot) (w h : Float) : Picture :=
  let l := p.layout w h
  let b := l.box
  let (top, bottom, left, right) := (b.y, b.y + b.h, b.x, b.x + b.w)
  let advance := monoAdvance labelSize
  let dataXs := evenly p.x0 p.x1 p.count
  let xs := dataXs.map l.px
  let heights := p.samples.map fun s => s.data.map l.py
  let grid :=
    l.xTicks.map (fun (x, _) => .line (crisp (l.px x)) top (crisp (l.px x)) bottom 1 gridRgb) ++
    l.yTicks.map (fun (y, _) => .line left (crisp (l.py y)) right (crisp (l.py y)) 1 gridRgb)
  let axes :=
    (if p.x0 ≤ 0 && 0 ≤ p.x1 then
      [.line (crisp (l.px 0)) top (crisp (l.px 0)) bottom 1 axisRgb] else []) ++
    (if l.y0 ≤ 0 && 0 ≤ l.y1 then
      [.line left (crisp (l.py 0)) right (crisp (l.py 0)) 1 axisRgb] else [])
  let labels :=
    l.xTicks.map (fun (x, s) =>
      .mono (l.px x - s.length.toFloat * advance / 2) (bottom + 16) labelSize labelRgb s) ++
    l.yTicks.map (fun (y, s) =>
      .mono (left - 6 - s.length.toFloat * advance) (l.py y + 4) labelSize labelRgb s)
  let lines := (heights.toList.zipIdx).flatMap fun (ys, i) =>
    segments xs ys top bottom (colour i)
  -- Each area, a box a pixel wide from y = 0 to the curve at each
  -- sample, on whole pixels across: boxes at fractions of a pixel would
  -- leave faint seams where their smoothed edges meet.
  let band (y : Float) : Float := max (top - 2) (min (bottom + 2) y)
  let shades := p.marks.flatMap fun
    | .area a b i _ => match heights[i]? with
      | some ys =>
        let (lo, hi, base) := (min a b, max a b, band (l.py 0))
        (List.range xs.size).filterMap fun j =>
          let y := ys[j]!
          if dataXs[j]! < lo || dataXs[j]! > hi || !y.isFinite then none else
          some (.rect xs[j]!.floor (min (band y) base) 1 (band y - base).abs 0
            (blend (colour i) areaRgb 0.35))
      | none => []
    | _ => []
  -- The dots: a mark's in the text's colour, a root in its curve's.
  let dot (x y : Float) (rgb : UInt32) (label : String) : List Picture :=
    let (dx, dy) := (l.px x, l.py y)
    if !(dx.isFinite && dy.isFinite) then [] else
    [.circle dx dy 5.5 areaRgb, .circle dx dy 4 rgb] ++
      (if label == "" then [] else [.mono (dx + 8) (dy - 8) labelSize textRgb label])
  let dots :=
    (p.marks.flatMap fun | .dot x y label => dot x y textRgb label | _ => []) ++
    p.zeros.flatMap fun (i, r) => dot r 0 (colour i) (fixed r (3 - l.xe).toNat)
  -- The legend: a short line in each curve's colour, and its label; then
  -- each area.
  let chars := ((b.w - 60) / monoAdvance legendSize).toUInt64.toNat
  let named : List (Swatch × String) := p.curves.zipIdx.filterMap (fun (c, i) =>
    if c.label == "" then none else some (.line (colour i), cut c.label chars)) ++
    p.shown.filterMap fun
      | .area _ _ i label =>
        if label == "" then none else some (.box (blend (colour i) areaRgb 0.35), cut label chars)
      | _ => none
  let (lw, lh) := table.tableSize named
  let points := heights.foldl (init := #[]) fun all ys => all ++ xs.zip ys
  let (lx, ly) := legendCorner left top b.w b.h lw lh points
  let legend := if named.isEmpty then [] else [table lx ly named]
  let readout := match p.hover, p.grab with
    | some (hx, hy), none => p.readout l hx hy
    | _, _ => []
  -- Each slider: its name and value, and its track.
  let sliders := p.params.toList.zipIdx.flatMap fun ((name, s), k) =>
    let (y, r) := p.sliderRow w h k
    [.mono 12 (y + 14) legendSize textRgb s!"{name} = {short s.value}", s.view r]
  .group ([.rect left top b.w b.h 0 areaRgb] ++ grid ++ axes ++ labels ++
    [.clip left top b.w b.h (.group (shades ++ lines ++ dots ++ legend ++ readout))] ++
    sliders)

-- The plot drawn at a size, from its samples if they are for that width.
def view (p : Plot) (w h : Float) : Picture :=
  if p.count == samplesFor w then p.draw w h else (p.sampled (samplesFor w)).draw w h

/-! ## Moving the view -/

-- The view zoomed by `f` (below 1: in) about the pointer at (x, y):
-- the point under it stays put. Over the curves both axes zoom; over
-- the x ticks' labels, x only; over the y ticks', y only.
def zoomed (p : Plot) (x y f : Float) : Option Plot :=
  let l := p.layout p.size.1 p.size.2
  let b := l.box
  let acrossX := b.x ≤ x && x < b.x + b.w
  let acrossY := b.y ≤ y && y < b.y + b.h
  let zx := acrossX && (acrossY || y ≥ b.y + b.h)
  let zy := acrossY && (acrossX || x < b.x)
  if !(zx || zy) then none else
  let about (lo hi c : Float) : Float × Float := (c - (c - lo) * f, c + (hi - c) * f)
  let (x0, x1) := if zx then about l.x0 l.x1 (l.xAt x) else (l.x0, l.x1)
  let (y0, y1) := if zy then about l.y0 l.y1 (l.yAt y) else (l.y0, l.y1)
  if !(usable x0 x1 && usable y0 y1) then none else
  some { p with x0, x1, y := some (y0, y1) }.resampled

-- The sliders after a press, motion or release, if any of them changed,
-- with the curves sampled for their values. The view's y range is the
-- view's own from then on, so the axes stay put as a curve changes.
def slid (p : Plot) (e : AppEvent) : Option Plot :=
  let (w, h) := p.size
  let heard := p.params.toList.zipIdx.map fun ((name, s), k) =>
    (name, s.heard (p.sliderRow w h k).2 e)
  if heard.all (·.2.isNone) then none else
  let params := (p.params.toList.zip heard).toArray.map fun ((name, s), (_, s')) =>
    (name, s'.getD s)
  some { p with params, y := some p.yRange, hover := none }.resampled

-- The plot after an event, as its view hears it: a resize, a drag on
-- the curves, the wheel, Home; `none` if it changes nothing.
def viewHeard (p : Plot) : AppEvent → Option Plot
  | .resize w h =>
    let p := { p with size := (w, h) }
    some (if p.count == samplesFor w then p else p.resampled)
  -- A press on the curves grabs the view; the y range is the view's
  -- own from then on, no longer fitted.
  | .press x y =>
    let l := p.layout p.size.1 p.size.2
    if !l.box.contains x y then none else
    some { p with y := some (l.y0, l.y1),
                  grab := some { px := x, py := y, x0 := l.x0, x1 := l.x1, y0 := l.y0,
                                 y1 := l.y1, w := l.box.w, h := l.box.h } }
  | .motion x y =>
    match p.grab with
    | some g =>
      let dx := (x - g.px) / g.w * (g.x1 - g.x0)
      let dy := (y - g.py) / g.h * (g.y1 - g.y0)
      some { p with x0 := g.x0 - dx, x1 := g.x1 - dx, y := some (g.y0 + dy, g.y1 + dy),
                    hover := none }.resampled
    | none =>
      let hover := if (p.layout p.size.1 p.size.2).box.contains x y then some (x, y) else none
      if hover == p.hover then none else some { p with hover }
  | .release x y =>
    p.grab.map fun _ =>
      { p with grab := none,
               hover := if (p.layout p.size.1 p.size.2).box.contains x y then some (x, y)
                        else none }
  -- A step of the wheel away from the user zooms in by a fifth.
  | .wheel x y dy => p.zoomed x y (Float.pow 0.8 dy)
  | .key .home _ =>
    some { p with x0 := p.home.1, x1 := p.home.2, y := none, grab := none }.resampled
  | _ => none

-- The plot after an event; `none` if it changes nothing. The sliders
-- hear a press, motion or release first.
def heard (p : Plot) (e : AppEvent) : Option Plot :=
  match e with
  | .press .. | .motion .. | .release .. => (p.slid e).orElse fun _ => p.viewHeard e
  | _ => p.viewHeard e

-- A plot as an app.
def app (p : Plot) (title : String) : App :=
  App.of title p heard view (size := (560, 380 + p.strip))

end Plot

-- Opens a window that plots each of `fs` from x = `xs.1` to `xs.2`, with
-- `marks` over them, and a slider for each of `sliders`: a name, the
-- ends of its track, and where it starts. Its title is `title`, or the
-- curves' labels.
def plot {α : Type} [ToCurve α] (fs : List α) (xs : Float × Float := (-5, 5))
    (title : String := "") (marks : List Plot.Mark := [])
    (sliders : List (String × Float × Float × Float) := []) : IO Unit :=
  let curves := fs.map ToCurve.toCurve
  let labels := curves.map (·.label) |>.filter (· != "")
  let title := if title != "" then title else if labels.isEmpty then "Plot"
    else ", ".intercalate labels
  let (x0, x1) := Plot.range xs
  let params := sliders.toArray.map fun (name, lo, hi, value) => (name, { lo, hi, value })
  let p : Plot := { curves, x0, x1, marks, params }
  launch (Plot.app { p with shown := marks.map (·.labelled p.funcs) } title)

end LeanMachine
