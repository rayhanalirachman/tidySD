# Plot a model diagram

Stocks and flows run left to right in material chains. The main feedback
loop is drawn as a clockwise ring, and chains and variables are placed
so that links are short, seldom cross and keep clear of names (see
\`layout\`). A causal loop diagram is laid out on a circle ordered to
keep each feedback loop on consecutive positions, with loops shaded and
badged \`R\` (reinforcing), \`B\` (balancing) or \`?\` (polarity
unknown).

## Usage

``` r
# S3 method for class 'sd_diagram'
autoplot(
  object,
  theme = c("black", "soft", "oi", "paper", "plain"),
  initials = NULL,
  title = FALSE,
  legend = TRUE,
  background = NULL,
  colors = NULL,
  shape = c("box", "circle"),
  links = c("curve", "arc"),
  layout = NULL,
  ...
)

# S3 method for class 'sd_diagram'
plot(x, ...)
```

## Arguments

- object:

  An \[sd_diagram()\].

- theme:

  \`"black"\` (the default: black ink on light cards, semibold text,
  flow names above their valves, a thin white halo so it also reads on
  dark pages), \`"soft"\` (a restrained slate palette with one blue
  accent), \`"oi"\` (Okabe-Ito, colour-blind safe), \`"paper"\`
  (monochrome print style of a journal figure: hairline black on white,
  plain rectangles, hollow pipes and arrowheads, tapped valves,
  regular-weight text, no shadows; best with \`shape = "circle", links =
  "arc"\`) or \`"plain"\` (a bare layered layout for quick reading).

- initials:

  Optional named numeric (or list) of stock start values, shown as a
  chip on each stock of a stock-and-flow diagram, e.g.
  \`parameters\$initials\`.

- title:

  If \`TRUE\`, a header panel with the model name and a one-line
  summary.

- legend:

  If \`TRUE\` (the default), a key of the glyphs used, on its own small
  panel under the diagram.

- background:

  \`NULL\` (the default) for a transparent page, or a colour. Nodes,
  legend and title carry their own opaque fills, so the diagram reads on
  light and dark pages alike.

- colors:

  Optional named list of overrides merged onto the palette, e.g.
  \`list(stock_fill = "#FFF4D6", link = "grey40")\`. Names are palette
  roles (\`stock_fill\`, \`stock_line\`, \`stock_lw\`, \`info\`, ...);
  \`text\` sets every text colour and \`link\` the influence links.
  Unknown names are an error.

- shape:

  \`"box"\` (the default) draws variables and constants of a
  stock-and-flow diagram as labelled cards; \`"circle"\` draws them as
  small circles with the name outside, on the side with the most free
  room, as STELLA and Vensim do. Stock-and-flow diagrams only.

- links:

  \`"curve"\` (the default) routes each influence link as the cleanest
  of several smooth curves; \`"arc"\` draws it as a circular arc of
  constant bend (a STELLA connector), the bend chosen to keep clear of
  other nodes and links. Stock-and-flow diagrams only.

- layout:

  \`NULL\` (the default) for the automatic layout of a stock-and-flow
  diagram, modelled on hand-drawn ones (Rammelt 2019). The feedback loop
  most of the others share is drawn as a clockwise ring, the other loops
  as round as they can be beside it; a chain that only feeds the loops
  runs into them from the left; constants sit round what they set. In a
  diagram of 20 links or more, a link from far off that is part of no
  loop starts from a dashed copy of its source, name in italics. The
  layout is found by a search (same result each time; some seconds for
  30 variables or more). \`"loops"\` is kept as another name for the
  default. Or a data frame with columns \`name\`, \`x\`, \`y\` giving
  positions (y up, any unit; rescaled so linked nodes sit about as far
  apart as in the automatic layout), e.g. read from a STELLA file.
  Missing names are placed next to their neighbours; a boundary flow's
  cloud goes on the side of the valve away from its stock. Or the
  \`view\` of a STELLA/XMILE file, \`sd_import(path)\$view\`, to draw
  the diagram as its author laid it out: positions, sizes and line
  breaks, label sides, each connector's take-off angle (an arc, as
  STELLA draws it), pipes with their clouds and a dashed second
  arrowhead on a biflow, aliases (dashed copies, names in italics), loop
  markers and the file's fills, at the file's scale (text at its font
  size; \`shape\` defaults to \`"circle"\`). Variables the file does not
  place are put by their neighbours (at the copy nearest the rest of an
  aliased one), off the file's connectors; links it has no connector for
  are routed as arcs. Use \[sd_view_rename()\] to apply one model's view
  to another.

- ...:

  Unused.

- x:

  An \[sd_diagram()\].

## Value

A \`ggplot\` object (also of class \`sd_diagram_plot\`); see
\[save_diagram()\] to write it at its natural size. Printed on a smaller
device or viewport (a plot pane, a knitr chunk), text, lines and arrow
heads shrink with the drawing (to at most half size), so it reads as a
scaled-down copy; at or above the natural size it is drawn as is.

## Details

Text uses the first installed of Inter, Avenir Next, Helvetica Neue,
Helvetica, Arial and DejaVu Sans when 'systemfonts' is installed, and
\`"sans"\` otherwise, or when the open device is \`pdf()\` or
\`postscript()\`. Semibold weights need a 'ragg' (or RStudio, 'svglite',
'httpgd') device. With no device open, the default device decides; if it
is not one of those, the plot uses plain \`"sans"\` so it prints
anywhere, and \[save_diagram()\] redraws it with the full fonts.
Diagrams of more than 30 variables warn once per session that text may
be small.

## Examples

``` r
ex <- sd_example("sir")
d <- sd_diagram(ex$structure, ex$equations, ex$parameters, type = "cld")
p <- autoplot(d)
p2 <- autoplot(d, theme = "soft", colors = list(link = "grey40"))
# a journal-style stock-and-flow diagram: circles, arcs, monochrome
sfd <- sd_diagram(ex$structure, ex$equations, ex$parameters)
p3 <- autoplot(sfd, theme = "paper", shape = "circle", links = "arc")
```
