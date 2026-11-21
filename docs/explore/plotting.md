# Plotting functions, from the REPL

`plot` draws functions of x in a window of its own: axes, ticks at
round values, a y range that fits the functions, a colour for each,
and a legend. Every REPL has it.

Copy each block below, click in the REPL (right-click the desktop and
pick REPL if none is open), press Ctrl+V, then Enter. A block opens its
plot over the REPL, in front and focused: drag it aside by its title,
and click the REPL again before you paste the next block.

## One function

```lean
plot [fun x => x.sin]
```

- x goes from −5 to 5, unless you say otherwise (below). The y range
  fits what the function does there, with a little room around it.
- Resize the window: the plot fills it, with the ticks still at round
  values, 1, 2 or 5 times a power of ten. The function is worked out
  again once for every pixel across.
- Try `x.cos`, `x * x - 3`, or `x.exp`, whose labels grow to 150.

## Several, with names

```lean
plot [("sin x", fun x => x.sin), ("x - x³/6", fun x => x - x ^ 3 / 6)] (-pi, pi)
```

- Each function comes with a label, for the legend, and gets the next
  of the desktop's colours. The legend goes in whichever corner it
  covers least of the lines.
- The labels name the window too. Its title's font has no `−` or `√`,
  so these labels keep to `-` and `sqrt`; the legend shows either.
- The last part, `(-pi, pi)`, is the x range.
- The second function is the start of sin's Taylor series. Add
  `+ x ^ 5 / 120` to it and paste again: it hugs sin for longer.

## Asymptotes

```lean
plot [("tan x", fun x => x.tan), ("1/x", fun x => 1 / x)]
```

- Near an asymptote the values run off to ±∞. The line breaks where a
  function jumps from one side of the plot to the other against the
  way it was going, instead of joining the two ends with a wall.
- The y range fits most of the values and leaves out the few huge ones
  by the asymptotes: otherwise the rest would be a flat line.
- Try `(-1.5, 1.5)`: between its asymptotes, tan is seen whole.

## Where there's no value

```lean
plot [("sqrt x", fun x => x.sqrt), ("log x", fun x => x.log)] (-1, 4)
```

- A `Float` has no square root or logarithm of a negative number: it
  says NaN, "not a number", and the line stops there. log 0 is −∞, and
  the line runs off the bottom of the plot.

## Marks

```lean
plot [("x³ - 3x + 1", fun x => x ^ 3 - 3 * x + 1)] (-3, 3) (marks := [.roots])
```

- `marks` go over the curves. `.roots` puts a dot wherever the first
  curve crosses 0, labelled with x there. Drag the plot or zoom out:
  it finds them again in what's in view.
- `.roots 1` is for the second curve in the list, and so on.

```lean
plot [("sin x", fun x => x.sin)] (-1, 7) (marks := [.area 0 pi, .dot (pi / 2) 1 "top"])
```

- `.area 0 pi` shades between sin and 0, from 0 to π, and the legend
  says how big that is: 2, worked out from the curve (Simpson's rule
  on 1000 strips).
- Try `.area 0 (2 * pi)`: 0, since below the axis counts against
  above it.
- `.dot x y "label"` puts a dot anywhere, with a label beside it.

## Sliders

```lean
plot [("a sin(bx)", fun p x => p "a" * (p "b" * x).sin)] (sliders := [("a", 0, 3, 1), ("b", 0.2, 4, 1)])
```

- Each slider under the plot sets a parameter: `("a", 0, 3, 1)` is
  its name, the ends of its track, and where it starts. A curve that
  takes `p` as well as `x` reads it as `p "a"`.
- Drag a slider: the curve changes as you drag, against axes that
  stay put. The y range was fitted to the curve with each slider at
  its start and at both ends of its track, so it stays in view.
- Ctrl+Shift+Z right after takes the drag back, as it does a pan.
  Home puts back the view, and leaves the sliders where they are.

```lean
plot [("x² + c", fun p x => x * x + p "c")] (-3, 3) (marks := [.roots]) (sliders := [("c", -4, 2, -2)])
```

- Marks follow the sliders: drag c up and the roots close in on 0,
  meet there, and vanish once c is above 0, where x² + c has no real
  roots.
- Try `.area (-1) 1` as a mark as well: its size in the legend changes
  with c too.

## Your own functions

```lean
def bump (x : Float) : Float := (-(x * x)).exp
```

```lean
plot [("bump", bump), ("its slope", fun x => -2 * x * bump x)] (-3, 3) (title := "A bump")
```

- A function defined with `def` goes in the list by its name, and the
  others can use it too.
- `title` names the window. Without one, the labels do.
- Where the bump is steepest, the slope is at its lowest and highest;
  at the top of the bump, it crosses 0.

## Look around

Any plot, the bump's say, can be moved about with the pointer:

- Hold the pointer over the curves: a readout beside it says x there
  and each function's value, with a dot where each curve crosses.
  Find where the slope crosses 0, at the top of the bump.
- Drag the curves to pan: they follow the pointer, both ways.
- Turn the wheel over the curves to zoom in or out about the pointer.
  Over the numbers under the plot it zooms x only, and over the
  numbers beside it, y only. The ticks stay at round values at any
  zoom: zoom far into the top of the bump and they go to 0.0001s.
- Home puts the plot back as it opened.

## A plot is an app

A plot is an app like any other, in the desktop's world. Where it's
looking is part of its state, so Ctrl+Shift+Z right after a drag puts
the view back as it was before the drag. Undo goes back a press at a
time: a zoom with the wheel is taken back with the press before it, as
the REPL's scrolling is. Right after a paste, Ctrl+Shift+Z takes the
plot's window back, and pressing it again goes on back past the pastes
before.

`plot` takes anything with a `ToCurve` instance: a function, a label
and one, or a `Plot.Curve`. A library adds an instance for its own
expressions, and then `plot` draws them, labels and all: [the SymLean
worksheet](symlean.md#draw-it) does so in a few lines.

## Where next

- [Pictures, from the REPL](pictures.md): what a plot is drawn with.
- [Algebra with proofs](symlean.md): SymLean's derivatives, and a plot
  of one (needs libs/ built).
- How `plot` fits the y range, picks ticks, breaks lines, finds roots and moves its
  view: `LeanMachine/Plot.lean`.

[↑ Explore](README.md)
