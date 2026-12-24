# Rename variables in a diagram view

Lets the hand layout of one model (the \`view\` that \[sd_import()\]
reads from a STELLA or XMILE file) be used for another whose variables
are named differently. A renamed variable takes the new name as its
label.

## Usage

``` r
sd_view_rename(view, map)
```

## Arguments

- view:

  An \`sd_view\`, e.g. \`sd_import(path)\$view\`.

- map:

  Named character vector, \`c(new = "old")\`.

## Value

The view, renamed.

## Examples

``` r
m <- sd_import(system.file("extdata", "sir.xmile", package = "tidysd"))
v <- sd_view_rename(m$view, c(S = "Susceptible"))
v$nodes$name
#> [1] "S"
```
