# The Rust engine (src/rust) against the R one it stands in for (R/engine.R).

same_run <- function(bm, tolerance = 1e-12) {
  a <- sd_run(bm); b <- sd_run_r(bm)
  expect_identical(a$lens, b$lens)
  expect_equal(a$time, b$time)
  expect_equal(a$value, b$value, tolerance = tolerance)
}
one_flow <- function(eq, spec = sim_spec(stop = 5, dt = 0.25, method = "rk4"), ...) {
  e <- do.call(sd_equations, list(stats::as.formula(call("~", quote(f), eq))))
  sd_bind(sd_structure(stock("S"), flow("f", from = .source, to = "S")), e,
          sd_parameters(initial(S = 3), constant(k = 0.7, m = 4, ...)), spec)
}

test_that("every example gives the same numbers in Rust and in R", {
  for (id in sd_example_ids()$name) for (m in c("euler", "rk4")) {
    e <- sd_example(id); s <- e$spec; s$method <- m
    s$stop <- min(s$stop, s$start + 200 * s$dt)
    bm <- sd_bind(e$structure, e$equations, e$parameters, s)
    expect_false(is.null(rust(td_run, rust_model(bm), list(list()),
                              list(start = s$start, nsteps = 1, save = 0:1, euler = m == "euler"))), label = id)
    same_run(bm)
  }
})

test_that("so do the functions equations are written with", {
  for (eq in expression(k * S^2 - S^3 / m, exp(-S) + log(S) * sqrt(S), ifelse(S > m & t < 3, k, -k),
                        min(S, m) + max(k, 0), pmin(S, m) %/% k + S %% k, sin(t) * cos(k) - tan(k), abs(-S)^k,
                        floor(S) + ceiling(S) - round(k), if (S > m) k else m))
    same_run(one_flow(eq))
})

test_that("what Rust does not cover runs in R, with R's errors", {
  bm <- one_flow(quote(round(S * k, 2)))
  expect_null(rust(td_run, rust_model(bm), list(list()), list(start = 0, nsteps = 1, save = 0:1, euler = TRUE)))
  expect_equal(run_values(sd_run(bm), "f")[1], 2.1)
  expect_warning(sd_run(one_flow(quote(log(-S)))), "NaN")
})

test_that("runs made side by side equal runs made alone", {
  bm <- one_flow(quote(k * S - S^2 / m))
  sets <- lapply(seq(0.1, 2, 0.1), function(k) list(k = k))
  all <- sd_runs(bm, sets)$value
  for (i in seq_along(sets)) expect_identical(all[, i], sd_run_with(bm, sets[[i]])$value[, 1])
})

test_that("a bug in the compiled code is an R error, and a layout repeats", {
  expect_error(rust(td_stress, "a", 1, 1, 1, 1, 1, 1), class = "tidysd_error")
  e <- sd_example("sir"); d <- sd_diagram(e$structure, e$equations, e$parameters)
  set.seed(5); a <- attr(autoplot(d), "geom")$boxes; r <- stats::runif(1); set.seed(5)
  expect_identical(attr(autoplot(d), "geom")$boxes, a)
  expect_identical(stats::runif(1), r)      # the user's random numbers are left alone
})
