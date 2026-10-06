solow_run <- function(..., stop = 100) {
  m <- sd_structure(
    stock("K"), stock("L"),
    flow("pop.growth", to = "L"),
    flow("investment", to = "K"),
    flow("depreciation", from = "K"),
    aux("Y")
  )
  e <- sd_equations(
    Y ~ K^alpha * L^beta,
    investment ~ s * Y,
    depreciation ~ delta * K,
    pop.growth ~ n * L
  )
  p <- sd_parameters(
    constant(alpha = .5, beta = .5, s = .2, delta = .05, n = .02),
    initial(K = 100, L = 100)
  )
  simulate(m, e, p, spec = sim_spec(start = 0, stop = stop, dt = .25), ...)
}

panel <- function(pl, lab) {
  ld <- ggplot2::layer_data(pl)
  lv <- levels(pl$data$variable)
  ld[ld$PANEL == match(lab, lv), , drop = FALSE]
}
raw <- function(out, v) out$value[out$variable == v]

test_that("plain names are unchanged and expressions follow `vars` order", {
  out <- solow_run()
  pl <- autoplot(out, vars = c("K", "log(Y)", "Y/L", "growth(K)"))
  expect_identical(levels(pl$data$variable), c("K", "log(Y)", "Y/L", "growth(K)"))
  expect_equal(panel(pl, "K")$y, raw(out, "K"))
  expect_equal(panel(autoplot(out, vars = "K"), "K")$y, raw(out, "K"))
  expect_equal(panel(pl, "log(Y)")$y, log(raw(out, "Y")))
  expect_equal(panel(pl, "Y/L")$y, raw(out, "Y") / raw(out, "L"))
  k <- raw(out, "K"); tt <- out$time[out$variable == "K"]
  expect_equal(pl$data$value[pl$data$variable == "growth(K)"],
               c(NA, diff(log(k)) / diff(tt)))
  expect_s3_class(autoplot(out, vars = "Y") + ggplot2::scale_y_log10(), "ggplot")
})

test_that("growth() never differences across scenarios", {
  out <- solow_run(scenarios = scenarios(base = list(), hi = list(s = .3)))
  pl <- autoplot(out, vars = "growth(K)")
  g <- pl$data[pl$data$variable == "growth(K)", ]
  for (sc in c("base", "hi")) {
    gs <- g[g$scenario == sc, ]
    k <- out$value[out$scenario == sc & out$variable == "K"]
    expect_true(is.na(gs$value[gs$time == 0]))
    expect_equal(gs$value, c(NA, diff(log(k)) / diff(gs$time)))
  }
})

test_that("bad expressions fail clearly", {
  out <- solow_run()
  expect_error(autoplot(out, vars = "log(Z)"), "Unknown variable Z", class = "tidysd_error")
  expect_error(autoplot(out, vars = "log(Y"), "parse", class = "tidysd_error")
})

test_that("phase portrait accepts expressions", {
  out <- solow_run()
  pl <- autoplot(out, x = "log(K/L)", y = "growth(K)")
  ld <- ggplot2::layer_data(pl)
  k <- raw(out, "K")
  expect_equal(ld$x, log(k / raw(out, "L")))
  expect_equal(ld$y, c(NA, diff(log(k)) / 0.25))
  expect_identical(pl$labels$x, "log(K/L)")
})

test_that("several y draw one line each against x, meeting at the steady state", {
  ys <- c("investment/L", "(depreciation + pop.growth*K/L)/L")
  out <- solow_run(stop = 500)
  pl <- autoplot(out, x = "K/L", y = ys)
  ld <- ggplot2::layer_data(pl)
  expect_identical(levels(pl$data$.ylab), ys)
  expect_equal(length(unique(ld$group)), 2L)
  expect_null(pl$labels$y)
  inv <- ld[ld$group == 1, ]
  brk <- ld[ld$group == 2, ]
  expect_equal(inv$x, brk$x)
  i <- which.min(abs(inv$y - brk$y))  # s*k^alpha meets (n + delta)*k at k*
  expect_equal(inv$x[i], (0.2 / 0.07)^2, tolerance = 1e-6)

  sc <- solow_run(stop = 500, scenarios = scenarios(base = list(), hi = list(s = .3)))
  pl <- autoplot(sc, x = "K/L", y = ys, time = c(NA, 300))
  ld <- ggplot2::layer_data(pl)
  expect_equal(length(unique(ld$group)), 4L)
  expect_equal(length(unique(ld$linetype)), 2L)
  expect_lte(max(pl$data$time), 300)

  expect_error(autoplot(out, x = "K/L", y = c("K", "nope")), "not in the result")
})
