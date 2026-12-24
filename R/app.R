## ---------------------------------------------------------------------------
## The model editor: a page in the browser, served by this R session.
##
## The page is written in Rust (src/editor, shipped built as inst/app/editor.wasm)
## and only draws and edits. It sends the whole model as JSON after each
## change; R turns that into the three layers, checks and runs them with the
## same code `simulate()` uses, and sends the numbers back. What the page
## cannot show (arrays, data series, docs, ...) stays here in `orig`, and each
## variable of the page says in `ref` which original it came from.
## ---------------------------------------------------------------------------

#' Edit a model in the browser
#'
#' Opens a workbench with the model's variables, its stock-and-flow diagram,
#' the selected variable's equation or value, and its behaviour over time.
#' Every change is run at once by this R session. **Done** in the page (or
#' closing it) returns the edited model; the page also shows the model as an R
#' script to copy or download.
#'
#' Subscripted constants, arrayed starting values and data series are kept and
#' used in the runs, but can only be changed in R.
#'
#' @param model A list with `structure`, `equations`, `parameters` and
#'   optionally `spec`, such as [sd_example()] or [sd_import()] returns; an
#'   [sd_structure()]; or `NULL` to start from nothing.
#' @return The edited model, invisibly: `model` with its layers replaced. If
#'   the diagram was rearranged by hand it also has `layout`, the positions, for
#'   `autoplot(sd_diagram(...), layout = )` and for the next `sd_app()`.
#' @details Needs the packages \pkg{httpuv} and \pkg{jsonlite}, and a browser on
#'   the computer R runs on. R is busy until the editor is closed; pressing
#'   Esc (or Ctrl-C) in the console also ends it and returns the last model that
#'   ran.
#' @examples
#' \dontrun{
#' m <- sd_app(sd_example("workforce"))
#' autoplot(simulate(m$structure, m$equations, m$parameters, m$spec))
#'
#' new <- sd_app()   # an empty model
#' }
#' @export
sd_app <- function(model = NULL) {
  for (p in c("httpuv", "jsonlite")) if (!requireNamespace(p, quietly = TRUE))
    sd_abort(sprintf("`sd_app()` needs the '%s' package.", p),
             i = sprintf("Install it with `install.packages(\"%s\")`.", p))
  if (!interactive()) sd_abort("`sd_app()` needs an interactive R session.")
  app <- app_server(model)
  port <- httpuv::randomPort()
  server <- httpuv::startServer("127.0.0.1", port, list(call = app$call, onWSOpen = app$open))
  on.exit(httpuv::stopServer(server))
  url <- sprintf("http://127.0.0.1:%d/?k=%s", port, app$key)
  message("Editing the model at ", url, "\nPress Done there to return to R.")
  utils::browseURL(url)
  tryCatch({
    while (!app$done()) httpuv::service(100)
    for (i in 1:5) httpuv::service(20)          # let the last answer out
  }, interrupt = function(e) NULL)
  invisible(app$result())
}

## The server without the web: `call()` answers one request, `result()` is the
## last complete model. Only a request with the page's key, to this machine by
## name, is answered, so no other web page can read or change the model.
app_server <- function(model = NULL) {
  orig <- as_layers(model %||% sd_structure(), "model")
  orig$equations <- orig$equations %||% sd_equations()
  orig$parameters <- orig$parameters %||% sd_parameters()
  orig$spec <- orig$spec %||% sim_spec()
  last <- orig; unfinished <- character(); finished <- FALSE; left <- NULL
  now <- app_state(orig)                        # what the page shows, so that a reload loses nothing
  key <- basename(tempfile("k"))
  page <- c("/" = "index.html", "/app.js" = "app.js", "/app.css" = "app.css",
            "/editor.wasm" = "editor.wasm")
  mime <- c(html = "text/html", js = "text/javascript", css = "text/css", wasm = "application/wasm")

  reply <- function(status, type, body) list(status = status, body = body, headers = list(
    "Content-Type" = if (startsWith(type, "text/")) paste0(type, "; charset=utf-8") else type, "Cache-Control" = "no-store",
    "Referrer-Policy" = "no-referrer", "X-Content-Type-Options" = "nosniff"))
  # an answer: the length of its JSON, that JSON, then the run's numbers as they are
  answer <- function(x, status = 200L) {
    v <- x$numbers %||% x$run$numbers; x$numbers <- x$run$numbers <- NULL
    js <- charToRaw(enc2utf8(jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", na = "null", digits = NA)))
    reply(status, "application/octet-stream", c(writeBin(length(js), raw(), endian = "little"), js, writeBin(as.numeric(v), raw(), endian = "little")))
  }

  run <- function(js) {
    now <<- js
    r <- app_run(js, orig)
    unfinished <<- c(names(r$out$err), r$out$problem)
    if (!length(unfinished)) last <<- r$model
    r$out
  }
  act <- list(
    start = function(js) c(now, list(geometry = app_geometry(app_model(now, orig)), run = run(now))),
    run = run,
    arrange = function(js) { js$moved <- FALSE; app_geometry(app_model(js, orig)) },
    code = function(js) list(code = paste(model_code(app_model(js, orig)), collapse = "\n")),
    done = function(js) { out <- run(js); finished <<- !length(unfinished); out },
    bye = function(js) { if (length(js)) run(js); list() })

  allowed <- function(req) grepl("^(127\\.0\\.0\\.1|localhost)(:[0-9]+)?$", req$HTTP_HOST %||% "")
  keyed <- function(req) identical(req$QUERY_STRING, paste0("?k=", key))
  # The page holds this connection open and never uses it: it drops when the page
  # goes, also when the browser is killed and cannot say goodbye.
  tabs <- 0L
  open <- function(ws) {
    if (!allowed(ws$request) || !keyed(ws$request)) return(ws$close())
    tabs <<- tabs + 1L; left <<- NULL
    ws$onClose(function() { tabs <<- tabs - 1L; if (!tabs) left <<- Sys.time() })
  }

  call <- function(req) {
    if (!allowed(req)) return(reply(403L, "text/plain", "Not allowed."))
    path <- req$PATH_INFO
    if (req$REQUEST_METHOD == "GET" && path %in% names(page)) {
      if (path == "/" && !keyed(req)) return(reply(403L, "text/plain", "Open the address R printed."))
      f <- system.file("app", page[[path]], package = "tidysd", mustWork = TRUE)
      return(reply(200L, mime[[tools::file_ext(f)]], readBin(f, "raw", file.size(f))))
    }
    what <- substring(path, 2)
    if (req$REQUEST_METHOD != "POST" || !what %in% names(act)) return(reply(404L, "text/plain", "Not found."))
    if (!keyed(req)) return(reply(403L, "text/plain", "Not allowed."))
    tryCatch({
      body <- rawToChar(req$rook.input$read()); Encoding(body) <- "UTF-8"
      answer(act[[what]](if (nzchar(body)) jsonlite::fromJSON(body, simplifyVector = FALSE)))
    }, error = function(e) answer(list(problem = cnd_text(e)), 500L))
  }
  list(key = key, call = call, open = open,
       # a reload also drops the connection, so wait a moment for the page to come back
       done = function() finished || (!is.null(left) && difftime(Sys.time(), left, units = "secs") > 3),
       result = function() {
         if (length(unfinished)) sd_warn("The model was left unfinished; returning the last one that ran.",
                                         x = paste("To finish:", comma(unfinished)))
         last })
}

## An error or warning as one line.
cnd_text <- function(e) gsub("\\s+", " ", paste(c(e$message, unname(e$body)), collapse = " "))

## ---- the model, for the page ------------------------------------------------

app_state <- function(m) {
  p <- m$parameters; eq <- m$equations$eqns
  one <- function(x) is.numeric(x) && length(x) == 1L && is.null(dim(x)) && is.finite(x)
  rhs <- function(k) if (!is.null(eq[[k]])) deparse1_(eq[[k]]$rhs)
  number <- function(x) if (is.null(x)) list(value = 0) else if (one(x)) list(value = unname(x)) else
    list(fixed = sprintf("%d values, set in R", length(x)))
  vars <- lapply(unname(m$structure$vars), function(v) {
    lab <- dim_labels(m$structure, v$dims)
    out <- list(name = v$name, ref = v$name, type = v$type,
                unit = (if (v$type == "lookup") v$out_units else v$units) %||% "",
                labels = I(if (is.null(lab)) character() else do.call(paste, c(unname(lab), sep = ", "))))
    end <- function(x) if (!is_boundary(x)) x
    c(out, switch(v$type,
      stock = if (is.null(eq[[paste0("init:", v$name)]])) number(p$initials[[v$name]]) else
        list(eq = rhs(paste0("init:", v$name))),
      flow = list(from = end(v$from), to = end(v$to), eq = rhs(v$name) %||% ""),
      aux = list(eq = rhs(v$name) %||% ""),
      lookup = list(input = v$input, px = I(p$lookups[[v$name]]$x %||% c(0, 1)),
                    py = I(p$lookups[[v$name]]$y %||% c(0, 1))),
      input = list(fixed = "A data series, set in R")))
  })
  consts <- lapply(setdiff(names(p$constants), names(m$structure$vars)), function(n)
    c(list(name = n, ref = n, type = "constant", unit = "", labels = I(character())), number(p$constants[[n]])))
  vars <- c(vars, consts); at <- m$layout; n <- vapply(vars, function(v) v$name, "")
  if (is.data.frame(at)) {      # back where they were; if some have no place yet, all where autoplot() puts them
    at <- if (all(n %in% at$name)) data.frame(name = at$name, x = at$x * APP_PX, y = -at$y * APP_PX) else
      do.call(rbind, lapply(app_geometry(m)$nodes, as.data.frame))
    vars <- Map(function(v, i) c(v, list(x = at$x[i], y = at$y[i])), vars, match(n, at$name))
  }
  s <- m$spec
  list(name = m$structure$meta$name %||% "", moved = is.data.frame(at), vars = unname(vars),
       spec = list(start = s$start, stop = s$stop, dt = s$dt, method = s$method, time_unit = s$time_unit %||% ""))
}

## Where everything goes, in pixels of the page's drawing (y down), and each
## arrow as start, middle and end. Dashed copies ("@...") are left out: the page
## draws those arrows from the variable itself.
APP_PX <- 75
app_geometry <- function(m) {
  if (!length(m$structure$vars)) return(list(nodes = list(), links = list()))
  d <- sd_diagram(m$structure, m$equations, m$parameters)
  g <- attr(suppressWarnings(autoplot(d, theme = "paper", shape = "circle", links = "arc",
                                      legend = FALSE, layout = m$layout)), "geom")
  n <- g$nodes[!startsWith(g$nodes$name, "@"), ]
  px <- function(x) round(x * APP_PX, 1); py <- function(y) round(-y * APP_PX, 1)
  P <- split(g$paths[c("x", "y")], g$paths$id)
  links <- lapply(names(P), function(i) {
    q <- P[[i]]; j <- as.integer(i); k <- c(1, round(nrow(q) / 2), nrow(q))
    list(from = g$info$from[j], to = g$info$to[j], p = as.vector(rbind(px(q$x[k]), py(q$y[k])))) })
  list(nodes = lapply(seq_len(nrow(n)), function(i) list(name = n$name[i], x = px(n$x[i]), y = py(n$y[i]),
                                                         dx = px(n$lx[i] - n$x[i]), dy = py(n$ly[i] - n$y[i]))),
       links = Filter(function(l) !startsWith(l$from, "@"), links))
}

## ---- and back ---------------------------------------------------------------

readable <- function(text) tryCatch(str2lang(text), error = function(e) NULL)

## The page's model as layers. Equations that are empty or that R cannot read
## are left out, and so are the variables in `drop`.
app_model <- function(js, orig, drop = character()) {
  V <- Filter(function(v) !v$name %in% drop, js$vars)
  names(V) <- vapply(V, function(v) v$name, "")
  type <- vapply(V, function(v) v$type, "")
  was <- function(from, v) if (!is.null(v$ref)) from[[v$ref]]
  number <- function(from, v) {        # the original unless changed: JSON rounds the 16th digit
    old <- was(from, v)
    if (is.null(v$value) || isTRUE(all.equal(unname(old), v$value, tolerance = 1e-14))) old else as.numeric(v$value)
  }
  els <- lapply(V[type != "constant"], function(v) {
    e <- was(orig$structure$vars, v) %||% switch(v$type, stock = stock(v$name), flow = flow(v$name), aux = aux(v$name))
    e$name <- v$name
    e[if (v$type == "lookup") "out_units" else "units"] <- list(if (nzchar(v$unit %||% "")) v$unit)
    if (v$type == "flow") { e$from <- v$from %||% .source; e$to <- v$to %||% .sink }
    if (v$type == "lookup") e["input"] <- list(v$input)
    e
  })
  o <- orig$structure
  m <- o$meta %||% meta(); m["name"] <- list(if (nzchar(js$name %||% "")) js$name)
  if (length(o$dims)) els <- c(list(do.call(subscripts, o$dims)), els)
  if (!is.null(m$name) || length(m$extra)) els <- c(list(m), els)
  out <- orig
  out$structure <- do.call(sd_structure, unname(els))

  # in the original's order, new ones last: the layout depends on it
  as_was <- function(x, from, key = function(n) V[[n]]$ref %||% "")
    if (length(x)) x[order(match(vapply(names(x), key, ""), names(from)))] else list()
  eq <- list(); was_key <- character()
  for (v in V) {
    if (is.null(v$eq) || is.null(rhs <- readable(v$eq))) next
    init <- v$type == "stock"; k <- function(n) paste0(if (init) "init:", n)
    old <- if (!is.null(v$ref)) orig$equations$eqns[[k(v$ref)]]
    if (!is.null(old) && identical(deparse1_(old$rhs), v$eq)) rhs <- old$rhs
    was_key[k(v$name)] <- k(v$ref %||% "")
    eq[[k(v$name)]] <- list(name = v$name, key = k(v$name), is_init = init, rhs = rhs, env = old$env %||% globalenv())
  }
  out$equations <- structure(list(eqns = as_was(eq, orig$equations$eqns, function(n) was_key[[n]])), class = "sd_equations")

  p <- orig$parameters
  pick <- function(t, f) { u <- V[type == t]; w <- lapply(u, f); w[!vapply(w, is.null, NA)] }
  consts <- as_was(pick("constant", function(v) number(p$constants, v)), p$constants)
  refs <- vapply(V[names(consts)], function(v) isTRUE(v$ref %in% p$references), NA)
  out$parameters <- structure(list(
    constants = consts, references = as.character(names(consts)[refs]),
    initials = as_was(pick("stock", function(v) if (is.null(v$eq)) number(p$initials, v)), p$initials),
    lookups = as_was(pick("lookup", function(v) unclass(lookup_data(v$name, as.numeric(unlist(v$px)), as.numeric(unlist(v$py))))[c("x", "y")]), p$lookups),
    inputs = as_was(pick("input", function(v) was(p$inputs, v)), p$inputs)), class = "sd_parameters")

  s <- js$spec; os <- orig$spec
  out$spec <- sim_spec(as.numeric(s$start), as.numeric(s$stop), as.numeric(s$dt), method = s$method, time_unit = if (nzchar(s$time_unit)) s$time_unit,
                       saveat = if (os$saveat > os$dt && os$saveat >= s$dt) os$saveat, check_units = os$check_units)
  out$layout <- if (isTRUE(js$moved)) data.frame(
    name = names(V), x = vapply(V, function(v) v$x / APP_PX, 1), y = vapply(V, function(v) -v$y / APP_PX, 1), row.names = NULL)
  out
}

## What each variable still needs, in words; `blank` are the new ones without an equation yet.
app_check <- function(js) {
  known <- c(vapply(js$vars, function(v) v$name, ""), "t", "dt", "pi")
  err <- list(); blank <- character()
  for (v in js$vars) {
    if (is.null(v$eq)) next
    if (!nzchar(trimws(v$eq))) { err[[v$name]] <- "needs an equation"; if (is.null(v$ref)) blank <- c(blank, v$name); next }
    e <- tryCatch(str2lang(v$eq), error = function(e) e)
    if (inherits(e, "error")) {
      w <- regmatches(conditionMessage(e), regexpr("unexpected [^\n]+", conditionMessage(e)))
      err[[v$name]] <- if (!length(w)) "R cannot read this equation" else
        if (grepl("end of input", w)) "the equation stops too early" else w
    } else if (length(miss <- setdiff(expr_vars(e), known)))
      err[[v$name]] <- sprintf("no variable called %s", comma(miss))
  }
  list(err = err, blank = blank)
}

## Check and run the page's model. `numbers` are the `nt` times and then the values
## of each variable of `series`, as many times as it has elements. While something is
## wrong there are none
## and the page keeps showing the last run; a new variable that has no equation
## yet and that nothing uses does not stop the run.
app_run <- function(js, orig) {
  chk <- app_check(js); err <- chk$err; problem <- NULL; note <- NULL
  out <- list(); m <- NULL
  tryCatch({
    m <- app_model(js, orig)
    ed <- if (length(m$structure$vars)) sd_diagram(m$structure, m$equations, m$parameters)$edges
    ed <- ed[ed$kind == "information", ]
    out$links <- unname(Map(function(a, b) c(a, b), ed$from, ed$to))
    idle <- setdiff(chk$blank, ed$from)
    r <- if (length(idle)) app_model(js, orig, idle) else m
    if (!length(setdiff(names(err), idle)) && length(r$structure$vars)) withCallingHandlers({
      bm <- sd_bind(r$structure, r$equations, r$parameters, r$spec)
      v <- sd_run(bm)
      i <- unique(round(seq(1, length(v$time), length.out = min(601, length(v$time)))))
      out$nt <- length(i)
      out$series <- as.list(v$lens)
      out$numbers <- c(v$time[i], matrix(v$value, length(v$time))[i, ])
    }, warning = function(w) { note <<- note %||% cnd_text(w); invokeRestart("muffleWarning") })
  }, error = function(e) {
    msg <- cnd_text(e)
    q <- regmatches(msg, gregexpr("(?<=')[^']+(?=')", msg, perl = TRUE))[[1]]
    q <- intersect(q, vapply(js$vars, function(v) v$name, ""))
    if (length(q)) err[[q[1]]] <<- msg else problem <<- msg
  })
  out$err <- err; out$problem <- problem; out$note <- note
  list(out = out, model = m)
}

## ---- the model as an R script -----------------------------------------------

## R code that gives `x` back exactly.
code_of <- function(x) {
  d <- deparse1_(x)
  if (identical(eval(str2lang(d), baseenv()), x)) d else
    paste(deparse(x, 500L, control = c("keepNA", "keepInteger", "niceNames", "showAttributes", "digits17")), collapse = " ")
}

model_code <- function(m) {
  s <- m$structure; p <- m$parameters
  nm <- function(n) ifelse(vapply(n, is_valid_name, NA), n, paste0("`", n, "`"))
  args <- function(x) { x <- x[!vapply(x, is.null, NA)]; if (length(x)) paste(nm(names(x)), "=", vapply(x, code_of, "")) }
  call <- function(f, name, ...) sprintf("%s(%s)", f, paste(c(if (!is.null(name)) code_of(name), args(list(...))), collapse = ", "))
  # one item a line, commas between, indented
  body <- function(items, pad = "  ") paste0(pad, gsub("\n", paste0("\n", pad), unlist(items)),
                                             c(rep(",", length(unlist(items)) - 1), ""))
  block <- function(head, items, close = ")") if (length(unlist(items))) c(head, body(items), close) else paste0(head, close)
  many <- function(f, x) if (length(x)) paste(block(paste0(f, "("), args(x)), collapse = "\n")
  end <- function(x) if (is_boundary(x)) paste0(".", x$which) else code_of(x)
  drop <- function(x, default) if (!identical(x, default)) x

  els <- lapply(s$vars, function(v) switch(v$type,
    stock = call("stock", v$name, units = v$units, dims = v$dims, non_negative = if (isTRUE(v$non_negative)) TRUE,
                 label = v$label, doc = v$doc),
    flow = sprintf("flow(%s)", paste(c(code_of(v$name), paste("from =", end(v$from)), paste("to =", end(v$to)),
      args(list(units = v$units, dims = v$dims, label = v$label, doc = v$doc))), collapse = ", ")),
    lookup = call("lookup", v$name, input = v$input, in_units = v$in_units, out_units = v$out_units,
                  interp = drop(v$interp, "linear"), range = drop(v$range, "clamp"), label = v$label, doc = v$doc),
    call(v$type, v$name, units = v$units, dims = v$dims, label = v$label, doc = v$doc)))
  top <- c(if (!is.null(s$meta)) sprintf("meta(%s)", paste(args(c(list(name = s$meta$name), s$meta$extra)), collapse = ", ")),
           if (length(s$dims)) sprintf("subscripts(%s)", paste(args(s$dims), collapse = ", ")))
  eqs <- lapply(m$equations$eqns, function(e) paste0(
    if (e$is_init) sprintf("init(%s)", e$name) else e$name, " ~ ", paste(deparse(e$rhs, 70L), collapse = "\n  ")))
  todo <- setdiff(c(struct_names(s, "flow"), struct_names(s, "aux")), names(m$equations$eqns))

  ref <- names(p$constants) %in% p$references
  pars <- c(many("constant", p$constants[!ref]), many("reference", p$constants[ref]), many("initial", p$initials),
    Map(function(n, l) sprintf("lookup_data(%s,\n  x = %s,\n  y = %s)", code_of(n), code_of(l$x), code_of(l$y)), names(p$lookups), p$lookups),
    Map(function(n, l) call("input_series", n, data = l$data, value_col = l$value_col, interp = drop(l$interp, "linear"),
                            range = drop(l$range, "hold")), names(p$inputs), p$inputs))
  sp <- m$spec
  spec <- sprintf("spec <- sim_spec(%s)", paste(args(list(start = sp$start, stop = sp$stop, dt = sp$dt, method = sp$method,
    time_unit = sp$time_unit, saveat = drop(sp$saveat, sp$dt), check_units = if (!sp$check_units) FALSE)), collapse = ", "))
  lay <- m$layout
  c("library(tidysd)", "",
    block("structure <- sd_structure(", c(top, els)), "",
    if (length(todo)) paste("# still needs an equation:", paste(todo, collapse = ", ")),
    block("equations <- sd_equations(", eqs), "",
    block("parameters <- sd_parameters(", pars), "", spec, "",
    "result <- simulate(structure, equations, parameters, spec)", "autoplot(result)",
    if (is.data.frame(lay)) c("", "# the diagram, as arranged in sd_app()", "layout <- data.frame(",
      body(c(name = sprintf("name = %s", code_of(lay$name)), sprintf("x = %s", code_of(round(lay$x, 2))),
             sprintf("y = %s", code_of(round(lay$y, 2))))), ")",
      "autoplot(sd_diagram(structure, equations, parameters), theme = \"paper\",",
      "         shape = \"circle\", links = \"arc\", layout = layout)"))
}
