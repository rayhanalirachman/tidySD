# Plot a simulation result

The tidy output means the plot comes free. By default every variable
gets a panel; give \`x\` and \`y\` for a phase portrait instead.

## Usage

``` r
# S3 method for class 'sd_result'
autoplot(
  object,
  vars = NULL,
  x = NULL,
  y = NULL,
  facet = c("variable", "scenario", "both", "none"),
  scales = "free_y",
  time = NULL,
  ...
)

# S3 method for class 'sd_result'
plot(x, ...)
```

## Arguments

- object:

  An \`sd_result\` from \[simulate()\].

- vars:

  Character vector of variables or expressions, one panel each. Defaults
  to every stock and flow when the model has any stocks, otherwise every
  variable.

- x, y:

  For \`autoplot()\`, variable names or expressions for a phase
  portrait; when given, \`vars\` is ignored. \`y\` may hold several
  expressions: each is drawn against \`x\` in one panel, coloured by a
  \`y\` legend, with scenarios told apart by linetype (e.g. the Solow
  diagram, \`x = "K/L", y = c("investment/L", "(depreciation +
  pop.growth\*K/L)/L")\`). For \`plot()\`, \`x\` is the \`sd_result\`
  itself.

- facet:

  One of \`"variable"\` (default), \`"scenario"\`, \`"both"\` or
  \`"none"\`.

- scales:

  Passed to \[ggplot2::facet_wrap()\].

- time:

  \`NULL\` (whole run) or \`c(from, to)\`, an inclusive time window;
  \`NA\` leaves that side open. Applied after expressions are evaluated,
  so \`growth()\` at the window start still uses the step before it;
  free y scales fit the window.

- ...:

  Unused.

## Value

A \`ggplot\` object.

## Details

Each entry of \`vars\`, \`x\` and \`y\` is either a variable name or an
R expression over variable names (and \`time\`), such as \`"log(Y)"\` or
\`"Y/L"\`. Inside expressions \`growth(x)\` gives the continuous growth
rate d ln x / dt, computed within each scenario and subscript (first
value \`NA\`). The panel label is the expression text. Axis transforms
stay plain ggplot2, e.g. \`autoplot(out, vars = "Y") +
ggplot2::scale_y_log10()\`.

## Examples

``` r
if (FALSE) { # \dontrun{
autoplot(out, vars = c("K", "log(Y)", "Y/L", "growth(K)"))
autoplot(out, x = "log(K/L)", y = "growth(K)")
autoplot(out, x = "K/L", y = c("investment/L", "(depreciation + pop.growth*K/L)/L"))
autoplot(out, vars = c("K", "growth(K)"), time = c(100, NA))
} # }
```
