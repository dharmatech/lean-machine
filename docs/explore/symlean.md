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

The REPL is still the desktop's, so a picture can show what SymLean
said. `plot` opens a window with functions drawn from x = −2 to 2:

```lean
def plot (title : String) (fs : List (UInt32 × (Float → Float))) : IO Unit :=
  launch <| App.of title () (fun _ _ => none) fun _ w h =>
    let (x0, x1, y0, y1) := (-2.0, 2.0, -8.0, 12.0)
    let px (x : Float) := (x - x0) / (x1 - x0) * w
    let py (y : Float) := h - (y - y0) / (y1 - y0) * h
    let xs := (List.range 101).map fun i => x0 + (x1 - x0) * i.toFloat / 100
    .group <| [.line 0 (py 0) w (py 0) 1 0x414868, .line (px 0) 0 (px 0) h 1 0x414868] ++
      fs.flatMap fun (rgb, f) => (xs.zip xs.tail).map fun (a, b) =>
        .line (px a) (py (f a)) (px b) (py (f b)) 2 rgb
```

```lean
plot "x^3, and its derivative" [(0x7aa2f7, fun x => x * x * x), (0x9ece6a, fun x => 3 * x * x)]
```

- Blue is x³, green the derivative `#cas` gave, 3x²: where blue is
  flat, at 0, green touches 0.
- The functions are typed again as `Float`s: SymLean's answers are
  about the real numbers, `ℝ`, which a computer can't evaluate.
- Try `sin x * x ^ 2` and its derivative, `x*(cos(x)*x + 2*sin(x))`:
  `fun x => x.sin * x * x` and `fun x => x * (x.cos * x + 2 * x.sin)`.

## Where next

- The same in a file: open Derive.lean in the editor and press Ctrl+R;
  put the cursor on the `#cas` line to see the answer
  ([Reloading an app](../use/reloading.md)).
- What else SymLean does, from limits to eigenvalues:
  [its README](https://github.com/Robertboy18/SymLean).
- How the import works, and what it costs: [Importing
  libraries](../use/repl-imports.md).
- [Pictures, from the REPL](pictures.md): more of what `plot` draws
  with.

[↑ Explore](README.md)
