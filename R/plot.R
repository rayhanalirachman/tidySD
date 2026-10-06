#' @importFrom ggplot2 autoplot
#' @export
ggplot2::autoplot

#' Plot a simulation result
#'
#' The tidy output means the plot comes free. By default every variable gets a
#' panel; give `x` and `y` for a phase portrait instead.
#'
#' Each entry of `vars`, `x` and `y` is either a variable name or an R
#' expression over variable names (and `time`), such as `"log(Y)"` or `"Y/L"`.
#' Inside expressions `growth(x)` gives the continuous growth rate
#' d ln x / dt, computed within each scenario and subscript (first value `NA`).
#' The panel label is the expression text. Axis transforms stay plain ggplot2,
#' e.g. `autoplot(out, vars = "Y") + ggplot2::scale_y_log10()`.
#'
#' @param object An `sd_result` from [simulate()].
#' @param vars Character vector of variables or expressions, one panel each.
#'   Defaults to every stock and flow when the model has any stocks, otherwise
#'   every variable.
#' @param x,y For `autoplot()`, variable names or expressions for a phase
#'   portrait; when given, `vars` is ignored. `y` may hold several
#'   expressions: each is drawn against `x` in one panel, coloured by a `y`
#'   legend, with scenarios told apart by linetype (e.g. the Solow diagram,
#'   `x = "K/L", y = c("investment/L", "(depreciation + pop.growth*K/L)/L")`).
#'   For `plot()`, `x` is the `sd_result` itself.
#' @param facet One of `"variable"` (default), `"scenario"`, `"both"` or
#'   `"none"`.
#' @param scales Passed to [ggplot2::facet_wrap()].
#' @param time `NULL` (whole run) or `c(from, to)`, an inclusive time window;
#'   `NA` leaves that side open. Applied after expressions are evaluated, so
#'   `growth()` at the window start still uses the step before it; free y
#'   scales fit the window.
#' @param ... Unused.
#' @return A `ggplot` object.
#' @examples
#' \dontrun{
#' autoplot(out, vars = c("K", "log(Y)", "Y/L", "growth(K)"))
#' autoplot(out, x = "log(K/L)", y = "growth(K)")
#' autoplot(out, x = "K/L", y = c("investment/L", "(depreciation + pop.growth*K/L)/L"))
#' autoplot(out, vars = c("K", "growth(K)"), time = c(100, NA))
#' }
#' @method autoplot sd_result
#' @export
autoplot.sd_result <- function(object, vars = NULL, x = NULL, y = NULL,
                               facet = c("variable", "scenario", "both", "none"),
                               scales = "free_y", time = NULL, ...) {
  facet <- match.arg(facet)
  if (!is.null(time) && (length(time) != 2L || !(is.numeric(time) || all(is.na(time))) ||
      isTRUE(time[1] > time[2])))
    sd_abort("`time` must be NULL or c(from, to) with from <= to; use NA for an open side.")
  meta <- attr(object, "sd_meta")
  d <- as.data.frame(object)
  has_scen <- "scenario" %in% names(d)
  has_src <- "source" %in% names(d)
  dims <- intersect(meta$dims %||% character(0), names(d))

  tlab <- if (!is.null(meta$time_unit)) paste0("time (", meta$time_unit, ")") else "time"

  if (!is.null(x) && !is.null(y)) {
    d <- add_exprs(d, c(x, y), c(if (has_scen) "scenario", dims))
    keys <- c(if (has_scen) "scenario", dims, "time")
    pick <- function(v, col) {
      r <- d[d$variable == v, c(keys, "value"), drop = FALSE]
      if (!nrow(r)) sd_abort(sprintf("`%s` is not in the result.", v))
      names(r)[names(r) == "value"] <- col
      r
    }
    dy <- do.call(rbind, lapply(y, function(v) cbind(pick(v, ".y"), .ylab = v)))
    dd <- window_time(merge(pick(x, ".x"), dy, by = keys), time)
    dd$.ylab <- factor(dd$.ylab, levels = unique(y))
    dd <- dd[order(dd$time), , drop = FALSE]
    p <- ggplot2::ggplot(dd, ggplot2::aes(x = .data$.x, y = .data$.y)) +
      ggplot2::labs(x = x, y = if (length(y) == 1L) y, title = meta$name)
    # Several y: colour = which y, linetype = scenario.
    p <- p + if (length(y) > 1L) {
      if (has_scen) ggplot2::geom_path(ggplot2::aes(colour = .data$.ylab, linetype = .data$scenario))
      else ggplot2::geom_path(ggplot2::aes(colour = .data$.ylab))
    } else if (has_scen)
      ggplot2::geom_path(ggplot2::aes(colour = .data$scenario)) else
      ggplot2::geom_path()
    if (length(y) > 1L) p <- p + ggplot2::labs(colour = "y")
    return(p + ggplot2::theme_minimal())
  }

  if (is.null(vars)) {
    st <- unique(d$variable[d$type %in% c("stock", "flow")])
    vars <- if (length(st)) st else unique(d$variable[d$type != "observed"])
  } else d <- add_exprs(d, vars, c(if (has_scen) "scenario", dims))
  d <- d[d$variable %in% vars, , drop = FALSE]
  if (!nrow(d)) sd_abort("Nothing left to plot after filtering by `vars`.")
  d <- window_time(d, time)
  d$variable <- factor(d$variable, levels = intersect(vars, unique(d$variable)))

  model <- if (has_src) d[d$source == "model", , drop = FALSE] else d
  obs <- if (has_src) d[d$source == "observed", , drop = FALSE] else d[0, , drop = FALSE]

  colour_by <- if (has_scen) "scenario" else if (length(dims) &&
    any(!is.na(model[[dims[1]]]))) dims[1] else NULL

  p <- ggplot2::ggplot(model, ggplot2::aes(x = .data$time, y = .data$value))
  p <- p + if (!is.null(colour_by))
    ggplot2::geom_line(ggplot2::aes(colour = .data[[colour_by]])) else
    ggplot2::geom_line()
  if (nrow(obs))
    p <- p + ggplot2::geom_point(data = obs, size = 1.4, alpha = 0.8,
                                 ggplot2::aes(x = .data$time, y = .data$value))

  p <- p + switch(facet,
    variable = ggplot2::facet_wrap(~variable, scales = scales),
    scenario = if (has_scen) ggplot2::facet_wrap(~scenario, scales = scales) else NULL,
    both = if (has_scen) ggplot2::facet_grid(variable ~ scenario, scales = scales) else
      ggplot2::facet_wrap(~variable, scales = scales),
    none = NULL
  )
  p + ggplot2::labs(x = tlab, y = NULL, title = meta$name) + ggplot2::theme_minimal()
}

## Keep rows with time inside the inclusive window `time` (NA = open side).
window_time <- function(d, time) {
  if (is.null(time) || !nrow(d)) return(d)
  keep <- (is.na(time[1]) | d$time >= time[1]) & (is.na(time[2]) | d$time <= time[2])
  if (!any(keep)) sd_abort(sprintf("No data in `time` window [%s, %s].", time[1], time[2]),
                           i = sprintf("Available time range: [%s, %s].",
                                       min(d$time), max(d$time)))
  d[keep, , drop = FALSE]
}

## Append rows for each non-name entry of `exprs`, evaluated over the model
## rows per group (scenario x dims), with `variable` = the expression text.
add_exprs <- function(d, exprs, grp) {
  exprs <- unique(exprs[!exprs %in% d$variable & make.names(exprs) != exprs])
  if (!length(exprs)) return(d)
  m <- if ("source" %in% names(d)) d[d$source == "model", , drop = FALSE] else d
  avail <- unique(m$variable)
  calls <- lapply(exprs, function(e) {
    p <- tryCatch(str2lang(e), error = function(err)
      sd_abort(sprintf("Can't parse `%s` as an R expression.", e), x = conditionMessage(err)))
    bad <- setdiff(all.vars(p), c(avail, "time"))
    if (length(bad)) sd_abort(sprintf("Unknown variable %s in `%s`.", comma(bad), e),
                              i = paste("Available:", comma(avail, 50L)))
    p
  })
  # paste() keeps NA dims (unsubscripted variables) as their own group.
  key <- if (length(grp)) do.call(paste, c(m[grp], sep = "\r")) else rep("", nrow(m))
  out <- lapply(split(m, key), function(s) {
    tt <- sort(unique(s$time))
    cols <- lapply(split(s, s$variable), function(v) v$value[match(tt, v$time)])
    env <- new.env(parent = baseenv())
    env$growth <- function(x) c(NA_real_, diff(log(x)) / diff(tt))
    tmpl <- s[match(tt, s$time), , drop = FALSE]
    rows <- Map(function(e, p) {
      # ponytail: an expression mixing subscripted and scalar variables is skipped
      # in groups lacking one of them; broadcast scalars if anyone needs it.
      if (!all(setdiff(all.vars(p), "time") %in% names(cols))) return(NULL)
      r <- tmpl
      r$variable <- e
      r$value <- rep_len(as.numeric(eval(p, c(cols, list(time = tt)), env)), length(tt))
      r$type <- "expression"
      if ("unit" %in% names(r)) r$unit <- NA_character_
      r
    }, exprs, calls)
    do.call(rbind, rows)
  })
  rbind(d, do.call(rbind, out))
}

#' @rdname autoplot.sd_result
#' @export
plot.sd_result <- function(x, ...) print(autoplot(x, ...))
