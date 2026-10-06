solow200 <- function(...) {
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
  simulate(m, e, p, spec = sim_spec(start = 0, stop = 200, dt = .25), ...)
}
out <- solow200()
trange <- function(pl) range(ggplot2::layer_data(pl)$x)

test_that("window bounds are respected, NA sides open", {
  expect_equal(trange(autoplot(out, vars = c("K", "growth(K)"), time = c(100, 150))),
               c(100, 150), tolerance = .25)
  expect_equal(trange(autoplot(out, time = c(100, NA))), c(100, 200))
  expect_equal(trange(autoplot(out, time = c(NA, 50))), c(0, 50))
  expect_equal(trange(autoplot(out, time = c(99.9, 100.1))), c(100, 100))
})

test_that("growth() at the window start uses the step before it", {
  full <- autoplot(out, vars = "growth(K)")$data
  win <- autoplot(out, vars = "growth(K)", time = c(100, 200))$data
  g0 <- win$value[win$time == 100]
  expect_false(is.na(g0))
  expect_equal(g0, full$value[full$time == 100])
  first <- autoplot(out, vars = "growth(K)", time = c(0, 10))$data
  expect_true(is.na(first$value[first$time == 0]))
})

test_that("free_y panel ranges fit the window", {
  pl <- autoplot(out, vars = c("K", "L"), time = c(100, 200))
  yr <- ggplot2::ggplot_build(pl)$layout$panel_scales_y[[1]]$range$range
  k <- out$value[out$variable == "K"]; tt <- out$time[out$variable == "K"]
  expect_equal(yr, range(k[tt >= 100]))
  expect_gt(yr[1], min(k))
})

test_that("scenarios and phase portraits are windowed", {
  sc <- solow200(scenarios = scenarios(base = list(), hi = list(s = .3)))
  d <- autoplot(sc, vars = "K", time = c(50, 60))$data
  for (s in c("base", "hi")) expect_equal(range(d$time[d$scenario == s]), c(50, 60))
  ph <- autoplot(sc, x = "log(K/L)", y = "growth(K)", time = c(100, NA))
  expect_equal(range(ph$data$time), c(100, 200))
  expect_false(anyNA(ggplot2::layer_data(ph)$y))
  ob <- solow200(observed = data.frame(time = c(10, 120, 180), K = c(1, 2, 3)))
  pt <- ggplot2::layer_data(autoplot(ob, vars = "K", time = c(100, NA)), 2)
  expect_equal(pt$x, c(120, 180))
})

test_that("bad or empty windows fail clearly; NULL is unchanged", {
  for (bad in list(100, c(1, 2, 3), c("a", "b"), c(200, 100)))
    expect_error(autoplot(out, time = bad), "`time` must be", class = "tidysd_error")
  expect_error(autoplot(out, time = c(300, NA)), "Available time range: \\[0, 200\\]",
               class = "tidysd_error")
  expect_error(autoplot(out, x = "K", y = "L", time = c(NA, -1)), "No data",
               class = "tidysd_error")
  expect_identical(ggplot2::layer_data(autoplot(out, time = NULL)),
                   ggplot2::layer_data(autoplot(out)))
  expect_identical(ggplot2::layer_data(autoplot(out, time = c(NA, NA))),
                   ggplot2::layer_data(autoplot(out)))
})
