## ---------------------------------------------------------------------------
## The integrator. Euler and classical RK4, written here rather than delegated
## so that the stateful built-ins (pipeline delays, `previous()`) see a
## well-defined outer time grid.
##
## Two implementations of the same steps: src/rust (engine.rs), which every
## model goes through, and `sd_run_r()` below for what the Rust one does not
## cover (an equation indexing by name, `round(x, 2)`, ...) or gives up on, so
## that errors and warnings are always R's own. test-native.R holds them equal.
## ---------------------------------------------------------------------------

## A call into src/rust. A string back is a Rust panic: a bug, not user error.
rust <- function(routine, ...) {
  r <- .Call(routine, ...)
  if (identical(r, "interrupted")) rlang::interrupt()
  if (is.character(r)) sd_abort(paste("Internal error in the compiled code:", r))
  r
}

rust_model <- function(bm) {
  ids <- names(bm$stateful)
  inputs <- bm$input_funs
  names(inputs) <- paste0(".inp_", names(inputs), recycle0 = TRUE)
  list(constants = bm$constants, dt = bm$spec$dt, start = bm$spec$start,
       stocks = bm$stock_names,
       nonneg = vapply(bm$stocks[bm$stock_names], function(s) s$non_negative, NA),
       init = lapply(bm$stocks, `[[`, "init_expr"), init_only = bm$init_only,
       init_order = bm$init_order, nodes = bm$node_expr, eval_order = bm$eval_order,
       deriv = bm$deriv[bm$stock_names], tables = lapply(c(bm$lookup_funs, inputs), attr, "table"),
       queues = as.character(ids), feeds = vapply(bm$stateful, function(s) s$in_node, ""),
       out = bm$out_vars)
}

n_steps <- function(spec) max(0L, as.integer(floor((spec$stop - spec$start) / spec$dt + 1e-9)))

## One run per element of `sets` (constants to replace in `bm`), side by side on
## all cores: `value` is a matrix with a column per run, the outputs of each
## variable one after the other (`lens` elements each, a row per time).
sd_runs <- function(bm, sets = list(list())) {
  spec <- bm$spec
  one <- function(i) {      # in R
    b <- bm; b$constants[names(sets[[i]])] <- sets[[i]]; sd_run_r(b) }
  if (!spec$method %in% c("euler", "rk4")) return(lapply(seq_along(sets), function(i) {
    b <- bm; b$constants[names(sets[[i]])] <- sets[[i]]; sd_run_ode(b) %||% sd_run_r(b) }))
  save_at <- save_steps(n_steps(spec), spec$dt, spec$saveat)
  r <- rust(td_run, rust_model(bm), sets, list(start = spec$start, nsteps = n_steps(spec),
                                               save = save_at, euler = identical(spec$method, "euler")))
  if (is.null(r)) return(lapply(seq_along(sets), one))
  if (any(r$nan & r$ok)) warning("NaNs produced", call. = FALSE)
  lens <- stats::setNames(r$lens, bm$out_vars)
  out <- list(time = spec$start + save_at * spec$dt, lens = lens,
              value = matrix(r$value, ncol = length(sets)))
  if (all(r$ok)) return(out)
  lapply(seq_along(sets), function(i) if (r$ok[i])
    list(time = out$time, lens = lens, value = out$value[, i, drop = FALSE]) else one(i))
}

## The run of a bound model: `time`, `lens` (elements per output) and `value`
## as above. `run_values()` gives one variable's times x elements matrix.
sd_run <- function(bm) sd_run_with(bm, list())
sd_run_with <- function(bm, constants) {
  r <- sd_runs(bm, list(constants))
  if (is.null(r$value)) r[[1L]] else r
}
run_values <- function(run, nm) {
  j <- match(nm, names(run$lens)); nt <- length(run$time)
  matrix(run$value[nt * sum(run$lens[seq_len(j - 1L)]) + seq_len(nt * run$lens[[j]])], nt)
}

make_state_store <- function(stateful) {
  ST <- new.env(parent = emptyenv())
  for (id in names(stateful)) {
    e <- new.env(parent = emptyenv())
    e$buf <- list()
    e$k <- 0L
    e$initial <- 0
    assign(id, e, envir = ST)
  }
  ST
}

make_run_env <- function(bm, ST) {
  env <- make_base_env(bm$constants, bm$lookup_funs, bm$input_funs, bm$spec)
  DT <- bm$spec$dt

  env$.sd_hist_get <- function(id, delay, time) {
    st <- get(id, envir = ST)
    if (st$k == 0L) return(st$initial)
    n <- as.numeric(delay) / DT
    n <- floor(n + 0.5)
    n[!is.finite(n) | n < 1] <- 1
    if (length(n) == 1L) {
      i <- st$k - as.integer(n) + 1L
      if (i < 1L) return(st$initial)
      return(st$buf[[i]])
    }
    ini <- st$initial
    vapply(seq_along(n), function(j) {
      i <- st$k - as.integer(n[j]) + 1L
      v <- if (i < 1L) ini else st$buf[[i]]
      if (length(v) > 1L) v[[j]] else v[[1L]]
    }, numeric(1))
  }

  env$.sd_prev_get <- function(id) {
    st <- get(id, envir = ST)
    if (st$k == 0L) st$initial else st$buf[[st$k]]
  }

  new.env(parent = env)
}

## Which outer steps to save: the step nearest each multiple of `saveat`, plus
## the last one. `saveat` need not be a whole multiple of `dt`.
save_steps <- function(nsteps, dt, saveat) {
  ntarget <- floor(nsteps * dt / saveat + 1e-9)
  j <- seq.int(0, ntarget)
  k <- as.integer(round(j * saveat / dt))
  k <- pmin(pmax(k, 0L), nsteps)
  sort(unique(c(k, nsteps)))
}

sd_run_r <- function(bm) {
  spec <- bm$spec
  dt <- spec$dt
  nsteps <- n_steps(spec)

  ST <- make_state_store(bm$stateful)
  env <- make_run_env(bm, ST)

  node_expr <- bm$node_expr
  eval_order <- bm$eval_order
  stock_names <- bm$stock_names
  deriv <- bm$deriv
  out_vars <- bm$out_vars
  stateful_in <- vapply(bm$stateful, function(s) s$in_node, character(1))
  stateful_ids <- names(bm$stateful)
  nn_stocks <- stock_names[vapply(bm$stocks[stock_names], function(s) s$non_negative, logical(1))]

  ## ---- initialisation ------------------------------------------------------
  env$t <- spec$start
  state <- list()
  for (node in bm$init_order) {
    if (startsWith(node, "init:")) {
      nm <- substring(node, 6L)
      ex <- bm$stocks[[nm]]$init_expr
      val <- if (is.numeric(ex)) ex else drop_matrix(eval(ex, env))
      val <- as.numeric(val)
      if (bm$stocks[[nm]]$internal) bm$stocks[[nm]]$len <- length(val)
      state[[nm]] <- val
      assign(nm, val, envir = env)
    } else {
      ex <- bm$init_only[[node]]
      if (is.null(ex)) ex <- node_expr[[node]]
      val <- drop_matrix(eval(ex, env))
      assign(node, val, envir = env)
      if (node %in% stateful_ids) {
        stx <- get(node, envir = ST)
        stx$initial <- val
      }
    }
  }
  state <- state[stock_names]

  ## ---- output storage ------------------------------------------------------
  save_at <- save_steps(nsteps, dt, spec$saveat)   # 0-based step indices
  nsave <- length(save_at)
  lens <- vapply(out_vars, function(nm) length(get0(nm, envir = env, ifnotfound = 0)),
                 integer(1))
  res <- lapply(out_vars, function(nm) matrix(NA_real_, nrow = nsave, ncol = lens[[nm]]))
  names(res) <- out_vars
  tvec <- numeric(nsave)

  ## The expression set and its order never change between steps, so resolve
  ## both once here: a closure over `env` is JIT-compiled on first call, where
  ## `eval(expr, env)` re-walks the AST on every step. Deliberately not
  ## `compiler::cmpfun()` -- compiling eagerly costs more than it saves on the
  ## many-short-runs shape (`calibrate()`), and the JIT gets there anyway.
  as_thunk <- function(ex) eval(call("function", NULL, ex), env)
  node_fun <- lapply(node_expr[eval_order], as_thunk)
  deriv_fun <- lapply(deriv[stock_names], as_thunk)
  n_nodes <- length(node_fun)
  n_stocks <- length(stock_names)
  deriv_out <- vector("list", n_stocks)

  eval_all <- function(tt, st) {
    env$t <- tt
    for (i in seq_len(n_stocks)) env[[stock_names[i]]] <- st[[i]]
    for (i in seq_len(n_nodes)) {
      v <- node_fun[[i]]()
      env[[eval_order[i]]] <- if (is.matrix(v)) drop_matrix(v) else v
    }
    invisible(NULL)
  }
  get_derivs <- function() {
    for (i in seq_len(n_stocks)) {
      v <- deriv_fun[[i]]()
      deriv_out[[i]] <- if (is.matrix(v)) drop_matrix(v) else v
    }
    deriv_out
  }
  record <- function(si, tt) {
    tvec[si] <<- tt
    for (nm in out_vars) {
      v <- env[[nm]]
      res[[nm]][si, ] <<- if (length(v) == lens[[nm]]) as.numeric(v) else
        rep_len(as.numeric(v), lens[[nm]])
    }
    invisible(NULL)
  }

  done <- function() list(time = tvec, lens = lens, value = matrix(unlist(res, use.names = FALSE), ncol = 1L))

  si <- 1L
  method <- spec$method
  is_euler <- identical(method, "euler")
  has_stateful <- length(stateful_ids) > 0L

  if (!method %in% c("euler", "rk4")) {
    desolve_steps(bm, state, spec$start + save_at * dt, eval_all, get_derivs, nn_stocks, record)
    return(done())
  }

  for (k in seq_len(nsteps + 1L) - 1L) {
    tk <- spec$start + k * dt
    eval_all(tk, state)
    if (si <= nsave && save_at[si] == k) { record(si, tk); si <- si + 1L }
    pending <- if (has_stateful)
      lapply(stateful_in, function(n) env[[n]]) else list()

    if (k == nsteps) break

    if (is_euler) {
      d <- get_derivs()
      for (i in seq_along(stock_names)) {
        state[[i]] <- state[[i]] + dt * d[[i]]
      }
    } else {
      y0 <- state
      k1 <- get_derivs()
      s2 <- y0; for (i in seq_along(s2)) s2[[i]] <- y0[[i]] + (dt / 2) * k1[[i]]
      eval_all(tk + dt / 2, s2); k2 <- get_derivs()
      s3 <- y0; for (i in seq_along(s3)) s3[[i]] <- y0[[i]] + (dt / 2) * k2[[i]]
      eval_all(tk + dt / 2, s3); k3 <- get_derivs()
      s4 <- y0; for (i in seq_along(s4)) s4[[i]] <- y0[[i]] + dt * k3[[i]]
      eval_all(tk + dt, s4); k4 <- get_derivs()
      for (i in seq_along(stock_names)) {
        state[[i]] <- y0[[i]] + (dt / 6) * (k1[[i]] + 2 * k2[[i]] + 2 * k3[[i]] + k4[[i]])
      }
    }
    for (nm in nn_stocks) state[[nm]][state[[nm]] < 0] <- 0

    if (has_stateful) {
      for (j in seq_along(stateful_ids)) {
        st <- get(stateful_ids[j], envir = ST)
        st$k <- st$k + 1L
        st$buf[[st$k]] <- pending[[j]]
      }
    }
  }

  done()
}

## ---------------------------------------------------------------------------
## Optional adaptive / stiff integration, delegated to deSolve. Everything the
## model needs already exists above: `eval_all()` puts the run environment at
## (t, state) and `get_derivs()` reads dState/dt back out. All this does is pack
## that pair into the `function(t, state, parms)` that `deSolve::ode()` wants,
## and unpack the state grid it returns back through `record()`.
##
## ponytail: no event or root handling. Lookup-table breakpoints, the MIN/MAX
## kinks and `step()`/`pulse()` of R/builtins.R are discontinuities the adaptive
## steppers will step straight over (or chatter on), and `non_negative` stocks
## are clamped only at the saved times, never inside a step. Revisit here: pass
## `events = ` / `rootfunc = ` through to `ode()`, and have the rewriter in
## R/bind.R report the breakpoint times, if this ever matters.
## ---------------------------------------------------------------------------

## User-facing method name -> deSolve's own.
desolve_method <- function(method) if (identical(method, "rk45")) "ode45" else method

## The state at each of `times` (rows), from `y0`; `func(t, y)` is dy/dt.
ode_states <- function(bm, y0, times, func) {
  method <- bm$spec$method
  if (length(bm$stateful))
    sd_abort(sprintf(
      paste("Method '%s' cannot run a model that uses `delay_fixed()` or",
            "`previous()`: those built-ins are queues over the fixed `dt` grid.",
            "Use method = \"euler\" or \"rk4\"."), method))
  if (length(times) < 2L) return(matrix(y0, nrow = 1L))
  out <- deSolve::ode(y = y0, times = times, parms = NULL, method = desolve_method(method),
                      func = function(t, y, parms) list(func(t, y)))
  if (nrow(out) < length(times))
    sd_abort(sprintf("`deSolve::ode()` stopped at t = %g with method '%s'.",
                     out[nrow(out), 1L], method))
  matrix(out[, -1L], nrow = length(times))
}

desolve_steps <- function(bm, state0, times, eval_all, get_derivs, nn_stocks, record) {
  lens <- vapply(state0, length, integer(1))
  idx <- split(seq_len(sum(lens)), factor(rep(seq_along(lens), lens),
                                          levels = seq_along(lens)))
  unpack <- function(y) stats::setNames(lapply(idx, function(i) unname(y[i])),
                                        names(state0))
  out <- ode_states(bm, unlist(state0, use.names = FALSE), times, function(t, y) {
    eval_all(t, unpack(y))
    unlist(get_derivs(), use.names = FALSE)
  })
  for (i in seq_along(times)) {
    st <- unpack(out[i, ])
    for (nm in nn_stocks) st[[nm]][st[[nm]] < 0] <- 0
    eval_all(times[i], st)
    record(i, times[i])
  }
  invisible(NULL)
}

## The same with the model in Rust; NULL if it has to be run in R.
sd_run_ode <- function(bm) {
  spec <- bm$spec
  e <- rust(td_engine, rust_model(bm))
  if (is.null(e)) return(NULL)
  times <- spec$start + save_steps(n_steps(spec), spec$dt, spec$saveat) * spec$dt
  needs_r <- function() stop(structure(class = c("tidysd_needs_r", "error", "condition"),
                                       list(message = "", call = NULL)))
  tryCatch({
    y <- ode_states(bm, e$init, times, function(t, y) rust(td_deriv, e$ptr, t, y) %||% needs_r())
    r <- rust(td_record, e$ptr, times, y) %||% needs_r()
    if (r$nan) warning("NaNs produced", call. = FALSE)
    list(time = times, lens = stats::setNames(e$out, bm$out_vars), value = matrix(r$value, ncol = 1L))
  }, tidysd_needs_r = function(cnd) NULL)
}
