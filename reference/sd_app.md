# Edit a model in the browser

Opens a workbench with the model's variables, its stock-and-flow
diagram, the selected variable's equation or value, and its behaviour
over time. Every change is run at once by this R session. \*\*Done\*\*
in the page (or closing it) returns the edited model; the page also
shows the model as an R script to copy or download.

## Usage

``` r
sd_app(model = NULL)
```

## Arguments

- model:

  A list with \`structure\`, \`equations\`, \`parameters\` and
  optionally \`spec\`, such as \[sd_example()\] or \[sd_import()\]
  returns; an \[sd_structure()\]; or \`NULL\` to start from nothing.

## Value

The edited model, invisibly: \`model\` with its layers replaced. If the
diagram was rearranged by hand it also has \`layout\`, the positions,
for \`autoplot(sd_diagram(...), layout = )\` and for the next
\`sd_app()\`.

## Details

Subscripted constants, arrayed starting values and data series are kept
and used in the runs, but can only be changed in R.

Needs the packages httpuv and jsonlite, and a browser on the computer R
runs on. R is busy until the editor is closed; pressing Esc (or Ctrl-C)
in the console also ends it and returns the last model that ran.

## Examples

``` r
if (FALSE) { # \dontrun{
m <- sd_app(sd_example("workforce"))
autoplot(simulate(m$structure, m$equations, m$parameters, m$spec))

new <- sd_app()   # an empty model
} # }
```
