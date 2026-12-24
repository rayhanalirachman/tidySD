# Model gallery

``` r

library(tidysd)
```

Twenty-two worked models ship with the package. Each one exercises a
different corner of the grammar, and each is verified in the test suite
against an independently hand-coded integration of the original. Every
entry below has two tabs: the stock-and-flow diagram that
[`sd_diagram()`](https://rayhanalirachman.github.io/tidySD/reference/sd_diagram.md)
draws from the model, and the run.

## At a glance

![Small multiples of one key variable from each of the 22 catalogue
models over time: exponential growth, S-curves, overshoot and collapse,
epidemic waves, damped and sustained oscillations, smoothed steps and
chaotic motion.](catalogue_files/figure-html/glance-1.png)

## Using a catalogue model

Run any of them by number or by name.
[`sd_example()`](https://rayhanalirachman.github.io/tidySD/reference/sd_example.md)
hands back the three layers and the spec, so you can read, edit or
re-parameterise any of them before running:

``` r

sd_example_ids()
#> # A tibble: 23 × 2
#>    number name           
#>     <int> <chr>          
#>  1      1 customer_growth
#>  2      2 s_shaped_growth
#>  3      3 overshoot      
#>  4      4 solow          
#>  5      5 sir            
#>  6      6 bass           
#>  7      7 cohort_sir     
#>  8      8 material_delay 
#>  9      9 teacup         
#> 10     10 lotka_volterra 
#> # ℹ 13 more rows
```

``` r

ex <- sd_example("sir")
ex
#> <sd_example 5: sir>
#>   SIR
#> <sim_spec> 0 -> 100, dt = 0.125, euler (day)
#>   3 stocks, 4 equations
ex$equations
#> <sd_equations> 4 equations
#>   beta ~ contact_rate * infectivity/total_population
#>   lambda ~ beta * I
#>   IR ~ S * lambda
#>   RR ~ I/recovery_time
out <- sd_example_run("sir")
```

The diagrams are drawn with the default theme and a white background:

``` r

p <- autoplot(sd_diagram(ex$structure, ex$equations, ex$parameters),
              background = "white")
save_diagram(p, "sir.png")
```

Models 1-8 follow Jim Duggan’s [SDMR](https://github.com/JimDuggan/SDMR)
code (MIT (c) 2016 Jim Duggan); 9-15 the
[SDXorg/test-models](https://github.com/SDXorg/test-models) conformance
corpus; 16-21 the
[SDXorg/PySD-Cookbook](https://github.com/SDXorg/PySD-Cookbook) samples
((c) 2014-2022 James Houghton and Eneko Martin-Martinez). The tidysd
versions are reimplementations in this grammar, not translations of
code.

## 1. Customer / population growth

Single stock, one inflow and one outflow, each a constant fraction of
the stock – the canonical first-order feedback loop, exponential growth.
From Duggan’s SDMR chapter 2. A variant, `customer_growth_piecewise`,
steps the growth fraction down in 2020 and 2025.

- Diagram
- Behaviour
- Piecewise variant

![Stock-and-flow diagram: the Customers stock with an inflow, recruits,
and an outflow, losses, each set by a constant fraction of the
stock.](figures/sfd-customer_growth.png)

``` r

out <- sd_example_run("customer_growth")
autoplot(out, vars = c("Customers", "recruits", "losses"))
```

![Customers, recruits and losses all grow exponentially over
time.](catalogue_files/figure-html/customer-growth-1.png)

``` r

out <- sd_example_run("customer_growth_piecewise")
autoplot(out, vars = c("Customers", "growth_fraction"))
```

![In the piecewise variant the growth fraction steps from 0.07 down to
0.03 in 2020 and to 0.02 in 2025, so customers grow, then flatten, then
decline.](catalogue_files/figure-html/customer-growth-piecewise-1.png)

## 2. S-shaped growth (logistic)

A fractional growth rate scaled by an “effect of availability” that
falls linearly to zero as the stock fills its carrying capacity.
Reinforcing loop dominant early, balancing loop dominant late.

- Diagram
- Behaviour

![Stock-and-flow diagram: one Stock with an inflow, net_flow, set by
growth_rate, which depends on effect and availability, which depends on
the Stock and the capacity.](figures/sfd-s_shaped_growth.png)

``` r

out <- sd_example_run("s_shaped_growth")
autoplot(out, vars = c("Stock", "net_flow", "growth_rate"))
```

![The stock follows an S-curve to the carrying capacity; net flow rises
then falls in a bell shape; the growth rate declines
steadily.](catalogue_files/figure-html/s-shaped-growth-1.png)

## 3. Overshoot and collapse

`Capital` reinvests a fraction of its profit; `Resource` is a finite
pool that only drains. Extraction efficiency is a graphical function of
the remaining resource – flat while abundant, collapsing as it depletes.
Five scenarios on the reinvestment fraction and desired growth.

- Diagram
- Behaviour

![Stock-and-flow diagram: a Capital stock with investment and
depreciation flows, and a Resource stock drained by extraction, linked
through an extraction-efficiency lookup, revenue and profit
variables.](figures/sfd-overshoot.png)

``` r

out <- sd_example_run("overshoot")
autoplot(out, vars = c("Capital", "Resource"))
```

![Five scenarios: in each, capital rises, peaks and collapses while the
resource drains. The two desired-growth scenarios peak near 100 around
year 30 and exhaust the resource quickly; the others peak near 27 around
year 90.](catalogue_files/figure-html/overshoot-1.png)

## 4. Solow economic growth

Output is concave in capital (`labour * sqrt(Machines)`); a fixed
fraction is reinvested, capital depreciates linearly. Converges to the
steady state where investment equals depreciation – here exactly 40,000
machines.

- Diagram
- Behaviour

![Stock-and-flow diagram: a Machines stock with an investment inflow and
a discards outflow; investment depends on economic output, which depends
on Machines and labour.](figures/sfd-solow.png)

``` r

out <- sd_example_run("solow")
autoplot(out, vars = c("Machines", "investment", "discards"))
```

![Machines rise toward 40,000 while investment and discards converge to
the same value.](catalogue_files/figure-html/solow-1.png)

## 5. SIR

Three stocks, two flows, frequency-dependent transmission and a constant
recovery rate. The grammar’s reference case.

- Diagram
- Behaviour

![Stock-and-flow diagram: S flows to I through the infection rate IR,
and I flows to R through the recovery rate RR; beta and lambda set IR,
recovery time sets RR.](figures/sfd-sir.png)

``` r

out <- sd_example_run("sir")
autoplot(out, vars = c("S", "I", "R", "IR", "RR"))
```

![S falls in an S-curve, I rises to a single peak and falls, R rises;
the two flows each have a single
peak.](catalogue_files/figure-html/sir-1.png)

## 6. Bass diffusion

Adoption driven by word of mouth only. S-shaped cumulative adoption,
bell-shaped adoption rate.

- Diagram
- Behaviour

![Stock-and-flow diagram: PotentialAdopters flow to Adopters through
adoption_rate, which depends on both stocks, the contact rate and
adoption fraction.](figures/sfd-bass.png)

``` r

out <- sd_example_run("bass")
autoplot(out, vars = c("PotentialAdopters", "Adopters", "adoption_rate"))
```

![Potential adopters decline and adopters rise in mirrored S-curves; the
adoption rate is bell-shaped.](catalogue_files/figure-html/bass-1.png)

## 7. Cohort SIR

The population split into three cohorts, each with its own S/I/R,
coupled by a 3x3 contact matrix. The force of infection is a
matrix-vector product; one `S -> I -> R` chain declared once over a
`cohort` dimension. Duggan’s horizon is 20,000 days; the epidemic is
over in 40, so the plot overrides `stop`.

- Diagram
- Behaviour

![Stock-and-flow diagram: the same S to I to R chain as SIR, declared
once over the cohort dimension, with lambda computed from the contact
matrix.](figures/sfd-cohort_sir.png)

``` r

out <- sd_example_run("cohort_sir", spec = sim_spec(0, 40, 0.125, time_unit = "day"))
autoplot(out, vars = "I", facet = "none")
```

![Infected per cohort: three epidemic waves of different heights for the
young, adult and elderly
cohorts.](catalogue_files/figure-html/cohort-sir-1.png)

## 8. Material delay

A step increase in the inflow, an outflow equal to the stock over a
fixed delay time. The outflow lags the inflow and approaches it
exponentially.

- Diagram
- Behaviour

![Stock-and-flow diagram: a Material stock with an inflow and an
outflow, the outflow set by the stock and the delay
time.](figures/sfd-material_delay.png)

``` r

out <- sd_example_run("material_delay")
autoplot(out, vars = c("Material", "inflow", "outflow"))
```

![The inflow steps up; the outflow and the stock approach their new
levels exponentially.](catalogue_files/figure-html/material-delay-1.png)

## 9. Teacup cooling

The smallest complete stock-and-flow model there is: one stock, one
outflow proportional to the gap between the stock and a constant goal.

- Diagram
- Behaviour

![Stock-and-flow diagram: one TeacupTemperature stock drained by
heat_loss_to_room, which depends on the stock, room temperature and
characteristic time.](figures/sfd-teacup.png)

``` r

out <- sd_example_run("teacup")
autoplot(out, vars = c("TeacupTemperature", "heat_loss_to_room"))
```

![Teacup temperature decays exponentially toward room temperature; heat
loss decays with it.](catalogue_files/figure-html/teacup-1.png)

## 10. Lotka-Volterra

Two stocks with reciprocal nonlinear coupling. The file asks for Euler
at `dt = 0.0625`, which inflates the peaks and drives prey to numerical
zero – kept as shipped.

- Diagram
- Behaviour

![Stock-and-flow diagram: Prey and Predators stocks, each with births
and deaths flows, each stock's flows depending on the other
stock.](figures/sfd-lotka_volterra.png)

``` r

out <- sd_example_run("lotka_volterra")
autoplot(out, vars = c("Prey", "Predators"))
```

![Prey spike to about 7,700 within the first year and crash to numerical
zero; predators spike to about 1,600 just after and then decay toward
zero.](catalogue_files/figure-html/lotka-volterra-1.png)

## 11. Town population with an aged outflow

One `Population` stock replicated over 351 towns. Deaths are the birth
flow pushed through an eighth-order delay of one lifespan – an aging
chain written as one `delayN()`.

- Diagram
- Behaviour

![Stock-and-flow diagram: one Population stock with births and deaths;
deaths are the delayed births.](figures/sfd-town_population.png)

``` r

out <- sd_example_run("town_population")
d <- as.data.frame(out)
d <- d[d$variable == "Population" & d$town %in% c("Town001", "Town010", "Town100"), ]
ggplot2::ggplot(d, ggplot2::aes(time, value, colour = town)) +
  ggplot2::geom_line() + ggplot2::scale_y_log10() +
  ggplot2::labs(y = "people (log scale)", x = "month") + ggplot2::theme_minimal()
```

![Population over time for three of the 351 towns, on a log scale, each
growing at its own
level.](catalogue_files/figure-html/town-population-1.png)

## 12. SMOOTH

A pure information-delay model: no stocks declared by hand, because
every smooth *is* the stock. The input steps at month 5 and the
adjustment time itself steps at month 10.

- Diagram
- Behaviour

![Diagram of an aux-only model: the input and adjustment time feed each
of the smooth variables; there are no hand-declared
stocks.](figures/sfd-smooth.png)

``` r

out <- sd_example_run("smooth")
autoplot(out, vars = c("input", "smooth_1", "smooth_3", "smooth_n"), facet = "none") +
  ggplot2::aes(colour = variable)
```

![The input steps from -1 to 4 at month 5; the first-order smooth
answers at once and the third-order smooth lags, then catches up;
smooth_n starts from its own initial value of 5, decays toward -1, then
follows the step.](catalogue_files/figure-html/smooth-1.png)

## 13. FORECAST

Smooth the input, read the growth rate implied by the gap between input
and smooth, project it forward. Deliberately naive: it overshoots
turning points.

- Diagram
- Behaviour

![Diagram of the forecast model: the input R feeds a delayed copy and a
forecast variable.](figures/sfd-forecast.png)

``` r

out <- sd_example_run("forecast")
autoplot(out, vars = c("R", "R_delayed", "R_forecast"), facet = "none") +
  ggplot2::aes(colour = variable)
```

![The input R ramps from 10 to 60, holds, and turns into a sine wave
after month 100; its delayed copy lags it; the forecast runs ahead
during the ramp, overshoots to about 70 when the ramp ends and amplifies
the sine.](catalogue_files/figure-html/forecast-1.png)

## 14. Fixed (pipeline) delay

`Time^2` driven through eight fixed delays at `dt = 1`. Whatever goes in
comes out unchanged, exactly `delay` later; delay times round to the
nearest step, and the delay may itself be a variable.

- Diagram
- Behaviour

![Diagram: time_squared feeds each of the fixed-delay
variables.](figures/sfd-delay_fixed.png)

``` r

out <- sd_example_run("delay_fixed")
autoplot(out, vars = c("time_squared", "DF1", "DF2", "DF37", "DT2"), facet = "none") +
  ggplot2::aes(colour = variable)
```

![Time squared and its delayed copies DF1, DF2 and DF37 are the same
parabola shifted right; DT2, whose delay is itself a variable, falls far
behind in steps.](catalogue_files/figure-html/delay-fixed-1.png)

## 15. Workforce and task backlog

An aging chain of rookies maturing into experts, and a backlog they work
off. Rookies consume expert supervision, so hiring in response to a
backlog makes the backlog worse before it gets better.

- Diagram
- Behaviour

![Stock-and-flow diagram: Rookies flow to Experts through maturation; a
TaskBacklog stock is filled by arriving tasks and drained by completed
tasks, which depend on both workforce
stocks.](figures/sfd-workforce.png)

``` r

out <- sd_example_run("workforce")
autoplot(out, vars = c("Rookies", "Experts", "TaskBacklog"))
```

![Two hiring waves: rookies peak around weeks 20 and 115, experts follow
each peak later, and the task backlog spikes before each wave and drops
back to about 230.](catalogue_files/figure-html/workforce-1.png)

## 16. Manufacturing defects

Two graphical functions of one backlog that both push the wrong way: a
bigger backlog makes people work faster *and* longer, and the defect
rate is the ratio of the two.

- Diagram
- Behaviour

![Stock-and-flow diagram: a Backlog stock with arrivals and completions;
two lookups of the backlog set work speed and work time, whose ratio is
the defect rate.](figures/sfd-defects.png)

``` r

out <- sd_example_run("defects")
autoplot(out, vars = c("Backlog", "defect_rate", "arrival_rate"))
```

![A pulse in arrivals swells the backlog; the defect rate rises with it
and both return to their base
levels.](catalogue_files/figure-html/defects-1.png)

## 17. Atmospheric carbon bathtub

The smallest possible climate model, and the example of driving a model
from a file. With emissions rising and removal proportional to the
stock, the stock cannot stabilise.

- Diagram
- Behaviour

![Stock-and-flow diagram: the ExcessAtmosphericCarbon stock filled by
emission_flow, driven by an emissions input series, and drained by
natural_removal.](figures/sfd-carbon_bathtub.png)

``` r

out <- sd_example_run("carbon_bathtub")
autoplot(out, vars = c("ExcessAtmosphericCarbon", "emission_flow", "natural_removal"))
```

![From 1751 to 2011 emissions are near zero until about 1850 and then
rise ever faster; excess atmospheric carbon and natural removal rise
with them without levelling
off.](catalogue_files/figure-html/carbon-bathtub-1.png)

## 18. Roessler attractor

Three stocks, no lookups – the minimum structure that produces
deterministic chaos. Each flow is a signed net rate. This is the entry
where `method` matters: Euler at the same `dt` is not accurate enough.

- Diagram
- Behaviour

![Stock-and-flow diagram: three stocks x, y and z, each with one net
flow that depends on the other stocks.](figures/sfd-roessler.png)

``` r

out <- sd_example_run("roessler")
autoplot(out, x = "x", y = "y")
```

![Phase portrait of x against y: a spiral that never repeats exactly,
the Roessler attractor.](catalogue_files/figure-html/roessler-1.png)

## 19. Single pendulum

A second-order mechanical system written the SD way: two stocks in a
chain, where the flow into position *is* the other stock. Undamped, so
RK4 conserves energy and Euler pumps it in.

- Diagram
- Behaviour

![Stock-and-flow diagram: AngularVelocity feeds the flow into
AngularPosition, and the position feeds back to the angular acceleration
flow.](figures/sfd-pendulum.png)

``` r

out <- sd_example_run("pendulum")
autoplot(out, vars = c("AngularPosition", "AngularVelocity"))
```

![Angular position and velocity oscillate with constant amplitude, a
quarter period apart.](catalogue_files/figure-html/pendulum-1.png)

## 20. Sales agent motivation

Motivation is a stock adjusting toward income; income depends on sales,
sales on effort, effort on motivation through a sharply convex graphical
function. A start-up subsidy holds the loop up; when it ends, the loop
reverses.

- Diagram
- Behaviour

![Stock-and-flow diagram: Motivation and Tenure stocks; motivation
drives effort through a lookup, effort drives sales and income, and
income feeds back to motivation; a start-up subsidy adds to
income.](figures/sfd-sales_agents.png)

``` r

out <- sd_example_run("sales_agents")
autoplot(out, vars = c("Motivation", "Tenure"))
```

![Four subsidy scenarios: motivation rises while the subsidy lasts, then
collapses to zero in every scenario; a bigger or longer subsidy only
delays the collapse and raises final
tenure.](catalogue_files/figure-html/sales-agents-1.png)

## 21. Capability trap

Repenning and Sterman’s archetype. Pressure to do work buys output now
but shortens improvement time, so the fast loop starves the slow one. At
the shipped defaults the model sits in exact equilibrium; a small
pressure step decides which way it goes.

- Diagram
- Behaviour

![Stock-and-flow diagram: Capability, PressureToDoWork and
PressureToImproveCapability stocks, linked through time spent working,
time spent on improvement, performance and three graphical-function
influences.](figures/sfd-capability_trap.png)

``` r

out <- sd_example_run("capability_trap")
autoplot(out, vars = c("Capability", "actual_performance"))
```

![Four scenarios over 100 weeks: capability and performance stay flat in
equilibrium and nearly flat under the demand step, fall by about a third
in the trap scenario, and rise in the escape
scenario.](catalogue_files/figure-html/capability-trap-1.png)

## 22. Boarding-school flu – SIR fitted to real data

The 1978 English boarding-school influenza outbreak: 763 boys, one index
case, daily counts of boys confined to bed over about two weeks. An SIR
model with mass-action transmission is fitted to those counts with
[`calibrate()`](https://rayhanalirachman.github.io/tidySD/reference/calibrate.md).

- Diagram
- Fit

![Stock-and-flow diagram: S to I to R with mass-action infection set by
beta and recovery set by the infectious
period.](figures/sfd-boarding_school_flu.png)

``` r

ex <- sd_example("boarding_school_flu")
fit <- calibrate(ex$structure, ex$equations, ex$parameters, spec = ex$spec,
                 observed = ex$observed, target = ex$calibration$target,
                 free = ex$calibration$free,
                 lower = ex$calibration$lower, upper = ex$calibration$upper)
fit
#> <sd_calibration>
#>   estimated:
#>     beta                         0.00218772
#>     infectious_period            2.25504
#>   SSE          4121.92 over 15 observations
#>   convergence  0 (converged)

out <- simulate(ex$structure, ex$equations, fit$parameters, spec = ex$spec,
                observed = ex$observed, map = ex$map)
autoplot(out, vars = "I")
```

![Fitted infected curve with the observed daily counts as points; the
curve passes through the peak of about 300 boys around day
6.](catalogue_files/figure-html/flu-1.png)
