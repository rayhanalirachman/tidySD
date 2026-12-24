# Plot a steady state

Sugar for \[sd_phase()\] on the model the steady state was computed
from: \`autoplot(ss, x, y, ...)\` is \`autoplot(sd_phase(\<model\>, x,
y, ...))\`. With \`y\` left out it draws the Solow diagram of \`x\`: the
inflow and outflow sides of its law of motion, computed numerically,
crossing at its steady state (\`type = "line"\` gives the phase line
instead). \`x\` may be left out when exactly one level-steady variable
is a stock or a ratio of two stocks. When a closed form was found (needs
'Ryacas') the two curves are labelled with its law of motion, e.g.
\`s\*k^alpha\` and \`(delta + n)\*k\`.

## Usage

``` r
# S3 method for class 'sd_steady_state'
autoplot(
  object,
  x = NULL,
  y = NULL,
  type = NULL,
  range = NULL,
  at = NULL,
  vary = NULL,
  var = NULL,
  ...
)
```

## Arguments

- object:

  An \`sd_steady_state\` from \[sd_steady_state()\].

- x, y, at, vary, range:

  Passed to \[sd_phase()\].

- type:

  Passed to \[autoplot.sd_phase()\]; defaults to \`"curves"\` for one
  state when there are curves to draw.

- var:

  Old name for \`x\`.

- ...:

  Unused.

## Value

A \`ggplot\` object.

## Examples

``` r
m <- sd_structure(stock("S"), flow("births", to = "S"), flow("harvest", from = "S"))
e <- sd_equations(births ~ r * S * (1 - S / C), harvest ~ h * S)
p <- sd_parameters(constant(r = .3, C = 1000, h = .1), initial(S = 10))
ss <- sd_steady_state(m, e, p, spec = sim_spec(0, 300, .25))
autoplot(ss)

autoplot(ss, type = "line")
```
