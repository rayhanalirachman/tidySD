# Subscripted, stratified and composed models

``` r

library(tidysd)
#> 
#> Attaching package: 'tidysd'
#> The following object is masked from 'package:stats':
#> 
#>     simulate
```

## One chain, declared once

A subscript is a named dimension. Declare it with
[`subscripts()`](https://rayhanalirachman.github.io/tidySD/reference/subscripts.md),
give a variable `dims =`, and write each equation once – element-wise,
as ordinary R arithmetic.

Duggan’s disaggregated SIR splits a population into three cohorts, each
with its own S/I/R, coupled through a 3x3 contact matrix.

``` r

coh_struct <- sd_structure(
  meta(name = "Cohort SIR"),
  subscripts(cohort = c("young", "adult", "elderly")),

  stock("S", dims = "cohort", units = "people", non_negative = TRUE),
  stock("I", dims = "cohort", units = "people", non_negative = TRUE),
  stock("R", dims = "cohort", units = "people", non_negative = TRUE),

  aux("lambda",         dims = "cohort", units = "1/day"),
  aux("total_infected",                  units = "people"),

  flow("IR", from = "S", to = "I", dims = "cohort", units = "people/day"),
  flow("RR", from = "I", to = "R", dims = "cohort", units = "people/day")
)

coh_eqns <- sd_equations(
  lambda         ~ (CE %*% I) / pop,   # CE is cohort x cohort; %*% contracts against I
  IR             ~ lambda * S,         # element-wise over cohort
  RR             ~ I / recovery_time,
  total_infected ~ sum(I)              # reduce the cohort dim -> scalar
)
```

The force of infection is a matrix-vector product; the transitions are
element-wise; the total is a reduction. Nothing else in the model text
knows there is more than one cohort – and neither does the diagram,
which is the plain SIR chain:

``` r

autoplot(sd_diagram(coh_struct, coh_eqns), background = "white")
```

![Stock-and-flow diagram of the cohort SIR: one S to I to R chain with
flows IR and RR; lambda depends on I and sets IR; total_infected reads
I. The cohort dimension does not add
boxes.](subscripts_files/figure-html/cohort-sfd-1.png)

## Constants can be vectors and matrices

``` r

coh_pars <- sd_parameters(
  constant(
    CE = matrix(c(3, 2, 1,
                  2, 2, 1,
                  1, 1, 0.5), nrow = 3, byrow = TRUE),
    pop = c(young = 25000, adult = 50000, elderly = 25000),
    recovery_time = 2                     # a scalar broadcasts over the dimension
  ),
  initial(
    S = c(young = 24999, adult = 50000, elderly = 25000),
    I = c(young = 1,     adult = 0,     elderly = 0),
    R = 0                                 # so does a scalar initial
  )
)

out <- simulate(coh_struct, coh_eqns, coh_pars,
                spec = sim_spec(0, 40, 0.125, time_unit = "day"))
```

## A subscript is just another column

The payoff of tidy output: the dimension comes back as a column, so
faceting is ordinary `ggplot2`.

``` r

autoplot(out, vars = c("S", "I", "R"))
```

![S, I and R over 40 days with one line per cohort: all three waves peak
within the first week; the adult cohort, twice the size of the others,
has the largest wave, and the young and elderly waves are
similar.](subscripts_files/figure-html/cohort-plot-1.png)

Or one panel per cohort, with ordinary `ggplot2`:

``` r

autoplot(out, vars = "I") + ggplot2::facet_wrap(~cohort)
```

![Infected people in three panels, young, adult and elderly, each
showing a single epidemic
wave.](subscripts_files/figure-html/cohort-facet-1.png)

Reductions are scalars, so their subscript column is `NA`:

``` r

subset(as.data.frame(out), variable == "total_infected" & time %in% c(0, 4, 40),
       select = c(cohort, time, variable, value))
#>      cohort time       variable        value
#> 5779   <NA>    0 total_infected 1.000000e+00
#> 5811   <NA>    4 total_infected 6.184651e+04
#> 6099   <NA>   40 total_infected 6.098787e-04
```

## The dimension can be large

Nothing about the model text changes when the dimension grows. The town
population model replicates one `Population` stock over 351 members, and
pushes births through an eighth-order delay of one lifespan – an aging
chain written as one `delayN()` rather than eight hand-built cohort
stocks.

``` r

ex <- sd_example("town_population")
ex$equations
#> <sd_equations> 2 equations
#>   births ~ birthrate * Population
#>   deaths ~ delayN(births, lifespan, order = 8, initial = Population/lifespan)

out <- sd_example_run("town_population")
d <- as.data.frame(out)
tot <- tapply(d$value[d$variable == "Population"], d$time[d$variable == "Population"], sum)
round(tot[c("0", "5", "10", "20")])
#>        0        5       10       20 
#>  6547704  9974080 15492293 38690983
```

All 351 trajectories on one plot, on a log scale – the same equation,
351 starting sizes:

``` r

pop <- d[d$variable == "Population", ]
ggplot2::ggplot(pop, ggplot2::aes(time, value, group = town)) +
  ggplot2::geom_line(alpha = 0.15, colour = "#12303B") +
  ggplot2::scale_y_log10() +
  ggplot2::labs(x = "month", y = "people (log scale)") +
  ggplot2::theme_minimal()
```

![351 thin lines, one per town, of population over time on a log scale,
spanning about two orders of magnitude and all growing in
parallel.](subscripts_files/figure-html/towns-plot-1.png)

## How other tools write the same sum

Two families. The **index** family adds a named dimension and uses a
reduction operator for `Lambda[c] = sum_j beta[c,j] * I[j]`:

| Tool               | how that sum is written                            |
|--------------------|----------------------------------------------------|
| Vensim             | `SUM(beta[cohort, cohort2!] * Infected[cohort2!])` |
| Stella / iThink    | `SUM(beta[Cohort, *] * Infected[*])`               |
| PySD (xarray)      | `(beta * Infected).sum("cohort2")`                 |
| ModelingToolkit.jl | `CE * I`                                           |
| **tidysd**         | `(CE %*% I) / pop`                                 |

The **composition** family (StockFlow.jl) never writes an index at all:
build the base SIR and a small model of the age structure, then
stratify. `tidysd` sits with the index family, with the payoff that a
subscript is just another column in the output tibble.

## Stratify an existing model

[`sd_stratify()`](https://rayhanalirachman.github.io/tidySD/reference/sd_stratify.md)
is the composition-family move done with the index machinery: it adds a
dimension to every variable of an existing model, and leaves the
equations alone. Scalars apply to every group; a vector gives one value
per group.

``` r

sir <- sd_example("sir")
regions <- sd_stratify(sir, by = list(region = c("city", "town", "village")))

pars <- update(regions$parameters,
               constant(contact_rate = c(city = 8, town = 6, village = 4)),
               initial(S = 999, I = 1, R = 0))
out <- simulate(regions$structure, regions$equations, pars, spec = sir$spec)
```

``` r

autoplot(out, vars = c("S", "I", "R"))
```

![S, I and R for three regions: the city, with the highest contact rate,
has the earliest and highest epidemic peak; the village the latest and
lowest.](subscripts_files/figure-html/stratify-plot-1.png)

## Compose two models

[`sd_compose()`](https://rayhanalirachman.github.io/tidySD/reference/sd_compose.md)
goes the other way: two models written separately become one, with an
output of the first wired into an
[`aux()`](https://rayhanalirachman.github.io/tidySD/reference/aux-variable.md)
“port” of the second. Here a supply model ships from inventory, and a
demand model fills a backlog from deliveries it does not yet know the
source of.

``` r

supply <- list(
  structure = sd_structure(
    meta(name = "Supply"),
    stock("Inventory"),
    flow("production", from = .source, to = "Inventory"),
    flow("shipping", from = "Inventory", to = .sink),
    aux("shipments")),
  equations = sd_equations(production ~ rate, shipments ~ Inventory * 0.1,
                           shipping ~ shipments),
  parameters = sd_parameters(constant(rate = 10), initial(Inventory = 20))
)
demand <- list(
  structure = sd_structure(
    meta(name = "Demand"),
    stock("Backlog"),
    flow("filling", from = "Backlog", to = .sink),
    aux("deliveries")),
  equations = sd_equations(filling ~ deliveries, deliveries ~ 0),
  parameters = sd_parameters(initial(Backlog = 500))
)
```

Before: two separate diagrams, `deliveries` a dead end.

``` r

draw <- function(m) autoplot(sd_diagram(m$structure, m$equations, m$parameters),
                             background = "white", legend = FALSE)
draw(supply)
draw(demand)
```

![Stock-and-flow diagram of the supply model: Inventory filled by
production and drained by shipping, set by
shipments.](subscripts_files/figure-html/compose-before-1.png)![Stock-and-flow
diagram of the demand model: Backlog drained by filling, which is set by
an unconnected deliveries
variable.](subscripts_files/figure-html/compose-before-2.png)

After: `link = c(deliveries = "shipments")` removes the port and wires
the supply chain straight into the backlog.

``` r

m <- sd_compose(supply, demand, link = c(deliveries = "shipments"))
draw(m)
```

![Stock-and-flow diagram of the composed model: shipments, computed from
Inventory, now sets both shipping out of Inventory and filling out of
Backlog.](subscripts_files/figure-html/compose-after-1.png)

``` r

out <- simulate(m$structure, m$equations, m$parameters, spec = sim_spec(0, 40, 0.25))
autoplot(out, vars = c("Inventory", "Backlog"))
```

![Inventory rises from 20 toward 100 units as shipments catch up with
production; the backlog falls from 500, slowly at first and then at a
steady 10 units per time
step.](subscripts_files/figure-html/compose-run-1.png)
