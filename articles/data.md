# Real data, scenarios and sweeps

``` r

library(tidysd)
#> 
#> Attaching package: 'tidysd'
#> The following object is masked from 'package:stats':
#> 
#>     simulate
```

Data enters a model in three ways, all additive to the three layers.

## 1. An exogenous driver

An
[`input()`](https://rayhanalirachman.github.io/tidySD/reference/input.md)
is an auxiliary whose values come from data rather than from a formula.
It is declared in the structure like anything else – so the dependency
graph and the unit check see it – and only the series itself is a
parameter.

``` r

carbon_struct <- sd_structure(
  meta(name = "Atmospheric carbon bathtub"),
  stock("ExcessAtmosphericCarbon", units = "MtC", non_negative = TRUE),
  input("emissions", units = "MtC/year"),
  flow("emission_flow",   from = .source, to = "ExcessAtmosphericCarbon",
       units = "MtC/year"),
  flow("natural_removal", from = "ExcessAtmosphericCarbon", to = .sink,
       units = "MtC/year")
)

carbon_eqns <- sd_equations(
  emission_flow   ~ emissions,
  natural_removal ~ ExcessAtmosphericCarbon * removal_constant
)

head(global_emissions_synthetic, 3)
#>   time emissions
#> 1 1751     3.000
#> 2 1752     3.049
#> 3 1753     3.099

carbon_pars <- sd_parameters(
  constant(removal_constant = 0.01),
  initial(ExcessAtmosphericCarbon = 0),
  input_series("emissions", data = global_emissions_synthetic, interp = "linear")
)

out <- simulate(carbon_struct, carbon_eqns, carbon_pars,
                spec = sim_spec(1751, 2011, dt = 1, time_unit = "year"))
```

In the diagram the input is a node like any other, feeding the flow it
drives:

``` r

autoplot(sd_diagram(carbon_struct, carbon_eqns, carbon_pars), background = "white")
```

![Stock-and-flow diagram: the emissions input sets emission_flow into
ExcessAtmosphericCarbon; natural_removal drains it at a rate set by the
stock and the removal
constant.](data_files/figure-html/bathtub-sfd-1.png)

``` r

autoplot(out, vars = c("ExcessAtmosphericCarbon", "emission_flow", "natural_removal"))
```

![From 1751 to 2011: emissions follow the data series and accelerate in
the twentieth century; the carbon stock and its natural removal rise
with them.](data_files/figure-html/bathtub-plot-1.png)

The solver interpolates the series onto its own grid, so the data’s row
spacing and the model’s `dt` need not agree. `range = "hold"` (the
default) holds the first and last values outside the data range;
`"extend"` extrapolates linearly. A `Date` time column is resolved
against `sim_spec(start = )`.

Because the series is a parameter, a counterfactual is a parameter edit
– the model text never moves:

``` r

flat <- transform(global_emissions_synthetic,
                  emissions = pmin(emissions,
                                   emissions[time == 1990]))
carbon_flat <- update(carbon_pars,
                      input_series("emissions", data = flat, interp = "linear"))
out2 <- simulate(carbon_struct, carbon_eqns, carbon_flat,
                 spec = sim_spec(1751, 2011, dt = 1, time_unit = "year"))
runs <- rbind(transform(as.data.frame(out),  run = "actual"),
              transform(as.data.frame(out2), run = "frozen at 1990"))
runs <- runs[runs$variable == "ExcessAtmosphericCarbon" & runs$time >= 1900, ]
ggplot2::ggplot(runs, ggplot2::aes(time, value, colour = run)) +
  ggplot2::geom_line() +
  ggplot2::labs(x = "year", y = "excess atmospheric carbon (MtC)", colour = NULL) +
  ggplot2::theme_minimal()
```

![Excess atmospheric carbon from 1900 to 2011 for the actual emissions
and for emissions frozen at their 1990 level: the two curves match until
1990, after which the frozen run rises more
slowly.](data_files/figure-html/counterfactual-1.png)

## 2. An observed series, for comparison

`simulate(..., observed = )` stacks the observed columns into the output
tibble tagged `source = "observed"` beside `"model"`, so
[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
overlays them. Use `map =` when the column names differ from the
model’s.

``` r

ex <- sd_example("boarding_school_flu")
head(ex$observed, 4)
#>   time sInfected
#> 1    0         1
#> 2    1         3
#> 3    2         8
#> 4    3        26

out <- simulate(ex$structure, ex$equations, ex$parameters, spec = ex$spec,
                observed = ex$observed, map = c(I = "sInfected"))
table(out$source)
#> 
#>    model observed 
#>      966       15
autoplot(out, vars = "I")
```

![Model curve for infected boys at the starting guesses together with
the observed daily counts as points; the curve does not match the
data.](data_files/figure-html/observed-1.png)

Those are the starting guesses, not a fit – the model is nowhere near
the data yet.

## 3. Calibration

[`calibrate()`](https://rayhanalirachman.github.io/tidySD/reference/calibrate.md)
takes the same three layers as
[`simulate()`](https://rayhanalirachman.github.io/tidySD/reference/simulate.md),
plus the observed frame, a `target` map from model variable to data
column, the `free` constants and their bounds. It returns a fitted
`sd_parameters` you pass straight back.

``` r

fit <- calibrate(ex$structure, ex$equations, ex$parameters, spec = ex$spec,
                 observed = ex$observed,
                 target = c(I = "sInfected"),
                 free   = c("beta", "infectious_period"),
                 lower  = c(beta = 0,    infectious_period = 1),
                 upper  = c(beta = 0.01, infectious_period = 5))
fit
#> <sd_calibration>
#>   estimated:
#>     beta                         0.00218772
#>     infectious_period            2.25504
#>   SSE          4121.92 over 15 observations
#>   convergence  0 (converged)
```

`beta` reproduces the value Duggan’s `FME::modFit` reports for this
outbreak (about 2.18e-3 per day). The implied basic reproduction number:

``` r

unname(fit$fit$estimate[["beta"]] * 762 * fit$fit$estimate[["infectious_period"]])
#> [1] 3.759251
```

And the fitted parameters go back through the same verb:

``` r

fitted <- simulate(ex$structure, ex$equations, fit$parameters, spec = ex$spec,
                   observed = ex$observed, map = c(I = "sInfected"))
autoplot(fitted, vars = "I")
```

![Model curve for infected boys after calibration together with the
observed daily counts as points; the curve now passes through the data,
peaking near day 6.](data_files/figure-html/fitted-1.png)

One verb, not a sweep or an optimisation framework. `observed =` on
[`simulate()`](https://rayhanalirachman.github.io/tidySD/reference/simulate.md)
is independent of the fit – it just carries the data through to the
output.

## Scenarios

Not data, but the same spirit: many runs, one call. Overrides name
constants, and every run is tagged in a `scenario` column, which
[`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
colours by.

``` r

ov <- sd_example("overshoot")
ov$scenarios
#> <sd_scenarios> 5 runs
#>   base           (base)
#>   fr13           fraction_reinvested = 0.13
#>   fr14           fraction_reinvested = 0.14
#>   dg15           fraction_reinvested = 0.14, desired_growth = 0.15
#>   dg16           fraction_reinvested = 0.14, desired_growth = 0.16
out <- sd_example_run("overshoot")
autoplot(out, vars = c("Capital", "Resource"))
```

![Capital and Resource under five overshoot scenarios: in each, capital
grows, peaks and collapses as the resource is used up; more reinvestment
peaks sooner.](data_files/figure-html/scenarios-1.png)

`facet = "scenario"` gives each run its own panel instead.

## Sweeps

[`sd_sweep()`](https://rayhanalirachman.github.io/tidySD/reference/sd_sweep.md)
is scenarios generated for you: Monte Carlo draws or a grid over named
constants. Each run carries the value it used, so it can colour the
plot.

``` r

sir <- sd_example("sir")
set.seed(1)
mc <- sd_sweep(sir$structure, sir$equations, sir$parameters, spec = sir$spec,
               contact_rate = c(3, 8), n = 40)
ggplot2::ggplot(subset(mc, variable == "I"),
                ggplot2::aes(time, value, group = .run, colour = contact_rate)) +
  ggplot2::geom_line(alpha = 0.7) +
  ggplot2::scale_colour_viridis_c() +
  ggplot2::labs(x = "day", y = "infected", colour = "contact rate") +
  ggplot2::theme_minimal()
```

![Forty SIR epidemic curves of infected people, coloured by contact rate
from 3 to 8: higher contact rates give earlier, taller
peaks.](data_files/figure-html/sweep-1.png)

A grid sweep over two constants reads naturally as a heat map of one
summary, here the epidemic peak:

``` r

grid <- sd_sweep(sir$structure, sir$equations, sir$parameters, spec = sir$spec,
                 contact_rate = c(2, 8), recovery_time = c(2, 8),
                 n = 7, method = "grid")
peaks <- aggregate(value ~ contact_rate + recovery_time,
                   subset(grid, variable == "I"), max)
ggplot2::ggplot(peaks, ggplot2::aes(contact_rate, recovery_time, fill = value)) +
  ggplot2::geom_tile() +
  ggplot2::scale_fill_viridis_c() +
  ggplot2::labs(x = "contact rate", y = "recovery time (days)", fill = "peak I") +
  ggplot2::coord_cartesian(expand = FALSE) +
  ggplot2::theme_minimal()
```

![Heat map of peak infected people over contact rate (2 to 8) and
recovery time (2 to 8 days): the peak is near zero in the low corner and
largest where both are high.](data_files/figure-html/grid-1.png)
