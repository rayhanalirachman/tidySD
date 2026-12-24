# Steady state: which variables settle, and their closed forms

Simulates the model and sorts every stock, flow and auxiliary into
\*level steady\* (its value settles), \*growth steady\* (it grows at a
constant rate, balanced growth) or \*not steady\* (oscillating,
exploding, still drifting). Then, where the algebra allows, it gives
each steady variable a closed form, checked against the simulation.

## Usage

``` r
sd_steady_state(
  structure,
  equations,
  parameters,
  spec = sim_spec(),
  tol = 1e-04,
  tail = 0.1,
  closed_form = TRUE,
  assume = NULL
)

# S3 method for class 'sd_steady_state'
print(x, derivation = FALSE, ...)

# S3 method for class 'sd_steady_state'
predict(object, ...)
```

## Arguments

- structure:

  An \[sd_structure()\] object.

- equations:

  An \[sd_equations()\] object.

- parameters:

  An \[sd_parameters()\] object.

- spec:

  A \[sim_spec()\] object.

- tol:

  Tolerance for "settled" and "constant growth".

- tail:

  Fraction of the run, at its end, that is examined.

- closed_form:

  Look for closed forms (needs 'Ryacas').

- assume:

  Optional named character vector of parameter relations used to
  simplify, e.g. \`c(beta = "1 - alpha")\`. Each must hold at your
  constants.

- x:

  An \`sd_steady_state\` result.

- derivation:

  For \`print()\`: also print each law of motion.

- ...:

  For \`predict()\`, constants to override, e.g. \`s = 0.3\`.

- object:

  An \`sd_steady_state\` result.

## Value

An \`sd_steady_state\` tibble with columns \`type\`, \`variable\`,
\`class\`, \`value\` (the settled value; \`NA\` unless level steady) and
\`growth\` (the settled growth rate; for not-steady variables the last
one, when defined). The closed forms are in \`attr(x, "closed_forms")\`.

\`predict()\` returns a named numeric vector: the level-steady closed
forms evaluated at your constants with the overrides. It errors when a
variable solved from its law of motion has no positive steady state
there, or an assumed tie no longer holds.

## Details

Over the last \`tail\` fraction of the run a variable is level steady
when its range is below \`tol\` times its size (or it stays within
\`tol\` of zero), and growth steady when it stays positive and its
growth rate d ln x / dt is constant to within \`tol\` (relative) and not
zero. The verdict is about the run you asked for: only steady states
reachable from your initial values show up, and a short horizon or a
loose \`tol\` changes the answer.

Ratios are not invented. To see that capital per worker settles, define
it in the model, \`aux("k")\` with \`k ~ K/L\`; the result then reports
\`k\` as level steady and \`K\` as growing at the rate of \`L\`.

Closed forms (needs 'Ryacas'), each verified against the simulated
value: \* a level-steady stock, or an auxiliary that is one stock over
another, is solved from its law of motion. For \`k ~ K/L\` that law is
\`dk/dt = (dK/dt)/L - k\*(dL/dt)/L\`, with every flow and auxiliary
replaced by its equation; \`L\` must cancel. When it doesn't but the
exponents on the two stocks add to one at your constants (constant
returns), the tie is assumed; otherwise pass \`assume\`. The law is
solved as a balance of single powers (positive terms = negative terms,
Solow-type), as a law linear in the variable, or as a polynomial one
such as the logistic \`r\*S\*(1 - S/C)\`, keeping roots \> 0; when
several remain, the one the run reaches is marked. Other level-steady
auxiliaries are written in terms of those by substitution; \* a
growth-steady stock with \`dS/dt = r\*S\`, \`r\` built from constants,
is a driver with rate \`r\`; any other growth-steady variable gets a
path \`X = ratio \* driver\` when its equation, or a level-steady
auxiliary \`ratio ~ X/driver\`, gives one.

Anything else, and any formula that disagrees with the simulation, is
listed under "No closed form" with the reason. Equations may use \`+ -
\* / ^\`, \`sqrt()\`, \`exp()\` and \`log()\`; lookups, delays,
\`ifelse()\`, \`step()\` and the like have no closed form. Printed
formulas are tidied taking every model quantity as positive
(\`sqrt(x^2)\` prints as \`x\`); a tidied form that doesn't equal the
original at your constants is not used.

\`print(x, derivation = TRUE)\` also prints, above each closed form
solved from a law of motion, that law (\`dk/dt = s\*k^alpha - (delta +
n)\*k\`) and any assumed tie. \`predict(x, s = 0.3)\` re-evaluates the
level-steady closed forms at other constants.
\[autoplot()\]\[autoplot.sd_steady_state\] draws the Solow diagram or
the phase line of one variable, computed numerically by \[sd_phase()\].

## Examples

``` r
m <- sd_structure(
  stock("K"), stock("L"),
  flow("pop.growth", to = "L"),
  flow("investment", to = "K"),
  flow("depreciation", from = "K"),
  aux("Y"), aux("k"), aux("y"), aux("c")
)
e <- sd_equations(
  Y ~ K^alpha * L^beta,
  investment ~ s * Y,
  depreciation ~ delta * K,
  pop.growth ~ n * L,
  k ~ K / L, y ~ Y / L, c ~ (1 - s) * y
)
p <- sd_parameters(
  constant(alpha = .5, beta = .5, s = .2, delta = .05, n = .02),
  initial(K = 100, L = 100)
)
ss <- sd_steady_state(m, e, p, spec = sim_spec(start = 0, stop = 500, dt = .25))
ss
#> STOCKS
#> variable   class           value     growth
#> K          growth steady   --        0.020
#> L          growth steady   --        0.020
#> 
#> FLOWS
#> variable       class           value     growth
#> pop.growth     growth steady   --        0.020
#> investment     growth steady   --        0.020
#> depreciation   growth steady   --        0.020
#> 
#> AUX
#> variable   class           value     growth
#> Y          growth steady   --        0.020
#> k          level steady    8.163     0
#> y          level steady    2.857     0
#> c          level steady    2.286     0
#> 
#> CLOSED FORMS
#>   Level-steady
#>     k*  = (s/(delta + n))^(1/(1 - alpha))
#>     y*  = k*^alpha
#>     c*  = (1 - s)*y*
#>   Growth-steady (rate g*, and path in terms of the driver stock)
#>     g*(L) = n
#>     K = k*·L        g*(K) = n
#>     Y = y*·L        g*(Y) = n
#>     pop.growth = n·L        g*(pop.growth) = n
#>     investment = s·y*·L        g*(investment) = n
#>     depreciation = delta·k*·L        g*(depreciation) = n
if (requireNamespace("Ryacas", quietly = TRUE)) {
  print(ss, derivation = TRUE)
  print(predict(ss, s = 0.3))
  autoplot(ss, var = "k")
}
#> STOCKS
#> variable   class           value     growth
#> K          growth steady   --        0.020
#> L          growth steady   --        0.020
#> 
#> FLOWS
#> variable       class           value     growth
#> pop.growth     growth steady   --        0.020
#> investment     growth steady   --        0.020
#> depreciation   growth steady   --        0.020
#> 
#> AUX
#> variable   class           value     growth
#> Y          growth steady   --        0.020
#> k          level steady    8.163     0
#> y          level steady    2.857     0
#> c          level steady    2.286     0
#> 
#> CLOSED FORMS
#>   Level-steady
#>     dk/dt = s*k^alpha - (delta + n)*k
#>       assuming beta = 1 - alpha (constant returns)
#>     k*  = (s/(delta + n))^(1/(1 - alpha))
#>     y*  = k*^alpha
#>     c*  = (1 - s)*y*
#>   Growth-steady (rate g*, and path in terms of the driver stock)
#>     g*(L) = n
#>     K = k*·L        g*(K) = n
#>     Y = y*·L        g*(Y) = n
#>     pop.growth = n·L        g*(pop.growth) = n
#>     investment = s·y*·L        g*(investment) = n
#>     depreciation = delta·k*·L        g*(depreciation) = n
#>         k         y         c 
#> 18.367347  4.285714  3.000000 
```
