## Pre-render the stock-and-flow diagram of every catalogue model into
## vignettes/figures/, for the catalogue article.
##
## The diagram engine takes 2-30 s per model (the large ones are slow), so a
## live chunk per model would make the vignette take minutes to build. Re-run
## this after changing a catalogue model or the diagram renderer:
##
##   Rscript data-raw/make-diagrams.R

devtools::load_all(quiet = TRUE)

out_dir <- file.path("vignettes", "figures")
dir.create(out_dir, showWarnings = FALSE)

# the piecewise variant has the same diagram as customer_growth
for (id in setdiff(sd_example_ids()$name, "customer_growth_piecewise")) {
  ex <- sd_example(id)
  p <- suppressWarnings(autoplot(sd_diagram(ex$structure, ex$equations, ex$parameters)))
  save_diagram(p, file.path(out_dir, paste0("sfd-", id, ".png")),
               dpi = 110, background = "white")
  message(id)
}
