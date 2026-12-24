# Changelog

## tidysd (development version)

- [`sd_app()`](https://rayhanalirachman.github.io/tidySD/reference/sd_app.md)
  opens a model in the browser to edit: draw stocks, flows, variables
  and constants, write equations, move sliders and see the run change at
  once. Done returns the edited model to R; the page also shows it as an
  R script. The page is written in Rust too (`src/editor`) and comes
  ready built.

- Much faster: the simulation engine, parameter sweeps, calibration runs
  and the layout and link routing of diagrams are now written in Rust
  (`src/rust`), with the same results as before. Over the shipped
  examples and 30 published models, simulations take about a tenth of
  the time, drawings a fifth (Forrester’s World2 is drawn in 2.5 s
  instead of 24 s) and grid sweeps a thirtieth, their runs going side by
  side on all cores. Installing from source now needs Rust (see the
  README). An equation the compiled engine does not cover, such as
  `round(x, 2)`, runs in R as before.

- Clearer automatic diagrams: the search’s few best layouts are drawn
  and the one with the fewest crossings and overlaps is kept, and in the
  default style a flow’s name moves aside when it keeps arrows from the
  valve. Over 80 published models links cross about 40% less often. A
  constant used only in a starting value is linked to its stock.

- [`sd_import()`](https://rayhanalirachman.github.io/tidySD/reference/sd_import.md)
  now also returns `$view`: the hand-drawn stock-and-flow diagram of a
  STELLA/XMILE file (positions, sizes, line breaks, label sides and
  angles, connector take-off angles, flow pipes, aliases, loop markers,
  fills, font size) as an `sd_view`. `autoplot(d, layout = m$view)`
  draws the diagram as its author laid it out: each connector is the
  file’s arc, pipes and clouds sit where the file puts them (a biflow
  gets STELLA’s dashed second arrowhead), aliases are dashed copies with
  italic names, loop markers are drawn, grey highlights are kept, and
  names sit on the file’s side at the file’s text size. Variables the
  file does not place go by their neighbours, off the file’s connectors.
  `shape` defaults to `"circle"` with a view; the theme still sets the
  look. On Rammelt (2019) Figs 1 and 4 every circle and valve lands
  within 1 px of the published figure (of a ~700 px drawing).

- [`sd_view_rename()`](https://rayhanalirachman.github.io/tidySD/reference/sd_view_rename.md)
  applies one model’s view to another whose variables are named
  differently.

- `theme = "paper"` is closer to the journal figure: Helvetica/Arial,
  regular weight, solid (not dashed) constants, larger link arrowheads.

- The automatic stock-and-flow layout is now a search over whole
  drawings (arcs, names, pipes and loops together), started from the
  rules in the next item and scored for what a reader sees: links
  crossing or running through nodes and names, links bunched at a node,
  and loops that are not round. The main loop is the one most other
  loops share, not the longest; in a diagram of 20 links or more a
  far-off link that closes no loop starts from a dashed copy of its
  source, as in Rammelt (2019, Fig 4). With `links = "arc"` a stock’s
  link to its own valve is a low arc over the pipe, and with
  `theme = "paper"` and circles all stocks have one size. The same model
  always gives the same layout, and the random number stream is left
  alone.

- Stock-and-flow diagrams draw every stock-to-stock flow between its own
  stocks. A flow that was not between neighbours on the line (a branch,
  a return flow, a second flow between the same stocks) was given two
  loose clouds and could be drawn on top of another. Such a flow now
  goes round on a track of its own, below or above the line; stocks are
  ordered so that few have to; several inflows or outflows of one stock
  no longer hide each other’s names; and with a `layout` data frame
  parallel flows keep apart and a valve you place clear of its stocks
  stays there.

- Checked on 30 published models (Forrester’s World2, Sterman’s long
  wave, Fasham’s plankton model, Hodgkin-Huxley, …), which turned up:

  - in the default style a flow’s name was not drawn where the links
    were told it was, so arrowheads could end under it;
  - with circles, a copy of a flow was drawn as a box, like a stock; in
    the default style copies now show as copies (dotted, italic);
  - with one size for all stocks, a name that fits its stock when
    wrapped goes inside it;
  - the search now goes on from its best drawing instead of starting its
    second stage over, tries more places for a constant, and re-routed
    links go round names;
  - a constant kept its height when its variable was moved up or down,
    and could end on top of it;
  - detours round other nodes have round corners.

- `autoplot(d, layout = m$view)` no longer fails on a view with one
  element.

- `theme = "paper"` no longer fails on a STELLA view with a small font
  size.

- The automatic stock-and-flow layout (no `layout =`) now follows rules
  measured on the author’s own layouts of the Rammelt (2019) STELLA
  models (fitted on model 1, checked on models 2 and 3 and on the
  shipped examples; no model or variable names are used):

  - pipes are short, as drawn by hand (valve about 0.85 from its stock’s
    edge, cloud about 0.8 from the valve), widened only for a long flow
    name; a flow from cloud to cloud now gets its pipe;
  - a ring is drawn clockwise and turned so it is entered at the top
    left, where chains from upstream feed it; such a chain runs straight
    into what it sets (its stock just left of it, on its line). This
    replaces trying eight turns both ways round, so large models lay out
    about twice as fast;
  - a constant that sets a flow sits up and out toward the cloud, 30
    degrees off vertical; when something else comes into the valve it
    goes out past the cloud on the pipe’s line (else up on the free
    side, else below), in the first slot clear of other blocks;
  - links are a little shorter (1.8 instead of 2.2 per hop), so text is
    larger at a given size;
  - `links = "arc"`: arcs bend about 32 degrees off the chord (never
    straight by preference) and bulge away from the middle of the
    diagram; a stock’s link to its own valve is a tall loop from the
    stock’s top edge;
  - `shape = "circle"`: a name goes in the widest gap between its node’s
    links, and a link that still runs through a name is routed round it
    when that does not add crossings; a flow’s name moves to the other
    side of its valve when a link comes in steeply on its side. On the
    held-out models, node positions after a shift-and-scale fit are
    about 40% closer to the author’s (Fig 8: 28.8% to 17.4% of the
    diagonal) and pairwise above/below and left/right order agrees
    83-87% (was 57-90%).

- [`sd_import()`](https://rayhanalirachman.github.io/tidySD/reference/sd_import.md)
  keeps an XMILE flow’s `<non_negative/>` (a STELLA uniflow) by wrapping
  its rate in `pmax(0, ...)`, instead of silently dropping it.

- [`sd_import()`](https://rayhanalirachman.github.io/tidySD/reference/sd_import.md)
  no longer rejects every STELLA Architect file: the `<module>` tag in
  the diagram’s `<style>` block is ignored; only modules, conveyors and
  queues under `<variables>` are refused.

- [`sd_import()`](https://rayhanalirachman.github.io/tidySD/reference/sd_import.md)
  translates STELLA’s `SAFEDIV(a, b[, c])` to
  `ifelse(b == 0, c or 0, a / b)` and `HISTORY(x, TIME - n)` to
  `delay_fixed(x, n)`; any other `HISTORY()` form aborts by name.

- [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
  on an
  [`sd_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/sd_diagram.md)
  draws a laid-out diagram: material chains with pipes, valves and
  clouds for a stock-and-flow diagram; a circular layout with shaded,
  badged feedback loops for a causal loop diagram. `theme = "black"`
  (default: black ink, semibold text, continuous corners, flow names
  above their valves, a thin halo so it reads on dark pages), `"soft"`,
  `"oi"` (Okabe-Ito) or `"plain"` (the old layered plot); `initials =`
  puts start values on stocks; `colors = list(...)` overrides palette
  roles. The page is transparent unless `background =` is set;
  `title = TRUE` adds a header, `legend = FALSE` drops the key.
  [`save_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/save_diagram.md)
  writes it as a PNG at its natural size. Printed on a smaller device
  (an RStudio plot pane, a knitr chunk, `ggsave()` at a small size), the
  diagram’s text, lines and arrow heads shrink with it (down to half
  size) and follow pane resizes, so text no longer overflows its boxes.

- A stock-and-flow diagram with several stocks is now laid out in two
  dimensions by its links instead of in rows: each material chain moves
  as a block, variables sit near what they affect, a constant that sets
  one flow sits just above its valve, and the layout with the fewest
  crossing links of a few starts is kept. Links are shorter and
  straighter, the drawing is more compact (so text is larger when
  printed at a fixed size), and wide pages are favoured over tall ones.

- `sd_diagram(type = "cld")` now links each flow to its stocks (`+` into
  the stock it fills, `-` into the one it drains), so loops through
  stocks close.

- [`sd_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/sd_diagram.md)
  no longer needs `equations`; without them it gives the stock-and-flow
  wiring alone. It now errors clearly when given something other than
  the model layers (e.g. a whole
  [`sd_example()`](https://rayhanalirachman.github.io/tidySD/reference/sd_example.md))
  or an empty structure.

- A diagram built with no device open uses plain `"sans"` unless the
  default device is ragg-capable, so it prints on
  [`pdf()`](https://rdrr.io/r/grDevices/pdf.html) and
  [`png()`](https://rdrr.io/r/grDevices/png.html) without errors or
  warnings;
  [`save_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/save_diagram.md)
  redraws it with the full fonts. `colors =` values are checked up
  front,
  [`save_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/save_diagram.md)
  refuses non-`.png` files, and diagrams of more than 30 variables warn
  once that text may be small.

- [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
  on a stock-and-flow diagram has new options; the default look is
  unchanged.

  - `shape = "circle"` draws variables and constants as small circles
    with the name outside, on the side with the most free room
    (STELLA/Vensim style).
  - `links = "arc"` draws each influence link as a circular arc of
    constant bend ending on the target’s edge (a STELLA connector), the
    bend chosen to keep clear of other nodes and links.
  - `layout = data.frame(name, x, y)` places nodes where you say (y up,
    any unit, rescaled), e.g. positions read from a STELLA file; names
    left out are placed beside their neighbours, and clouds go on the
    far side of each valve, so pipes can point either way.
  - `theme = "paper"`: monochrome print style of a journal figure
    (hairline black on white, plain rectangles, hollow pipes and
    arrowheads, valves with a tap, no shadows).

- The automatic stock-and-flow layout follows how modellers draw larger
  models by hand (studied on the three STELLA models of Rammelt 2019):
  when the longest feedback loop runs through three or more stock chains
  it is drawn as a ring, a one-stock chain on it turned to run with the
  loop (its pipe may point right to left), hubs inside, and links at a
  hub get more room. A constant that sets one variable sits beside it,
  one that sets a flow sits above its valve (below when the valve’s
  other links come from above), and variables or constants linked to
  nothing else are stacked beside the diagram instead of being flung far
  off. On the Rammelt models link crossings drop (Fig 8: 7 to 4) and the
  layout is closer to the author’s own; Fig 8 draws in under 5 s instead
  of about 8. Smaller models keep their previous layout. This supersedes
  `layout = "loops"`, now another name for the default.

- [`sd_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/sd_diagram.md)
  stock-and-flow diagrams now draw a link from a flow to each variable
  or flow whose equation uses it (e.g. `production` to
  `employed population` when production is a flow), as STELLA does; such
  links were dropped before.

- Stock-and-flow layouts get a repair pass: when an influence link would
  cross another link or run through a variable, that variable is moved
  and the links re-routed, keeping the change only if the diagram gets
  cleaner.

## tidysd 0.1.0

First release.

- Three independent model layers –
  [`sd_structure()`](https://rayhanalirachman.github.io/tidySD/reference/sd_structure.md),
  [`sd_equations()`](https://rayhanalirachman.github.io/tidySD/reference/sd_equations.md),
  [`sd_parameters()`](https://rayhanalirachman.github.io/tidySD/reference/sd_parameters.md)
  – bound and validated inside a single
  [`simulate()`](https://rayhanalirachman.github.io/tidySD/reference/simulate.md)
  verb.
- [`stock()`](https://rayhanalirachman.github.io/tidySD/reference/stock.md),
  [`flow()`](https://rayhanalirachman.github.io/tidySD/reference/flow.md),
  [`aux()`](https://rayhanalirachman.github.io/tidySD/reference/aux-variable.md),
  [`lookup()`](https://rayhanalirachman.github.io/tidySD/reference/lookup.md),
  [`input()`](https://rayhanalirachman.github.io/tidySD/reference/input.md),
  [`subscripts()`](https://rayhanalirachman.github.io/tidySD/reference/subscripts.md),
  [`meta()`](https://rayhanalirachman.github.io/tidySD/reference/meta.md)
  in the structure layer; `.source` and `.sink` for boundary flows.
- Equations are order-independent: they resolve into a dependency graph
  at run time, and a simultaneous loop is reported with the cycle that
  caused it.
- Built-ins on an equation right-hand side: `delayN()`, `smoothN()`,
  `delay_fixed()`, `forecast()`, `previous()`,
  [`step()`](https://rdrr.io/r/stats/step.html), `pulse()`, `ramp()`,
  `t` and `dt`, alongside base-R maths.
- Subscripted (arrayed) models over named dimensions, including matrix
  constants and `%*%` contraction; subscripts come back as output
  columns.
- Euler and RK4 integrators, `saveat` thinning, `non_negative` stocks,
  and a flow-versus-stock unit check.
- [`sd_import()`](https://rayhanalirachman.github.io/tidySD/reference/sd_import.md)
  reads an XMILE file (`.xmile`, `.stmx`) into the three layers plus a
  [`sim_spec()`](https://rayhanalirachman.github.io/tidySD/reference/sim_spec.md).
- Real data:
  [`input_series()`](https://rayhanalirachman.github.io/tidySD/reference/input_series.md)
  drivers, `observed =` overlays, and
  [`calibrate()`](https://rayhanalirachman.github.io/tidySD/reference/calibrate.md)
  for bounded least-squares estimation of free constants.
- Tidy long-format output with
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html),
  [`summary()`](https://rdrr.io/r/base/summary.html) and
  [`print()`](https://rdrr.io/r/base/print.html) methods, plus
  [`sd_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/sd_diagram.md)
  for stock-and-flow and causal-loop diagrams read out of the model.
- A catalogue of 22 worked models,
  [`sd_example()`](https://rayhanalirachman.github.io/tidySD/reference/sd_example.md)
  /
  [`sd_example_run()`](https://rayhanalirachman.github.io/tidySD/reference/sd_example_run.md),
  each verified against an independently hand-coded integration of the
  original.
