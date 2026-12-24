# Plot a phase diagram

Default layers for an \[sd_phase()\] object, built from the same tibbles
\`as.data.frame(x, what = )\` returns, so you can draw your own instead.

## Usage

``` r
# S3 method for class 'sd_phase'
autoplot(object, type = NULL, ...)
```

## Arguments

- object:

  An \`sd_phase\` object.

- type:

  \`"line"\`, \`"curves"\` or \`"portrait"\`; by default \`"curves"\`
  when \`y\` was given, \`"line"\` when not, \`"portrait"\` for two
  states.

- ...:

  Unused.

## Value

A \`ggplot\` object.

## Details

\* \`"line"\` (one state, \`y\` omitted): \`d(x)\` against \`x\`,
equilibria as dots (filled: stable, open: unstable) and arrows on the
axis showing which way \`x\` moves; \* \`"curves"\` (one state): the
curves against \`x\` (your \`y\`, or the in/out sides of the law of
motion) with each equilibrium where they meet marked, dashed guides and
a \`x\* = \` label; \* \`"portrait"\` (two states): nullclines, the
vector field, equilibria labelled by type, saddle paths and any
trajectories.

A slice whose picture depends on the held stocks says so in the
subtitle.
