## sd_phase(): numeric equilibria and phase diagrams.
solow_m <- function(beta = .5, extra = FALSE) {
  m <- do.call(sd_structure, c(list(stock("K"), stock("L"),
    flow("pop.growth", to = "L"), flow("investment", to = "K"), flow("depreciation", from = "K"),
    aux("Y"), aux("k"), aux("y")), if (extra) list(aux("inv_pc"), aux("break_even"))))
  e <- sd_equations(Y ~ K^alpha * L^beta, investment ~ s * Y, depreciation ~ delta * K,
                    pop.growth ~ n * L, k ~ K / L, y ~ Y / L)
  if (extra) e <- update(e, inv_pc ~ s * y, break_even ~ (n + delta) * k)
  p <- sd_parameters(constant(alpha = .5, beta = beta, s = .2, delta = .05, n = .02),
                     initial(K = 100, L = 100))
  list(m = m, e = e, p = p, spec = sim_spec(0, 500, .25))
}
one_stock <- function(net, consts, S0) list(
  m = sd_structure(stock("S"), flow("net", to = "S")), e = sd_equations(net),
  p = sd_parameters(do.call(constant, consts), initial(S = S0)), spec = sim_spec(0, 300, .25))
ramsey_m <- function() list(
  m = sd_structure(stock("k"), stock("c"), flow("saving", to = "k"), flow("break_even", from = "k"),
                   flow("c_change", to = "c"), aux("y"), aux("mpk")),
  e = sd_equations(saving ~ y - c, break_even ~ (n + delta) * k,
                   c_change ~ c * (mpk - delta - rho) / theta, y ~ k^alpha, mpk ~ alpha * k^(alpha - 1)),
  p = sd_parameters(constant(alpha = .3, delta = .05, rho = .03, theta = 2, n = .01),
                    initial(k = 3, c = 1)),
  spec = sim_spec(0, 50, .25))
jones_m <- function() list(
  m = sd_structure(stock("A"), stock("L"), flow("ideas", to = "A"), flow("births", to = "L"),
                   aux("L_A"), aux("a")),
  e = sd_equations(ideas ~ delta * L_A^lambda * A^phi, births ~ n * L, L_A ~ sR * L,
                   a ~ A / L^(lambda / (1 - phi))),
  p = sd_parameters(constant(delta = .05, lambda = .75, phi = .5, n = .02, sR = .1),
                    initial(A = 1, L = 100)),
  spec = sim_spec(0, 1000, .5))
run_phase <- function(mod, ...) sd_phase(mod$m, mod$e, mod$p, spec = mod$spec, ...)
ks <- (0.2 / 0.07)^2

test_that("Solow: numeric in/out curves are the symbolic ones, crossing at k*", {
  ph <- expect_no_warning(run_phase(solow_m(), x = "k"))
  cv <- as.data.frame(ph, what = "curves")
  expect_named(cv, c("x", "curve", "value"))
  expect_identical(levels(cv$curve), c("investment/L", "depreciation/L + k*growth(L)"))
  i <- cv$curve == "investment/L"
  expect_equal(cv$value[i], 0.2 * cv$x[i]^0.5, tolerance = 1e-8)
  expect_equal(cv$value[!i], 0.07 * cv$x[!i], tolerance = 1e-8)
  eq <- as.data.frame(ph, what = "equilibria")
  expect_named(eq, c("x", "y", "type", "stable", "eigenvalues"))
  expect_equal(eq$x, c(0, ks), tolerance = 1e-10)
  expect_identical(eq$type, c("unstable", "stable"))
  expect_equal(ph$range, c(0, 2 * ks), tolerance = 1e-10)
  expect_true(ph$slice$homogeneous)
  expect_equal(ph$slice$vary, "K")
  ## the phase line is in - out
  f <- as.data.frame(ph, what = "field")
  expect_named(f, c("x", "dx"))
  expect_equal(f$dx, 0.2 * sqrt(f$x) - 0.07 * f$x, tolerance = 1e-8)
  expect_s3_class(autoplot(ph), "ggplot")
  expect_match(paste(capture.output(print(ph)), collapse = "\n"), "8.163 stable")
})

test_that("Solow: user aux as y, and the slice warning without constant returns", {
  ph <- run_phase(solow_m(extra = TRUE), x = "k", y = c("inv_pc", "break_even"))
  pl <- autoplot(ph)
  pt <- ggplot2::layer_data(pl, 4)
  expect_equal(pt$x, ks, tolerance = 1e-10)
  expect_equal(pt$y, 0.07 * ks, tolerance = 1e-10)
  expect_warning(run_phase(solow_m(beta = .6), x = "k"), "slice at L", class = "tidysd_warning")
  ph6 <- suppressWarnings(run_phase(solow_m(beta = .6), x = "k"))
  expect_false(ph6$slice$homogeneous)
  expect_match(ggplot2::get_labs(autoplot(ph6, type = "curves"))$subtitle, "slice at L")
})

test_that("static d() and growth(): exact on stocks, finite differences elsewhere", {
  ## d(K) and d(Y) scale with L: the picture is a slice, and says so
  expect_warning(ph <- run_phase(solow_m(), x = "k", y = c("d(K)", "growth(L)", "d(k)", "growth(k)", "d(Y)")),
                 "slice at L", class = "tidysd_warning")
  cv <- as.data.frame(ph, what = "curves")
  v <- function(nm) cv$value[cv$curve == nm]
  L <- ph$slice$held[["L"]]
  K <- cv$x[cv$curve == "d(K)"] * L
  expect_equal(v("d(K)"), 0.2 * sqrt(K * L) - 0.05 * K, tolerance = 1e-12)
  expect_identical(unique(v("growth(L)")), 0.02)
  dk <- 0.2 * sqrt(cv$x[1:201]) - 0.07 * cv$x[1:201]
  expect_equal(v("d(k)"), dk, tolerance = 1e-7)
  expect_equal(v("growth(k)")[-1], dk[-1] / cv$x[2:201], tolerance = 1e-7)
  ## Y = sqrt(K L): dY/dt = (dK/K + dL/L) Y / 2
  Y <- sqrt(K * L)
  expect_equal(v("d(Y)")[-1], (((0.2 * Y - 0.05 * K) / K + 0.02) * Y / 2)[-1], tolerance = 1e-7)
  expect_error(run_phase(solow_m(), x = "k", y = "zz * 2"), "Unknown variable zz",
               class = "tidysd_error")
})

test_that("one stock: harvested logistic and an Allee effect (unstable root)", {
  h <- run_phase(one_stock(net ~ r * S * (1 - S / C) - h * S, list(r = .3, C = 1000, h = .1), 10), x = "S")
  e <- as.data.frame(h, what = "equilibria")
  expect_equal(e$x, c(0, 1000 * (1 - .1 / .3)), tolerance = 1e-10)
  expect_identical(e$type, c("unstable", "stable"))
  expect_equal(unlist(e$eigenvalues), c(.2, -.2), tolerance = 1e-6)

  a <- run_phase(one_stock(net ~ r * S * (S / A - 1) * (1 - S / C), list(r = .1, A = 100, C = 1000), 150),
                 x = "S")
  e <- as.data.frame(a, what = "equilibria")
  expect_equal(e$x, c(0, 100, 1000), tolerance = 1e-10)
  expect_identical(e$stable, c(TRUE, FALSE, TRUE))
  ## arrows: left below 100, right between 100 and 1000, left above
  ar <- a$arrows
  expect_identical(sign(ar$xend - ar$x), c(-1, 1, -1))
  pl <- autoplot(a)
  expect_identical(ggplot2::layer_data(pl, 4)$fill, c("black", "white", "black"))
})

test_that("Ramsey: a saddle at the analytic (k*, c*), nullclines and the saddle path", {
  ph <- run_phase(ramsey_m(), x = "k", y = "c")
  e <- as.data.frame(ph, what = "equilibria")
  k <- (.3 / .08)^(1 / .7); c <- k^.3 - .06 * k
  i <- which(e$type == "saddle")
  expect_length(i, 1L)
  expect_equal(c(e$x[i], e$y[i]), c(k, c), tolerance = 1e-9)
  ev <- e$eigenvalues[[i]]
  expect_true(is.numeric(ev) && prod(ev) < 0)
  nc <- as.data.frame(ph, what = "nullclines")
  expect_named(nc, c("nullcline", "piece", "x", "y"))
  v <- nc[nc$nullcline == "dc/dt = 0", ]
  expect_equal(v$x, rep(k, nrow(v)), tolerance = 1e-3)            # the vertical line at k*
  w <- nc[nc$nullcline == "dk/dt = 0" & nc$x > 1, ]                # contours are piecewise linear
  expect_equal(w$y, w$x^.3 - .06 * w$x, tolerance = 1e-3)         # c = k^alpha - (n + delta) k
  p <- as.data.frame(ph, what = "paths")
  expect_named(p, c("path", "kind", "time", "x", "y"))
  sp <- p[p$kind == "saddle path", ]
  expect_true(any(sp$x < k / 2) && any(sp$x > 1.5 * k))
  expect_true(all(sp$time <= 0))
  ## on the stable manifold: integrating forward from a point on it approaches (k*, c*)
  j <- which.min(abs(sp$x - 0.8 * k))
  f <- deSolve::lsoda(c(sp$x[j], sp$y[j]), c(0, -sp$time[j]), function(t, z, p) {
    list(c(z[1]^.3 - z[2] - .06 * z[1], z[2] * (.3 * z[1]^(-.7) - .08) / 2)) }, NULL, rtol = 1e-10)
  expect_equal(unname(f[2, 2:3]), c(k, c), tolerance = 1e-2)
  expect_s3_class(autoplot(ph), "ggplot")
})

test_that("Jones: the ratio a = A/L^(lambda/(1 - phi)) settles at its analytic value", {
  ph <- expect_no_warning(run_phase(jones_m(), x = "a"))
  g <- .75 / .5
  a <- (.05 * .1^.75 / (g * .02))^(1 / (1 - .5))
  e <- as.data.frame(ph, what = "equilibria")
  expect_equal(e$x[e$stable], a, tolerance = 1e-9)
  expect_identical(levels(ph$curves$curve),
                   c("ideas/L^(lambda/(1 - phi))", "(lambda/(1 - phi))*a*growth(L)"))
})

test_that("Lotka-Volterra: a centre and a saddle, with trajectories", {
  ex <- sd_example("lotka_volterra")
  ph <- sd_phase(ex$structure, ex$equations, ex$parameters, x = "Prey", y = "Predators",
                 spec = ex$spec, paths = data.frame(x0 = 150, y0 = 300))
  e <- as.data.frame(ph, what = "equilibria")
  expect_equal(e$x, c(0, 100), tolerance = 1e-9)
  expect_equal(e$y, c(0, 300), tolerance = 1e-9)
  expect_identical(e$type, c("saddle", "centre (linearisation inconclusive)"))
  expect_equal(abs(Im(e$eigenvalues[[2]])), rep(sqrt(.3), 2), tolerance = 1e-6)
  f <- as.data.frame(ph, what = "field")
  expect_named(f, c("x", "y", "dx", "dy"))
  p <- as.data.frame(ph, what = "paths")
  expect_true(any(p$kind == "trajectory"))
  expect_match(paste(capture.output(print(ph)), collapse = "\n"), "centre")
})

test_that("two-state slices of a bigger model warn only when the held stock matters", {
  ex <- sd_example("sir")
  ## total_population is a constant: (S, I) do not depend on R
  ph <- expect_no_warning(sd_phase(ex$structure, ex$equations, ex$parameters, x = "S", y = "I",
                                   spec = ex$spec))
  expect_true(ph$slice$homogeneous)
  expect_identical(names(ph$slice$held), "R")
  e <- update(ex$equations, beta ~ contact_rate * infectivity / (S + I + R))
  expect_warning(ph <- sd_phase(ex$structure, e, ex$parameters, x = "S", y = "I", spec = ex$spec),
                 "slice at R", class = "tidysd_warning")
  expect_equal(nrow(as.data.frame(ph, what = "paths")), 0L)          # no saddle paths on a slice
})

test_that("stateful built-ins and bad arguments are errors", {
  m <- sd_structure(stock("S"), flow("inflow", to = "S"), aux("sm"))
  p <- sd_parameters(constant(r = .1), initial(S = 1))
  expect_error(sd_phase(m, sd_equations(inflow ~ r * sm, sm ~ smoothN(S, 3)), p, x = "S"),
               "built-ins", class = "tidysd_error")
  expect_error(sd_phase(m, sd_equations(inflow ~ r * sm, sm ~ delay_fixed(S, 3, 1)), p, x = "S"),
               "built-ins", class = "tidysd_error")
  s <- solow_m()
  expect_error(run_phase(s, x = "k", vary = "zz"), "`vary`", class = "tidysd_error")
  expect_error(run_phase(s, x = "k", at = c(zz = 1)), "`at`", class = "tidysd_error")
  expect_error(run_phase(s, x = "k", paths = data.frame(x0 = 1, y0 = 1)), "`paths`",
               class = "tidysd_error")
  expect_error(autoplot(run_phase(s, x = "y"), type = "curves"), "No curves for `y`",
               class = "tidysd_error")
})
