# Change constants mid-run

A \[scenarios()\] entry in which each named constant keeps its base
value before \`at\` and takes the new value from \`at\` onward.
Equivalent to writing \`(x + step(new - x, at))\` in place of \`x\` in
every equation.

## Usage

``` r
shock(..., at)
```

## Arguments

- ...:

  Named numeric constant overrides.

- at:

  The single time at which the new values take effect.

## Value

An object of class \`sd_shock\`.

## Details

Only constants used on an equation right-hand side can be shocked; one
that only feeds an initial value cannot change mid-run and is an error.

## Examples

``` r
scenarios(base = list(), high = shock(s = 0.3, at = 50))
#> <sd_scenarios> 2 runs
#>   base           (base)
#>   high           s = 0.3 from t = 50
```
