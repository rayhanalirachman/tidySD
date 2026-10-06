#' Simulation settings
#'
#' The fourth, non-model layer: when the run starts and stops, the integration
#' step and method, and how often to save.
#'
#' @param start,stop Numeric start and end time.
#' @param dt Integration step.
#' @param method `"euler"` or `"rk4"` (fixed step, `dt`), or `"lsoda"` /
#'   `"rk45"` to hand the integration to the 'deSolve' package: adaptive step
#'   size, and in `"lsoda"`'s case automatic stiff/non-stiff switching. With
#'   those two, `dt` only sets the output grid; the solver picks its own steps,
#'   so the queue built-ins `delay_fixed()` and `previous()` are not available
#'   and discontinuities are not treated specially.
#' @param time_unit Name of the time unit (`"day"`, `"year"`, ...). Used for the
#'   flow-versus-stock unit check and for axis labels.
#' @param saveat Save interval; defaults to `dt` (every step).
#' @param check_units Warn when a flow's declared units disagree with the stock
#'   it moves.
#' @return An object of class `sim_spec`.
#' @examples
#' sim_spec(start = 0, stop = 100, dt = 0.125, method = "euler", time_unit = "day")
#' ## adaptive, stiff-capable, via deSolve
#' sim_spec(start = 0, stop = 100, dt = 0.125, method = "lsoda", time_unit = "day")
#' @export
sim_spec <- function(start = 0, stop = 100, dt = 1,
                     method = c("euler", "rk4", "lsoda", "rk45"),
                     time_unit = NULL, saveat = NULL, check_units = TRUE) {
  method <- match.arg(method)
  if (!is.numeric(start) || length(start) != 1L) sd_abort("`start` must be one number.")
  if (!is.numeric(stop) || length(stop) != 1L) sd_abort("`stop` must be one number.")
  if (!is.numeric(dt) || length(dt) != 1L || dt <= 0) sd_abort("`dt` must be a positive number.")
  if (stop < start) sd_abort("`stop` must not be before `start`.")
  if (!is.null(saveat) && (!is.numeric(saveat) || length(saveat) != 1L || saveat <= 0))
    sd_abort("`saveat` must be a positive number.")
  structure(list(start = start, stop = stop, dt = dt, method = method,
                 time_unit = time_unit, saveat = saveat %||% dt,
                 check_units = isTRUE(check_units)),
            class = "sim_spec")
}

#' Named constant overrides for a multi-scenario run
#'
#' @param ... Named lists of constant overrides; an empty list is the base run.
#'   An entry may instead be a [shock()], which changes constants mid-run.
#' @return An object of class `sd_scenarios`.
#' @examples
#' scenarios(base = list(), aggressive = list(fraction_reinvested = 0.14))
#' scenarios(base = list(), late = shock(fraction_reinvested = 0.14, at = 50))
#' @export
scenarios <- function(...) {
  s <- list(...)
  if (!length(s)) sd_abort("`scenarios()` needs at least one named scenario.")
  if (!is_named_scalar_list(s)) sd_abort("Every scenario must be named.")
  for (nm in names(s)) {
    if (!is.list(s[[nm]]))
      sd_abort(sprintf("Scenario '%s' must be a list of constant overrides.", nm))
    if (length(s[[nm]]) && !is_named_scalar_list(s[[nm]]))
      sd_abort(sprintf("Every override in scenario '%s' must be named.", nm))
  }
  structure(s, class = "sd_scenarios")
}

#' Change constants mid-run
#'
#' A [scenarios()] entry in which each named constant keeps its base value
#' before `at` and takes the new value from `at` onward. Equivalent to writing
#' `(x + step(new - x, at))` in place of `x` in every equation.
#'
#' Only constants used on an equation right-hand side can be shocked; one that
#' only feeds an initial value cannot change mid-run and is an error.
#'
#' @param ... Named numeric constant overrides.
#' @param at The single time at which the new values take effect.
#' @return An object of class `sd_shock`.
#' @examples
#' scenarios(base = list(), high = shock(s = 0.3, at = 50))
#' @export
shock <- function(..., at) {
  v <- list(...)
  if (!length(v)) sd_abort("`shock()` needs at least one named constant.")
  if (!is_named_scalar_list(v)) sd_abort("Every constant in `shock()` must be named.")
  if (!all(vapply(v, is.numeric, logical(1))))
    sd_abort("Every value in `shock()` must be numeric.")
  if (missing(at) || !is.numeric(at) || length(at) != 1L || is.na(at))
    sd_abort("`shock()` needs `at`, a single time.")
  structure(v, at = at, class = "sd_shock")
}

## Rewrite the equations so each shocked constant jumps at `at`. Init equations
## are left alone: a stock's starting value cannot change mid-run.
apply_shock <- function(eqns, pars, spec, sh, nm) {
  at <- attr(sh, "at")
  unknown <- setdiff(names(sh), names(pars$constants))
  if (length(unknown))
    sd_abort(sprintf("Shock in scenario '%s' for unknown constant(s): %s.", nm, comma(unknown)),
             i = "Only constants declared in `sd_parameters()` can be shocked.")
  used <- unique(unlist(lapply(Filter(function(e) !e$is_init, eqns$eqns),
                               function(e) all.vars(e$rhs))))
  unused <- setdiff(names(sh), used)
  if (length(unused))
    sd_abort(sprintf("Shock in scenario '%s': %s %s used in no equation.", nm,
                     comma(unused), if (length(unused) > 1) "are" else "is"),
             i = "A constant that only sets an initial value cannot change mid-run.")
  if (at < spec$start || at > spec$stop)
    sd_warn(sprintf("Shock in scenario '%s' at t = %s is outside [%s, %s].",
                    nm, format(at), format(spec$start), format(spec$stop)))
  subs <- lapply(names(sh), function(k) {
    s <- as.symbol(k)
    bquote((.(s) + step(.(sh[[k]]) - .(s), .(at))))
  })
  names(subs) <- names(sh)
  swap <- function(x) {
    if (is.symbol(x)) return(if (as.character(x) %in% names(subs)) subs[[as.character(x)]] else x)
    if (is.call(x)) x[-1] <- lapply(as.list(x)[-1], swap)  # heads untouched
    x
  }
  eqns$eqns <- lapply(eqns$eqns, function(e) {
    if (!e$is_init) e$rhs <- swap(e$rhs)
    e
  })
  eqns
}
