skip_if_not_installed("jsonlite")

## What the page sends back when nothing was changed.
from_page <- function(m) jsonlite::fromJSON(
  jsonlite::toJSON(app_state(m), auto_unbox = TRUE, null = "null", na = "null", digits = NA), simplifyVector = FALSE)
run_of <- function(m) suppressWarnings(simulate(m$structure, m$equations, m$parameters, m$spec))
edit <- function(js, name, ...) {
  i <- which(vapply(js$vars, function(v) v$name, "") == name)
  js$vars[[i]] <- utils::modifyList(js$vars[[i]], list(...)); js
}
## A variable's values among the numbers sent to the page.
shown <- function(out, name) {
  k <- c(0, cumsum(unlist(out$series)))[match(name, names(out$series))]
  out$numbers[out$nt * (1 + k) + seq_len(out$nt * out$series[[name]])]
}
added <- function(js, ...) { js$vars <- c(js$vars, list(...)); js }

test_that("a model goes through the page and through the R script unchanged", {
  for (id in sd_example_ids()$name) {
    m <- sd_example(id)
    back <- app_run(from_page(m), m)
    expect_length(back$out$err, 0); expect_null(back$out$problem)
    expect_equal(back$model$structure, m$structure, info = id)
    expect_equal(back$model$equations, m$equations, info = id)
    expect_equal(back$model$parameters, m$parameters, info = id)
    code <- model_code(back$model)
    env <- new.env(parent = asNamespace("tidysd"))
    suppressWarnings(eval(parse(text = code[!grepl("^library|^autoplot", code)]), env))
    expect_equal(env$result, run_of(m), info = id)
  }
})

test_that("edits reach the model, and the numbers are simulate()'s", {
  m <- sd_example("sir"); js <- from_page(m)
  consts <- names(m$parameters$constants)
  js <- edit(js, consts[1], value = 7)
  js <- added(js, list(name = "Extra", type = "stock", unit = "people", value = 3),
              list(name = "leak", type = "flow", unit = "", from = "Extra", to = NULL, eq = "Extra / 10"))
  r <- app_run(js, m)
  expect_length(r$out$err, 0)
  expect_equal(r$model$parameters$constants[[consts[1]]], 7)
  sim <- run_of(r$model)
  x <- sim$value[sim$variable == "Extra"]
  expect_equal(shown(r$out, "Extra")[c(1, r$out$nt)], x[c(1, length(x))])
})

test_that("unfinished equations are named and do not run; an unused new one does not stop the run", {
  m <- sd_example("workforce"); js <- from_page(m)
  err <- function(eq) { r <- app_run(edit(js, "hiring", eq = eq), m)$out; expect_null(r$series); r$err$hiring }
  expect_equal(err(""), "needs an equation")
  expect_equal(err("Rookies *"), "the equation stops too early")
  expect_match(err("Rookies * nobody"), "no variable called nobody", fixed = TRUE)
  expect_match(err("Rookies )"), "unexpected")
  file <- tempfile()
  app_run(edit(js, "hiring", eq = sprintf("file.create('%s')", file)), m)
  expect_false(file.exists(file))                        # only the modelling functions run
  blank <- app_run(added(js, list(name = "idea", type = "aux", unit = "", eq = "")), m)$out
  expect_equal(names(blank$err), "idea"); expect_true(length(blank$series) > 0)
})

test_that("a hand-arranged diagram opens as it was left, also after a variable was added in R", {
  m <- sd_example("teacup"); n <- c(names(m$structure$vars), names(m$parameters$constants))
  m$layout <- data.frame(name = n, x = seq_along(n) * 2, y = seq_along(n) %% 2)
  r <- app_run(from_page(m), m)
  expect_null(r$out$problem)
  expect_equal(r$model$layout, m$layout)
  m$layout <- m$layout[-1, ]
  expect_setequal(app_run(from_page(m), m)$model$layout$name, n)
})

test_that("an empty model can be opened, built and scripted", {
  m <- app_server()$result()
  expect_length(app_run(from_page(m), m)$out$err, 0)
  js <- added(from_page(m), list(name = "Water", type = "stock", unit = "", value = 5))
  r <- app_run(js, m)
  expect_equal(unique(shown(r$out, "Water")), 5)
  expect_true(any(grepl('stock("Water")', model_code(r$model), fixed = TRUE)))
})

test_that("only the page itself, on this machine, is answered", {
  app <- app_server(sd_example("teacup"))
  ask <- function(path, body = "", key = app$key, host = "127.0.0.1:1234", method = "POST")
    app$call(list(REQUEST_METHOD = method, PATH_INFO = path, QUERY_STRING = paste0("?k=", key), HTTP_HOST = host,
                  rook.input = list(read = function() charToRaw(body))))
  expect_equal(ask("/start", host = "evil.example")$status, 403L)
  expect_equal(ask("/start", key = "guess")$status, 403L)
  expect_equal(ask("/", key = "guess", method = "GET")$status, 403L)
  expect_equal(ask("/../DESCRIPTION", method = "GET")$status, 404L)
  expect_equal(ask("/", method = "GET")$status, 200L)
  expect_equal(ask("/editor.wasm", method = "GET")$body[1:4], as.raw(c(0, 0x61, 0x73, 0x6d)))
  b <- ask("/start")$body                                # length, JSON, numbers
  n <- readBin(b, "integer", endian = "little")
  js <- jsonlite::fromJSON(rawToChar(b[4 + seq_len(n)]))
  expect_equal(js$name, sd_example("teacup")$structure$meta$name)
  expect_equal(length(b), 4 + n + 8 * js$run$nt * (1 + sum(unlist(js$run$series))))

  refused <- FALSE; gone <- NULL
  ws <- function(key) list(request = list(HTTP_HOST = "127.0.0.1:1234", QUERY_STRING = paste0("?k=", key)),
                           close = function() refused <<- TRUE, onClose = function(f) gone <<- f)
  app$open(ws("guess")); expect_true(refused); expect_null(gone)
  app$open(ws(app$key)); expect_type(gone, "closure")

  js <- from_page(sd_example("teacup"))
  send <- function(path, js) ask(path, jsonlite::toJSON(js, auto_unbox = TRUE, null = "null", digits = NA))
  broken <- edit(js, js$vars[[which(!vapply(js$vars, function(v) is.null(v$eq), NA))[1]]]$name, eq = "")
  send("/done", broken); expect_false(app$done())
  expect_warning(expect_equal(app$result()$equations, sd_example("teacup")$equations), "unfinished")
  send("/done", js); expect_true(app$done())
  expect_no_warning(app$result())
})
