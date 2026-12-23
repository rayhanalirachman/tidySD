#' Phase diagrams and equilibria, computed numerically from the model
#'
#' Evaluates the model's equations at fixed points of its state space (no
#' simulation in between) and returns what a phase diagram is made of: curves,
#' the vector field, nullclines, equilibria with their stability, and saddle
#' paths. Everything is numeric, so any functional form works.
#'
#' **One state** (`y` omitted or a set of expressions). `x` is a stock, an aux
#' or an expression over stocks. The phase line is `d(x)` against `x`;
#' equilibria are where it changes sign (refined with [stats::uniroot()]),
#' stable when its slope there is negative. For a stock, or a ratio
#' `N / D^e` of two stocks (`k ~ K/L`, `a ~ A/L^(lambda/(1 - phi))`), the
#' default curves are the inflow and outflow sides of that law of motion,
#' `in = inflows(N)/D^e` and `out = outflows(N)/D^e + e*x*growth(D)`, which
#' cross at the equilibria (the Solow diagram). Give `y` to draw your own
#' expressions against `x` instead.
#'
#' **Ratio axes.** When `x` is not a stock, each value of `x` is reached by
#' changing the stock `vary` (by default the first stock in `x`'s definition)
#' with the other stocks held at `at`. That is a slice of the state space: the
#' curves are recomputed with the held stocks scaled by 1.13 and a warning is
#' raised when they move (the ratio's law of motion is not homogeneous, e.g.
#' Solow without constant returns).
#'
#' **Two states** (`x` and `y` both stocks). Equilibria by Newton's method
#' from a grid of starts (deduplicated), typed from the eigenvalues of the
#' numerical Jacobian: stable/unstable node or spiral, saddle, or centre
#' (eigenvalues on the imaginary axis, where the linearisation is
#' inconclusive). Nullclines are the zero contours of `dx/dt` and `dy/dt` on a
#' grid. For each saddle the stable manifold (the saddle path) is integrated
#' backwards with 'deSolve' from both sides of the equilibrium along the
#' stable eigenvector until it leaves the plot window. Other stocks are held
#' at `at` (a slice, with the same homogeneity warning; saddle paths are then
#' not drawn).
#'
#' **Expression grammar.** `y` entries are R expressions over the model's
#' names. Inside them `d(X)` is dX/dt at that point of the state space (exact
#' for a stock; for anything else a central finite difference along the
#' vector field) and `growth(X)` is `d(X)/X`. This is the static counterpart
#' of `growth()` in [autoplot.sd_result()], which differentiates a simulated
#' series in time.
#'
#' Equations are evaluated at the end time of the run over `spec` (this only
#' matters for models with time-varying inputs). Built-ins that carry hidden
#' state (`delayN()`, `smoothN()`, `forecast()`, `delay_fixed()`,
#' `previous()`) have no meaning at a fixed point and are an error, as are
#' subscripted stocks.
#'
#' @inheritParams simulate
#' @param x The horizontal axis: a stock, an aux, or an expression over them.
#' @param y `NULL` (the phase line and in/out curves of `x`), a second stock
#'   (a two-state phase portrait), or a character vector of expressions drawn
#'   against `x`.
#' @param at Named values for the stocks not on an axis. Defaults to their
#'   values at the end of a simulation over `spec`.
#' @param vary For a ratio axis: the stock changed to move along `x`.
#' @param range The axis range: `c(from, to)` for one state; for two,
#'   `list(c(from, to), c(from, to))`. By default from 0 to twice the largest
#'   stable equilibrium (one state) or twice the interior equilibrium (two).
#' @param paths For two states: a data frame of starting points (columns
#'   `x0`, `y0`, or the first two) for forward trajectories.
#' @return An `sd_phase` object. Use `as.data.frame(x, what = )` for its
#'   parts as tibbles:
#'   * `"curves"`: `x`, `curve`, `value` (one state);
#'   * `"field"`: `x`, `dx` (one state) or `x`, `y`, `dx`, `dy` (two);
#'   * `"nullclines"`: `nullcline`, `piece`, `x`, `y`;
#'   * `"equilibria"`: `x`, `y`, `type`, `stable`, `eigenvalues` (a list);
#'   * `"paths"`: `path`, `kind` (`"saddle path"` or `"trajectory"`), `time`,
#'     `x`, `y`.
#' @examples
#' m <- sd_structure(stock("K"), stock("L"), flow("pop.growth", to = "L"),
#'   flow("investment", to = "K"), flow("depreciation", from = "K"),
#'   aux("Y"), aux("k"))
#' e <- sd_equations(Y ~ K^alpha * L^(1 - alpha), investment ~ s * Y,
#'   depreciation ~ delta * K, pop.growth ~ n * L, k ~ K / L)
#' p <- sd_parameters(constant(alpha = .5, s = .2, delta = .05, n = .02),
#'   initial(K = 100, L = 100))
#' ph <- sd_phase(m, e, p, x = "k", spec = sim_spec(0, 500, .25))
#' ph
#' autoplot(ph)                    # the phase line dk/dt against k
#' autoplot(ph, type = "curves")   # the Solow diagram
#' as.data.frame(ph, what = "equilibria")
#' @export
sd_phase <- function(structure, equations, parameters, x, y = NULL, at = NULL, vary = NULL,
                     range = NULL, spec = sim_spec(), paths = NULL) {
  bm <- sd_bind(structure, equations, parameters, spec)
  if (length(bm$stateful) || any(vapply(bm$stocks, `[[`, NA, "internal")))
    sd_abort("`sd_phase()` can't use a model with delay, smooth, forecast or `previous()` built-ins.",
             i = "They carry hidden state (internal stocks or queues) that has no meaning at a fixed point of the state space.")
  stocks <- bm$explicit_stocks
  if (any(vapply(bm$stocks[stocks], `[[`, 0L, "len") != 1L))
    sd_abort("`sd_phase()` does not support subscripted stocks.")
  if (!is.character(x) || length(x) != 1L) sd_abort("`x` must be one name or expression.")
  y <- if (is.null(y)) NULL else unlist(y)

  ## The run gives the initial and end-of-run states and the evaluation time.
  run <- tryCatch(sd_run(bm), error = function(err)
    sd_abort("The simulation over `spec` failed, so there is no default state.",
             x = conditionMessage(err), i = "Pass `at =` and `range =`."))
  S <- do.call(cbind, lapply(stocks, function(s) run_values(run, s)[, 1]))
  colnames(S) <- stocks
  fin <- which(apply(is.finite(S), 1L, all))
  if (!length(fin)) sd_abort("The simulation over `spec` has no finite state.")
  s0 <- S[1L, ]; s1 <- S[max(fin), ]; tt <- run$time[max(fin)]
  base <- s1
  if (length(at)) {
    at <- unlist(at)
    bad <- setdiff(names(at), stocks)
    if (is.null(names(at)) || length(bad))
      sd_abort(sprintf("`at` must name stocks; not a stock: %s.", comma(bad %||% "(unnamed)")))
    base[names(at)] <- at
  }
  eng <- phase_engine(bm, tt)
  consts <- Filter(function(v) is.numeric(v) && length(v) == 1L, bm$constants)

  two <- length(y) == 1L && x %in% stocks && y %in% stocks
  if (two) {
    if (x == y) sd_abort("`x` and `y` must be different stocks.")
    out <- phase_2d(eng, x, y, base, S[fin, , drop = FALSE], range, paths, spec)
  } else {
    if (!is.null(paths)) sd_abort("`paths` needs two states: `x` and `y` both stocks.")
    out <- phase_1d(eng, bm, structure, equations, consts, x, y, base, s0, s1, vary, range)
  }
  out$name <- structure$meta$name
  out$t <- tt
  structure(out, class = "sd_phase")
}

## ---- the static evaluator ----------------------------------------------------

## A function of a state vector giving every node value and dState/dt, with
## the run environment set up once (as in sd_run(), without the integrator).
phase_engine <- function(bm, t) {
  env <- make_run_env(bm, make_state_store(list()))
  env$t <- t
  st <- bm$explicit_stocks
  nodes <- bm$eval_order
  th <- function(ex) eval(call("function", NULL, ex), env)
  nf <- lapply(bm$node_expr[nodes], th)
  df <- lapply(bm$deriv[st], th)
  at <- function(s) {
    for (i in seq_along(st)) env[[st[i]]] <- s[[i]]
    v <- numeric(length(nodes))
    for (i in seq_along(nodes)) {
      r <- as.numeric(nf[[i]]())
      env[[nodes[i]]] <- r
      v[i] <- r[1L]
    }
    list(v = c(stats::setNames(as.numeric(s), st), stats::setNames(v, nodes)),
         f = stats::setNames(vapply(df, function(g) as.numeric(g())[1L], 0), st))
  }
  safe <- function(s) tryCatch(suppressWarnings(at(s)), error = function(err) {
    nn <- c(st, nodes)
    list(v = stats::setNames(rep(NA_real_, length(nn)), nn),
         f = stats::setNames(rep(NA_real_, length(st)), st))
  })
  ptr <- rust(td_engine, rust_model(bm))$ptr      # NULL: not covered (see engine.R)
  fast <- function(s) {
    r <- if (!is.null(ptr)) drop(rust(td_static, ptr, t, matrix(as.numeric(s), 1L)[, match(bm$stock_names, st), drop = FALSE]))
    if (is.null(r) || anyNA(r)) return(safe(s))
    names(r) <- c(nodes, bm$stock_names)
    list(v = c(stats::setNames(as.numeric(s), st), r[nodes]), f = r[length(nodes) + match(st, bm$stock_names)])
  }
  list(at = fast, stocks = st, names = c(st, nodes), t = t,
       env = parent.env(env), constants = names(bm$constants))
}

## Values at state `s` and at s +- h*f(s), for d() along the vector field.
probe <- function(eng, s) {
  a <- eng$at(s)
  f <- a$f
  sc <- pmax(abs(s), 1e-6 * max(abs(s), na.rm = TRUE), 1e-12)
  r <- abs(f) / sc
  r <- r[is.finite(r) & r > 0]
  h <- if (length(r)) 1e-6 / max(r) else 1
  list(v = a$v, f = f, h = h, vp = eng$at(s + h * f)$v, vm = eng$at(s - h * f)$v)
}

stack_probes <- function(P) {
  m <- function(k) do.call(rbind, lapply(P, `[[`, k))
  list(V = m("v"), VP = m("vp"), VM = m("vm"), F = m("f"),
       h = vapply(P, `[[`, 0, "h"))
}

parse_phase_expr <- function(e, eng) {
  p <- tryCatch(str2lang(e), error = function(err)
    sd_abort(sprintf("Can't parse `%s` as an R expression.", e), x = conditionMessage(err)))
  bad <- setdiff(all.vars(p), c(eng$names, eng$constants, "t"))
  if (length(bad)) sd_abort(sprintf("Unknown variable %s in `%s`.", comma(bad), e),
                            i = paste("Available:", comma(eng$names, 50L)))
  p
}

## Evaluate parsed expressions over the probed points, with the static d()
## and growth().
static_eval <- function(exprs, tab, eng) {
  cols <- function(M) c(stats::setNames(lapply(seq_len(ncol(M)), function(j) M[, j]), colnames(M)),
                        list(t = eng$t))
  cur <- cols(tab$V); fwd <- cols(tab$VP); bwd <- cols(tab$VM)
  env <- new.env(parent = eng$env)
  env$d <- function(X) {
    e <- substitute(X)
    if (is.symbol(e) && as.character(e) %in% eng$stocks) return(tab$F[, as.character(e)])
    (eval(e, fwd, env) - eval(e, bwd, env)) / (2 * tab$h)
  }
  env$growth <- function(X) {
    e <- substitute(X)
    eval(call("/", call("d", e), e), cur, env)
  }
  lapply(exprs, function(p) rep_len(as.numeric(eval(p, cur, env)), nrow(tab$V)))
}

## Stocks behind an expression, in order of appearance through the auxes.
stock_deps <- function(e, bm, seen = character(0)) {
  out <- character(0)
  for (v in all.vars(e)) {
    if (v %in% bm$explicit_stocks) out <- c(out, v)
    else if (v %in% names(bm$node_expr) && !v %in% seen)
      out <- c(out, stock_deps(bm$node_expr[[v]], bm, c(seen, v)))
  }
  unique(out)
}

## x as N / D^e over two stocks (exponent from constants), else NULL.
ratio_parts <- function(e, eq, stocks, consts) {
  strip <- function(z) { while (is.call(z) && identical(z[[1]], as.name("("))) z <- z[[2]]; z }
  e <- strip(tryCatch(inline(e, eq, c(stocks, names(consts)), stocks),
                      tidysd_error = function(err) NULL))
  if (!is.call(e) || !identical(e[[1]], as.name("/")) || length(e) != 3L) return(NULL)
  N <- strip(e[[2]]); D <- strip(e[[3]]); ex <- 1
  if (is.call(D) && identical(D[[1]], as.name("^"))) { ex <- strip(D[[3]]); D <- strip(D[[2]]) }
  if (!is.symbol(N) || !is.symbol(D)) return(NULL)
  N <- as.character(N); D <- as.character(D)
  if (!all(c(N, D) %in% stocks) || N == D) return(NULL)
  ev <- tryCatch(eval(ex, consts, baseenv()), error = function(err) NA_real_)
  if (length(ev) != 1L || !is.finite(ev)) return(NULL)
  list(N = N, D = D, e = ev, etext = deparse1_(ex))
}

## ---- one state ---------------------------------------------------------------

phase_1d <- function(eng, bm, structure, equations, consts, x, y, base, s0, s1, vary, range) {
  stocks <- eng$stocks
  xp <- parse_phase_expr(x, eng)
  xstock <- x %in% stocks
  nd <- NULL
  if (xstock) {
    if (!is.null(vary)) sd_abort("`vary` is for a ratio axis; `x` is a stock.")
    vary <- x
  } else {
    def <- if (x %in% names(bm$node_expr)) bm$node_expr[[x]] else xp
    deps <- stock_deps(def, bm)
    if (!length(deps)) sd_abort(sprintf("`%s` does not depend on any stock.", x))
    vary <- vary %||% deps[1]
    if (!vary %in% deps)
      sd_abort(sprintf("`vary` must be a stock that `%s` depends on: %s.", x, comma(deps)))
    nd <- ratio_parts(if (x %in% names(bm$node_expr)) as.name(x) else xp,
                      equations$eqns, stocks, consts)
  }
  held <- setdiff(stocks, vary)
  xval <- function(s) as.numeric(eval(xp, as.list(eng$at(s)$v), eng$env))[1L]

  ## The state at which x takes the value xv.
  state_of <- function(xv, b) {
    s <- b
    if (xstock) { s[[x]] <- xv; return(s) }
    if (!is.null(nd) && vary == nd$N) { s[[vary]] <- xv * s[[nd$D]]^nd$e; return(s) }
    g <- function(v) { s[[vary]] <- v; xval(s) - xv }
    if (isTRUE(g(0) == 0)) { s[[vary]] <- 0; return(s) }
    v0 <- abs(b[[vary]]); if (!is.finite(v0) || v0 == 0) v0 <- 1
    s[[vary]] <- tryCatch(suppressWarnings(stats::uniroot(
      g, c(0.5, 1.5) * v0, extendInt = "yes", tol = 1e-12 * v0, maxiter = 2000)$root),
      error = function(err) NA_real_)
    s
  }

  ## The two sides of the law of motion, as expressions of the static grammar.
  io <- NULL
  if (xstock || !is.null(nd)) {
    N <- if (xstock) x else nd$N
    f <- flows_of(structure, N)
    sum_ <- function(v) if (length(v) > 1L) sprintf("(%s)", paste(v, collapse = " + ")) else v
    if (xstock) {
      io <- c(if (length(f$ins)) paste(f$ins, collapse = " + ") else "0",
              if (length(f$outs)) paste(f$outs, collapse = " + ") else "0")
    } else {
      par <- function(s) if (grepl("^[[:alnum:]._]+$", s)) s else sprintf("(%s)", s)
      Dp <- if (nd$e == 1) nd$D else sprintf("%s^%s", nd$D, par(nd$etext))
      xe <- if (nd$e == 1) par(x) else sprintf("%s*%s", par(nd$etext), par(x))
      io <- c(if (length(f$ins)) sprintf("%s/%s", sum_(f$ins), Dp) else "0",
              paste(c(if (length(f$outs)) sprintf("%s/%s", sum_(f$outs), Dp),
                      sprintf("%s*growth(%s)", xe, nd$D)), collapse = " + "))
    }
  }
  net_txt <- if (!is.null(io) && !xstock) sprintf("(%s) - (%s)", io[1], io[2]) else
    sprintf("d(%s)", if (xstock) x else sprintf("(%s)", x))
  curve_txt <- y %||% io
  net_p <- parse_phase_expr(net_txt, eng)
  curve_p <- lapply(curve_txt, parse_phase_expr, eng = eng)

  ## Everything along a grid of x values, with the held stocks at `b`.
  along <- function(grid, b, what = c(list(net_p), curve_p)) {
    tab <- stack_probes(lapply(grid, function(xv) probe(eng, state_of(xv, b))))
    suppressWarnings(static_eval(what, tab, eng))
  }
  netf <- function(xv) along(xv, base, list(net_p))[[1]]

  if (is.null(range)) {
    xs <- c(xval(s0), xval(s1))
    m <- max(abs(xs[is.finite(xs)]), 0)
    if (m == 0) m <- 1
    lo <- if (any(xs < 0, na.rm = TRUE)) -4 * m else 0
    sg <- seq(lo, 4 * m, length.out = 401)
    eq0 <- roots_1d(sg, along(sg, base, list(net_p))[[1]], netf)
    st <- eq0$x[eq0$stable & eq0$x > 0]
    range <- if (length(st)) c(lo / 2, 2 * max(st)) else c(lo / 2, 2 * m)
  }
  if (!is.numeric(range) || length(range) != 2L || !(range[2] > range[1]))
    sd_abort("`range` must be c(from, to) with from < to.")
  grid <- seq(range[1], range[2], length.out = 201)
  vals <- along(grid, base)
  eq <- roots_1d(grid, vals[[1]], netf)

  ## Does the picture depend on the held stocks?
  homog <- NA
  if (length(held)) {
    b2 <- base; b2[held] <- b2[held] * 1.13
    v2 <- along(grid, b2)
    homog <- all(mapply(same_curve, vals, v2))
    if (!homog)
      sd_warn(sprintf("The curves of `%s` move when the held %s change%s: this is a slice at %s, not a self-contained phase line.",
                      x, if (length(held) > 1L) "stocks" else "stock", if (length(held) > 1L) "" else "s",
                      held_text(base[held])),
              i = "Its law of motion is not homogeneous in the held stocks (e.g. no constant returns).")
  }

  curves <- if (length(curve_txt)) tibble::tibble(
    x = rep(grid, length(curve_txt)),
    curve = factor(rep(curve_txt, each = length(grid)), levels = unique(curve_txt)),
    value = unlist(vals[-1], use.names = FALSE)) else
      tibble::tibble(x = numeric(0), curve = factor(character(0)), value = numeric(0))
  ## Curve values at each equilibrium, for the dot on the curves view.
  eq$at <- lapply(eq$x, function(xv) if (length(curve_p)) unlist(along(xv, base, curve_p)))

  list(dim = 1L, x = x, y = y, user_y = !is.null(y), range = range,
       curves = curves,
       field = tibble::tibble(x = grid, dx = vals[[1]]),
       nullclines = tibble::tibble(nullcline = character(0), piece = integer(0),
                                   x = numeric(0), y = numeric(0)),
       equilibria = tibble::tibble(x = eq$x, y = rep(NA_real_, length(eq$x)), type = eq$type,
                                   stable = eq$stable, eigenvalues = as.list(eq$slope)),
       eq_curve = eq$at,
       paths = empty_paths(),
       slice = list(vary = if (!xstock) vary, held = base[held], homogeneous = homog),
       net = net_txt, arrows = phase_arrows(grid, vals[[1]], eq$x, range))
}

## Sign changes (and exact zeros) of `f` on `grid`, refined; stability by slope.
roots_1d <- function(grid, f, netf) {
  ok <- is.finite(f)
  i <- which(ok[-length(f)] & ok[-1] & f[-length(f)] * f[-1] < 0)
  r <- c(grid[ok & f == 0], vapply(i, function(j) stats::uniroot(
    netf, grid[j + 0:1], f.lower = f[j], f.upper = f[j + 1],
    tol = 1e-14 * max(1, abs(grid[j + 1])), maxiter = 2000)$root, 0))
  r <- sort(unique(r))
  w <- diff(range(grid))
  slope <- vapply(r, function(z) {
    h <- 1e-6 * max(abs(z), 1e-3 * w)
    d <- if (z - h >= min(grid)) (netf(z + h) - netf(z - h)) / (2 * h) else NA_real_
    if (!is.finite(d)) d <- (netf(z + h) - netf(z)) / h
    d
  }, 0)
  sc <- max(abs(f[ok]), 0) / w
  type <- ifelse(is.na(slope), "unknown",
                 ifelse(abs(slope) <= 1e-9 * max(sc, 1e-300), "non-hyperbolic (linearisation inconclusive)",
                        ifelse(slope < 0, "stable", "unstable")))
  list(x = r, slope = slope, type = type, stable = type == "stable")
}

same_curve <- function(a, b) {
  ok <- is.finite(a) & is.finite(b)
  s <- max(abs(c(a[ok], b[ok])), 0)
  ## relative, with a floor for points near zero (finite-difference noise)
  all(abs(a[ok] - b[ok]) <= 1e-6 * pmax(abs(a[ok]), abs(b[ok])) + 1e-8 * s)
}

held_text <- function(h) paste(names(h), "=", format(signif(h, 4)), collapse = ", ")

## Arrows on the axis between equilibria, pointing the way x moves.
phase_arrows <- function(grid, f, eq, range) {
  br <- sort(unique(c(range, eq[eq > range[1] & eq < range[2]])))
  w <- diff(range)
  out <- lapply(seq_len(length(br) - 1L), function(i) {
    m <- (br[i] + br[i + 1]) / 2
    s <- sign(stats::approx(grid, f, m)$y)
    len <- min(0.4 * (br[i + 1] - br[i]), 0.08 * w)
    if (!is.finite(s) || s == 0) return(NULL)
    data.frame(x = m - s * len / 2, xend = m + s * len / 2)
  })
  do.call(rbind, out) %||% data.frame(x = numeric(0), xend = numeric(0))
}

empty_paths <- function() tibble::tibble(path = integer(0), kind = character(0), time = numeric(0),
                                         x = numeric(0), y = numeric(0))

## ---- two states --------------------------------------------------------------

phase_2d <- function(eng, x, y, base, S, range, paths, spec) {
  xy <- c(x, y)
  held <- setdiff(eng$stocks, xy)
  F2 <- function(z, b = base) { s <- b; s[xy] <- z; unname(eng$at(s)$f[xy]) }

  ## Equilibria: Newton from grids of starts spanning the initial state, the
  ## end state and the whole run.
  s0 <- S[1L, ]; s1 <- S[nrow(S), ]
  box0 <- function(s) { m <- abs(s[xy]); m[!is.finite(m) | m == 0] <- 1; m }
  boxes <- unique(list(4 * box0(s0), 4 * box0(s1), 2 * box0(apply(abs(S), 2L, max))))
  starts <- list(s0[xy], s1[xy])
  for (m in boxes)
    for (a in seq(0.05, 0.95, length.out = 5)) for (b in seq(0.05, 0.95, length.out = 5))
      starts <- c(starts, list(c(a, b) * m))
  starts <- Filter(function(z) all(is.finite(z)), starts)
  Fs <- do.call(rbind, lapply(starts, F2))
  sc <- apply(abs(Fs), 2L, function(v) max(v[is.finite(v)], 0))
  sc[sc == 0] <- 1
  wid <- do.call(pmax, boxes)
  jac <- function(z) {
    h <- 1e-6 * pmax(abs(z), 1e-3 * wid)
    cbind((F2(z + c(h[1], 0)) - F2(z - c(h[1], 0))) / (2 * h[1]),
          (F2(z + c(0, h[2])) - F2(z - c(0, h[2]))) / (2 * h[2]))
  }
  newton <- function(z) {
    for (it in 1:100) {
      Fz <- F2(z)
      if (!all(is.finite(Fz))) return(NULL)
      if (max(abs(Fz) / sc) < 1e-13) break
      dz <- tryCatch(solve(jac(z), -Fz), error = function(err) NULL)
      if (is.null(dz) || !all(is.finite(dz))) return(NULL)
      lam <- 1
      repeat {
        zn <- z + lam * dz; Fn <- F2(zn)
        if (all(is.finite(Fn)) && sum((Fn / sc)^2) < sum((Fz / sc)^2)) break
        lam <- lam / 2
        if (lam < 1e-6) break
      }
      if (lam < 1e-6) break
      z <- zn
    }
    Fz <- F2(z)
    if (all(is.finite(Fz)) && max(abs(Fz) / sc) < 1e-9) ifelse(abs(z) < 1e-9 * wid, 0, z)
  }
  eqs <- list()
  for (z in starts) {
    r <- newton(z)
    if (is.null(r)) next
    if (!any(vapply(eqs, function(e) all(abs(e - r) <= 1e-6 * wid), NA))) eqs <- c(eqs, list(r))
  }
  eqs <- eqs[order(vapply(eqs, `[`, 0, 1L), vapply(eqs, `[`, 0, 2L))]
  J <- lapply(eqs, jac)
  ev <- lapply(J, function(j) { v <- eigen(j, only.values = TRUE)$values; if (all(Im(v) == 0)) Re(v) else v })
  ty <- vapply(ev, eq_type, "")
  equilibria <- tibble::tibble(x = vapply(eqs, `[`, 0, 1L), y = vapply(eqs, `[`, 0, 2L),
                               type = ty, stable = startsWith(ty, "stable"), eigenvalues = ev)

  if (is.null(range)) {
    inner <- Filter(function(z) all(z > 1e-9 * wid), eqs)
    range <- if (length(inner)) {
      m <- 2 * apply(do.call(rbind, inner), 2L, max); list(c(0, m[1]), c(0, m[2]))
    } else list(c(0, wid[1]), c(0, wid[2]))
  }
  if (is.numeric(range) && length(range) == 4L) range <- list(range[1:2], range[3:4])
  if (!is.list(range) || length(range) != 2L ||
      !all(vapply(range, function(r) is.numeric(r) && length(r) == 2L && r[2] > r[1], NA)))
    sd_abort("For two states `range` must be list(c(from, to), c(from, to)).")
  rx <- range[[1]]; ry <- range[[2]]
  w2 <- c(diff(rx), diff(ry))

  ## Field and nullclines on cell-centred grids: never exactly on an axis,
  ## where the trivial nullclines (k = 0, c = 0) lie and some laws are 0/0.
  cc <- function(r, n) seq(r[1], r[2], length.out = n + 1L)[-1L] - diff(r) / (2 * n)
  grid_f <- function(n, b = base) {
    g <- expand.grid(x = cc(rx, n), y = cc(ry, n))
    f <- do.call(rbind, lapply(seq_len(nrow(g)), function(i) F2(c(g$x[i], g$y[i]), b)))
    f[!is.finite(f)] <- NA
    tibble::tibble(x = g$x, y = g$y, dx = f[, 1], dy = f[, 2])
  }
  field <- grid_f(21)
  nc <- grid_f(101)
  gx <- unique(nc$x); gy <- unique(nc$y)
  lines_of <- function(z, lab) {
    cl <- grDevices::contourLines(gx, gy, matrix(z, length(gx)), levels = 0)
    do.call(rbind, lapply(seq_along(cl), function(i)
      tibble::tibble(nullcline = lab, piece = i, x = cl[[i]]$x, y = cl[[i]]$y)))
  }
  labs <- sprintf("d%s/dt = 0", xy)
  nullclines <- rbind(lines_of(nc$dx, labs[1]), lines_of(nc$dy, labs[2]))
  if (is.null(nullclines))
    nullclines <- tibble::tibble(nullcline = character(0), piece = integer(0), x = numeric(0), y = numeric(0))

  homog <- NA
  if (length(held)) {
    homog <- isTRUE(same_curve(c(field$dx, field$dy), {
      b2 <- base; b2[held] <- b2[held] * 1.13
      f2 <- grid_f(21, b2); c(f2$dx, f2$dy) }))
    if (!homog)
      sd_warn(sprintf("The vector field of (%s, %s) moves when the held %s change: this is a slice at %s.",
                      x, y, if (length(held) > 1L) "stocks" else "stock", held_text(base[held])),
              i = "Equilibria and nullclines hold only for those values; no saddle paths are drawn.")
  }

  ## Saddle paths (backwards from the saddle) and forward trajectories.
  lo <- c(rx[1], ry[1]) - 0.02 * w2; hi <- c(rx[2], ry[2]) + 0.02 * w2
  inside <- function(z) all(z >= lo & z <= hi)
  integrate <- function(z0, dir, tmax) {
    fn <- function(t, z, p) { f <- dir * F2(z); f[!is.finite(f)] <- 0; list(f) }
    rt <- function(t, z, p) c(z - lo, hi - z)
    o <- tryCatch(suppressWarnings(deSolve::lsoda(z0, seq(0, tmax, length.out = 1000), fn, NULL,
                                                  rootfunc = rt)), error = function(err) NULL)
    if (is.null(o)) return(NULL)
    o <- o[stats::complete.cases(o[, 1:3]), 1:3, drop = FALSE]
    data.frame(time = dir * o[, 1], x = o[, 2], y = o[, 3])
  }
  pl <- list()
  if (!length(held)) for (i in which(ty == "saddle")) {
    z <- eqs[[i]]
    if (!inside(z)) next
    E <- eigen(J[[i]])
    k <- which(Re(E$values) < 0)[1]
    u <- Re(E$vectors[, k]) / w2; u <- u / sqrt(sum(u^2))
    for (sg in c(-1, 1)) {
      tr <- integrate(z + sg * 1e-4 * u * w2, -1, 40 / abs(Re(E$values[k])))
      if (!is.null(tr)) pl <- c(pl, list(cbind(tr[rev(seq_len(nrow(tr))), ], kind = "saddle path")))
    }
  }
  if (!is.null(paths)) {
    paths <- as.data.frame(paths)
    if (all(c("x0", "y0") %in% names(paths))) paths <- paths[c("x0", "y0")]
    if (ncol(paths) < 2L) sd_abort("`paths` needs two columns of starting points (x0, y0).")
    for (i in seq_len(nrow(paths))) {
      tr <- integrate(as.numeric(paths[i, 1:2]), 1, spec$stop - spec$start)
      if (!is.null(tr)) pl <- c(pl, list(cbind(tr, kind = "trajectory")))
    }
  }
  pt <- if (length(pl)) {
    d <- do.call(rbind, Map(function(p, i) cbind(path = i, p), pl, seq_along(pl)))
    tibble::tibble(path = as.integer(d$path), kind = as.character(d$kind), time = d$time, x = d$x, y = d$y)
  } else empty_paths()

  list(dim = 2L, x = x, y = y, user_y = TRUE, range = list(rx, ry), curves = NULL,
       field = field, nullclines = nullclines, equilibria = equilibria, paths = pt,
       slice = list(vary = NULL, held = base[held], homogeneous = homog))
}

## Equilibrium type from the eigenvalues of the Jacobian.
eq_type <- function(ev) {
  if (!all(is.finite(ev))) return("unknown")
  re <- Re(ev); im <- Im(ev)
  tol <- 1e-6 * max(Mod(ev), 1e-12)
  spiral <- any(abs(im) > tol)
  if (any(re > tol) && any(re < -tol)) return("saddle")
  if (all(re < -tol)) return(if (spiral) "stable spiral" else "stable node")
  if (all(re > tol)) return(if (spiral) "unstable spiral" else "unstable node")
  if (spiral) "centre (linearisation inconclusive)" else "non-hyperbolic (linearisation inconclusive)"
}

## ---- methods -----------------------------------------------------------------

#' @rdname sd_phase
#' @param row.names,optional Unused.
#' @param what Which part: `"curves"`, `"field"`, `"nullclines"`,
#'   `"equilibria"` or `"paths"`.
#' @export
as.data.frame.sd_phase <- function(x, row.names = NULL, optional = FALSE,
                                   what = c("curves", "field", "nullclines", "equilibria", "paths"),
                                   ...) {
  what <- match.arg(what)
  x[[what]] %||% tibble::tibble(x = numeric(0), curve = factor(character(0)), value = numeric(0))
}

#' @rdname sd_phase
#' @export
print.sd_phase <- function(x, ...) {
  ax <- if (x$dim == 2L) sprintf("%s and %s", x$x, x$y) else
    sprintf("%s, %s", x$x, if (x$user_y) paste("against", comma(x$y)) else "phase line")
  cat(sprintf("<sd_phase> %s%s\n", if (!is.null(x$name)) paste0(x$name, ": ") else "", ax))
  sl <- x$slice
  if (length(sl$held)) {
    cat(sprintf("  slice: %sheld at %s (t = %s)\n",
                if (!is.null(sl$vary)) sprintf("%s varied, ", sl$vary) else "",
                held_text(sl$held), format(x$t)))
    cat(if (isTRUE(sl$homogeneous)) "  homogeneous: the picture does not depend on the held values\n" else
      "  NOT homogeneous: the picture is for these held values only\n")
  }
  e <- x$equilibria
  if (!nrow(e)) { cat("  no equilibria in range\n"); return(invisible(x)) }
  num <- function(v) format(signif(v, 4))
  evs <- vapply(e$eigenvalues, function(v) paste(format(signif(v, 3)), collapse = ", "), "")
  tab <- data.frame(x = num(e$x), check.names = FALSE)
  names(tab) <- x$x
  if (x$dim == 2L) tab[[x$y]] <- num(e$y)
  tab$type <- e$type
  tab[[if (x$dim == 2L) "eigenvalues" else "slope"]] <- evs
  cat("equilibria\n")
  print(tab, row.names = FALSE, right = FALSE)
  invisible(x)
}

#' Plot a phase diagram
#'
#' Default layers for an [sd_phase()] object, built from the same tibbles
#' `as.data.frame(x, what = )` returns, so you can draw your own instead.
#'
#' * `"line"` (one state, `y` omitted): `d(x)` against `x`, equilibria as dots
#'   (filled: stable, open: unstable) and arrows on the axis showing which way
#'   `x` moves;
#' * `"curves"` (one state): the curves against `x` (your `y`, or the in/out
#'   sides of the law of motion) with each equilibrium where they meet marked,
#'   dashed guides and a `x* = ` label;
#' * `"portrait"` (two states): nullclines, the vector field, equilibria
#'   labelled by type, saddle paths and any trajectories.
#'
#' A slice whose picture depends on the held stocks says so in the subtitle.
#'
#' @param object An `sd_phase` object.
#' @param type `"line"`, `"curves"` or `"portrait"`; by default `"curves"`
#'   when `y` was given, `"line"` when not, `"portrait"` for two states.
#' @param ... Unused.
#' @return A `ggplot` object.
#' @method autoplot sd_phase
#' @export
autoplot.sd_phase <- function(object, type = NULL, ...) {
  type <- type %||% if (object$dim == 2L) "portrait" else if (object$user_y) "curves" else "line"
  ok <- if (object$dim == 2L) "portrait" else c("line", "curves")
  if (!type %in% ok)
    sd_abort(sprintf("`type` must be %s here.", paste0("\"", ok, "\"", collapse = " or ")))
  sub <- if (identical(object$slice$homogeneous, FALSE))
    sprintf("slice at %s (the curves depend on it)", held_text(object$slice$held))
  th <- ggplot2::theme_minimal()
  x <- object$x
  eq <- object$equilibria
  r <- object$range

  if (type == "curves") {
    d <- object$curves
    if (!nrow(d))
      sd_abort(sprintf("No curves for `%s`: it is not a stock or a ratio of two stocks.", x),
               i = "Give `y =` expressions, or use type = \"line\".")
    ## Equilibria where the curves meet, away from the axis origin.
    hit <- vapply(seq_len(nrow(eq)), function(i) {
      v <- object$eq_curve[[i]]
      eq$x[i] > r[1] + 1e-9 * diff(r) && eq$x[i] <= r[2] && length(v) && all(is.finite(v)) &&
        (length(v) == 1L || diff(range(v)) <= 1e-6 * max(abs(v), 1e-12))
    }, NA)
    pts <- data.frame(x = eq$x[hit], y = vapply(object$eq_curve[hit], `[`, 0, 1L))
    pts$label <- sprintf("%s* = %s", x, format(signif(pts$x, 4)))
    return(ggplot2::ggplot(d, ggplot2::aes(x = .data$x, y = .data$value)) +
      ggplot2::geom_line(ggplot2::aes(colour = .data$curve)) +
      ggplot2::geom_segment(data = pts, ggplot2::aes(x = .data$x, xend = .data$x, y = 0, yend = .data$y),
                            linetype = "dashed", inherit.aes = FALSE) +
      ggplot2::geom_segment(data = pts, ggplot2::aes(x = r[1], xend = .data$x, y = .data$y, yend = .data$y),
                            linetype = "dashed", inherit.aes = FALSE) +
      ggplot2::geom_point(data = pts, ggplot2::aes(x = .data$x, y = .data$y), inherit.aes = FALSE) +
      ggplot2::geom_text(data = pts, ggplot2::aes(x = .data$x, y = .data$y, label = .data$label),
                         hjust = -0.15, vjust = 1.5, inherit.aes = FALSE) +
      ggplot2::labs(x = x, y = NULL, colour = NULL, title = object$name, subtitle = sub) + th)
  }

  if (type == "line") {
    d <- object$field
    pts <- eq[eq$x >= r[1] & eq$x <= r[2], , drop = FALSE]
    pts$y <- 0
    ylab <- if (make.names(x) == x) sprintf("d%s/dt", x) else sprintf("d(%s)/dt", x)
    return(ggplot2::ggplot(d, ggplot2::aes(x = .data$x, y = .data$dx)) +
      ggplot2::geom_hline(yintercept = 0, colour = "grey60", linewidth = 0.3) +
      ggplot2::geom_line() +
      ggplot2::geom_segment(data = object$arrows, ggplot2::aes(x = .data$x, xend = .data$xend, y = 0, yend = 0),
                            arrow = grid::arrow(length = grid::unit(0.18, "cm"), type = "closed"),
                            colour = "grey25", inherit.aes = FALSE) +
      ggplot2::geom_point(data = pts, ggplot2::aes(x = .data$x, y = .data$y), shape = 21, size = 2.6,
                          fill = ifelse(pts$stable, "black", "white"), inherit.aes = FALSE) +
      ggplot2::labs(x = x, y = ylab, title = object$name, subtitle = sub) + th)
  }

  ## portrait
  rx <- r[[1]]; ry <- r[[2]]
  f <- object$field
  ux <- f$dx / diff(rx); uy <- f$dy / diff(ry); len <- sqrt(ux^2 + uy^2)
  a <- 0.6 / 20 / 2
  f$x0 <- f$x - a * ux / len * diff(rx); f$x1 <- f$x + a * ux / len * diff(rx)
  f$y0 <- f$y - a * uy / len * diff(ry); f$y1 <- f$y + a * uy / len * diff(ry)
  f <- f[is.finite(len) & len > 0, , drop = FALSE]
  nc <- object$nullclines
  ps <- object$paths
  sp <- ps[ps$kind == "saddle path", , drop = FALSE]
  tr <- ps[ps$kind == "trajectory", , drop = FALSE]
  lines <- rbind(data.frame(curve = nc$nullcline, grp = paste(nc$nullcline, nc$piece), x = nc$x, y = nc$y),
                 data.frame(curve = rep("saddle path", nrow(sp)), grp = paste("s", sp$path), x = sp$x, y = sp$y))
  lv <- c(sprintf("d%s/dt = 0", c(object$x, object$y)), if (nrow(sp)) "saddle path")
  lines$curve <- factor(lines$curve, levels = lv)
  pts <- eq[eq$x >= rx[1] & eq$x <= rx[2] & eq$y >= ry[1] & eq$y <= ry[2], , drop = FALSE]
  p <- ggplot2::ggplot() +
    ggplot2::geom_segment(data = f, ggplot2::aes(x = .data$x0, y = .data$y0, xend = .data$x1, yend = .data$y1),
                          colour = "grey70", linewidth = 0.3,
                          arrow = grid::arrow(length = grid::unit(0.1, "cm"), type = "closed"))
  if (nrow(tr)) p <- p + ggplot2::geom_path(data = tr, ggplot2::aes(x = .data$x, y = .data$y, group = .data$path),
                                            colour = "grey35", linewidth = 0.4)
  p + ggplot2::geom_path(data = lines, ggplot2::aes(x = .data$x, y = .data$y, colour = .data$curve,
                                                   group = .data$grp), linewidth = 0.6) +
    ggplot2::scale_colour_manual(values = c("#F8766D", "#00BFC4", "black")[seq_along(lv)], drop = FALSE) +
    ggplot2::geom_point(data = pts, ggplot2::aes(x = .data$x, y = .data$y), shape = 21, size = 2.6,
                        fill = ifelse(pts$stable, "black", "white")) +
    ggplot2::geom_text(data = pts, ggplot2::aes(x = .data$x, y = .data$y, label = .data$type),
                       hjust = -0.12, vjust = -0.7, size = 3, colour = "grey20") +
    ggplot2::coord_cartesian(xlim = rx, ylim = ry) +
    ggplot2::labs(x = object$x, y = object$y, colour = NULL, title = object$name, subtitle = sub) + th
}
