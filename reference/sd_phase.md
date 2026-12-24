# Phase diagrams and equilibria, computed numerically from the model

Evaluates the model's equations at fixed points of its state space (no
simulation in between) and returns what a phase diagram is made of:
curves, the vector field, nullclines, equilibria with their stability,
and saddle paths. Everything is numeric, so any functional form works.

## Usage

``` r
sd_phase(
  structure,
  equations,
  parameters,
  x,
  y = NULL,
  at = NULL,
  vary = NULL,
  range = NULL,
  spec = sim_spec(),
  paths = NULL
)

# S3 method for class 'sd_phase'
as.data.frame(
  x,
  row.names = NULL,
  optional = FALSE,
  what = c("curves", "field", "nullclines", "equilibria", "paths"),
  ...
)

# S3 method for class 'sd_phase'
print(x, ...)
```

## Arguments

- structure:

  An \[sd_structure()\] object.

- equations:

  An \[sd_equations()\] object.

- parameters:

  An \[sd_parameters()\] object.

- x:

  The horizontal axis: a stock, an aux, or an expression over them.

- y:

  \`NULL\` (the phase line and in/out curves of \`x\`), a second stock
  (a two-state phase portrait), or a character vector of expressions
  drawn against \`x\`.

- at:

  Named values for the stocks not on an axis. Defaults to their values
  at the end of a simulation over \`spec\`.

- vary:

  For a ratio axis: the stock changed to move along \`x\`.

- range:

  The axis range: \`c(from, to)\` for one state; for two, \`list(c(from,
  to), c(from, to))\`. By default from 0 to twice the largest stable
  equilibrium (one state) or twice the interior equilibrium (two).

- spec:

  A \[sim_spec()\] object.

- paths:

  For two states: a data frame of starting points (columns \`x0\`,
  \`y0\`, or the first two) for forward trajectories.

- row.names, optional:

  Unused.

- what:

  Which part: \`"curves"\`, \`"field"\`, \`"nullclines"\`,
  \`"equilibria"\` or \`"paths"\`.

- ...:

  Unused; present so that misspelled arguments are caught.

## Value

An \`sd_phase\` object. Use \`as.data.frame(x, what = )\` for its parts
as tibbles: \* \`"curves"\`: \`x\`, \`curve\`, \`value\` (one state); \*
\`"field"\`: \`x\`, \`dx\` (one state) or \`x\`, \`y\`, \`dx\`, \`dy\`
(two); \* \`"nullclines"\`: \`nullcline\`, \`piece\`, \`x\`, \`y\`; \*
\`"equilibria"\`: \`x\`, \`y\`, \`type\`, \`stable\`, \`eigenvalues\` (a
list); \* \`"paths"\`: \`path\`, \`kind\` (\`"saddle path"\` or
\`"trajectory"\`), \`time\`, \`x\`, \`y\`.

## Details

\*\*One state\*\* (\`y\` omitted or a set of expressions). \`x\` is a
stock, an aux or an expression over stocks. The phase line is \`d(x)\`
against \`x\`; equilibria are where it changes sign (refined with
\[stats::uniroot()\]), stable when its slope there is negative. For a
stock, or a ratio \`N / D^e\` of two stocks (\`k ~ K/L\`, \`a ~
A/L^(lambda/(1 - phi))\`), the default curves are the inflow and outflow
sides of that law of motion, \`in = inflows(N)/D^e\` and \`out =
outflows(N)/D^e + e\*x\*growth(D)\`, which cross at the equilibria (the
Solow diagram). Give \`y\` to draw your own expressions against \`x\`
instead.

\*\*Ratio axes.\*\* When \`x\` is not a stock, each value of \`x\` is
reached by changing the stock \`vary\` (by default the first stock in
\`x\`'s definition) with the other stocks held at \`at\`. That is a
slice of the state space: the curves are recomputed with the held stocks
scaled by 1.13 and a warning is raised when they move (the ratio's law
of motion is not homogeneous, e.g. Solow without constant returns).

\*\*Two states\*\* (\`x\` and \`y\` both stocks). Equilibria by Newton's
method from a grid of starts (deduplicated), typed from the eigenvalues
of the numerical Jacobian: stable/unstable node or spiral, saddle, or
centre (eigenvalues on the imaginary axis, where the linearisation is
inconclusive). Nullclines are the zero contours of \`dx/dt\` and
\`dy/dt\` on a grid. For each saddle the stable manifold (the saddle
path) is integrated backwards with 'deSolve' from both sides of the
equilibrium along the stable eigenvector until it leaves the plot
window. Other stocks are held at \`at\` (a slice, with the same
homogeneity warning; saddle paths are then not drawn).

\*\*Expression grammar.\*\* \`y\` entries are R expressions over the
model's names. Inside them \`d(X)\` is dX/dt at that point of the state
space (exact for a stock; for anything else a central finite difference
along the vector field) and \`growth(X)\` is \`d(X)/X\`. This is the
static counterpart of \`growth()\` in \[autoplot.sd_result()\], which
differentiates a simulated series in time.

Equations are evaluated at the end time of the run over \`spec\` (this
only matters for models with time-varying inputs). Built-ins that carry
hidden state (\`delayN()\`, \`smoothN()\`, \`forecast()\`,
\`delay_fixed()\`, \`previous()\`) have no meaning at a fixed point and
are an error, as are subscripted stocks.

## Examples

``` r
m <- sd_structure(stock("K"), stock("L"), flow("pop.growth", to = "L"),
  flow("investment", to = "K"), flow("depreciation", from = "K"),
  aux("Y"), aux("k"))
e <- sd_equations(Y ~ K^alpha * L^(1 - alpha), investment ~ s * Y,
  depreciation ~ delta * K, pop.growth ~ n * L, k ~ K / L)
p <- sd_parameters(constant(alpha = .5, s = .2, delta = .05, n = .02),
  initial(K = 100, L = 100))
ph <- sd_phase(m, e, p, x = "k", spec = sim_spec(0, 500, .25))
ph
#> <sd_phase> k, phase line
#>   slice: K varied, held at L = 2148000 (t = 500)
#>   homogeneous: the picture does not depend on the held values
#> equilibria
#>  k     type     slope 
#>  0.000 unstable 1570  
#>  8.163 stable   -0.035
autoplot(ph)                    # the phase line dk/dt against k

autoplot(ph, type = "curves")   # the Solow diagram

as.data.frame(ph, what = "equilibria")
#> # A tibble: 2 × 5
#>       x     y type     stable eigenvalues
#>   <dbl> <dbl> <chr>    <lgl>  <list>     
#> 1  0       NA unstable FALSE  <dbl [1]>  
#> 2  8.16    NA stable   TRUE   <dbl [1]>  
```
