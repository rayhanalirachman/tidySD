## ---------------------------------------------------------------------------
## One long-format tibble per run.
## ---------------------------------------------------------------------------

## Labels for every element of a variable, as a data frame of dimension columns
## (or NULL when the variable is a scalar).
dim_labels <- function(struct, dims) {
  if (is.null(dims) || !length(dims)) return(NULL)
  lv <- lapply(dims, function(d) struct$dims[[d]])
  names(lv) <- dims
  g <- expand.grid(lv, stringsAsFactors = FALSE, KEEP.OUT.ATTRS = FALSE)
  g[dims]
}

## `run` is what sd_runs() gave: one run, or one per element of `scenario`.
build_output <- function(bm, run, scenario = NULL) {
  if (is.null(run$value))      # runs of different shapes
    return(do.call(rbind, lapply(seq_along(run), function(i) build_output(bm, run[[i]], scenario[i]))))
  struct <- bm$struct
  all_dims <- names(struct$dims)
  vars <- struct$vars[bm$out_vars]
  nt <- length(run$time); ne <- unname(run$lens); nr <- ncol(run$value)
  each <- function(x) rep(rep(x, nt * ne), nr)     # one value per variable
  out <- list(
    time = rep(run$time, sum(ne) * nr),
    variable = each(bm$out_vars),
    value = as.vector(run$value),
    unit = each(vapply(vars, function(v) v$units %||% NA_character_, "", USE.NAMES = FALSE)),
    type = each(vapply(vars, function(v) v$type, "", USE.NAMES = FALSE)))
  labs <- lapply(vars, function(v) dim_labels(struct, v$dims))
  for (dn in all_dims) {
    lab <- unlist(lapply(seq_along(vars), function(i) labs[[i]][[dn]] %||% rep(NA_character_, ne[i])))
    out[[dn]] <- rep(rep(lab, each = nt), nr)
  }
  if (!is.null(scenario)) out$scenario <- rep(scenario, each = nt * sum(ne))
  order_output_cols(tibble::new_tibble(out, nrow = nt * sum(ne) * nr), all_dims)
}

order_output_cols <- function(out, all_dims) {
  first <- intersect(c("scenario", all_dims), names(out))
  rest <- intersect(c("time", "variable", "value", "unit", "type", "source"), names(out))
  out[c(first, rest, setdiff(names(out), c(first, rest)))]
}

## Stack an observed data frame into the same long shape.
observed_long <- function(observed, map = NULL, all_dims = character(0),
                          scenario = NULL, model_vars = character(0)) {
  if (is.null(observed)) return(NULL)
  if (!is.data.frame(observed)) sd_abort("`observed` must be a data frame.")
  cols <- names(observed)
  tcol <- cols[tolower(cols) == "time"]
  if (!length(tcol)) sd_abort("`observed` needs a `time` column.")
  tcol <- tcol[1]
  vcols <- setdiff(cols, tcol)

  if (is.null(map)) {
    map <- stats::setNames(vcols, vcols)
  } else {
    if (is.null(names(map)) || any(!nzchar(names(map))))
      sd_abort("`map` must be named: `c(model_variable = \"observed_column\")`.")
    miss <- setdiff(unname(map), cols)
    if (length(miss))
      sd_abort(sprintf("`observed` has no column(s): %s.", comma(miss)))
  }
  bad <- setdiff(names(map), model_vars)
  if (length(bad) && length(model_vars))
    sd_warn(sprintf("Observed series for variable(s) not in the model: %s.", comma(bad)))

  pieces <- lapply(names(map), function(mv) {
    d <- list(
      time = as.numeric(observed[[tcol]]),
      variable = mv,
      value = as.numeric(observed[[map[[mv]]]]),
      unit = NA_character_,
      type = "observed"
    )
    for (dn in all_dims) d[[dn]] <- NA_character_
    tibble::as_tibble(d)
  })
  out <- tibble::as_tibble(do.call(rbind, pieces))
  if (!is.null(scenario)) out$scenario <- scenario
  out
}

new_sd_result <- function(tbl, bm, observed_tbl = NULL) {
  if (!is.null(observed_tbl)) {
    tbl$source <- "model"
    observed_tbl$source <- "observed"
    miss <- setdiff(names(tbl), names(observed_tbl))
    for (m in miss) observed_tbl[[m]] <- NA
    observed_tbl <- observed_tbl[names(tbl)]
    tbl <- tibble::as_tibble(rbind(tbl, observed_tbl))
  }
  tbl <- order_output_cols(tbl, names(bm$struct$dims))
  class(tbl) <- c("sd_result", class(tbl))
  attr(tbl, "sd_meta") <- list(
    name = bm$struct$meta$name %||% NULL,
    spec = bm$spec,
    dims = names(bm$struct$dims),
    time_unit = bm$spec$time_unit
  )
  tbl
}
