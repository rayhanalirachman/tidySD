## Automatic placement of a stock-and-flow diagram, after the hand layouts in
## Rammelt (2019, Figs 1 and 4). place_sfd() gives starting positions; the
## search in src/rust/src/tune.rs then moves whole units about on a score of the
## drawing as it will look: arcs (crossings, links through nodes, names or
## pipes, links bunched at a node), names, and feedback loops as round clockwise
## rings. place_tuned() is the entry point.
## shortcut: a stochastic search with a fixed seed and budget, so the same
## diagram each time but not the best layout there is; more `runs` if it matters.

## What the tuner needs to know about a diagram whose chains are laid out: the
## unit `u` of each node (a chain with its clouds, or a variable), links
## (`from`, `to`; not a stock's to its own valve), and the boxes `B` to keep
## clear, each at (dx, dy) from its node `at`: bodies, names (with the `slots`
## they may take: dx, dy, penalty), pipes, clouds. A variable linked to one
## unit only travels with it (`root`).
tune_model <- function(nd, ed, cm, src, dst, round_ = list()) {
  n <- nrow(nd); nm <- nd$name; id <- stats::setNames(seq_len(n), nm)
  mat <- nd$type %in% c("stock", "flow") & !is.na(nd$row)
  u <- match(ifelse(mat, paste0("#", nd$row), nm), unique(ifelse(mat, paste0("#", nd$row), nm))); nu <- max(u)
  e <- unique(ed[ed$from != ed$to & ed$from %in% nm & ed$to %in% nm, c("from", "to", "kind")])
  inf <- e[e$kind == "information", ]
  own <- inf$to %in% names(src) & (inf$from == src[inf$to] | inf$from == dst[inf$to]) %in% TRUE
  f <- id[inf$from[!own]]; t <- id[inf$to[!own]]
  circ <- which(nd$circ)
  B <- list(); LS <- list()
  add <- function(at, dx, dy, w, h, body = FALSE, lab = FALSE, pipe = FALSE, slots = NULL) {
    B[[length(B) + 1]] <<- data.frame(at = at, dx = dx, dy = dy, hw = w / 2, hh = h / 2, body = body, lab = lab, pipe = pipe)
    LS[length(B)] <<- list(slots) }
  for (i in seq_len(n)) {
    if (nd$type[i] == "stock") {
      add(i, 0, 0, nd$w[i], nd$h[i], body = TRUE)
      if (nd$lout[i]) { y <- nd$h[i] / 2 + 0.08 + nd$lh[i] / 2
        add(i, 0, -y, nd$lw[i], nd$lh[i], lab = TRUE, slots = rbind(c(0, -y, 0), c(0, y, 0.5))) }
    }
    else if (nd$type[i] == "flow") {
      add(i, 0, 0, 0.42, 0.42, body = TRUE)
      y <- 0.27 + nd$lh[i] / 2
      if (nd$lsd[i]) add(i, nd$lsd[i] * (0.3 + nd$w[i] / 2), 0, nd$lw[i], nd$lh[i])   # fixed, beside a vertical pipe
      else add(i, 0, -y, nd$lw[i], nd$lh[i], lab = TRUE, slots = rbind(c(0, -y, 0), c(0, y + 0.12, 1.2),
          c(-nd$lw[i] / 2 - 0.12, -y + 0.06, 1), c(nd$lw[i] / 2 + 0.12, -y + 0.06, 1)))
      s <- c(src[nm[i]], dst[nm[i]]); s <- s[!is.na(s)]
      for (k in s) { j <- id[k]; d <- nd$x[j] - nd$x[i]
        if (abs(nd$y[j] - nd$y[i]) > 0.01) {
          if (nd$lsd[i]) { h <- nd$y[j] - nd$y[i]; h <- h - sign(h) * nd$h[j] / 2; add(i, 0, h / 2, 0.28, abs(h), pipe = TRUE) }
          next }
        g <- abs(d) - nd$w[j] / 2
        add(i, sign(d) * g / 2, 0, g, 0.28, pipe = TRUE)
        if (any(own & inf$from == k & inf$to == nm[i])) add(i, sign(d) * (g / 2 + 0.05), 0.27, g - 0.15, 0.2, pipe = TRUE) }
      pa <- round_[[nm[i]]]        # round its stocks: a box per stretch, room for their links to it inside
      for (k in seq_len(if (is.null(pa)) 0 else 3)) { m <- (pa[k, ] + pa[k + 1, ]) / 2 - c(nd$x[i], nd$y[i]); l <- abs(pa[k + 1, ] - pa[k, ])
        lk <- 0.2 * any(own & inf$to == nm[i])
        add(i, m[1], m[2] + if (k == 2) sign(pa[1, 2] - pa[2, 2]) * lk / 2 else 0, l[1] + 0.28, l[2] + if (k == 2) 0.28 + lk else 0, pipe = TRUE) }
      if (length(s) < 2 && !is.null(cm)) {
        q <- cm[cm[, 4] == match(nm[i], names(src)), , drop = FALSE]
        for (r in seq_len(nrow(q))) { d <- q[r, 1:2] - c(nd$x[i], nd$y[i]); add(i, d[1], d[2], 0.5, 0.4)
          if (abs(d[2]) < 0.01) add(i, d[1] / 2, 0, abs(d[1]), 0.2, pipe = TRUE) else add(i, 0, d[2] / 2, 0.2, abs(d[2]), pipe = TRUE) }
      }
    } else if (nd$circ[i]) {
      add(i, 0, 0, 2 * CIRC_R, 2 * CIRC_R, body = TRUE)
      dirs <- rbind(c(0, 1), c(0, -1), c(1, 0), c(-1, 0), c(1, .8), c(-1, .8), c(1, -.8), c(-1, -.8))
      r <- CIRC_R + 0.13; lw <- nd$lw[i]; lh <- nd$lh[i]
      sl <- cbind(sign(dirs[, 1]) * (lw / 2 + r * ifelse(dirs[, 2] == 0, 1, 0.75)), 
                  ifelse(dirs[, 1] == 0, dirs[, 2] * (r + lh / 2), dirs[, 2] * (0.5 * lh + 0.06)), c(0.1, 0.1, 0, 0, .1, .1, .1, .1))
      add(i, sl[1, 1], sl[1, 2], lw, lh, lab = TRUE, slots = sl)
    } else add(i, 0, 0, nd$w[i] + 0.14, nd$h[i] + 0.02, body = TRUE)
  }
  B <- do.call(rbind, B); LS[nrow(B) + 1] <- list(NULL); LS <- LS[seq_len(nrow(B))]
  # units and who travels with whom
  ue <- unique(cbind(u[f], u[t])); ue <- ue[ue[, 1] != ue[, 2], , drop = FALSE]
  nb <- lapply(seq_len(nu), function(j) unique(c(ue[ue[, 1] == j, 2], ue[ue[, 2] == j, 1])))
  chain <- seq_len(nu) %in% u[mat]
  root <- seq_len(nu); lf <- which(!chain & lengths(nb) == 1)
  for (j in lf) { k <- nb[[j]]; if (chain[k] || length(nb[[k]]) > 1 || k < j) root[j] <- k }
  # loops through more than one unit
  g <- rbind(inf[!own, c("from", "to")], data.frame(from = names(dst), to = unname(dst)), data.frame(from = names(src), to = unname(src)))
  g <- unique(g[!is.na(g$to), ])
  cy <- find_cycles(g, 300); cy <- Filter(function(z) length(unique(u[id[z]])) > 1, cy)
  list(n = n, u = u, from = unname(f), to = unname(t), B = B, slots = LS, circ = circ,
       rad = ifelse(nd$type == "stock", 0.55, ifelse(nd$type == "flow", 0.32, ifelse(nd$circ, 0.3, nd$h / 2 + 0.12))),
       flow = nd$type == "flow", root = root, chain = chain, flip = chain & tabulate(u[nd$type == "stock"], nu) == 1, 
       ownend = cbind(unname(id[inf$to[own]]), sign(nd[inf$from[own], "x"] - nd[inf$to[own], "x"])),
       round = nd$type == "flow" | nd$circ, hw = nd$w / 2 + 0.1, hh = nd$h / 2 + 0.1, cy = lapply(cy, function(z) unname(id[z])), ue = ue, mat = mat)
}

## Loops: `part`, the share of all loops that use each of its links (mean), and
## how many units it runs through.
rank_loops <- function(M) {
  if (!length(M$cy)) return(NULL)
  key <- lapply(M$cy, function(z) paste(z, c(z[-1], z[1])))
  tb <- table(unlist(key)) / length(key)
  data.frame(part = vapply(key, function(k) mean(tb[k]), 1),
             units = vapply(M$cy, function(z) length(unique(M$u[z])), 1))
}

## The loops drawn as rings: `main` (an index of M$cy) and up to seven more, at
## less weight; those sharing a link with it run clockwise too. Also which
## chains feed the loops from upstream.
with_loop <- function(M, main) {
  key <- lapply(M$cy, function(z) paste(z, c(z[-1], z[1]))); R <- rank_loops(M)
  M$onc <- numeric(length(M$from)); M$cyc <- list()
  if (!is.null(R)) {
    o <- setdiff(order(-R$part * R$units), main); o <- utils::head(o, 7)
    M$cyc <- lapply(c(main, o), function(i) list(n = M$cy[[i]], w = if (i == main) 1 else 0.3, main = i == main || any(key[[i]] %in% key[[main]])))
    M$onc <- as.numeric(paste(M$from, M$to) %in% unlist(key[c(main, o)[vapply(M$cyc, function(z) z$main, TRUE)]]))
  }
  # chains fed by no loop: they run into what they set, from the left
  onl <- unique(M$u[unlist(M$cy)]); re <- seq_len(max(M$u)) %in% onl
  repeat { nw <- re | seq_along(re) %in% M$ue[re[M$ue[, 1]], 2]; if (all(nw == re)) break; re <- nw }
  k <- which(M$chain[M$u[M$from]] & !re[M$u[M$from]] & M$u[M$from] != M$u[M$to] & length(M$cy) > 0)
  k <- k[!duplicated(M$u[M$from[k]])]
  # (stock, what it sets, its flow: to the stock's left; the stock itself if it has none)
  M$feed <- cbind(M$from[k], M$to[k], vapply(M$from[k], function(i) c(setdiff(which(M$mat & M$u == M$u[i]), i), i)[1], 1)); M
}

## The loop to draw round: the longest that carries the most feedback, once
## detours are out: a loop one step longer than another through the same nodes
## is drawn on the shorter, its detour beside it.
main_loop <- function(M) {
  R <- rank_loops(M); if (is.null(R)) return(NA)
  dt <- vapply(seq_along(M$cy), function(i) any(vapply(seq_along(M$cy), function(j)
    R$units[i] - R$units[j] == 1 && sum(!unique(M$u[M$cy[[j]]]) %in% M$u[M$cy[[i]]]) <= 1 &&
      R$units[j] > 2, TRUE)), TRUE)
  if (all(dt)) dt[] <- FALSE
  s <- R$part * R$units; s[dt] <- -1
  which.max(s)
}

## The placement: node x/y, each chain's shift and mirror (rows by `row`, for
## its clouds), names' offsets from their nodes, each link's bend, and routing
## channels just above and below each chain. `others` are the search's next best
## layouts; each can be given back as `state`.
place_tuned <- function(nd, ed, cm, src, dst, round_ = list(), state = NULL, runs = c(16, 6, 6), sweeps = c(6, 8), T0 = 1) {
  M <- tune_model(nd, ed, cm, src, dst, round_); M <- with_loop(M, main_loop(M))
  if (is.null(state)) {
    starts <- list(place_sfd(nd, ed, cm))
    if (length(M$cyc) && length(unique(M$u[M$cyc[[1]]$n])) > 2)
      starts <- c(list(place_sfd(nd, ed, cm, ring_nodes = nd$name[M$cyc[[1]]$n])), starts)
    state <- rust(td_tune, M, lapply(starts, function(P) list(x = P$x, y = P$y, sgn = as.vector(tapply(P$dir, M$u, `[`, 1)))),
                  runs, sweeps, T0)
  } else state <- list(state)
  R <- state[[1]]
  X <- cbind(R$x, R$y); g <- which(M$mat & !duplicated(M$u))      # one node of each chain
  dir <- ifelse(M$mat, R$sgn[M$u], 1); shift <- matrix(0, max(nd$row, na.rm = TRUE), 2); dir_row <- rep(1, nrow(shift))
  dir_row[nd$row[g]] <- dir[g]; shift[nd$row[g], ] <- cbind(X[g, 1] - dir[g] * nd$x[g], X[g, 2] - nd$y[g])
  B <- M$B; by <- X[B$at, 2] + R$Bdy; ch <- M$mat[B$at]; l <- B$lab
  lab <- data.frame(name = nd$name[B$at[l]], dx = R$Bdx[l], dy = R$Bdy[l])
  list(x = X[, 1], y = X[, 2], shift = shift, dir_row = dir_row, dir = dir, labels = lab,
       bends = data.frame(from = nd$name[M$from], to = nd$name[M$to], phi = R$phi),
       chan = c(tapply(by[ch] + B$hh[ch], M$u[B$at[ch]], max) + 0.25, tapply(by[ch] - B$hh[ch], M$u[B$at[ch]], min) - 0.25),
       others = state[-1])
}

## Copies ("ghosts") of what is used in two far-apart places, as hand-drawn
## diagrams have them: a link that closes no feedback loop, whose target is
## three or more links away from the source's other targets when the source is
## left out, starts from a dashed copy beside that target. Not one that hangs
## on the source alone, or also on a valve of the source: it can sit beside it.
## The source keeps the target nearest the feedback. Diagrams of 20 links or more only.
ghost_sfd <- function(nd, ed) {
  nd$ghost <- FALSE; i <- which(ed$kind == "information" & ed$from != ed$to)
  if (length(i) < 20) return(list(nd = nd, ed = ed))
  nm <- nd$name; A <- matrix(FALSE, length(nm), length(nm), dimnames = list(nm, nm))
  A[cbind(ed$from, ed$to)] <- TRUE
  R <- A; o <- ed$kind == "outflow"; R[cbind(ed$to[o], ed$from[o])] <- TRUE     # a flow moves the stock it drains
  for (k in nm) R <- R | outer(R[, k], R[k, ], "&")     # reachability
  U <- A | t(A); drop <- c()
  for (s in unique(ed$from[i])) {
    j <- i[ed$from[i] == s & !(ed$to[i] %in% ed$to[ed$from == s & ed$kind != "information"])]
    j <- j[!R[cbind(ed$to[j], s)]]; to <- unique(ed$to[j]); if (length(to) < 2) next
    V <- U; V[s, ] <- V[, s] <- FALSE
    own <- c(ed$to[ed$from == s & ed$kind == "outflow"], ed$from[ed$to == s & ed$kind == "inflow"])   # its valves
    hop <- function(a) { d <- stats::setNames(rep(Inf, length(nm)), nm); d[a] <- 0
      for (q in nm) d <- pmin(d, apply(ifelse(V, 1, Inf) + d, 2, min)); d }
    home <- to[order(-(R[cbind(to, to)] %in% TRUE), -colSums(U)[to])][1]; near <- hop(home)
    for (a in setdiff(to, home)) if (near[[a]] >= 3 && is.finite(near[[a]]) && !any(U[a, own])) drop <- c(drop, j[ed$to[j] == a])
  }
  for (q in drop) {
    g <- nd[ed$from[q], ]; g$name <- rownames(g) <- paste0("@", ed$from[q], "@", ed$to[q])
    if (g$type == "flow") { g$type <- "aux"; g$circ <- any(nd$circ); g$h <- g$h + CIRC_R * g$circ }
    g$ghost <- TRUE; g$row <- NA; ed$from[q] <- g$name; nd <- rbind(nd, g)
  }
  list(nd = nd, ed = ed)
}

## The tuner's arcs as routed links (see route_links()); a stock's link to its
## own valve is a low arc from the stock's side edge, just above the pipe. A
## link that still enters a node is routed anew.
tuned_route <- function(L, bends, soft) {
  info <- L$info; nd <- L$nodes; bx <- L$boxes
  v <- match(nd$name[nd$type == "flow"], rownames(bx)); bx$circ[v] <- TRUE; bx$w[v] <- bx$h[v] <- 2 * VALVE_R - 0.06
  phi <- bends$phi[match(paste(info$from, info$to), paste(bends$from, bends$to))]
  res <- own_links(L); own <- lengths(res) > 0
  for (i in which(!own)) {
    a <- bx[info$from[i], ]; b <- bx[info$to[i], ]; ph <- phi[i]; p0 <- c(a$x, a$y); p1 <- c(b$x, b$y)
    if (info$own[i] && abs(a$y - b$y) < 0.01) {
      d <- sign(b$x - a$x); p0 <- c(a$x + d * a$w / 2, a$y + min(0.24, 0.35 * a$h)); ph <- d * 0.55 }
    if (is.na(ph)) next
    full <- arc_pts(p0, p1, ph, 160)
    pts <- if (info$own[i]) full[!inside(full, b), , drop = FALSE] else clip_curve(full, a, b)
    if (NROW(pts) > 3) res[[i]] <- list(sc = 0, pts = pts, full = full, seg = segs(pts, 3))
  }
  body <- bx[!bx$lab & nzchar(bx$name), ]
  redo <- which(!own & vapply(seq_along(res), function(i) is.null(res[[i]]) ||
    box_hits(res[[i]]$pts, body[!body$name %in% c(info$from[i], info$to[i]), ]) > 0, TRUE))
  lb <- nd[nd$circ, ]; if (nrow(lb)) soft <- rbind(soft, data.frame(x = lb$lx, y = lb$ly, w = lb$lw, h = lb$lh))   # round names too
  if (length(redo)) route_links(bx, info, L$chan, soft = soft, keep = res, redo = redo, arc = TRUE) else route_draw(res, info)
}
