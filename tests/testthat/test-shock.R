solow2 <- function() {
  list(
    model = sd_structure(
      stock("K"), stock("L"),
      flow("pop.growth", to = "L"),
      flow("investment", to = "K"),
      flow("depreciation", from = "K"),
      aux("Y")
    ),
    eq = sd_equations(
      Y ~ K^alpha * L^beta,
      investment ~ s * Y,
      depreciation ~ delta * K,
      pop.growth ~ n * L
    ),
    param = sd_parameters(
      constant(alpha = .5, beta = .5, s = .2, delta = .05, n = .02),
      initial(K = 100, L = 100)
    ),
    spec = sim_spec(start = 0, stop = 200, dt = .25)
  )
}

k_at <- function(out, sc, tt) {
  out$value[out$scenario == sc & out$variable == "K" & out$time == tt]
}

test_that("shock() matches base before `at`, differs after, equals hand-written step()", {
  m <- solow2()
  out <- sd_simulate(m$model, m$eq, m$param, m$spec,
                     scenarios = scenarios(base = list(), high = shock(s = 0.3, at = 50)))
  b <- out[out$scenario == "base", ]
  h <- out[out$scenario == "high", ]
  pre <- b$time < 50
  expect_identical(h$value[h$time < 50], b$value[pre])
  expect_false(isTRUE(all.equal(h$value[!pre & b$time > 50], b$value[!pre & b$time > 50])))

  hand <- sd_simulate(m$model, update(m$eq, investment ~ (s + step(ds, 50)) * Y),
                      update(m$param, constant(ds = 0.1)), m$spec)
  expect_equal(k_at(out, "high", 200), hand$value[hand$variable == "K" & hand$time == 200])
  expect_equal(k_at(out, "high", 200), 98860, tolerance = 1e-3)
})

test_that("shock() takes several constants and mixes with plain list scenarios", {
  m <- solow2()
  sc <- scenarios(base = list(), lvl = list(s = 0.3), both = shock(s = 0.3, n = 0.01, at = 50))
  expect_output(print(sc), "from t = 50")
  out <- sd_simulate(m$model, m$eq, m$param, m$spec, scenarios = sc)
  expect_equal(levels(out$scenario), c("base", "lvl", "both"))
  expect_true(k_at(out, "lvl", 10) > k_at(out, "base", 10))
  expect_identical(k_at(out, "both", 10), k_at(out, "base", 10))
  expect_s3_class(autoplot(out, facet = "scenario"), "ggplot")
  expect_s3_class(autoplot(out, facet = "variable"), "ggplot")
})

test_that("shock() validates its input", {
  m <- solow2()
  run <- function(sh) sd_simulate(m$model, m$eq, m$param, m$spec,
                                  scenarios = scenarios(x = sh))
  expect_error(shock(at = 5), "at least one")
  expect_error(shock(s = 0.3), "single time")
  expect_error(shock(s = 0.3, at = c(1, 2)), "single time")
  expect_error(shock(s = 0.3, at = "5"), "single time")
  expect_error(shock(s = "a", at = 5), "numeric")
  expect_error(run(shock(nope = 1, at = 5)), "unknown constant")
  expect_warning(run(shock(s = 0.3, at = 500)), "outside")

  ## a constant that only feeds an initial value cannot change mid-run
  eq <- update(m$eq, init(K) ~ K0)
  par <- sd_parameters(constant(alpha = .5, beta = .5, s = .2, delta = .05, n = .02,
                                K0 = 100), initial(L = 100))
  expect_error(sd_simulate(m$model, eq, par, m$spec,
                           scenarios = scenarios(x = shock(K0 = 50, at = 5))),
               "used in no equation")
})
