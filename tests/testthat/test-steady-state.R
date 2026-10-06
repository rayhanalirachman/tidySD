## Solow with K, L as stocks; `ratios` adds the per-worker auxes k, y, c.
solow_vars <- function(ratios = TRUE, beta = .5, n = .02) {
  m <- do.call(sd_structure, c(list(
    stock("K"), stock("L"),
    flow("pop.growth", to = "L"), flow("investment", to = "K"), flow("depreciation", from = "K"),
    aux("Y")), if (ratios) list(aux("k"), aux("y"), aux("c"))))
  e <- sd_equations(Y ~ K^alpha * L^beta, investment ~ s * Y, depreciation ~ delta * K,
                    pop.growth ~ n * L)
  if (ratios) e <- update(e, k ~ K / L, y ~ Y / L, c ~ (1 - s) * y)
  p <- sd_parameters(constant(alpha = .5, beta = beta, s = .2, delta = .05, n = n),
                     initial(K = 100, L = 100))
  list(m = m, e = e, p = p, spec = sim_spec(start = 0, stop = 500, dt = .25))
}
solow_ss <- function(..., assume = NULL) {
  s <- solow_vars(...)
  sd_steady_state(s$m, s$e, s$p, s$spec, assume = assume)
}
cls <- function(x) stats::setNames(x$class, x$variable)
lev <- function(x) with(attr(x, "closed_forms")$level, stats::setNames(formula, variable))

## --- classification -------------------------------------------------------

test_that("Solow with ratio auxes: classification", {
  s <- solow_vars()
  x <- sd_steady_state(s$m, s$e, s$p, s$spec, closed_form = FALSE)
  expect_s3_class(x, "sd_steady_state")
  expect_named(x, c("type", "variable", "class", "value", "growth"))
  g <- c("K", "L", "Y", "investment", "depreciation", "pop.growth")
  expect_true(all(cls(x)[g] == "growth steady"))
  expect_equal(x$growth[match(g, x$variable)], rep(0.02, 6), tolerance = 1e-2)
  expect_true(all(cls(x)[c("k", "y", "c")] == "level steady"))
  v <- stats::setNames(x$value, x$variable)
  expect_equal(v[["k"]], (0.2 / 0.07)^2, tolerance = 1e-4)
  expect_equal(v[["y"]], 0.2 / 0.07, tolerance = 1e-4)
  expect_equal(v[["c"]], 0.8 * 0.2 / 0.07, tolerance = 1e-4)
  expect_identical(attr(x, "closed_forms"), "skipped (closed_form = FALSE).")
})

test_that("a settling one-stock model: the teacup", {
  ex <- sd_example("teacup")
  x <- sd_steady_state(ex$structure, ex$equations, ex$parameters,
                       sim_spec(start = 0, stop = 300, dt = 0.125))
  expect_identical(unname(cls(x)), c("level steady", "level steady"))
  expect_equal(x$value[1], 70, tolerance = 1e-6)
  ## too short a run: not steady, with the hint
  y <- sd_steady_state(ex$structure, ex$equations, ex$parameters, ex$spec, closed_form = FALSE)
  expect_identical(cls(y)[["TeacupTemperature"]], "not steady")
  expect_true(any(grepl("longer horizon", capture.output(print(y)))))
  skip_if_not_installed("Ryacas")
  expect_identical(unname(lev(x)), c("room_temperature", "0"))
})

test_that("exponential growth: g* = r", {
  m <- sd_structure(stock("S"), flow("inflow", to = "S"))
  x <- sd_steady_state(m, sd_equations(inflow ~ r * S),
                       sd_parameters(constant(r = .03), initial(S = 1)), sim_spec(0, 100, .25))
  expect_identical(unname(cls(x)), c("growth steady", "growth steady"))
  skip_if_not_installed("Ryacas")
  gr <- attr(x, "closed_forms")$growth
  expect_identical(gr$variable, c("S", "inflow"))
  expect_identical(gr$rate, c("r", "r"))
})

test_that("an oscillator is not steady and nothing errors", {
  ex <- sd_example("pendulum")
  x <- sd_steady_state(ex$structure, ex$equations, ex$parameters, ex$spec)
  expect_true(all(cls(x)[c("AngularPosition", "AngularVelocity")] == "not steady"))
  expect_true(all(is.na(x$value[x$class == "not steady"])))
})

test_that("print: sections in order, empty types omitted", {
  txt <- capture.output(print(solow_ss()))
  hd <- match(c("STOCKS", "FLOWS", "AUX"), txt)
  expect_false(anyNA(hd))
  expect_true(all(diff(hd) > 0))
  expect_identical(txt[hd[1] + 1], "variable   class           value     growth")
  expect_identical(txt[hd[1] + 2], "K          growth steady   --        0.020")
  expect_true(any(txt == "k          level steady    8.163     0"))
  cf <- grep("^CLOSED FORMS", txt)
  expect_length(cf, 1L)
  expect_gt(cf, hd[3])
  expect_false(any(grepl("dk/dt", txt, fixed = TRUE)))     # derivation is opt-in

  ex <- sd_example("teacup")
  txt <- capture.output(print(sd_steady_state(ex$structure, ex$equations, ex$parameters,
                                              sim_spec(0, 300, .125), closed_form = FALSE)))
  expect_false("AUX" %in% txt)
  expect_true(any(txt == "CLOSED FORMS skipped (closed_form = FALSE)."))
})

test_that("missing Ryacas skips the closed forms with one line", {
  local_mocked_bindings(has_ryacas = function() FALSE)
  ex <- sd_example("teacup")
  x <- sd_steady_state(ex$structure, ex$equations, ex$parameters, ex$spec)
  expect_match(attr(x, "closed_forms"), "install the Ryacas")
  expect_error(predict(x), "install the Ryacas", class = "tidysd_error")
  ## the diagram is numeric: it needs no closed form
  pl <- autoplot(x, "TeacupTemperature")
  expect_equal(ggplot2::layer_data(pl, 4)$x, 70, tolerance = 1e-9)
})

test_that("subsetting gives a plain tibble", {
  s <- solow_vars()
  x <- sd_steady_state(s$m, s$e, s$p, s$spec, closed_form = FALSE)
  expect_no_warning(y <- x[, 1:4])
  expect_false(inherits(y, "sd_steady_state"))
  expect_named(y, c("type", "variable", "class", "value"))
  expect_no_warning(capture.output(print(y)))
})

test_that("tol and tail are checked", {
  s <- solow_vars()
  expect_error(sd_steady_state(s$m, s$e, s$p, tol = 0), "`tol`", class = "tidysd_error")
  expect_error(sd_steady_state(s$m, s$e, s$p, tail = 2), "`tail`", class = "tidysd_error")
})

## --- closed forms ---------------------------------------------------------

test_that("Solow with ratio auxes: closed forms", {
  skip_if_not_installed("Ryacas")
  cf <- attr(solow_ss(), "closed_forms")
  lv <- stats::setNames(cf$level$formula, cf$level$variable)
  expect_identical(lv[["k"]], "(s/(delta + n))^(1/(1 - alpha))")
  expect_identical(lv[["y"]], "k*^alpha")
  expect_identical(lv[["c"]], "(1 - s)*y*")
  gr <- cf$growth
  expect_identical(gr$rate, rep("n", 6))
  expect_true(is.na(gr$path[gr$variable == "L"]))
  path <- stats::setNames(gsub("·| \\* ", "|", gr$path), gr$variable)  # either locale
  expect_identical(path[c("K", "Y", "investment", "depreciation", "pop.growth")],
                   c(K = "k*|L", Y = "y*|L", investment = "s|y*|L",
                     depreciation = "delta|k*|L", pop.growth = "n|L"))
  expect_equal(nrow(cf$none), 0L)
})

test_that("Solow: values, predict() at other constants, and the simulation agree", {
  skip_if_not_installed("Ryacas")
  x <- solow_ss()
  v <- predict(x)
  expect_named(v, c("k", "y", "c"))
  expect_equal(v[["k"]], (0.2 / 0.07)^2, tolerance = 1e-9)
  expect_equal(v[["y"]], 0.2 / 0.07, tolerance = 1e-9)
  expect_equal(v[["c"]], 0.8 * 0.2 / 0.07, tolerance = 1e-9)
  expect_equal(predict(x, s = 0.3)[["k"]], (0.3 / 0.07)^2, tolerance = 1e-9)
  expect_equal(predict(x, s = 0.3)[["c"]], 0.7 * 0.3 / 0.07, tolerance = 1e-9)
  sim <- stats::setNames(x$value, x$variable)
  expect_equal(sim[c("k", "y", "c")], v, tolerance = 1e-3)
})

test_that("predict() guards: unknown constants, broken ties, no positive steady state", {
  skip_if_not_installed("Ryacas")
  x <- solow_ss()
  expect_error(predict(x, zz = 1), "zz is not a constant", class = "tidysd_error")
  expect_error(predict(x, 0.3), "Name every constant", class = "tidysd_error")
  expect_error(predict(x, beta = 0.6), "assume beta = 1 - alpha", class = "tidysd_error")
  expect_error(predict(x, s = -0.3), "No positive steady state for `k`.*do not meet",
               class = "tidysd_error")
  expect_error(predict(x, delta = -0.1), "No positive steady state for `k`",
               class = "tidysd_error")
})

test_that("print(derivation = TRUE): the law of motion above its closed form", {
  skip_if_not_installed("Ryacas")
  txt <- capture.output(print(solow_ss(), derivation = TRUE))
  i <- grep("dk/dt = s*k^alpha - (delta + n)*k", txt, fixed = TRUE)
  expect_length(i, 1L)
  expect_identical(trimws(txt[i + 1]), "assuming beta = 1 - alpha (constant returns)")
  expect_match(txt[i + 2], "k*  = (s/(delta + n))^(1/(1 - alpha))", fixed = TRUE)
  expect_true(any(grepl("y*  = k*^alpha", txt, fixed = TRUE)))
  expect_false(any(grepl("dy/dt", txt, fixed = TRUE)))       # y is by substitution
})

test_that("explicit assume works; without it a non-CRS ratio doesn't reduce", {
  skip_if_not_installed("Ryacas")
  ## n = 0 and beta = .6: k settles, but L does not cancel from dk/dt.
  cf <- attr(solow_ss(beta = .6, n = 0), "closed_forms")
  expect_match(cf$none$reason[cf$none$variable == "k"], "`L` does not cancel from dk/dt")
  x <- solow_ss(assume = c(beta = "1 - alpha"))
  expect_equal(predict(x)[["k"]], (0.2 / 0.07)^2, tolerance = 1e-9)
  txt <- capture.output(print(x, derivation = TRUE))
  expect_true(any(grepl("assuming beta = 1 - alpha", txt, fixed = TRUE)))
  expect_false(any(grepl("constant returns", txt)))
})

test_that("assume must agree with the constants", {
  s <- solow_vars(beta = .6)
  expect_error(sd_steady_state(s$m, s$e, s$p, assume = c(beta = "1 - alpha")),
               "beta = 1 - alpha gives 0.5 but beta = 0.6", class = "tidysd_error")
  expect_error(sd_steady_state(s$m, s$e, s$p, assume = c(gamma = "1 - alpha")),
               "not a constant", class = "tidysd_error")
  expect_error(sd_steady_state(s$m, s$e, s$p, assume = c(beta = "1 - theta")),
               "uses theta", class = "tidysd_error")
  expect_error(sd_steady_state(s$m, s$e, s$p, assume = "1 - alpha"),
               "must be named", class = "tidysd_error")
})

test_that("exponents written as 1 - a cancel without an assumption", {
  skip_if_not_installed("Ryacas")
  m <- sd_structure(
    stock("Cap"), stock("Lab"),
    flow("g", to = "Lab"), flow("inv", to = "Cap"), flow("dep", from = "Cap"),
    aux("Out"), aux("k"), aux("y")
  )
  e <- sd_equations(Out ~ A * Cap^a * Lab^(1 - a), inv ~ sv * Out, dep ~ d * Cap, g ~ gr * Lab,
                    k ~ Cap / Lab, y ~ Out / Lab)
  p <- sd_parameters(constant(A = 1.5, a = .3, sv = .25, d = .06, gr = .01),
                     initial(Cap = 100, Lab = 100))
  x <- sd_steady_state(m, e, p, sim_spec(0, 1500, .25))
  txt <- capture.output(print(x, derivation = TRUE))
  expect_false(any(grepl("assuming", txt)))
  expect_true(any(grepl("dk/dt = .*k\\^a\\b", txt)))
  ks <- (1.5 * .25 / .07)^(1 / .7)
  expect_equal(predict(x)[["k"]], ks, tolerance = 1e-9)
  expect_equal(predict(x)[["y"]], 1.5 * ks^.3, tolerance = 1e-9)
})

test_that("sqrt production: k* = (s/(delta + n))^2", {
  skip_if_not_installed("Ryacas")
  m <- sd_structure(stock("K"), stock("L"), flow("pop.growth", to = "L"),
                    flow("investment", to = "K"), flow("depreciation", from = "K"), aux("Y"),
                    aux("k"))
  e <- sd_equations(Y ~ sqrt(K * L), investment ~ s * Y, depreciation ~ delta * K,
                    pop.growth ~ n * L, k ~ K / L)
  p <- sd_parameters(constant(s = .2, delta = .05, n = .02), initial(K = 100, L = 100))
  x <- sd_steady_state(m, e, p, sim_spec(0, 500, .25))
  expect_identical(lev(x)[["k"]], "(s/(delta + n))^2")
  expect_equal(predict(x)[["k"]], (.2 / .07)^2)
})

test_that("Domar debt: d settles at p/(g - r)", {
  m <- sd_structure(stock("D"), stock("Y"), flow("interest", to = "D"), flow("deficit", to = "D"),
                    flow("growth", to = "Y"), aux("d"))
  e <- sd_equations(interest ~ r * D, deficit ~ p * Y, growth ~ g * Y, d ~ D / Y)
  p <- sd_parameters(constant(r = .03, p = .02, g = .05), initial(D = 50, Y = 100))
  x <- sd_steady_state(m, e, p, sim_spec(0, 1000, .25))
  expect_identical(cls(x)[["d"]], "level steady")
  expect_equal(x$value[x$variable == "d"], 1, tolerance = 1e-4)
  expect_true(all(cls(x)[c("D", "Y")] == "growth steady"))
  skip_if_not_installed("Ryacas")
  ## The linear rung solves it; sums of terms beyond linear still have no form.
  cf <- attr(x, "closed_forms")
  expect_identical(cf$level$formula, "p/(g - r)")
  expect_identical(cf$growth$variable[1], "Y")
  expect_equal(predict(x, p = .04)[["d"]], 2)
})

test_that("sqrt and fractional powers: the catalogue Solow solves in closed form", {
  skip_if_not_installed("Ryacas")
  ex <- sd_example("solow")
  x <- sd_steady_state(ex$structure, ex$equations, ex$parameters, sim_spec(0, 1000, .25))
  lv <- lev(x)
  expect_identical(lv[["Machines"]], "((labour*reinvest_fraction)/dep_fraction)^2")
  expect_equal(eval(str2lang(lv[["Machines"]]), ex$parameters$constants), 40000)
  expect_equal(x$value[x$variable == "Machines"], 40000, tolerance = 1e-3)
  expect_setequal(names(lv), c("Machines", "investment", "discards", "economic_output"))
  expect_equal(nrow(attr(x, "closed_forms")$none), 0L)

  ## Machines^(1/3): K* = (labour*s/d)^(3/2)
  e <- update(ex$equations, economic_output ~ labour * Machines^(1/3))
  cf <- attr(sd_steady_state(ex$structure, e, ex$parameters, sim_spec(0, 3000, .25)), "closed_forms")
  expect_identical(cf$level$formula[cf$level$variable == "Machines"],
                   "((labour*reinvest_fraction)/dep_fraction)^(3/2)")
  expect_equal(nrow(cf$none), 0L)
})

test_that("Solow without ratio auxes: only L and pop.growth get closed forms", {
  s <- solow_vars(ratios = FALSE)
  x <- sd_steady_state(s$m, s$e, s$p, s$spec, closed_form = FALSE)
  expect_true(all(x$class == "growth steady"))
  skip_if_not_installed("Ryacas")
  cf <- attr(sd_steady_state(s$m, s$e, s$p, s$spec), "closed_forms")
  ## No ratio is discovered: K has no path without k ~ K/L, and neither has
  ## anything built on K. g*(L) = n and pop.growth = n*L are what is honest.
  expect_equal(nrow(cf$level), 0L)
  expect_identical(cf$growth$variable, c("L", "pop.growth"))
  expect_setequal(cf$none$variable, c("K", "Y", "investment", "depreciation"))
  expect_match(cf$none$reason[cf$none$variable == "K"], "no ratio K/L is defined")
})

test_that("unsupported functions are reported, not hidden", {
  skip_if_not_installed("Ryacas")
  ex <- sd_example("customer_growth_piecewise")
  cf <- attr(sd_steady_state(ex$structure, ex$equations, ex$parameters, ex$spec), "closed_forms")
  expect_match(cf$none$reason[cf$none$variable == "growth_fraction"], "ifelse")

  s <- solow_vars()
  e <- update(s$e, investment ~ ifelse(K > 50, s * Y, 0))
  cf <- attr(sd_steady_state(s$m, e, s$p, s$spec), "closed_forms")
  expect_match(cf$none$reason[cf$none$variable == "k"], "ifelse")

  m <- sd_structure(
    stock("K"), stock("L"), flow("pop.growth", to = "L"), flow("investment", to = "K"),
    flow("depreciation", from = "K"), aux("Y"), aux("k"), aux("y"), aux("c"),
    lookup("save_rate", input = "K"))
  e <- update(s$e, investment ~ save_rate(K) * Y)
  p <- sd_parameters(constant(alpha = .5, beta = .5, s = .2, delta = .05, n = .02),
                     initial(K = 100, L = 100), lookup_data("save_rate", x = c(0, 1e9), y = c(.2, .2)))
  cf <- attr(sd_steady_state(m, e, p, s$spec), "closed_forms")
  expect_match(cf$none$reason[cf$none$variable == "k"], "save_rate")
})

test_that("polynomial laws: logistic S* = C, harvested S* = C*(1 - h/r)", {
  skip_if_not_installed("Ryacas")
  ex <- sd_example("s_shaped_growth")
  x <- sd_steady_state(ex$structure, ex$equations, ex$parameters, sim_spec(0, 300, .25))
  expect_identical(lev(x)[["Stock"]], "capacity  (root 0 excluded)")
  expect_equal(x$value[x$variable == "Stock"], 10000, tolerance = 1e-3)
  expect_equal(nrow(attr(x, "closed_forms")$none), 0L)

  m <- sd_structure(stock("S"), flow("births", to = "S"), flow("harvest", from = "S"))
  e <- sd_equations(births ~ r * S * (1 - S / C), harvest ~ h * S)
  p <- sd_parameters(constant(r = .3, C = 1000, h = .1), initial(S = 10))
  x <- sd_steady_state(m, e, p, sim_spec(0, 300, .25))
  f <- sub("  \\(root 0 excluded\\)$", "", lev(x)[["S"]])
  expect_equal(eval(str2lang(f), list(r = .3, C = 1000, h = .1)), 1000 * (1 - .1 / .3))
  expect_equal(x$value[x$variable == "S"], 1000 * (1 - .1 / .3), tolerance = 1e-3)
  expect_equal(predict(x, h = .2)[["S"]], 1000 * (1 - .2 / .3))
  expect_error(predict(x, h = .4), "No positive steady state for `S`", class = "tidysd_error")

  ## two positive roots (Allee): the simulation marks the one reached
  m <- sd_structure(stock("S"), flow("net", to = "S"))
  e <- sd_equations(net ~ r * S * (S / A - 1) * (1 - S / C))
  p <- sd_parameters(constant(r = .1, A = 100, C = 1000), initial(S = 150))
  x <- sd_steady_state(m, e, p, sim_spec(0, 500, .25))
  expect_match(lev(x)[["S"]], "  or  .*\\(reached\\)")
  expect_equal(predict(x)[["S"]], 1000)
})

test_that("closed forms print tidied: no sqrt(x^2), no ^0 or ^1", {
  skip_if_not_installed("Ryacas")
  ex <- sd_example("solow")
  lv <- lev(sd_steady_state(ex$structure, ex$equations, ex$parameters, sim_spec(0, 1000, .25)))
  expect_false(any(grepl("sqrt", lv)))
  k <- ex$parameters$constants
  expect_equal(eval(str2lang(lv[["investment"]]), k), 4000)
  expect_equal(eval(str2lang(lv[["economic_output"]]), k), 20000)

  e <- update(ex$equations, economic_output ~ labour * Machines^0.5)
  lv <- lev(sd_steady_state(ex$structure, e, ex$parameters, sim_spec(0, 1000, .25)))
  expect_false(any(grepl("\\^[01]\\b", lv)))

  ## the positivity assumption is checked: sqrt(x^2) stays when x < 0
  expect_identical(tidy_expr(quote(sqrt(x^2)), list(x = 2)), quote(x))
  expect_identical(tidy_expr(quote(sqrt(x^2)), list(x = -2)), quote(sqrt(x^2)))
})

## --- the Solow diagram (numeric, via sd_phase) -----------------------------

ks <- (0.2 / 0.07)^2

test_that("autoplot(var = 'k') draws the two curves crossing at k*", {
  x <- solow_ss()
  pl <- autoplot(x, var = "k")
  expect_s3_class(pl, "ggplot")
  ld <- ggplot2::layer_data(pl, 1)
  expect_equal(max(ld$x), 2 * ks)
  pt <- ggplot2::layer_data(pl, 4)
  expect_equal(pt$x, ks)
  expect_equal(pt$y, 0.2 * sqrt(ks))     # on s*k^alpha ...
  expect_equal(pt$y, 0.07 * ks)          # ... and on (delta + n)*k
  expect_identical(ggplot2::layer_data(pl, 5)$label, "k* = 8.163")
  ## the numeric curves are the symbolic ones
  d <- pl$data
  i <- as.integer(d$curve) == 1L
  expect_equal(d$value[i], 0.2 * d$x[i]^0.5, tolerance = 1e-8)
  expect_equal(d$value[!i], 0.07 * d$x[!i], tolerance = 1e-8)
  ## the only qualifying variable is picked when `x` is left out
  expect_equal(ggplot2::layer_data(autoplot(x), 4)$x, ks)
  expect_equal(ggplot2::layer_data(autoplot(x, "k"), 4)$x, ks)
  skip_if_not_installed("Ryacas")
  ## labels from the symbolic law of motion
  expect_identical(levels(pl$data$curve), c("s*k^alpha", "(delta + n)*k"))
})

test_that("autoplot(ss) forwards to sd_phase: phase line, user curves, other variables", {
  x <- solow_ss()
  pl <- autoplot(x, "k", type = "line")
  expect_identical(pl$labels$y, "dk/dt")
  ## y has no in/out curves (not a ratio of stocks): its phase line instead
  expect_identical(autoplot(x, var = "y")$labels$y, "dy/dt")
  expect_error(autoplot(x, var = "y", type = "curves"), "No curves for `y`", class = "tidysd_error")
  ## K alone, with L held, is a slice that depends on L
  expect_warning(autoplot(x, var = "K"), "slice at L", class = "tidysd_warning")
  ## teacup: one level-steady stock, drawn with its outflow
  ex <- sd_example("teacup")
  t <- sd_steady_state(ex$structure, ex$equations, ex$parameters, sim_spec(0, 300, .125),
                       closed_form = FALSE)
  expect_equal(ggplot2::layer_data(autoplot(t), 4)$x, 70, tolerance = 1e-9)
})
