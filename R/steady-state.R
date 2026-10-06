#' Steady state: which variables settle, and their closed forms
#'
#' Simulates the model and sorts every stock, flow and auxiliary into
#' *level steady* (its value settles), *growth steady* (it grows at a constant
#' rate, balanced growth) or *not steady* (oscillating, exploding, still
#' drifting). Then, where the algebra allows, it gives each steady variable a
#' closed form, checked against the simulation.
#'
#' Over the last `tail` fraction of the run a variable is level steady when its
#' range is below `tol` times its size (or it stays within `tol` of zero), and
#' growth steady when it stays positive and its growth rate d ln x / dt is
#' constant to within `tol` (relative) and not zero. The verdict is about the
#' run you asked for: only steady states reachable from your initial values
#' show up, and a short horizon or a loose `tol` changes the answer.
#'
#' Ratios are not invented. To see that capital per worker settles, define it
#' in the model, `aux("k")` with `k ~ K/L`; the result then reports `k` as
#' level steady and `K` as growing at the rate of `L`.
#'
#' Closed forms (needs 'Ryacas'), each verified against the simulated value:
#' * a level-steady stock, or an auxiliary that is one stock over another, is
#'   solved from its law of motion. For `k ~ K/L` that law is
#'   `dk/dt = (dK/dt)/L - k*(dL/dt)/L`, with every flow and auxiliary replaced
#'   by its equation; `L` must cancel. When it doesn't but the exponents on the
#'   two stocks add to one at your constants (constant returns), the tie is
#'   assumed; otherwise pass `assume`. The law is solved as a balance of single
#'   powers (positive terms = negative terms, Solow-type), as a law linear in
#'   the variable, or as a polynomial one such as the logistic `r*S*(1 - S/C)`,
#'   keeping roots > 0; when several remain, the one the run reaches is marked.
#'   Other level-steady auxiliaries are written in terms of those by
#'   substitution;
#' * a growth-steady stock with `dS/dt = r*S`, `r` built from constants, is a
#'   driver with rate `r`; any other growth-steady variable gets a path
#'   `X = ratio * driver` when its equation, or a level-steady auxiliary
#'   `ratio ~ X/driver`, gives one.
#'
#' Anything else, and any formula that disagrees with the simulation, is listed
#' under "No closed form" with the reason. Equations may use `+ - * / ^`,
#' `sqrt()`, `exp()` and `log()`; lookups, delays, `ifelse()`, `step()` and the
#' like have no closed form. Printed formulas are tidied taking every model
#' quantity as positive (`sqrt(x^2)` prints as `x`); a tidied form that doesn't
#' equal the original at your constants is not used.
#'
#' `print(x, derivation = TRUE)` also prints, above each closed form solved
#' from a law of motion, that law (`dk/dt = s*k^alpha - (delta + n)*k`) and any
#' assumed tie. `predict(x, s = 0.3)` re-evaluates the level-steady closed forms
#' at other constants. [autoplot()][autoplot.sd_steady_state] draws the Solow
#' diagram or the phase line of one variable, computed numerically by
#' [sd_phase()].
#'
#' @inheritParams simulate
#' @param tol Tolerance for "settled" and "constant growth".
#' @param tail Fraction of the run, at its end, that is examined.
#' @param closed_form Look for closed forms (needs 'Ryacas').
#' @param assume Optional named character vector of parameter relations used to
#'   simplify, e.g. `c(beta = "1 - alpha")`. Each must hold at your constants.
#' @return An `sd_steady_state` tibble with columns `type`, `variable`,
#'   `class`, `value` (the settled value; `NA` unless level steady) and
#'   `growth` (the settled growth rate; for not-steady variables the last
#'   one, when defined). The closed forms are in `attr(x, "closed_forms")`.
#'
#'   `predict()` returns a named numeric vector: the level-steady closed forms
#'   evaluated at your constants with the overrides. It errors when a variable
#'   solved from its law of motion has no positive steady state there, or an
#'   assumed tie no longer holds.
#' @examples
#' m <- sd_structure(
#'   stock("K"), stock("L"),
#'   flow("pop.growth", to = "L"),
#'   flow("investment", to = "K"),
#'   flow("depreciation", from = "K"),
#'   aux("Y"), aux("k"), aux("y"), aux("c")
#' )
#' e <- sd_equations(
#'   Y ~ K^alpha * L^beta,
#'   investment ~ s * Y,
#'   depreciation ~ delta * K,
#'   pop.growth ~ n * L,
#'   k ~ K / L, y ~ Y / L, c ~ (1 - s) * y
#' )
#' p <- sd_parameters(
#'   constant(alpha = .5, beta = .5, s = .2, delta = .05, n = .02),
#'   initial(K = 100, L = 100)
#' )
#' ss <- sd_steady_state(m, e, p, spec = sim_spec(start = 0, stop = 500, dt = .25))
#' ss
#' if (requireNamespace("Ryacas", quietly = TRUE)) {
#'   print(ss, derivation = TRUE)
#'   print(predict(ss, s = 0.3))
#'   autoplot(ss, var = "k")
#' }
#' @export
sd_steady_state <- function(structure, equations, parameters, spec = sim_spec(),
                            tol = 1e-4, tail = 0.1, closed_form = TRUE, assume = NULL) {
  if (!is.numeric(tol) || length(tol) != 1L || !(tol > 0))
    sd_abort("`tol` must be a positive number.")
  if (!is.numeric(tail) || length(tail) != 1L || !(tail > 0 && tail <= 1))
    sd_abort("`tail` must be a number in (0, 1].")
  if (length(assume) && !all(nzchar(names(assume) %||% "")))
    sd_abort("`assume` must be named, e.g. c(beta = \"1 - alpha\").")
  check_assume(assume, parameters$constants)
  res <- simulate(structure, equations, parameters, spec)
  d <- as.data.frame(res)
  d <- d[d$type %in% c("stock", "flow", "aux"), , drop = FALSE]
  ## Subscripted elements are classified one by one, as S[young].
  lab <- d$variable
  dims <- intersect(attr(res, "sd_meta")$dims %||% character(0), names(d))
  if (length(dims)) {
    sub <- Reduce(function(a, b) ifelse(is.na(b), a, ifelse(a == "", b, paste(a, b, sep = ","))),
                  lapply(d[dims], as.character), rep("", nrow(d)))
    lab <- ifelse(sub == "", lab, paste0(lab, "[", sub, "]"))
  }
  t0 <- min(d$time); t1 <- max(d$time)
  cut <- t1 - tail * (t1 - t0)
  idx <- split(seq_len(nrow(d)), factor(lab, unique(lab)))
  cl <- lapply(idx, function(i) {
    i <- i[order(d$time[i])]
    w <- d$time[i] >= cut
    if (sum(w) < 3L) w <- seq_along(i) > length(i) - 3L
    c(classify_tail(d$value[i][w], d$time[i][w], tol), last = d$value[i][length(i)])
  })
  tp <- d$type[vapply(idx, `[`, 1L, FUN.VALUE = integer(1))]
  out <- tibble::tibble(
    type = factor(tp, c("stock", "flow", "aux")),
    variable = names(idx),
    class = unname(vapply(cl, `[[`, "", "class")),
    value = unname(vapply(cl, `[[`, 0, "value")),
    growth = unname(vapply(cl, `[[`, 0, "growth"))
  )
  out <- out[order(out$type), ]
  out$type <- as.character(out$type)
  drift <- names(idx)[vapply(cl, `[[`, NA, "drift")]
  last <- vapply(cl, `[[`, 0, "last")

  cf <- if (!isTRUE(closed_form)) "skipped (closed_form = FALSE)." else
    if (!has_ryacas()) "skipped; install the Ryacas package to get them." else
      steady_closed(structure, equations$eqns, parameters$constants, out, last, tol, assume)
  structure(out, class = c("sd_steady_state", class(out)), closed_forms = cf, drift = drift,
            model = list(structure = structure, equations = equations,
                         parameters = parameters, spec = spec))
}

## Subsetting gives a plain tibble: a column subset is no longer a steady-state table.
#' @export
`[.sd_steady_state` <- function(x, ...) {
  out <- NextMethod()
  class(out) <- setdiff(class(out), "sd_steady_state")
  attr(out, "closed_forms") <- attr(out, "drift") <- attr(out, "model") <- NULL
  out
}

## Level steady, growth steady or not steady, from the tail of one series.
## ponytail: simulation-based -- finds only stable steady states reachable from
## the initial values, and the verdict depends on `tol` and the horizon.
classify_tail <- function(x, t, tol) {
  if (!all(is.finite(x))) return(list(class = "not steady", value = NA_real_,
                                      growth = NA_real_, drift = FALSE))
  g <- if (all(x > 0)) diff(log(x)) / diff(t)
  sc <- max(abs(x))
  if (sc < tol || diff(range(x)) <= tol * sc)
    return(list(class = "level steady", value = x[length(x)], growth = 0, drift = FALSE))
  lg <- if (length(g)) g[length(g)] else NA_real_
  if (length(g) && all(is.finite(g)) && mean(g) != 0 && diff(range(g)) <= tol * abs(mean(g)))
    return(list(class = "growth steady", value = NA_real_, growth = lg, drift = FALSE))
  list(class = "not steady", value = NA_real_, growth = lg,
       drift = all(diff(x) >= 0) || all(diff(x) <= 0))
}

## Closed forms for the steady variables of `tab`, each checked against the
## simulated `last` values. Returns data frames `level`, `growth`, `none`, plus
## what predict() and autoplot() need: `exprs` (level-steady formulas in
## solving order), `laws` (the law of motion of each one solved from it),
## `constants` and the model `name`.
## ponytail: one driver per path, and paths only through equations or
## user-defined ratio auxiliaries; no ratio is discovered.
steady_closed <- function(structure, eq, consts, tab, last, tol, assume = NULL) {
  consts <- Filter(function(v) is.numeric(v) && length(v) == 1L, consts)
  stocks <- struct_names(structure, "stock")
  keep <- c(names(consts), stocks)
  none <- list()
  why <- function(err) sub("^No closed form( for this model)?[:;] *", "",
                           strsplit(conditionMessage(err), "\n")[[1]][1])
  try_ <- function(v, expr) tryCatch(expr, tidysd_error = function(err) {
    none[[v]] <<- why(err); NULL })
  ok <- function(a, b) is.finite(a) && (abs(a - b) <= 1e-3 * max(abs(a), abs(b)) ||
                                          max(abs(a), abs(b)) < tol)
  disagree <- function(v, a) none[[v]] <<- sprintf("formula disagrees with simulation (it gives %s)",
                                                  paste(format(a, digits = 4), collapse = " or "))
  strip <- function(e) { while (is.call(e) && identical(e[[1]], as.name("("))) e <- e[[2]]; e }
  ## Stock names of a stock/stock expression, else NULL.
  ratio_of <- function(e) {
    e <- strip(e)
    if (is.call(e) && identical(e[[1]], as.name("/")) && is.symbol(e[[2]]) && is.symbol(e[[3]]))
      as.character(e[-1])
  }

  scalar <- !grepl("[", tab$variable, fixed = TRUE)
  for (v in tab$variable[!scalar & tab$class != "not steady"]) none[[v]] <- "subscripted variable"
  lev <- tab$variable[scalar & tab$class == "level steady"]
  grow <- tab$variable[scalar & tab$class == "growth steady"]
  solved <- list()                         # name -> list(expr, value)
  cores <- list()                          # name -> list(N, D, kn, assume)
  laws <- list()                           # name -> list(P, M, pos, neg, assume)
  known <- function() c(consts, lapply(solved, `[[`, "value"))

  ## Level steady 1: a stock, or an aux that is stock/stock, from its law of motion.
  tried <- character(0)
  for (v in lev) {
    nd <- if (v %in% stocks) v else tryCatch({
      r <- ratio_of(inline(eq[[v]]$rhs, eq, keep, stocks))
      if (all(r %in% stocks)) r
    }, tidysd_error = function(err) NULL)
    if (is.null(nd)) next
    tried <- c(tried, v)
    cs <- try_(v, steady_core(structure, eq, consts, nd[1], if (length(nd) > 1L) nd[2],
                              v, assume, linear = TRUE))
    if (is.null(cs)) next
    ## Several positive roots: the simulation says which one is reached.
    ks <- cs$roots %||% list(cs$kstar)
    vals <- vapply(ks, function(e) eval(e, consts, baseenv()), 0)
    hit <- which(vapply(vals, ok, NA, last[[v]]))[1]
    if (is.na(hit)) { disagree(v, vals); next }
    ## `expr` is what later formulas substitute; `shown` is tidied for display.
    tk <- lapply(ks, tidy_expr, consts)
    solved[[v]] <- list(expr = ks[[hit]], shown = tk[[hit]], value = vals[[hit]],
                        roots = if (length(tk) > 1L) tk, hit = hit, excluded = cs$excluded)
    cores[[v]] <- list(N = nd[1], D = if (length(nd) > 1L) nd[2], kn = v, assume = cs$assume)
    ## Sides for display and the diagram: tidied when the balance rung gave them.
    shw <- function(x) if (identical(x, 0)) 0 else tryCatch(ysimplify(x), tidysd_error = function(err) x)
    laws[[v]] <- list(P = cs$P, M = cs$M, pos = cs$pos %||% shw(cs$P), neg = cs$neg %||% shw(cs$M),
                      assume = cs$assume)
  }
  ## Level steady 2: the rest by substitution, in terms of what is solved.
  level_of <- function(v) {
    e <- inline(eq[[v]]$rhs, eq, c(keep, names(solved)), stocks)
    st <- setdiff(intersect(all.vars(e), stocks), names(solved))
    ## A solved stock enters by its formula: (T - Room)/tau -> 0.
    ss <- intersect(all.vars(e), intersect(stocks, names(solved)))
    if (length(ss)) e <- subst(e, lapply(solved[ss], function(s) call("(", s$expr)))
    if (length(st)) {
      cr <- Find(function(c) all(st %in% c(c$N, c$D)), cores)
      if (is.null(cr))
        sd_abort(sprintf("depends on %s, with no solved steady state or ratio", comma(st)))
      e <- subst(e, lapply(cr$assume, function(a) call("(", str2lang(a))))
      ND <- c(cr$N, cr$D)
      if (!is.null(cr$D) && !cancels(e, cr$N, cr$D, cr$kn, known()))
        sd_abort(sprintf("`%s` does not cancel from it", cr$D))
      e <- subst(e, stats::setNames(list(as.name(cr$kn), 1)[seq_along(ND)], ND))
    }
    if (length(st) || length(ss)) ysimplify(e) else e
  }
  repeat {
    prog <- FALSE
    for (v in setdiff(lev, c(names(solved), tried, stocks))) {
      f <- try_(v, level_of(v))
      if (is.null(f)) next
      val <- eval(f, known(), baseenv())
      if (!ok(val, last[[v]])) { disagree(v, val); next }
      solved[[v]] <- list(expr = f, shown = tidy_expr(f, known()), value = val)
      none[[v]] <- NULL; prog <- TRUE
    }
    if (!prog) break
  }

  ## Growth steady 1: drivers, dS/dt = r*S with r from constants.
  drivers <- list()
  for (S in intersect(grow, stocks)) {
    f <- flows_of(structure, S)
    if (!length(c(f$ins, f$outs))) next
    net <- Reduce(function(a, b) call("+", a, b),
                  c(lapply(f$ins, as.name), lapply(f$outs, function(x) call("-", as.name(x)))))
    e <- tryCatch(inline(net, eq, keep, stocks), tidysd_error = function(err) NULL)
    if (is.null(e) || !all(all.vars(e) %in% c(S, names(consts)))) next
    at <- function(s, k) eval(e, c(lapply(consts, `*`, k), stats::setNames(list(s), S)),
                              baseenv()) / s
    if (!all(vapply(c(1, 1.13), function(k) isTRUE(all.equal(at(1.7, k), at(3.7, k),
                                                             tolerance = 1e-9)), NA))) next
    r <- try_(S, ysimplify(subst(e, stats::setNames(list(1), S))))
    if (is.null(r)) next
    rv <- eval(r, consts, baseenv())
    if (!ok(rv, (sum(last[f$ins]) - sum(last[f$outs])) / last[[S]])) { disagree(S, rv); next }
    drivers[[S]] <- list(rate = r, value = rv)
  }
  ## Growth steady 2: paths X = ratio * driver.
  paths <- list()
  for (z in names(solved)) {
    r <- if (!z %in% stocks) ratio_of(eq[[z]]$rhs)
    if (length(r) == 2L && r[1] %in% grow && r[2] %in% names(drivers) && !r[1] %in% names(paths) &&
        ok(solved[[z]]$value * last[[r[2]]], last[[r[1]]]))
      paths[[r[1]]] <- list(ratio = as.name(z), D = r[2])
  }
  gsim <- stats::setNames(tab$growth, tab$variable)
  path_of <- function(X) {
    if (is.null(eq[[X]])) {
      D <- Filter(function(D) abs(gsim[[X]] - gsim[[D]]) <= 1e-3 * abs(gsim[[D]]), names(drivers))
      sd_abort(if (length(D))
        sprintf("grows like %s, but no ratio %s/%s is defined as an aux", D[1], X, D[1]) else
          "no stock with dS/dt = r*S drives it")
    }
    e <- inline(eq[[X]]$rhs, eq, c(keep, names(solved), names(paths)), stocks)
    e <- subst(e, lapply(paths, function(p) call("(", call("*", p$ratio, as.name(p$D)))))
    st <- setdiff(intersect(all.vars(e), stocks), names(solved))
    bad <- setdiff(st, names(drivers))
    if (length(bad)) sd_abort(sprintf("depends on %s, which has no steady ratio to a driver stock",
                                      comma(bad)))
    if (length(st) != 1L) sd_abort("not proportional to one driver stock")
    at <- function(s) eval(e, c(known(), stats::setNames(list(s), st)), baseenv()) / s
    if (!isTRUE(all.equal(at(1.7), at(3.7), tolerance = 1e-9)))
      sd_abort(sprintf("not proportional to %s", st))
    list(ratio = ysimplify(subst(e, stats::setNames(list(1), st))), D = st)
  }
  repeat {
    prog <- FALSE
    for (X in setdiff(grow, c(names(drivers), names(paths)))) {
      p <- try_(X, path_of(X))
      if (is.null(p)) next
      val <- eval(p$ratio, known(), baseenv()) * last[[p$D]]
      if (!ok(val, last[[X]])) { disagree(X, val); next }
      paths[[X]] <- p; none[[X]] <- NULL; prog <- TRUE
    }
    if (!prog) break
  }

  ## Display: solved names starred, products in paths as a middle dot.
  md <- if (isTRUE(l10n_info()[["UTF-8"]])) "\u00b7" else " * "
  stars <- function(s) { for (nm in names(solved)) s <- star(s, nm); s }
  dot <- function(e) {
    s <- fmt_expr(e)
    if (is.call(e) && deparse1_(e[[1]]) %in% c("+", "-")) s <- paste0("(", s, ")")
    stars(gsub("*", md, s, fixed = TRUE))
  }
  num <- function(x) format(x, digits = 4)
  pv <- vapply(paths, function(p) if (identical(p$ratio, 1)) p$D else
    paste0(dot(p$ratio), md, p$D), "")
  pr <- vapply(paths, function(p) fmt_expr(drivers[[p$D]]$rate), "")
  ord <- function(v) v[order(match(v, tab$variable))]
  nn <- ord(names(none) %||% character(0))
  list(
    level = data.frame(variable = names(solved) %||% character(0),
                       formula = vapply(solved, function(s) {
                         f <- vapply(s$roots %||% list(s$shown), fmt_expr, "")
                         if (length(f) > 1L) f[s$hit] <- paste(f[s$hit], "(reached)")
                         f <- paste(f, collapse = "  or  ")
                         if (length(s$excluded))
                           f <- sprintf("%s  (root%s %s excluded)", f,
                                        if (length(s$excluded) > 1L) "s" else "",
                                        paste(format(s$excluded, digits = 4), collapse = ", "))
                         stars(f)
                       }, ""),
                       row.names = NULL),
    growth = data.frame(
      variable = c(names(drivers), names(paths)) %||% character(0),
      path = c(rep(NA_character_, length(drivers)), unname(pv)),
      rate = c(vapply(drivers, function(d) fmt_expr(d$rate), ""), unname(pr)),
      row.names = NULL),
    none = data.frame(
      variable = nn, reason = unlist(none[nn], use.names = FALSE) %||% character(0),
      simulated = vapply(nn, function(v) {
        r <- tab[tab$variable == v, ]
        if (r$class == "growth steady") sprintf("simulated growth: %.3f", r$growth) else
          paste("simulated value:", num(r$value))
      }, "", USE.NAMES = FALSE),
      row.names = NULL),
    exprs = lapply(solved, `[[`, "expr"), laws = laws[intersect(names(solved), names(laws))],
    constants = consts, name = structure$meta$name
  )
}

#' @rdname sd_steady_state
#' @param x An `sd_steady_state` result.
#' @export
print.sd_steady_state <- function(x, derivation = FALSE, ...) {
  num <- function(v) vapply(v, function(z) format(z, digits = 4), "")
  heads <- c(stock = "STOCKS", flow = "FLOWS", aux = "AUX")
  for (tp in names(heads)) {
    r <- x[x$type == tp, ]
    if (!nrow(r)) next
    lev <- r$class == "level steady"
    val <- ifelse(lev, num(r$value), "--")
    gr <- ifelse(lev, "0", ifelse(is.na(r$growth), "--", sprintf("%.3f", r$growth)))
    w <- max(8L, nchar(r$variable)) + 3L
    wv <- max(10L, nchar(val) + 2L)
    cat(heads[[tp]], "\n", sep = "")
    cat(sprintf(paste0("%-", w, "s%-16s%-", wv, "s%s\n"), c("variable", r$variable),
                c("class", r$class), c("value", val), c("growth", gr)), sep = "")
    cat("\n")
  }
  dr <- attr(x, "drift")
  if (length(dr))
    cat(sprintf("Hint: %s still drift%s one way at the end of the run; a longer horizon (sim_spec(stop = )) may let %s settle.\n\n",
                comma(dr, 5L), if (length(dr) == 1L) "s" else "", if (length(dr) == 1L) "it" else "them"))
  cf <- attr(x, "closed_forms")
  if (is.character(cf)) {
    cat("CLOSED FORMS ", cf, "\n", sep = "")
    return(invisible(x))
  }
  cat("CLOSED FORMS\n")
  if (!nrow(cf$level) && !nrow(cf$growth) && !nrow(cf$none)) cat("  (no steady variables)\n")
  if (nrow(cf$level)) {
    cat("  Level-steady\n")
    nm <- paste0(cf$level$variable, "*")
    ln <- sprintf(paste0("    %-", max(nchar(nm)) + 1L, "s = %s\n"), nm, cf$level$formula)
    if (isTRUE(derivation)) {
      law <- vapply(cf$level$variable, function(v) {
        l <- cf$laws[[v]]
        if (is.null(l)) return("")
        a <- if (length(l$assume)) sprintf("      assuming %s%s\n",
          paste(names(l$assume), "=", l$assume, collapse = ", "),
          if (isTRUE(attr(l$assume, "auto"))) " (constant returns)" else "")
        paste0("    ", law_text(l, v), "\n", a)
      }, "")
      ln <- paste0(law, ln)
    }
    cat(ln, sep = "")
  }
  if (nrow(cf$growth)) {
    cat("  Growth-steady (rate g*, and path in terms of the driver stock)\n")
    g <- cf$growth
    cat(ifelse(is.na(g$path), sprintf("    g*(%s) = %s\n", g$variable, g$rate),
               sprintf("    %s = %s        g*(%s) = %s\n", g$variable, g$path, g$variable, g$rate)),
        sep = "")
  }
  if (nrow(cf$none)) {
    cat("  No closed form\n")
    cat(sprintf("    %s: %s  (%s)\n", cf$none$variable, cf$none$reason, cf$none$simulated), sep = "")
  }
  invisible(x)
}

## "dk/dt = s*k^alpha - (delta + n)*k" from a law's two sides.
law_text <- function(l, v) {
  par <- function(e) if (is.call(e) && deparse1_(e[[1]]) %in% c("+", "-")) call("(", e) else e
  rhs <- if (identical(l$neg, 0)) fmt_expr(l$pos) else
    if (identical(l$pos, 0)) paste0("-", fmt_expr(par(l$neg))) else
      paste(fmt_expr(l$pos), "-", fmt_expr(par(l$neg)))
  sprintf("d%s/dt = %s", v, rhs)
}

#' @rdname sd_steady_state
#' @param object An `sd_steady_state` result.
#' @param derivation For `print()`: also print each law of motion.
#' @param ... For `predict()`, constants to override, e.g. `s = 0.3`.
#' @export
predict.sd_steady_state <- function(object, ...) {
  cf <- attr(object, "closed_forms")
  if (is.character(cf)) sd_abort(paste("No closed forms to evaluate: they were", cf))
  ov <- list(...)
  bad <- setdiff(names(ov), names(cf$constants))
  if (length(ov) && (is.null(names(ov)) || any(!nzchar(names(ov)))))
    sd_abort("Name every constant to override, e.g. `predict(x, s = 0.3)`.")
  if (length(bad))
    sd_abort(sprintf("%s %s not a constant of the model.", comma(bad),
                     if (length(bad) > 1L) "are" else "is"))
  p <- utils::modifyList(cf$constants, ov)
  for (l in cf$laws) tryCatch(check_assume(l$assume, p), tidysd_error = function(err)
    sd_abort(sprintf("The closed forms assume %s, which does not hold at these constants.",
                     paste(names(l$assume), "=", l$assume, collapse = ", "))))
  for (v in names(cf$exprs)) {
    p[[v]] <- val <- eval(cf$exprs[[v]], p, baseenv())
    l <- cf$laws[[v]]
    if (is.null(l)) next
    ## Guard, as at your constants: the two sides of the law must meet at v* > 0.
    pv <- eval(l$P, p, baseenv()); mv <- eval(l$M, p, baseenv())
    if (!is.finite(val) || val <= 0 || !is.finite(pv) ||
        abs(pv - mv) > 1e-8 * max(1, abs(pv), abs(mv)))
      sd_abort(sprintf("No positive steady state for `%s` at these constants: %s* = %s gives %s, %s.",
                       v, v, fmt_expr(cf$exprs[[v]]), format(val),
                       if (is.finite(val) && val <= 0) "not positive" else
                         sprintf("where the two sides of d%s/dt do not meet", v)))
  }
  unlist(p[names(cf$exprs)])
}

#' Plot a steady state
#'
#' Sugar for [sd_phase()] on the model the steady state was computed from:
#' `autoplot(ss, x, y, ...)` is `autoplot(sd_phase(<model>, x, y, ...))`. With
#' `y` left out it draws the Solow diagram of `x`: the inflow and outflow sides
#' of its law of motion, computed numerically, crossing at its steady state
#' (`type = "line"` gives the phase line instead). `x` may be left out when
#' exactly one level-steady variable is a stock or a ratio of two stocks.
#' When a closed form was found (needs 'Ryacas') the two curves are labelled
#' with its law of motion, e.g. `s*k^alpha` and `(delta + n)*k`.
#'
#' @param object An `sd_steady_state` from [sd_steady_state()].
#' @param x,y,at,vary,range Passed to [sd_phase()].
#' @param type Passed to [autoplot.sd_phase()]; defaults to `"curves"` for one
#'   state when there are curves to draw.
#' @param var Old name for `x`.
#' @param ... Unused.
#' @return A `ggplot` object.
#' @examples
#' m <- sd_structure(stock("S"), flow("births", to = "S"), flow("harvest", from = "S"))
#' e <- sd_equations(births ~ r * S * (1 - S / C), harvest ~ h * S)
#' p <- sd_parameters(constant(r = .3, C = 1000, h = .1), initial(S = 10))
#' ss <- sd_steady_state(m, e, p, spec = sim_spec(0, 300, .25))
#' autoplot(ss)
#' autoplot(ss, type = "line")
#' @method autoplot sd_steady_state
#' @export
autoplot.sd_steady_state <- function(object, x = NULL, y = NULL, type = NULL, range = NULL,
                                     at = NULL, vary = NULL, var = NULL, ...) {
  m <- attr(object, "model")
  if (is.null(m)) sd_abort("This steady state does not carry its model; recompute it with `sd_steady_state()`.")
  x <- x %||% var
  if (is.null(x)) {
    stocks <- struct_names(m$structure, "stock")
    consts <- Filter(function(v) is.numeric(v) && length(v) == 1L, m$parameters$constants)
    lev <- object$variable[object$class == "level steady" & !grepl("[", object$variable, fixed = TRUE)]
    ok <- Filter(function(v) v %in% stocks || !is.null(ratio_parts(as.name(v), m$equations$eqns, stocks, consts)), lev)
    if (length(ok) != 1L)
      sd_abort(if (length(ok)) sprintf("Pick one with `x`: %s.", comma(ok)) else
        "No level-steady variable is a stock or a ratio of two stocks; pick one with `x`.",
        i = if (!length(ok)) "Define a ratio as an aux to draw it, e.g. `aux(\"k\")` with `k ~ K/L`.")
    x <- ok
  }
  ph <- sd_phase(m$structure, m$equations, m$parameters, x = x, y = y, at = at, vary = vary,
                 range = range, spec = m$spec)
  ## The symbolic law, when there is one, names the two curves.
  l <- if (is.list(attr(object, "closed_forms"))) attr(object, "closed_forms")$laws[[x]]
  if (is.null(y) && !is.null(l) && !identical(l$pos, 0) && !identical(l$neg, 0) &&
      nlevels(ph$curves$curve) == 2L)
    levels(ph$curves$curve) <- c(fmt_expr(l$pos), fmt_expr(l$neg))
  if (is.null(type) && ph$dim == 1L) type <- if (nrow(ph$curves)) "curves" else "line"
  autoplot(ph, type = type)
}
