# Algebra with proofs: SymLean in the REPL

[SymLean](https://github.com/Robertboy18/SymLean) is a computer algebra
system written in Lean: ask it for a derivative, an integral or the
roots of a polynomial, and the answer comes with a theorem that Lean's
kernel checked. In the desktop, it's a library a REPL imports.

It needs libs/ built first, once: about 10 minutes and 10 GB on disk
([libs/](../../libs/README.md) says how).

Open a new REPL (right-click the desktop, pick REPL), copy each block
below, click in the REPL, press Ctrl+V, then Enter. The REPL has no
shortcut for typing `ℝ` or `≠`, so pasting is the easy way.

## Import it

```lean
import CAS
```

This has to be the REPL's first input, as at the top of a file. The
first REPL to import SymLean waits about 3 seconds while Lean loads it,
Mathlib and all, and the desktop grows by about 4.6 GB. A REPL that
imports it after that starts at once, and so does a file that imports
it in the editor: they all share it.

## A derivative

```lean
#cas [derive x] (x ^ 3)
```

- The answer is `3*x^2`, under what SymLean read: the domain, the input
  and its kind. Variables need no declaring.
- The last line, `[CAS.Command.details] More details ▸ 49 lines`, is
  folded: the steps SymLean took and the theorems that prove them,
  each checked by the kernel.
- Try `(sin x * x ^ 2)`, or `(exp (x ^ 2))`, in place of `(x ^ 3)`.

## Integrals

```lean
#cas [integrate x] (atan x)
```

```lean
#cas [integrate x in [0, 1]] (x * exp x)
```

- The first is an antiderivative, `x*atan(x) - 1/2*log(1 + x^2)`.
  SymLean found it by searching, then proved that its derivative is
  `atan x`: a wrong guess would have failed that check.
- The second is a number, 1, and the theorem it proved says so in
  Lean: `∫ (x : ℝ) in 0..1, x * Real.exp x = 1`.

## Conditions

```lean
#cas [simplify] ((x ^ 4 - 1) / (x ^ 2 - 1))
```

- The answer, `x^2 + 1`, comes with a condition: `x^2 - 1 ≠ 0`. In Lean
  `1 / 0` is `0`, so without the condition the identity would be false
  at `x = 1`.

## Exact values and series

```lean
#cas (gamma (5/2))
```

```lean
#cas [series x 0 7] (sin x)
```

- Γ(5/2) is `3√π/4`, exactly, not a decimal.
- The series is sin's Taylor polynomial at 0 up to `x^7`, with exact
  fractions. Try `(exp x)`, or `6` in place of `7`.

## Equations

```lean
#cas [solve x] (x ^ 2 - 3 * x + 2 = 0)
```

```lean
#cas [roots x] (x ^ 5 - x - 1 = 0)
```

```lean
#cas [factor] (2*x^3 - 3*x^2 + 1)
```

- `solve` gives `x = 2 ∨ x = 1`: a statement equivalent to the
  equation.
- A quintic has no formula, so `roots` gives the one real root to 20
  decimals, and proves that it's the only one.
- Try `(x ^ 2 - 2 = 0)` with `roots`: both roots, ±1.41421356….

## Proofs

```lean
example (x : ℝ) (hx : x ≠ 0) : x / x = 1 := by cas
```

```lean
theorem integral_x_exp : ∫ x in (0 : ℝ)..1, x * Real.exp x = 1 := by cas
```

```lean
example (x : ℝ) (h0 : 0 ≤ x) (h1 : x ≤ 1) : x * (1 - x) ≤ 1 / 4 := by cega
```

- `cas` is a tactic: it proves the goal or says why not. Nothing
  coming back means it's proved.
- Take `(hx : x ≠ 0)` out of the first and paste it again: `cas` fails,
  and says it needs a hypothesis that the denominator isn't zero.
- The theorem is now there to use: `#check integral_x_exp`.
- `cega` proves bounds with numbers: here, that `x * (1 - x)` is at
  most 1/4 between 0 and 1.

## Draw it

The REPL is still the desktop's, so it has `plot` ([Plotting functions,
from the REPL](plotting.md)). A few lines teach it SymLean's
expressions, and every block after them builds on them:

```lean
open CAS Verified Verified.Expr

def x : Expr (Fin 1) := .var 0

def toFloat {ι : Type} (ρ : ι → Float) : Expr ι → Float
  | .nat n => n.toFloat | .int n => Float.ofInt n | .rat p q => Float.ofInt p / q.toFloat
  | .pi => 3.141592653589793 | .e => Float.exp 1 | .var i => ρ i
  | .add a b => toFloat ρ a + toFloat ρ b | .sub a b => toFloat ρ a - toFloat ρ b
  | .mul a b => toFloat ρ a * toFloat ρ b | .div a b => toFloat ρ a / toFloat ρ b
  | .neg a => - toFloat ρ a | .pow a n => (toFloat ρ a) ^ n.toFloat
  | .sin a => (toFloat ρ a).sin | .cos a => (toFloat ρ a).cos | .atan a => (toFloat ρ a).atan
  | .exp a => (toFloat ρ a).exp | .log a => (toFloat ρ a).log | .sqrt a => (toFloat ρ a).sqrt
  | _ => 0.0 / 0.0

instance : ToCurve (Expr (Fin 1)) where
  toCurve f := { f := fun v => toFloat (fun _ => v) f, label := renderWith (fun _ => "x") f }

def d (f v : Expr (Fin 1)) : Expr (Fin 1) :=
  match v with
  | .var i => (f.diff i).simplify
  | _ => 0
```

- SymLean's expressions are a Lean type, `Expr`: `sin x * x ^ 2` is a
  value of it, a tree, which SymLean takes apart to differentiate.
  `x` is the variable of expressions in one variable, the first
  (`.var 0`). SymLean has one too, `Euclid1.x`, but Lean reads
  `x ^ 3 - 3 * x` with that one as sums of variables, not of
  expressions, and can't make sense of it; this `x` is an expression
  from the start.
- `toFloat` works an expression out at a number, with `Float`s.
  SymLean's own `eval` works it out in the real numbers, `ℝ`, which a
  computer can't compute with: a proof can use it, a plot can't.
- The instance is how `plot` takes an expression: as the function
  `toFloat` makes of it, labelled the way SymLean writes it
  (`renderWith`).
- `d f x` is the derivative of `f` by `x`, simplified: SymLean's
  `diff` and `simplify`, the first steps of `#cas [derive x]`.
- `#cas` reads `x` its own way, so the lines above still work.

## A function and its derivative

```lean
def f := sin x * x ^ 2
```

```lean
plot [f, d f x] (-4, 4)
```

- Blue is `f`, green its derivative, as SymLean worked it out:
  `cos(x)*x^2 + sin(x)*2*x`, as the legend and the title say. Hold
  the pointer where blue is flat: green is 0 there.
- `#cas [derive x] (sin x * x ^ 2)` goes a step further and tidies the
  same derivative into `x*(cos(x)*x + 2*sin(x))`, with a proof.
- Add the second derivative, `d (d f x) x`, to the list. SymLean
  doesn't gather its like terms, so the label is long.
- Try a function of your own under a new name, a bump and its slope:
  `def g := exp (-(x ^ 2))`, then `plot [g, d g x]`.
- The range is `(-4, 4)`, not `(-pi, pi)`: with SymLean's expressions
  open, `pi` is SymLean's π as well as the desktop's, and Lean can't
  tell which is meant.

## Where Float and ℝ part ways

```lean
plot [sqrt x, 1 / x] (-2, 2)
```

- SymLean's answers are about ℝ as Mathlib defines it, where every
  function has a value everywhere: the square root of a negative number
  is 0, and so is anything divided by 0.
- A `Float` has no square root of a negative number (NaN, so the line
  stops at 0), and 1/0 is ∞ (so the line runs off the plot at 0).
- So at the edges of a function's domain, the plot and SymLean can
  disagree. Where it matters, SymLean asks for a condition, as in
  [Conditions](#conditions) above, and the plot shows where it's
  needed.

## Roots and areas

A little more glue: the real roots of a polynomial, found as
`#cas [roots x]` finds them, and an antiderivative, as `#cas
[integrate]` finds it, each as a value to use.

```lean
def realRoots (f : Expr (Fin 1)) : List Float :=
  let mid (l : CAS.Polynomial.RealRoot.RootLoc) : ℚ := (l.lower + l.upper) / 2
  match Alg.mvPolyOf? f with
  | none => []
  | some p => match CAS.Command.RootIsolation.generate (CAS.Polynomial.Sparse.coeffs p) 12 with
    | .error _ => []
    | .ok (_, locs) => locs.map fun l => Float.ofInt (mid l).num / (mid l).den.toFloat

def rootDots (f : Expr (Fin 1)) : List Plot.Mark :=
  (realRoots f).map fun r => .dot r 0 (Plot.short r)

def antiderivative (f : Expr (Fin 1)) : Option (Expr (Fin 1)) :=
  (CAS.integrate? 0 f).map (·.candidate)
```

- `RootIsolation.generate` puts each real root in an interval 10⁻¹²
  wide, or finds it exactly if it's rational; `realRoots` takes the
  middle of each. It's what `#cas [roots x]` runs before it proves
  the list complete.
- `integrate?` gives an antiderivative only once it has checked that
  its derivative is the integrand.

```lean
def p := x ^ 3 - 3 * x + 1
```

```lean
#cas [roots x] (x ^ 3 - 3 * x + 1 = 0)
```

```lean
plot [p, d p x] (-2.5, 2.5) (marks := rootDots p ++ rootDots (d p x))
```

- The white dots on blue's crossings are the three roots `#cas`
  listed, and proved are all there are. Those on green's are where p
  is flat, −1 and 1, rational, so found exactly.
- The plot can find roots by itself too, from its samples:
  `(marks := [.roots, .roots 1])` puts dots in the curves' colours, in
  the same places. SymLean's come with the proof that there are no
  others.

```lean
def g := x * exp x
```

```lean
def G := (antiderivative g).getD 0
```

```lean
plot [g, G] (-2, 1.5) (marks := [.area 0 1])
```

- Green is SymLean's antiderivative of blue, `exp(x)*(x + -1)`: where
  blue crosses 0, green is flat.
- The shaded area is blue's integral from 0 to 1. The plot works it
  out as 1 from the curve, which is G(1) − G(0); `integral_x_exp`, in
  [Proofs](#proofs) above, proved it is exactly 1.

## A tangent that slides

```lean
def tangent (f : Expr (Fin 1)) (p : String → Float) (v : Float) : Float :=
  let a := p "a"
  toFloat (fun _ => a) f + toFloat (fun _ => a) (d f x) * (v - a)
```

```lean
plot [Plot.curve f, Plot.curve ("tangent at a", tangent f)] (-4, 4) (sliders := [("a", -4, 4, 1)])
```

- `tangent f` is the line that touches `f` at x = a, with the slope
  SymLean's derivative has there. It reads a from the slider under the
  plot ([Plotting functions](plotting.md#sliders) has more on sliders).
- Drag a: the line slides along `f`, always touching it. Where `f` is
  flat it lies flat too: there `d f x` is 0, as the green curve showed
  above.
- `Plot.curve` puts two kinds of curve in one list: an expression, and
  a labelled function of the sliders and x.


- The same in a file: open Derive.lean in the editor and press Ctrl+R;
  put the cursor on the `#cas` line to see the answer
  ([Reloading an app](../use/reloading.md)).
- What else SymLean does, from limits to eigenvalues:
  [its README](https://github.com/Robertboy18/SymLean).
- How the import works, and what it costs: [Importing
  libraries](../use/repl-imports.md).
- [Plotting functions, from the REPL](plotting.md): more of what `plot`
  does: asymptotes, Float functions of your own, and looking around a
  plot by dragging and zooming.

[↑ Explore](README.md)
