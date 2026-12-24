## Drawing sd_diagram objects. Everything here is internal; the entry point is
## autoplot.sd_diagram() in diagram.R. Positions are in "data units" of
## UNIT_IN inches; every style value travels in `k` (a palette plus fonts).

UNIT_IN <- 0.75
CIRC_R  <- 0.18       # radius of a variable drawn as a circle
VIEW_PX <- CIRC_R / 9 # data units per pixel of a STELLA view (its circles are 18 px)
VALVE_R <- 0.19       # radius of a valve
VIEW_PT <- 0.88       # STELLA draws an n pt name n * 0.88 px of its canvas high (measured
                      # on the figures Rammelt 2019 exported from STELLA)
CHAR_W  <- 0.088      # data units per character at FONT size, when no metrics
LINE_H  <- 0.19
FONT    <- 3
FONT_CHAIN <- c("Inter", "Avenir Next", "Helvetica Neue", "Helvetica", "Arial",
                "DejaVu Sans")

## ---- palettes -------------------------------------------------------------------
## Roles: *_fill/_line/_text per node type; *_lw stroke weights; loop{R,B,Q}_* are
## the ribbon hue plus badge fill/line/text; band_a = ribbon opacity.
PALETTES <- list(
  # cool slate ramp, one blue accent for material flow and feedback loops;
  # a muted green/red pair only for link polarity
  mono = list(
    bg = "#F8F9FB", ink = "#14171F", muted = "#5F6673", rule = "#E3E6EB",
    shadow = "#0F172A",
    stock_fill = "#FFFFFF", stock_line = "#434A57", stock_text = "#14171F", stock_lw = 0.6,
    chip_fill = "#F1F3F6", chip_line = "#F1F3F6", chip_text = "#4A5261",
    pipe_out = "#8FA7EC", pipe_in = "#E4EBFC", valve = "#2F5BD3", valve_fill = "#FFFFFF",
    flow_fill = "#FFFFFF", flow_line = "#D3D8E0", flow_text = "#2E3440", flow_lw = 0.4,
    aux_fill = "#EEF0F3", aux_line = "#D9DDE3", aux_text = "#2E3440", aux_lw = 0.4,
    const_fill = "#F8F9FB", const_line = "#CDD2DA", const_text = "#5A616D", const_lw = 0.45,
    cloud_fill = "#EEF0F3", cloud_line = "#CDD2DA",
    info = "#A3AAB6",
    plus_fill = "#E3F1EA", plus_text = "#1F6B45",
    minus_fill = "#FBE7E4", minus_text = "#B3261E",
    loopR = "#2F5BD3", loopR_fill = "#2F5BD3", loopR_line = "#2F5BD3", loopR_text = "#FFFFFF",
    loopB = "#2F5BD3", loopB_fill = "#E4EBFC", loopB_line = "#9DB2EE", loopB_text = "#1E43A8",
    loopL = "#8A93A3", loopL_fill = "#EEF0F3", loopL_line = "#CDD2DA", loopL_text = "#4A5261",
    band_a = 0.14),
  # Okabe-Ito, muted: stock blue, flow bluish green, variable orange, constant
  # reddish purple; loops R vermilion, B sky blue
  oi = list(
    bg = "#FAFAF8", ink = "#1A1A1A", muted = "#5E5E5E", rule = "#E5E5E0",
    shadow = "#1A1A1A",
    stock_fill = "#E8F1F8", stock_line = "#7FB2D6", stock_text = "#004A75", stock_lw = 0.55,
    chip_fill = "#FFFFFF", chip_line = "#BCD6EA", chip_text = "#005A8C",
    pipe_out = "#7CC7B0", pipe_in = "#E1F2EC", valve = "#009E73", valve_fill = "#FFFFFF",
    flow_fill = "#E6F4EF", flow_line = "#9CD3C1", flow_text = "#005E44", flow_lw = 0.4,
    aux_fill = "#FDF3DE", aux_line = "#EDC878", aux_text = "#7A4F00", aux_lw = 0.4,
    const_fill = "#FAFAF8", const_line = "#DDB0CB", const_text = "#8C3C6C", const_lw = 0.45,
    cloud_fill = "#F0F0EC", cloud_line = "#D6D6D0",
    info = "#A6A6A0",
    plus_fill = "#E3F1FA", plus_text = "#11608F",
    minus_fill = "#FBE9DE", minus_text = "#A34300",
    loopR = "#D55E00", loopR_fill = "#FBE9DE", loopR_line = "#EDB08A", loopR_text = "#A34300",
    loopB = "#56B4E9", loopB_fill = "#E3F1FA", loopB_line = "#A5D3F0", loopB_text = "#11608F",
    loopL = "#999990", loopL_fill = "#F0F0EC", loopL_line = "#D6D6D0", loopL_text = "#55554F",
    band_a = 0.16),
  # black ink: all text #000 on light fills; black outlines/pipes/links with a thin
  # white halo so they also read on dark pages. Loops and signs are told apart by
  # fill, outline weight and dashing, not hue. Extra keys (all optional elsewhere):
  # halo (NA = none), halo_w, link_lw, const_lty, sign_ring, loop{R,B,L}_lw/_lty, loopB_band_lty.
  black = list(
    bg = "#FFFFFF", ink = "#000000", muted = "#000000", rule = "#000000",
    shadow = "#000000",
    stock_fill = "#FFFFFF", stock_line = "#000000", stock_text = "#000000", stock_lw = 0.9,
    chip_fill = "#EDEDED", chip_line = "#000000", chip_text = "#000000",
    pipe_out = "#000000", pipe_in = "#FFFFFF", valve = "#000000", valve_fill = "#FFFFFF",
    flow_fill = "#FFFFFF", flow_line = "#000000", flow_text = "#000000", flow_lw = 0.8,
    aux_fill = "#E6E6E6", aux_line = "#000000", aux_text = "#000000", aux_lw = 0.6,
    const_fill = "#FFFFFF", const_line = "#000000", const_text = "#000000", const_lw = 0.8,
    cloud_fill = "#FFFFFF", cloud_line = "#000000",
    info = "#000000",
    plus_fill = "#FFFFFF", plus_text = "#000000",
    minus_fill = "#A6A6A6", minus_text = "#000000",
    loopR = "#7A7A7A", loopR_fill = "#A6A6A6", loopR_line = "#000000", loopR_text = "#000000",
    loopB = "#7A7A7A", loopB_fill = "#FFFFFF", loopB_line = "#000000", loopB_text = "#000000",
    loopL = "#7A7A7A", loopL_fill = "#FFFFFF", loopL_line = "#000000", loopL_text = "#000000",
    band_a = 0.4,
    halo = "#FFFFFF", halo_w = 1.3, link_lw = 1.1, const_lty = "22", sign_ring = "#000000",
    loopR_lw = 1.6, loopB_lw = 0.8, loopL_lw = 0.8, loopR_lty = "solid", loopB_lty = "solid",
    loopL_lty = "22", loopB_band_lty = "32",
    # style knobs (optional everywhere): text weight/size bump, continuous corners
    # ("round" for circular), pipe walls, flow name as haloed text above the valve
    font_w = "semibold", font_w_const = "medium", txt_up = 0.4,
    corner = "squircle", corner_k = 0.5, corner_max = 0.45,
    pipe_w_out = 4.0, pipe_w_in = 2.5,
    flow_above = TRUE, text_halo = "#FFFFFF", text_halo_w = 0.028))

## monochrome print style of a journal figure (e.g. Rammelt 2019, Fig 4): hairline
## black on white, square stocks, hollow pipes and arrowheads, tapped valves,
## regular text, no shadows or halos. Extra keys: flat (no shadows), head_fill,
## valve_tap, valve_hub, stock_bold, stock_txt, stock_min (smallest stock w, h),
## arrow_len (link arrowheads, inches), fonts (families to try, first first).
PALETTES$paper <- utils::modifyList(PALETTES$black, list(
  stock_lw = 0.5, flow_lw = 0.4, aux_fill = "#FFFFFF", aux_lw = 0.45,
  const_lw = 0.45, chip_fill = "#FFFFFF", chip_line = "#FFFFFF",
  flow_line = "#FFFFFF", minus_fill = "#D9D9D9", loopR_fill = "#D9D9D9",
  halo = NA_character_, link_lw = 0.5, font_w = "normal", font_w_const = "normal", txt_up = 0.3,
  const_lty = "solid", arrow_len = 0.1, fonts = c("Helvetica", "Arial", "Helvetica Neue", "DejaVu Sans"),
  corner = "square", pipe_w_out = 3.4, pipe_w_in = 2.0, flow_above = FALSE,
  text_halo = "#FFFFFF", text_halo_w = 0.02,
  flat = TRUE, head_fill = "#FFFFFF", valve_tap = TRUE, valve_hub = 0,
  stock_bold = FALSE, stock_txt = 0, stock_min = c(1.2, 0.8)))

## Validate user colour overrides (a named list) against every known palette key,
## then merge them onto the chosen palette.
apply_colors <- function(pal, colors) {
  if (is.null(colors)) return(pal)
  ok <- unique(unlist(lapply(PALETTES, names)))
  if (!is.list(colors) || is.null(names(colors)) || any(!nzchar(names(colors))))
    stop("`colors` must be a named list.", call. = FALSE)
  # aliases: text = every *_text role, link = the influence-link colour
  al <- list(text = grep("_text$", names(pal), value = TRUE), link = "info")
  for (n in intersect(names(colors), names(al))) {
    colors[al[[n]]] <- colors[n]; colors[[n]] <- NULL }
  bad <- setdiff(names(colors), ok)
  if (length(bad)) stop("Unknown colour role(s): ", paste(bad, collapse = ", "),
                        ". Known: ", paste(ok, collapse = ", "), call. = FALSE)
  # a role whose defaults are all "#RRGGBB" takes a colour; the rest (weights,
  # line types, ...) take a single value of the default's type
  for (n in names(colors)) {
    v <- colors[[n]]
    dv <- unlist(lapply(PALETTES, `[[`, n))
    is_col <- is.character(dv) && all(grepl("^#", dv[!is.na(dv)]))
    good <- length(v) == 1L && !is.na(v) && (if (is_col) is.character(v) &&
      !inherits(tryCatch(grDevices::col2rgb(v), error = identity), "error")
      else !is.numeric(dv) || is.numeric(v))
    if (!good) sd_abort(sprintf("`colors$%s` = %s is not a valid %s.", n,
                                paste(deparse(v), collapse = ""),
                                if (is_col) "colour" else "value"),
                        i = if (is_col) "Use one colour name or hex code, e.g. \"grey40\" or \"#FFF4D6\"."
                            else sprintf("Use a single value like the default, %s.", deparse(dv[[1]])))
  }
  pal[names(colors)] <- colors
  pal
}

## Thin halo under a path layer (no-op unless the palette sets `halo`).
halo_path <- function(p, k, data, lw, arrow = NULL, ...) {
  if (is.null(k$halo) || is.na(k$halo)) return(p)
  p + ggplot2::geom_path(data = data, xy(group = .data$id), colour = k$halo,
                         linewidth = lw + (k$halo_w %||% 0), lineend = "round",
                         linejoin = "round", arrow = arrow, ...)
}
halo_poly <- function(p, k, data, lw) {
  if (is.null(k$halo) || is.na(k$halo)) return(p)
  p + ggplot2::geom_polygon(data = data, xy(group = .data$id), fill = k$halo,
                            colour = k$halo, linewidth = lw + (k$halo_w %||% 0), linejoin = "round")
}

## Can the device the plot will be printed on see systemfonts-registered
## variants? The open device decides; with none open, the one R would open
## (getOption("device"): "RStudioGD", or a ragg/svglite/httpgd function).
ragg_device <- function() {
  dev <- names(grDevices::dev.cur())
  if (dev == "null device") {
    o <- getOption("device")
    dev <- if (is.character(o)) o else if (is.function(o)) environmentName(environment(o)) else ""
  }
  grepl("^(agg|ragg|RStudioGD|devSVG|svglite|httpgd)", dev)
}

## First installed family of FONT_CHAIN. pdf()/postscript() only know their own
## font tables (Latin-1), so an open one of those gets "sans" and ASCII glyphs,
## as does a non-UTF-8 locale, and so does a plot built with no device open
## unless the default device is ragg-capable (`ragg`).
diagram_fonts <- function(ragg = ragg_device(), chain = FONT_CHAIN) {
  sf <- requireNamespace("systemfonts", quietly = TRUE)
  ps <- !ragg && names(grDevices::dev.cur()) %in% c("pdf", "postscript", "null device")
  utf8 <- isTRUE(l10n_info()[["UTF-8"]])
  fam <- "sans"
  if (sf && !ps) {
    have <- intersect(chain, systemfonts::system_fonts()$family)
    if (length(have)) fam <- have[[1]]
  }
  # metrics only for a real family, and only if freetype can read it
  sf <- sf && fam != "sans" &&
    !inherits(try(systemfonts::string_width("x", family = fam), silent = TRUE), "try-error")
  list(fam = fam, sf = sf,
       minus = if (utf8 && !ps) "\u2212" else "-",
       dot = if (utf8) " \u00b7 " else " - ")
}

## Register the palette's text weights as font variants (ragg/systemfonts only);
## k$fam_r / k$fam_c are the families for plain and constant text. Base devices
## (png(), quartz(), knitr's default) cannot see registered variants, so those
## keep the regular weight.
font_weights <- function(k, ragg = ragg_device()) {
  k$fam_r <- k$fam_c <- k$fam
  if (!k$sf || !ragg) return(k)
  reg <- function(w) { if (is.null(w) || w == "normal") return(k$fam)
    nm <- paste0("tidysd_", k$fam, "_", w)
    if (nm %in% systemfonts::registry_fonts()$family) return(nm)      # from an earlier drawing: registering is slow
    # a family without that weight (e.g. DejaVu Sans has no semibold) keeps regular
    ok <- tryCatch({ systemfonts::register_variant(nm, k$fam, weight = w); TRUE },
                   error = function(e) FALSE)
    if (ok) nm else k$fam }
  k$fam_r <- reg(k$font_w); k$fam_c <- reg(k$font_w_const %||% k$font_w)
  k
}

## Width (data units) of the widest line of each label.
text_w <- function(lab, k, size = FONT) {
  size <- size + (k$txt_up %||% 0)
  ls <- strsplit(lab, "\n", fixed = TRUE); sz <- rep_len(size, length(ls))
  # note: the metrics branch passes the whole `size` vector (recycled by
  # systemfonts); kept as is because the released look depends on it
  vapply(seq_along(ls), function(i) max(
    if (k$sf) systemfonts::string_width(ls[[i]], family = k$fam_r %||% k$fam, size = size * ggplot2::.pt,
                                        res = 72) / 72 / UNIT_IN
    else nchar(ls[[i]]) * CHAR_W * sz[i] / FONT), 1)
}

## Greedy wrap at spaces, underscores and CamelCase joins (the join itself is
## dropped, so "TotalCumulativeSales" becomes "TotalCumulative\nSales").
wrap_label <- function(x, width = 14) unname(mapply(function(s, width) {
  s <- gsub("([a-z0-9])([A-Z])", "\\1\r\\2", gsub("_", " ", s))
  tok <- regmatches(s, gregexpr("[^ \r]+[ \r]?", s))[[1]]
  out <- character(); cur <- ""
  for (t in tok) if (nzchar(cur) && nchar(trimws(paste0(cur, t))) > width) {
    out <- c(out, cur); cur <- t } else cur <- paste0(cur, t)
  paste(gsub("\r", "", trimws(c(out, cur))), collapse = "\n")
}, x, width))

label_box <- function(lab, k, pad_w = 0.2, pad_h = 0.14, size = FONT)
  list(w = text_w(lab, k, size) + pad_w,
       h = lengths(strsplit(lab, "\n", fixed = TRUE)) * LINE_H * (size + (k$txt_up %||% 0)) / FONT + pad_h)

## ---- geometry helpers -------------------------------------------------------------

bez3 <- function(p0, c1, c2, p1, n = 80) {
  t <- seq(0, 1, length.out = n); u <- 1 - t
  cbind(x = u^3 * p0[1] + 3 * u^2 * t * c1[1] + 3 * u * t^2 * c2[1] + t^3 * p1[1],
        y = u^3 * p0[2] + 3 * u^2 * t * c1[2] + 3 * u * t^2 * c2[2] + t^3 * p1[2])
}

## points of `pts` inside one box (a circle when `box$circ`)
inside <- function(pts, box, pad = 0.07) {
  dx <- pts[, 1] - box$x; dy <- pts[, 2] - box$y
  if (isTRUE(box$circ)) return(dx^2 + dy^2 <= (box$w / 2 + pad)^2)
  abs(dx) <= box$w / 2 + pad & abs(dy) <= box$h / 2 + pad
}

## Circular arc from p0 to p1 leaving at `phi` radians to the left of the
## chord (a STELLA connector; it arrives at -phi). phi = 0 is the chord.
arc_pts <- function(p0, p1, phi, n = 60) {
  d <- p1 - p0; c0 <- sqrt(sum(d^2)); t <- seq(0, 1, length.out = n)
  if (abs(phi) < 1e-3) return(cbind(x = p0[1] + t * d[1], y = p0[2] + t * d[2]))
  R <- c0 / (2 * sin(abs(phi))); th0 <- atan2(d[2], d[1]) + phi
  s <- sign(phi)          # phi > 0: turns clockwise, centre right of the start tangent
  C <- p0 + s * R * c(sin(th0), -cos(th0))
  a <- atan2(p0[2] - C[2], p0[1] - C[1]) - 2 * phi * t
  cbind(x = C[1] + R * cos(a), y = C[2] + R * sin(a))
}

## Where the ray from q through p enters box `b` (x, y, w, h); p if it misses.
edge_hit <- function(q, p, b) {
  d <- p - q; lo <- c(b$x - b$w / 2, b$y - b$h / 2); hi <- c(b$x + b$w / 2, b$y + b$h / 2)
  t0 <- -Inf; t1 <- Inf
  for (a in 1:2) {
    if (abs(d[a]) < 1e-9) { if (q[a] < lo[a] || q[a] > hi[a]) return(p); next }
    t <- sort(c(lo[a] - q[a], hi[a] - q[a]) / d[a]); t0 <- max(t0, t[1]); t1 <- min(t1, t[2])
  }
  if (t0 > t1 || t0 <= 0) p else q + t0 * d
}

## Centre of a name block (lw x lh) beside a node at (x, y) (a circle of
## radius hw if `round`, else a box hw x hh half-size), as STELLA places it,
## measured on Rammelt's exported figures: on side "left" or "right" the
## middle of the block's near edge sits `side_gap` out from the node's edge,
## turned by `angle` (degrees anticlockwise from east) round the node's centre,
## so at 45 degrees a name on the right rises beside the node; on "top" or
## "bottom" the block sits `gap` above or below; "center" is on the node.
view_label_xy <- function(x, y, hw, hh, round, side, angle, lw, lh, gap = 0.1, side_gap = 0.2) {
  a <- c(right = 0, top = 90, left = 180, bottom = 270)[side]
  a <- ifelse(is.na(angle), ifelse(is.na(a), 270, a), angle) * pi / 180
  ux <- cos(a); uy <- sin(a)
  lr <- side %in% c("left", "right")
  k <- ifelse(round, 1, 1 / pmax(abs(ux), abs(uy), 1e-9))   # box: out to its edge
  r <- ifelse(lr, hw + side_gap, hh + gap)
  ax <- x + ux * k * ifelse(round | lr, r, hw + gap); ay <- y + uy * k * ifelse(round, r, hh + gap)
  cbind(ifelse(side %in% "center", x, ax + ifelse(lr, sign(ux) * lw / 2, 0)),
        ifelse(side %in% "center", y, ay + ifelse(lr, 0, sign(uy) * lh / 2)))
}

## STELLA connector: a circular arc leaving box `a` (on its edge) at `angle`
## (radians anticlockwise from east), ending where it meets box `b`. A box is
## round (a circle of radius `r`) when r is given, else a rectangle.
view_arc <- function(a, b, angle, ra = NA, rb = NA, pad = 0.02) {
  u <- c(cos(angle), sin(angle)); c0 <- c(a$x, a$y)
  p0 <- if (!is.na(ra)) c0 + ra * u else c0 + u / max(abs(u[1]) / (a$w / 2), abs(u[2]) / (a$h / 2))
  p1 <- c(b$x, b$y); d <- p1 - p0
  phi <- (angle - atan2(d[2], d[1]) + pi) %% (2 * pi) - pi
  full <- arc_pts(p0, p1, phi, 160)
  ins <- if (!is.na(rb)) (full[, 1] - b$x)^2 + (full[, 2] - b$y)^2 <= (rb + pad)^2 else
    abs(full[, 1] - b$x) <= b$w / 2 + pad & abs(full[, 2] - b$y) <= b$h / 2 + pad
  i <- which(ins)[1]
  pts <- full[seq_len(if (is.na(i)) nrow(full) else max(2, i - 1)), , drop = FALSE]
  list(sc = 0, pts = pts, full = full, seg = segs(pts, 3))
}

## rows of `bx` that the polyline enters, in the order it enters them
box_first <- function(pts, bx, pad = 0) {
  if (!NROW(bx) || !nrow(pts)) return(integer())
  hw <- bx$w / 2 + pad; hh <- bx$h / 2 + pad; xr <- range(pts[, 1]); yr <- range(pts[, 2])
  hit <- which(bx$x + hw >= xr[1] & bx$x - hw <= xr[2] & bx$y + hh >= yr[1] & bx$y - hh <= yr[2])
  if (!length(hit)) return(integer())   # boxes off the curve's bounding box cannot be hit
  n <- nrow(pts)
  m <- abs(outer(pts[, 1], bx$x[hit], "-")) <= rep(hw[hit], each = n) &
    abs(outer(pts[, 2], bx$y[hit], "-")) <= rep(hh[hit], each = n)
  k <- which(colSums(m) > 0)
  hit[k][order(apply(m[, k, drop = FALSE], 2, which.max))]
}
box_hits <- function(pts, bx, pad = 0) length(box_first(pts, bx, pad))

## Corner points of the padded boxes the detours may turn at, and the distances
## between those that see each other (src/rust/src/route.rs).
vis_graph <- function(bx) rust(td_graph, bx)

## polyline -> segment matrix (x1, y1, x2, y2), every `by`-th point
segs <- function(pts, by = 1) {
  pts <- pts[unique(c(seq(1, nrow(pts), by), nrow(pts))), , drop = FALSE]
  n <- nrow(pts); cbind(pts[-n, 1], pts[-n, 2], pts[-1, 1], pts[-1, 2])
}

## proper crossings between two segment sets
n_cross <- function(A, B) rust(td_cross, A, B)

## Keep the stretch of the curve between leaving the source and entering the
## target, so arrowheads land on box edges instead of under the box.
clip_curve <- function(pts, from, to) {
  out_from <- which(!inside(pts, from)); out_to <- which(!inside(pts, to))
  if (!length(out_from) || !length(out_to)) return(NULL)
  i0 <- min(out_from)
  i1 <- max(out_to[out_to >= i0], i0)
  if (i1 - i0 < 2) return(NULL)
  pts[i0:i1, , drop = FALSE]
}

cloud_poly <- function(x, y, r = 0.26, id) {
  th <- seq(0, 2 * pi, length.out = 120)
  rr <- r * (0.82 + 0.25 * abs(sin(3.5 * th)))
  data.frame(x = x + rr * cos(th), y = y + 0.75 * rr * sin(th), id = id)
}

arrow_head <- function(tip, dir, len = 0.26, wid = 0.3, id) {
  dir <- dir / sqrt(sum(dir^2)); nrm <- c(-dir[2], dir[1])
  base <- tip - len * dir
  data.frame(x = c(tip[1], base[1] + nrm[1] * wid / 2, base[1] - nrm[1] * wid / 2),
             y = c(tip[2], base[2] + nrm[2] * wid / 2, base[2] - nrm[2] * wid / 2),
             id = id)
}

## ---- SFD layout -------------------------------------------------------------------

## Left-to-right order of a chain's stocks: `ord` (following the flows) unless
## moving stocks one at a time leaves fewer flows to go round others, then
## shorter ones, then fewer running right to left.
chain_order <- function(ord, src, dst) {
  f <- which(src %in% ord & dst %in% ord & src != dst)
  cost <- function(o) {
    i <- match(src[f], o); j <- match(dst[f], o); s <- abs(i - j); at <- pmin(i, j)[s == 1]
    line <- unique(at); fwd <- at[(j > i)[s == 1]]     # one flow on the line per pair of neighbours
    c(10 * (length(f) - length(line)) + sum(s) + 1.5 * sum(!line %in% fwd), length(f) - length(line))
  }
  best <- cost(ord)
  while (best[2] > 0) {
    n <- length(ord); m <- expand.grid(i = seq_len(n), k = seq_len(n) - 1L)
    os <- lapply(seq_len(nrow(m)), function(r) append(ord[-m$i[r]], ord[m$i[r]], m$k[r]))
    cs <- vapply(os, cost, numeric(2)); r <- which.min(cs[1, ])
    if (cs[1, r] > best[1] - 1e-9) break
    ord <- os[[r]]; best <- cs[, r]
  }
  ord
}

## What does not fit on a chain's line, relative to it (y = 0): boundary flows
## above (sources) and below (sinks) their stock, and stock-to-stock flows `mid`
## (f, from stock i to stock j of `ord`) that go round, each on a track of its
## own below the line or, where that is freer, above. The pipes meeting a
## stock's edge share it out so that nested ones do not cross.
chain_round <- function(nd, ord, inl, bnd, mid) {
  vert <- NULL; ns <- length(ord); S <- nd[ord, ]
  lh <- function(f) if (length(f)) nd[f, "h"] - 0.14 else numeric()
  nv <- cbind(lengths(lapply(bnd, `[[`, "up")), lengths(lapply(bnd, `[[`, "down")))   # by stock; up, down
  deep <- function(n) ifelse(n > 0, 2.1 + 1.5 * (ceiling(n / 2) - 1) + 0.25, 0)       # reach of n of them
  mid$lo <- pmin(mid$i, mid$j); mid$hi <- pmax(mid$i, mid$j); mid <- mid[order(mid$hi - mid$lo), ]
  mid$side <- mid$d <- numeric(nrow(mid))
  for (r in seq_len(nrow(mid))) {
    m <- mid[r, ]; o <- mid[seq_len(r - 1), ]; k <- m$lo:m$hi
    o <- o[pmax(o$lo, m$lo) < pmin(o$hi, m$hi) | (o$lo == m$lo & o$hi == m$hi), ]
    part <- (o$lo < m$lo & o$hi < m$hi) | (o$lo > m$lo & o$hi > m$hi)      # must cross on one side
    busy <- function(z) sum((1 + 3 * part)[o$side == z]) + 1.5 * sum(nv[k, 1 + (z < 0)]) + 0.5 * (z > 0)
    z <- if (busy(1) < busy(-1)) 1 else -1
    o <- o[o$side == z, ]; me <- lh(m$f); h <- S$h[k] / 2
    d <- max(h + 1, deep(nv[k, 1 + (z < 0)]) + 0.65 + (z > 0) * (me + 0.1),
             if (z < 0) c(h + S$lout[k] * (S$lh[k] + 0.1), 0.25 + lh(stats::na.omit(inl[k[-1]]))) + 0.75
             else h + 0.6 + me,
             if (nrow(o)) o$d + 0.85 + if (z < 0) lh(o$f) else me)
    mid$side[r] <- z; mid$d[r] <- d
  }
  # places on each stock's top and bottom edge, left to right: pipes off to the
  # left (nearest track first), boundary flows, pipes off to the right
  xa <- xb <- numeric(nrow(mid))
  for (s in seq_len(ns)) for (z in c(1, -1)) {
    a <- which(mid$i == s & mid$side == z); b <- which(mid$j == s & mid$side == z); self <- mid$i == mid$j
    v <- bnd[[s]][[if (z > 0) "up" else "down"]]; n <- length(v)
    E <- data.frame(r = c(a, b), src = rep(c(TRUE, FALSE), c(length(a), length(b))))
    g <- ifelse(self[E$r], ifelse(E$src, -1, 1) * 1e-3, sign(ifelse(E$src, mid$j[E$r], mid$i[E$r]) - s))
    key <- c(g * (100 - mid$d[E$r]), numeric(n)); m <- length(key); if (!m) next
    wide <- S$w[s] / 2 - 0.22
    x <- S$x[s] + (if (m == 1) 0 else seq(-1, 1, length.out = m) *
      if (any(self[E$r])) wide else min(wide, (if (n) 0.5 else 0.35) * (m - 1)))[rank(key, ties.method = "first")]
    for (q in seq_len(nrow(E))) if (E$src[q]) xa[E$r[q]] <- x[q] else xb[E$r[q]] <- x[q]
    if (!n) next
    x <- x[nrow(E) + seq_len(n)]; p <- pmin(seq_len(n), rev(seq_len(n)))   # outer pair short, inner ones longer
    y <- 1.25 + 1.5 * (p - 1)
    side <- if (n == 1) (if (any(g > 0) && !any(g < 0)) -1 else 1) else ifelse(seq_len(n) <= n / 2, -1, 1)
    vert <- rbind(vert, data.frame(f = v, x = x, y = z * y, cloud = z * (y + 0.85), side = side))
  }
  path <- lapply(seq_len(nrow(mid)), function(r) { m <- mid[r, ]; y <- m$side * m$d
    # the valve in the widest stretch no other pipe comes down through
    q <- which(mid$side == m$side & mid$d > m$d); q <- c(xa[q], xb[q]); e <- sort(c(xa[r], xb[r]))
    q <- c(e[1], sort(q[q > e[1] & q < e[2]]), e[2]); w <- which.max(diff(q) + 1e-6 * (length(q) - seq_along(q[-1])))
    list(x = (q[w] + q[w + 1]) / 2, path = rbind(c(xa[r], m$side * S$h[m$i] / 2), c(xa[r], y), c(xb[r], y),
                                                 c(xb[r], m$side * S$h[m$j] / 2))) })
  list(vert = vert, path = stats::setNames(path, mid$f))
}

## A stock's link to a valve on a pipe that leaves its top or bottom edge runs
## along that pipe, on its inside (`path`, from the stock's end); NULL for a
## pipe on the line. As in route_links()' `$res`.
own_link <- function(v, path, side, into) {
  s <- path[1, ]; y <- sign(path[2, 2] - s[2]); if (abs(path[2, 1] - s[1]) > 1e-6) return(NULL)
  off <- if (into) 0.3 else 0.22                      # clear of the pipe's arrowhead
  if (nrow(path) == 2) {                              # up or down to the valve, away from its name
    p0 <- s - c(side * off, 0); p1 <- v - c(side * VALVE_R, y * 0.06)
    pts <- bez3(p0, p0 + c(-side * 0.05, y * 0.25), p1 - c(side * 0.22, y * 0.12), p1, 40)
  } else if (abs(v[1] - s[1]) < 1) {                  # close by: straight down to the valve's shoulder
    d <- sign(v[1] - s[1]); p0 <- s + c(d * off, 0); p1 <- v - c(d * 0.15, y * 0.13)
    pts <- bez3(p0, p0 + c(0, y * 0.4), p1 - c(d * 0.05, y * 0.3), p1, 40)
  } else {
    d <- sign(v[1] - s[1]); x <- s[1] + d * off; yy <- v[2] - y * 0.24; xe <- v[1] - d * VALVE_R
    r <- min(0.5, abs(xe - x) / 2, abs(yy - s[2]) * 0.8); p1 <- c(xe, v[2] - y * 0.1)
    pts <- rbind(c(x, s[2]), bez3(c(x, yy - y * r), c(x, yy), c(x, yy), c(x + d * r, yy), 30),
                 bez3(c(max(d * x + r, d * xe - 0.5) * d, yy), c(xe - d * 0.2, yy), c(xe - d * 0.15, yy), p1, 20))
  }
  colnames(pts) <- c("x", "y"); list(sc = 0, pts = pts, full = pts, seg = segs(pts, 3))
}
own_links <- function(L) {
  nd <- L$nodes
  lapply(seq_len(nrow(L$info)), function(i) { f <- L$info$to[i]; pa <- L$pipes[[f]]$path
    if (!isTRUE(L$info$own[i]) || is.null(pa)) return(NULL)
    v <- unlist(nd[f, c("x", "y")]); s <- nd[L$info$from[i], ]
    at <- function(p) abs(abs(p[2] - s$y) - s$h / 2) < 1e-6 && abs(p[1] - s$x) <= s$w / 2 + 1e-6
    n <- nrow(pa); into <- !at(pa[1, ]); if (into && !at(pa[n, ])) return(NULL)
    own_link(unname(v), unname(if (into) pa[n:1, ] else pa), if (nd[f, "lsd"] < 0) -1 else 1, into) })
}

layout_sfd <- function(d, k, initials = NULL, o = list()) {
  nd <- as.data.frame(d$nodes, stringsAsFactors = FALSE)
  ed <- as.data.frame(d$edges, stringsAsFactors = FALSE)
  st <- nd$type == "stock"
  nd$label <- wrap_label(nd$name, ifelse(st, 16, 14))
  # a view (the hand layout of a STELLA file): its line breaks, sizes, label sides
  view <- if (inherits(o$layout, "sd_view")) o$layout
  vn <- if (!is.null(view)) view$nodes[match(nd$name, view$nodes$name), ]
  inv <- if (is.null(vn)) logical(nrow(nd)) else !is.na(vn$name)
  if (!is.null(vn)) rownames(vn) <- nd$name
  if (any(inv)) {
    i <- inv & !is.na(vn$label); nd$label[i] <- vn$label[i]
    nd$fill <- ifelse(inv, vn$fill, NA_character_)
  }
  bx <- label_box(nd$label, k)
  nd$w <- bx$w; nd$h <- bx$h
  # circles: room for the circle and its outside label while placing
  nd$circ <- identical(o$shape, "circle") & !nd$type %in% c("stock", "flow")
  nd$lw <- bx$w - 0.2; nd$lh <- bx$h - 0.14
  nd$h[nd$circ] <- nd$h[nd$circ] + CIRC_R
  nd$dir <- 1                                 # chain direction: 1 left to right
  sb <- label_box(nd$label[st], k, size = FONT + (k$stock_txt %||% 1.3))   # stock text is larger
  mn <- k$stock_min %||% c(1.55, 1.05)
  nd$w[st] <- pmax(mn[1], sb$w + 0.4); nd$h[st] <- pmax(mn[2], sb$h + 0.6)
  nd$lw[st] <- sb$w - 0.2; nd$lh[st] <- sb$h - 0.14       # its name, drawn larger
  if (any(inv & st)) {      # the file's size; grown only to hold a name drawn inside
    j <- which(inv[st]); i <- which(st)[j]; cen <- vn$label_side[i] %in% "center"
    nd$w[i] <- pmax(vn$w[i] * VIEW_PX, ifelse(cen, sb$w[j] + 0.1, 0))
    nd$h[i] <- pmax(vn$h[i] * VIEW_PX, ifelse(cen, sb$h[j], 0))
  }
  # stocks all one size, a name too wide for it under the box (paper style)
  one <- !is.null(k$stock_min) && identical(o$shape, "circle") && !is.data.frame(o$layout) &&
    is.null(view) && !length(initials)
  wide <- function() st & one & (nd$lw > mn[1] - 0.12 | nd$lh > mn[2] - 0.12)
  for (i in which(wide())) {                  # inside after all if it fits on narrower lines
    lab <- wrap_label(nd$name[i], 10); b <- label_box(lab, k, size = FONT + (k$stock_txt %||% 1.3))
    if (b$w - 0.2 <= mn[1] - 0.12 && b$h - 0.14 <= mn[2] - 0.12) {
      nd$label[i] <- lab; nd$lw[i] <- b$w - 0.2; nd$lh[i] <- b$h - 0.14 }
  }
  nd$lout <- wide()
  if (one) { nd$w[st] <- mn[1]; nd$h[st] <- mn[2] }
  s0 <- st & nd$name %in% names(initials)     # room for the "starts at" chip
  if (any(s0)) nd$w[s0] <- pmax(nd$w[s0], text_w(chip_lab(initials, nd$name[s0]), k, FONT - 0.6) + 0.6)
  nd$x <- NA_real_; nd$y <- NA_real_; nd$row <- NA_integer_
  rownames(nd) <- nd$name

  flows <- nd$name[nd$type == "flow"]
  src <- stats::setNames(rep(NA_character_, length(flows)), flows); dst <- src
  for (i in which(ed$kind == "outflow")) src[ed$to[i]] <- ed$from[i]
  for (i in which(ed$kind == "inflow"))  dst[ed$from[i]] <- ed$to[i]
  stocks <- nd$name[st]

  # material components (union-find over stock-to-stock flows)
  comp <- stats::setNames(seq_along(stocks), stocks)
  find <- function(s) { while (comp[[s]] != match(s, stocks)) s <- stocks[comp[[s]]]; s }
  for (f in flows) if (!is.na(src[f]) && !is.na(dst[f])) {
    a <- find(src[f]); b <- find(dst[f]); if (a != b) comp[b] <- match(a, stocks)
  }
  roots <- vapply(stocks, find, "")
  groups <- split(stocks, factor(roots, unique(roots)))
  groups <- groups[order(-lengths(groups))]

  clouds <- list()
  GAP <- 1.0; ROW_H <- 6.5
  # short pipes, as hand-drawn (Rammelt 2019: valve centre 0.83 from the stock's
  # edge, cloud centre 0.82 from the valve), but room for the flow's name
  # centred on its valve
  half <- function(f) (nd[f, "w"] - 0.2) / 2
  to_valve <- function(f) max(0.85, half(f) + 0.12)
  to_cloud <- function(f) max(0.82, half(f) + 0.05)

  nd$lsd <- 0                                 # name's side of a vertical pipe: -1 left, 1 right
  round_ <- list()                            # pipes that go round other stocks: f -> path
  cloud <- function(x, y, g, f) clouds[[length(clouds) + 1]] <<- c(x, y, g, match(f, flows))
  for (g in seq_along(groups)) {
    y0 <- -(g - 1) * ROW_H
    ss <- groups[[g]]
    # DFS order following stock -> stock flows
    kids <- function(s) unname(dst[flows[!is.na(src[flows]) & src[flows] == s &
                                     !is.na(dst[flows]) & dst[flows] %in% ss]])
    has_parent <- vapply(ss, function(s) any(!is.na(dst[flows]) & dst[flows] == s &
                                               !is.na(src[flows]) & src[flows] %in% ss), TRUE)
    order_s <- character()
    visit <- function(s) { if (s %in% order_s) return(); order_s <<- c(order_s, s)
                           for (kk in kids(s)) visit(kk) }
    for (s in c(ss[!has_parent], ss)) visit(s)
    order_s <- chain_order(order_s, src, dst); ns <- length(order_s)

    # the flow on the line between each stock and the one before it, either way
    inl <- vapply(seq_len(ns), function(i) if (i == 1) NA_character_ else {
      p <- order_s[i - 1]; s <- order_s[i]
      c(flows[(src == p & dst == s) %in% TRUE], flows[(src == s & dst == p) %in% TRUE])[1] }, "")
    bnd <- lapply(order_s, function(s) list(up = flows[is.na(src) & (dst == s) %in% TRUE],
                                            down = flows[is.na(dst) & (src == s) %in% TRUE]))
    # boundary flows on the line: a source at the left end, a sink at the right
    # end; the other way about where the flow beside it runs right to left
    take <- function(i, k) { f <- bnd[[i]][[k]][1]; bnd[[i]][[k]] <<- bnd[[i]][[k]][-1]; f }
    left <- vapply(seq_len(ns), function(i) if (!is.na(inl[i])) NA_character_ else
      if (length(bnd[[i]]$up)) take(i, "up") else
        if (i == 1 && ns > 1 && (dst[inl[2]] == order_s[1]) %in% TRUE) take(1, "down") else NA_character_, "")
    right <- if (length(bnd[[ns]]$down)) take(ns, "down") else
      if (ns > 1 && (src[inl[ns]] == order_s[ns]) %in% TRUE) take(ns, "up") else NA

    # names beside the vertical pipes of two neighbours need room between them
    room <- function(i) max(vapply(c("up", "down"), function(z) {
      a <- bnd[[i - 1]][[z]]; b <- bnd[[i]][[z]]; if (!length(a) || !length(b)) return(0)
      off <- 0.5 * (c(length(a), length(b)) > 1)
      sum(off) + 0.45 + nd[a[length(a)], "w"] + if (length(b) > 1) 0.3 + nd[b[1], "w"] else 0.2 }, 1))

    cursor <- 0
    for (i in seq_len(ns)) {
      s <- order_s[i]; sw <- nd[s, "w"]; f <- inl[i]
      if (!is.na(f)) {
        nd[f, c("x", "y")] <- c(cursor + to_valve(f), y0)
        cursor <- cursor + 2 * to_valve(f)
      } else if (!is.na(f <- left[i])) {
        cx <- cursor + (if (i == 1) 0 else GAP) + 0.3
        cloud(cx, y0, g, f)
        nd[f, c("x", "y")] <- c(cx + to_cloud(f), y0)
        cursor <- nd[f, "x"] + to_valve(f)
      } else if (i > 1) cursor <- cursor + 2 * GAP
      if (i > 1) { more <- room(i) - (cursor + sw / 2 - nd[order_s[i - 1], "x"])
        if (more > 0) { cursor <- cursor + more; if (!is.na(inl[i])) nd[f, "x"] <- nd[f, "x"] + more / 2 } }
      nd[s, c("x", "y")] <- c(cursor + sw / 2, y0)
      cursor <- cursor + sw
    }
    if (!is.na(right)) {
      nd[right, c("x", "y")] <- c(cursor + to_valve(right), y0)
      cloud(cursor + to_valve(right) + to_cloud(right), y0, g, right)
    }
    mid <- setdiff(flows[(src %in% order_s & dst %in% order_s) %in% TRUE], inl)
    R <- chain_round(nd, order_s, inl, bnd, data.frame(f = mid, i = match(src[mid], order_s),
                                                       j = match(dst[mid], order_s)))
    for (r in seq_len(NROW(R$vert))) { v <- R$vert[r, ]
      nd[v$f, c("x", "y", "lsd")] <- c(v$x, y0 + v$y, v$side); cloud(v$x, y0 + v$cloud, g, v$f) }
    for (f in names(R$path)) { q <- R$path[[f]]
      round_[[f]] <- q$path + rep(c(0, y0), each = 4); nd[f, c("x", "y")] <- c(q$x, y0 + q$path[2, 2]) }
    nd[c(order_s, flows[src %in% order_s | dst %in% order_s]), "row"] <- g
  }
  # flows with no stock at all: cloud -> valve -> cloud on a row of their own
  lone <- flows[is.na(nd[flows, "x"])]
  for (i in seq_along(lone)) {
    g <- length(groups) + i; y0 <- -(g - 1) * ROW_H
    cx <- to_cloud(lone[i])
    nd[lone[i], c("x", "y", "row")] <- c(cx, y0, g)
    cloud(0, y0, g, lone[i]); cloud(2 * cx, y0, g, lone[i])
  }

  # place chains (as rigid blocks) and variables together in 2-D by connectivity,
  # or where the user said
  cm <- if (length(clouds)) do.call(rbind, clouds)
  chan <- NULL; tuned <- NULL; user <- is.data.frame(o$layout) || !is.null(view)
  if (user) {
    U <- if (is.null(view)) user_layout(nd, ed, o$layout, src, dst) else
      user_layout(nd, ed, data.frame(name = view$nodes$name, x = view$nodes$x * VIEW_PX,
                                     y = view$nodes$y * VIEW_PX), src, dst, view = view)
    nd <- U$nd; clouds <- U$clouds
  } else if (any(st)) {
    G <- ghost_sfd(nd, ed); nd <- G$nd; ed <- G$ed; inv <- logical(nrow(nd))
    P <- place_tuned(nd, ed, cm, src, dst, round_, state = o$state)
    for (f in names(round_)) { g <- nd[f, "row"]   # moved with its chain
      round_[[f]][, 1] <- round_[[f]][, 1] * P$dir_row[g]
      round_[[f]] <- round_[[f]] + rep(P$shift[g, ], each = 4) }
    nd$x <- P$x; nd$y <- P$y; nd$dir <- P$dir; nd$lsd <- nd$lsd * nd$dir; chan <- P$chan; tuned <- P
    if (!is.null(cm)) { cm[, 1] <- cm[, 1] * P$dir_row[cm[, 3]]   # mirrored chains
      cm[, 1:2] <- cm[, 1:2] + P$shift[cm[, 3], ]
      clouds <- lapply(seq_len(nrow(cm)), function(i) cm[i, ]) }
  }

  # pipes: geometry from endpoints now that everything material is placed
  pipe_list <- list()
  end_pt <- function(s, toward) {         # point on stock edge facing `toward`
    b <- nd[s, ]
    if (abs(toward[2] - b$y) < 1e-6) c(b$x + sign(toward[1] - b$x) * b$w / 2, b$y)
    else c(toward[1], b$y + sign(toward[2] - b$y) * b$h / 2)
  }
  cloud_of <- function(f, k = 1) {            # its k-th cloud
    cc <- do.call(rbind, clouds); cc[which(cc[, 4] == match(f, flows))[k], 1:2] }
  near <- function(x, taken, out) {           # x, or beside it (outward first) where another pipe is
    o <- x + out * c(0, 0.35, -0.35, 0.6, -0.6); c(o[!vapply(o, function(z) any(abs(z - taken) < 0.3), TRUE)], x)[1] }
  for (f in flows) {
    vp <- if (!is.null(view$pipes)) view$pipes[view$pipes$name == f, ]
    if (NROW(vp) >= 2) {     # the file's pipe, its ends on the stocks (or clouds)
      pa <- cbind(vp$x, vp$y) * VIEW_PX; n <- nrow(pa)
      for (e in list(list(s = src[f], i = 1, j = 2), list(s = dst[f], i = n, j = n - 1))) {
        if (!is.na(e$s)) pa[e$i, ] <- edge_hit(pa[e$j, ], pa[e$i, ], nd[e$s, ])
        else {   # STELLA centres the cloud on the pipe's end
          u <- pa[e$i, ] - pa[e$j, ]; clouds[[length(clouds) + 1]] <- c(pa[e$i, ], 0, match(f, flows))
          pa[e$i, ] <- pa[e$i, ] - 0.24 * u / sqrt(sum(u^2)) }
      }
      pipe_list[[f]] <- list(path = pa, into_stock = TRUE, biflow = isTRUE(vn[f, "biflow"]))
      next
    }
    v <- unlist(nd[f, c("x", "y")])
    a <- if (!is.na(src[f])) end_pt(src[f], v) else cloud_of(f)
    b <- if (!is.na(dst[f])) end_pt(dst[f], v) else cloud_of(f, 1 + is.na(src[f]))   # cloud to cloud: the other one
    # stock to stock: straight between neighbours on a line, else round them
    path <- round_[[f]]
    if (user && !is.na(src[f]) && !is.na(dst[f])) {
      s0 <- nd[src[f], ]; t0 <- nd[dst[f], ]
      up <- sign(t0$y - s0$y); x <- (max(s0$x - s0$w / 2, t0$x - t0$w / 2) + min(s0$x + s0$w / 2, t0$x + t0$w / 2)) / 2
      ends <- unlist(lapply(pipe_list, function(z) { n <- nrow(z$path); w <- c(1, n)[abs(z$path[c(1, n), 1] - z$path[c(2, n - 1), 1]) < 1e-6]
        z$path[w, 1] }))                                        # where vertical pipes are already
      x <- near(x, ends, 1); ys <- c(s0$y + up * s0$h / 2, t0$y - up * t0$h / 2)     # one above the other, the valve between them: straight
      if (up != 0 && abs(x - s0$x) < s0$w / 2 - 0.2 && abs(x - t0$x) < t0$w / 2 - 0.2 &&
          (v[2] - ys[1]) * up > 0.2 && (ys[2] - v[2]) * up > 0.5) {
        path <- cbind(x, ys); nd[f, "x"] <- x
      } else if (src[f] == dst[f] || abs(t0$y - s0$y) > 1e-6 || abs(v[2] - s0$y) > 1e-6) {
        # where the user put the valve if that is clear of both stocks, else under them
        own <- f %in% o$layout$name && all(abs(v[2] - c(s0$y, t0$y)) > c(s0$h, t0$h) / 2 + 0.4)
        yb <- if (own) v[[2]] else min(s0$y - s0$h / 2, t0$y - t0$h / 2) - 1.0
        used <- Filter(function(z) nrow(z$path) == 4, pipe_list)
        lo <- min(s0$x, t0$x); hi <- max(s0$x, t0$x)
        while (!own && any(vapply(used, function(z) abs(z$path[2, 2] - yb) < 0.9 &&
          min(hi, max(z$path[, 1])) - max(lo, min(z$path[, 1])) > -0.3, TRUE))) yb <- yb - 1.15
        out <- if (s0$x > t0$x) 1 else -1
        xa <- near(s0$x, ends, out); xb <- near(t0$x, c(ends, if (src[f] == dst[f]) xa), -out)
        path <- rbind(c(xa, s0$y + sign(yb - s0$y) * s0$h / 2), c(xa, yb), c(xb, yb),
                      c(xb, t0$y + sign(yb - t0$y) * t0$h / 2))
        nd[f, c("x", "y")] <- c(if (own && v[[1]] > lo + 0.3 && v[[1]] < hi - 0.3) v[[1]] else (xa + xb) / 2, yb)
      }
    }
    if (is.null(path)) path <- rbind(a, b)
    pipe_list[[f]] <- list(path = path, into_stock = !is.na(dst[f]))
  }

  # flow labels sit under the valve, or beside it on a vertical pipe
  fl <- flows[!is.na(nd[flows, "x"])]
  vert <- vapply(fl, function(f) { pa <- pipe_list[[f]]$path
    nrow(pa) == 2 && abs(pa[2, 1] - pa[1, 1]) < 1e-6 }, TRUE)
  nd$lx <- nd$x; nd$ly <- nd$y
  nd[fl, "lx"] <- nd[fl, "x"] + ifelse(vert, (0.3 + nd[fl, "w"] / 2) * ifelse(nd[fl, "lsd"] < 0, -1, 1), 0)
  nd[fl, "ly"] <- nd[fl, "y"] - ifelse(vert, 0, 0.42 + nd[fl, "h"] / 2 - 0.02)
  flat <- fl[vapply(fl, function(f) { pa <- pipe_list[[f]]$path
    nrow(pa) == 2 && abs(pa[2, 2] - pa[1, 2]) < 1e-6 }, TRUE)]
  # haloed names sit above the valve, or just below it when links are arcs
  # (which end on the valve, often from a constant above it)
  if (isTRUE(k$flow_above)) nd[flat, "ly"] <- nd[flat, "y"] + if (identical(o$links, "arc"))
    -0.25 - (nd[flat, "h"] - 0.14) / 2 else 0.3
  nd$flat <- nd$name %in% flat
  if (!user) for (f in flat) {   # a name in the way of a link that comes in steeply moves across
    nb <- c(ed$to[ed$from == f & ed$kind == "information"], ed$from[ed$to == f & ed$kind == "information"])
    dx <- nd[nb, "x"] - nd[f, "x"]; dy <- nd[nb, "y"] - nd[f, "y"]
    steep <- pmax(0, 1 - abs(dx) / pmax(abs(dy), 1e-9))
    now <- sign(nd[f, "ly"] - nd[f, "y"])
    if (sum(steep[sign(dy) == now]) > sum(steep[sign(dy) == -now]) + 1e-9)
      nd[f, "ly"] <- 2 * nd[f, "y"] - nd[f, "ly"] + if (now < 0 && isTRUE(k$valve_tap)) 0.24 else 0
  }
  if (!is.null(tuned)) {     # names where the placement left room for them
    q <- tuned$labels[nd[tuned$labels$name, "type"] != "flow" | tuned$labels$name %in% c(flat, names(round_)), ]
    if (!identical(o$links, "arc")) q <- q[!nd[q$name, "circ"], ]
    nd[q$name, "lx"] <- nd[q$name, "x"] + q$dx; nd[q$name, "ly"] <- nd[q$name, "y"] + q$dy
  }
  nd$lab_fixed <- inv & (nd$circ | nd$type %in% c("stock", "flow"))
  if (any(nd$lab_fixed)) {    # names on the file's sides
    i <- which(nd$lab_fixed); fv <- nd$type[i] == "flow"
    r <- ifelse(fv, VALVE_R, CIRC_R)
    tap <- fv & isTRUE(k$valve_tap) & vn$label_side[i] %in% "top"   # a name above clears the tap
    xy <- view_label_xy(nd$x[i], nd$y[i], ifelse(nd$circ[i] | fv, r, nd$w[i] / 2),
                        ifelse(nd$circ[i] | fv, r + 0.24 * tap, nd$h[i] / 2), nd$circ[i] | fv,
                        vn$label_side[i], vn$label_angle[i], nd$lw[i], nd$lh[i],
                        gap = ifelse(fv, 0.05, 0.1))   # a valve: closer
    nd$lx[i] <- xy[, 1]; nd$ly[i] <- xy[, 2]
  }
  cm <- if (length(clouds)) do.call(rbind, clouds)
  fixed <- sfd_boxes(nd[nd$type %in% c("stock", "flow"), ], cm)

  info <- ed[ed$kind == "information", ]
  # a stock's link to a valve on its own pipe (drawn as a tall loop by hand)
  info$own <- info$from %in% stocks & info$to %in% flows &
    (info$from == src[info$to] | info$from == dst[info$to]) %in% TRUE
  other <- nd$name[!nd$type %in% c("stock", "flow")]
  if (!any(st) && length(other) && !user) {
    # no stock-flow spine: layer by longest path from the sources, each node at
    # the mean x of its neighbours, overlaps pushed apart along the layer
    nbrs <- function(n) unique(c(info$to[info$from == n], info$from[info$to == n]))
    dep <- stats::setNames(rep(0, length(other)), other)
    for (it in seq_along(other)) for (i in seq_len(nrow(info)))
      dep[info$to[i]] <- max(dep[info$to[i]], dep[info$from[i]] + 1)
    nd[other, "y"] <- dep * 1.6
    mx <- mean(nd$x, na.rm = TRUE); nd[other, "x"] <- if (is.na(mx)) 0 else mx
    for (it in 1:30) {
      for (n in other) { nb <- nbrs(n); if (length(nb)) nd[n, "x"] <- mean(nd[nb, "x"]) }
      nd <- spread_bands(nd, other, nd[other, "y"], if (it > 20) fixed)
    }
  }
  nd$w[nd$circ] <- nd$h[nd$circ] <- 2 * CIRC_R   # placed: now just the circle
  list(nodes = nd, info = info, pipes = pipe_list, clouds = cm,
       boxes = sfd_boxes(nd, cm), chan = chan, bends = tuned$bends, others = tuned$others)
}

## Positions given by the user (`lay`: name, x, y; y up, any unit), rescaled so
## the median link is L0 long. A name not given goes beside its placed
## neighbours (else in a column to the right); a valve within 0.35 of its
## stock's centre line snaps onto it; each boundary flow gets a cloud on the
## side of its valve away from its stock, as far out as the stock edge is in.
## With a `view` (sd_view) the positions are used as given, its flows with a
## pipe get no cloud here, and a name not given goes by the nearest copy
## (original or alias) of each neighbour, clear of the aliases too.
user_layout <- function(nd, ed, lay, src, dst, L0 = 2.2, view = NULL) {
  lay <- lay[lay$name %in% nd$name & is.finite(lay$x) & is.finite(lay$y), ]
  if (!nrow(lay)) sd_abort("No name in `layout` matches a variable of the diagram.",
                           i = paste("Names are:", paste(utils::head(nd$name, 8), collapse = ", ")))
  nd[lay$name, "x"] <- lay$x; nd[lay$name, "y"] <- lay$y
  e <- ed[ed$from %in% lay$name & ed$to %in% lay$name & ed$from != ed$to, ]
  dl <- sqrt((nd[e$from, "x"] - nd[e$to, "x"])^2 + (nd[e$from, "y"] - nd[e$to, "y"])^2)
  s <- if (length(dl) && stats::median(dl) > 0) L0 / stats::median(dl) else 1
  # and at least enough that each pipe shows between its stock and its valve
  pf <- ed[ed$kind %in% c("inflow", "outflow") & ed$from %in% lay$name & ed$to %in% lay$name, ]
  sk <- ifelse(pf$kind == "outflow", pf$from, pf$to); fv <- ifelse(pf$kind == "outflow", pf$to, pf$from)
  gap <- pmax(abs(nd[fv, "x"] - nd[sk, "x"]) / (nd[sk, "w"] / 2 + 0.9),
              abs(nd[fv, "y"] - nd[sk, "y"]) / (nd[sk, "h"] / 2 + 0.9))
  if (length(gap) && min(gap) > 0) s <- max(s, 1 / min(gap))
  if (is.null(view)) nd[lay$name, c("x", "y")] <- (nd[lay$name, c("x", "y")] -
                                  rep(colMeans(nd[lay$name, c("x", "y")]), each = nrow(lay))) * s
  al <- if (is.null(view)) data.frame(of = character(), x = numeric(), y = numeric(), w = numeric(),
                                       h = numeric()) else view$aliases[view$aliases$of %in% nd$name, ]
  cp <- split(as.data.frame(cbind(al$x, al$y) * VIEW_PX), al$of)   # alias copies
  ab <- data.frame(x = al$x * VIEW_PX, y = al$y * VIEW_PX, w = al$w * VIEW_PX, h = al$h * VIEW_PX)
  al$uid <- al$uid %||% character()
  at <- function(nb) {     # mean of the neighbours; of an aliased one, the copy nearest the rest
    P <- lapply(nb, function(n) rbind(unlist(nd[n, c("x", "y")]), unname(as.matrix(cp[[n]] %||% matrix(0, 0, 2)))))
    one <- vapply(P, nrow, 1) == 1
    m <- if (any(one)) colMeans(do.call(rbind, P[one])) else P[[1]][1, ]
    for (it in 1:2) m <- colMeans(do.call(rbind, lapply(P, function(Q)
      Q[which.min((Q[, 1] - m[1])^2 + (Q[, 2] - m[2])^2), ])))
    m
  }
  clouds <- list()
  cloud_of <- function(f) {
    s0 <- c(src[f], dst[f]); s0 <- s0[!is.na(s0)]; v <- unlist(nd[f, c("x", "y")]); id <- match(f, names(src))
    if (length(s0) == 2 || f %in% view$pipes$name) return()
    if (!length(s0)) {
      clouds <<- c(clouds, list(c(v - c(1.1, 0), 0, id), c(v + c(1.1, 0), 0, id))); return() }
    b <- nd[s0, ]
    if (abs(v[2] - b$y) < 0.35) { v[2] <- b$y; nd[f, "y"] <<- b$y }
    u <- if (v[2] == b$y) c(sign(v[1] - b$x), 0) else c(0, sign(v[2] - b$y))
    out <- if (u[1] != 0) abs(v[1] - b$x) - b$w / 2 else abs(v[2] - b$y) - b$h / 2
    clouds[[length(clouds) + 1]] <<- c(v + u * max(out, 0.9), 0, id)
  }
  for (f in intersect(names(src), lay$name)) cloud_of(f)
  todo <- setdiff(nd$name, lay$name); done <- lay$name
  # the file's connectors (centre to centre), kept clear of and not crossed
  vl <- if (is.null(view)) NULL else view$links[view$links$to %in% lay$name &
                                                 (view$links$from %in% lay$name | !is.na(view$links$from_alias)), ]
  vseg <- do.call(rbind, lapply(seq_len(NROW(vl)), function(i) {
    a <- match(vl$from_alias[i], al$uid)
    p0 <- if (is.na(a)) unlist(nd[vl$from[i], c("x", "y")]) else unlist(ab[a, c("x", "y")])
    p1 <- unlist(nd[vl$to[i], c("x", "y")]); d <- p1 - p0
    if (anyNA(p0) || sum(d^2) < 1e-6) return(NULL)
    segs(arc_pts(p0, p1, (vl$angle[i] * pi / 180 - atan2(d[2], d[1]) + pi) %% (2 * pi) - pi, 30))
  }))
  ring <- expand.grid(a = seq(0, 2 * pi, length.out = 13)[-13], r = c(1.3, 2, 2.8))
  vring <- expand.grid(a = seq(0, 2 * pi, length.out = 25)[-25], r = c(1, 1.3, 1.6, 2, 2.4, 2.8, 3.4))
  while (length(todo)) {      # the free spot nearest its placed neighbours, else a column
    nb <- lapply(todo, function(n) intersect(c(ed$to[ed$from == n], ed$from[ed$to == n]), done))
    if (!any(lengths(nb) > 0)) {
      nd[todo, "x"] <- max(nd$x[nd$name %in% done]) + 2
      nd[todo, "y"] <- max(nd$y[nd$name %in% done]) - 1.2 * (seq_along(todo) - 1)
      for (f in intersect(names(src), todo)) cloud_of(f)
      break }
    i <- which(lengths(nb) > 0)[1]; m <- at(nb[[i]])
    cx <- m[1] + ring$r * cos(ring$a); cy <- m[2] + ring$r * sin(ring$a)
    cc <- do.call(rbind, c(clouds, list(matrix(0, 0, 4))))
    b <- rbind(nd[done, c("x", "y", "w", "h")], data.frame(x = cc[, 1], y = cc[, 2], w = rep(0.6, nrow(cc)),
                                                         h = rep(0.45, nrow(cc))), ab)
    free <- vapply(seq_along(cx), function(j) !any(abs(b$x - cx[j]) < (b$w + nd[todo[i], "w"]) / 2 + 0.3 &
                                                     abs(b$y - cy[j]) < (b$h + nd[todo[i], "h"]) / 2 + 0.3), TRUE)
    if (!is.null(view)) {  # the best spot: near, clear of nodes and names, off the connectors, not across them
      cx <- m[1] + vring$r * cos(vring$a); cy <- m[2] + vring$r * sin(vring$a)
      sc <- vring$r + vapply(seq_along(cx), function(j) {
        over <- sum(abs(b$x - cx[j]) < (b$w + nd[todo[i], "w"]) / 2 + 0.1 &
                      abs(b$y - cy[j]) < (b$h + nd[todo[i], "h"]) / 2 + 0.1)
        near <- if (is.null(vseg)) 0 else sum((vseg[, 1] - cx[j])^2 + (vseg[, 2] - cy[j])^2 < (CIRC_R + 0.3)^2)
        cr <- if (is.null(vseg)) 0 else n_cross(rbind(c(cx[j], cy[j], m)), vseg)
        8 * over + 2 * min(near, 3) + 3 * cr }, 1)
      free <- seq_along(cx) == which.min(sc)
    }
    j <- if (any(free)) which(free)[1] else 1
    nd[todo[i], c("x", "y")] <- c(cx[j], cy[j]); done <- c(done, todo[i])
    if (todo[i] %in% names(src)) cloud_of(todo[i])
    todo <- todo[-i]
  }
  list(nd = nd, clouds = clouds)
}

## 2-D placement of a stock-and-flow diagram, after the hand layouts in
## Rammelt (2019, Figs 1 and 4). Each material chain (rows of `nd` sharing
## `row`, laid out left to right around (0, -(row - 1) * ROW_H)) moves as one
## rigid block. When the longest feedback loop runs through three or more
## chains it is drawn as a ring, clockwise, turned so the ring units fed from
## upstream sit at the top left (8 turns when nothing feeds it): a one-stock
## chain on it is turned to run with the loop (so its pipe may point right to
## left), an upstream chain that feeds it at one place runs into it, the rest
## starts beside what it links to, and stress majorisation on hop distances
## (`L0` per hop, longer at hubs) settles it. Otherwise multi-start stress,
## the start best on the straight-link score (crossings, links through
## blocks, length, a tall page) kept. A constant that sets one flow sits up
## toward its cloud or out past it (see leaves()), one that sets a variable
## beside it, away from its other links;
## overlapping blocks are pushed apart; parts not linked to the main diagram
## are stacked at its right. Returns node x/y, each chain's shift and mirror
## (rows indexed by `row`, applied to its clouds `cm`) and routing channels
## just above and below each chain.
## `ring_nodes`, if given, are the nodes to draw the ring through.
## Used as starting positions: place_tuned() (diagram-tune.R) does the rest.
place_sfd <- function(nd, ed, cm, L0 = 1.8, ring_nodes = NULL) {
  n <- nrow(nd); nm <- nd$name
  mat <- !is.na(nd$row) & nd$type %in% c("stock", "flow")
  unit <- ifelse(mat, paste0("#", nd$row), nm)
  us <- unique(unit); u <- match(unit, us); nu <- length(us); ch <- grepl("^#", us)
  D <- matrix(Inf, n, n, dimnames = list(nm, nm)); diag(D) <- 0   # hop distances
  e <- ed[ed$from %in% nm & ed$to %in% nm & ed$from != ed$to, ]
  A <- matrix(FALSE, n, n, dimnames = list(nm, nm))
  A[cbind(e$from, e$to)] <- TRUE; A[cbind(e$to, e$from)] <- TRUE
  D[A] <- 1; D0 <- D
  for (k in seq_len(n)) D <- pmin(D, outer(D[, k], D[k, ], "+"))
  # connected parts, by unit; all but the largest are set aside and stacked later
  cmp <- apply(is.finite(D), 1, function(r) which(r)[1])
  ucmp <- cmp[match(seq_len(nu), u)]
  main <- as.integer(names(which.max(table(ucmp))))
  # the ring: the loop through the most blocks (chains count double). A loop
  # through three or more chains is the diagram's backbone, drawn as a ring
  # even at some cost in crossings or length; smaller models read fine with
  # plain stress
  ue <- unique(cbind(u[match(e$from, nm)], u[match(e$to, nm)]))
  ue <- ue[ue[, 1] != ue[, 2] & ucmp[ue[, 1]] == main, , drop = FALSE]
  cyc <- if (nrow(ue)) find_cycles(data.frame(from = us[ue[, 1]], to = us[ue[, 2]]), 400) else list()
  cyc <- lapply(cyc, match, us)
  cy <- if (length(cyc)) cyc[[which.max(vapply(cyc, function(c) length(c) + sum(ch[c]), 1))]]
  is_ring <- sum(ch[cy]) >= 3
  if (!is.null(ring_nodes)) { cy <- unique(u[match(ring_nodes, nm)]); is_ring <- TRUE }
  if (is_ring) {   # and a link at a hub is longer, so what a hub sets has room round it
    dg <- rowSums(A); D <- D0; D[A] <- (1 + 0.15 * pmax(0, outer(dg, dg, pmax) - 3))[A]
    for (k in seq_len(n)) D <- pmin(D, outer(D[, k], D[k, ], "+"))
  }
  D[!is.finite(D)] <- max(D[is.finite(D)]) + 1
  O0 <- cbind(ifelse(mat, nd$x, 0), ifelse(mat, nd$y, 0))   # offsets within a unit
  W <- 1 / D^2; W[outer(u, u, "==") | outer(cmp, cmp, "!=")] <- 0; DL <- D * L0
  ok <- rowsum(rowSums(W), u)[, 1] > 0
  # extent of each unit around its anchor: chains include clouds and room for
  # flow names; variables keep a margin
  bb0 <- t(vapply(seq_len(nu), function(j) {
    i <- which(u == j)
    if (!mat[i[1]]) return(c(-1, 1, -1, 1) * rep(c(nd$w[i] / 2 + 0.3, nd$h[i] / 2 + 0.25), each = 2))
    g <- nd$row[i[1]]; cc <- if (is.null(cm)) matrix(0, 0, 3) else cm[cm[, 3] == g, , drop = FALSE]
    c(min(O0[i, 1] - nd$w[i] / 2, cc[, 1] - 0.35) - 0.2, max(O0[i, 1] + nd$w[i] / 2, cc[, 1] + 0.35) + 0.2,
      min(O0[i, 2] - nd$h[i] / 2, cc[, 2] - 0.3) - 0.45, max(O0[i, 2] + nd$h[i] / 2, cc[, 2] + 0.3) + 0.6)
  }, numeric(4)))
  # sgn: 1, or -1 for a chain drawn mirrored (right to left); O and bb follow it
  sgn <- rep(1, nu); O <- O0; bb <- bb0
  set_sgn <- function(s) {
    sgn <<- s; O <<- O0; O[, 1] <<- O0[, 1] * s[u]; bb <<- bb0
    bb[s < 0, 1:2] <<- -bb0[s < 0, 2:1, drop = FALSE]
  }
  mid <- function() cbind((bb[, 1] + bb[, 2]) / 2, (bb[, 3] + bb[, 4]) / 2)   # box centre - anchor
  mass <- ifelse(ch, 4, 1)
  stress <- function(P, iters, free = ok) rust(td_stress, P, O, u, W, DL, free, iters)   # each unit moved rigidly
  spread <- function(P) rust(td_spread, P, bb, mass)
  # a variable that only sets one flow sits just above its valve, side by side
  nb <- lapply(seq_len(n), function(i) which(A[i, ]))
  leaf <- which(!mat & lengths(nb) == 1L)
  # and one that only sets a variable sits beside it, away from its other links
  tg <- unlist(nb[leaf]); lv <- leaf[!nd$type[tg] %in% c("flow", "stock") & lengths(nb[tg]) > 1]
  leaf <- leaf[nd$type[tg] == "flow"]
  # where hand-drawn diagrams put them (Rammelt 2019, model 1): a constant on a
  # valve whose only other link is its own stock's sits up and out toward the
  # cloud, 30 degrees off vertical; when something else comes in, it goes out
  # past the cloud on the pipe's line, else up on the side away from the rest,
  # else below. On a valve between two stocks: above (below when its other
  # links come from above), side by side. All at 0.75 of a link.
  pst <- lapply(nm, function(f) match(c(ed$from[ed$kind == "outflow" & ed$to == f],
                                        ed$to[ed$kind == "inflow" & ed$from == f]), nm))
  dc <- 0.75 * L0; ang <- pi / 6
  leaves <- function(P) {
    X <- P[u, , drop = FALSE] + O
    for (f in unique(unlist(nb[leaf]))) {
      i <- leaf[unlist(nb[leaf]) == f]
      o <- setdiff(nb[[f]], c(leaf, which(u == u[f])))
      up <- !length(o) || mean(X[o, 2]) < X[f, 2] + 0.5
      st <- pst[[f]]; st <- st[!is.na(st)]
      if (length(st) == 2 || !mat[f]) {
        w <- nd$w[i] + 0.4; x <- X[f, 1] + cumsum(w) - w / 2 - sum(w) / 2
        P[u[i], ] <- cbind(x, X[f, 2] + if (up) dc else -dc)
        next
      }
      cs <- if (length(st)) sign(X[f, 1] - X[st, 1]) else -1     # the cloud's side
      if (cs == 0) cs <- 1
      side <- if (length(o)) -sign(mean(X[o, 1]) - X[f, 1]) else cs
      if (side == 0) side <- cs
      past <- X[f, ] + c(cs * (max(0.82, (nd$w[f] - 0.2) / 2 + 0.05) + 0.55 * L0), 0)
      slot <- function(sx, sy) X[f, ] + dc * c(sx * sin(ang), sy * cos(ang))
      sl <- if (!length(o)) list(slot(cs, 1), past, slot(-cs, 1), slot(cs, -1))
            else list(past, slot(side, 1), slot(-side, 1), slot(cs, -1))
      for (j in seq_along(i)) {      # the first free slot (clear of the other blocks)
        uj <- u[i[j]]; oth <- setdiff(seq_len(nu), c(uj, u[f]))
        m <- 0.25     # blocks carry a margin; a slot only needs to clear the things themselves
        free <- vapply(sl, function(q) !any(q[1] + bb[uj, 2] - m > P[oth, 1] + bb[oth, 1] + m &
                                              q[1] + bb[uj, 1] + m < P[oth, 1] + bb[oth, 2] - m &
                                              q[2] + bb[uj, 4] - m > P[oth, 2] + bb[oth, 3] + m &
                                              q[2] + bb[uj, 3] + m < P[oth, 2] + bb[oth, 4] - m), TRUE)
        k <- if (any(free)) which(free)[1] else 1
        P[uj, ] <- sl[[k]]; sl <- sl[-k]
        if (!length(sl)) sl <- list(X[f, ] + c(0, -dc * (j + 1)))
      }
    }
    X <- P[u, , drop = FALSE] + O
    for (t in unique(unlist(nb[lv]))) {
      i <- lv[unlist(nb[lv]) == t]; v <- X[t, ] - colMeans(X[setdiff(nb[[t]], lv), , drop = FALSE])
      a <- atan2(v[2], v[1]) + (seq_along(i) - (length(i) + 1) / 2) * 0.9
      P[u[i], ] <- cbind(X[t, 1] + dc * cos(a), X[t, 2] + dc * sin(a))
    }
    P
  }
  # score with straight links: crossings, links through other units, length, a tall page
  ij <- unique(cbind(match(e$from, nm), match(e$to, nm)))
  score <- function(P) {
    X <- P[u, , drop = FALSE] + O
    S <- cbind(X[ij[, 1], , drop = FALSE], X[ij[, 2], , drop = FALSE])
    cr <- n_cross(S, S) / 2              # each pair counted both ways; shared ends never cross
    box <- data.frame(x = P[, 1] + (bb[, 1] + bb[, 2]) / 2, y = P[, 2] + (bb[, 3] + bb[, 4]) / 2,
                      w = bb[, 2] - bb[, 1] - 0.5, h = bb[, 4] - bb[, 3] - 0.5)
    hit <- rust(td_through, S, u[ij[, 1]], u[ij[, 2]], box)   # links through a unit other than their own two
    xr <- diff(range(P[, 1] + bb[, 1:2])); yr <- diff(range(P[, 2] + bb[, 3:4]))
    # a link meeting a valve along its pipe hides in it
    fv <- (nd$type[ij[, 1]] == "flow" | nd$type[ij[, 2]] == "flow") & u[ij[, 1]] != u[ij[, 2]]
    side <- sum(fv & abs(S[, 1] - S[, 3]) > 1.5 * abs(S[, 2] - S[, 4]))
    10 * cr + 15 * hit + 3 * side + sum(sqrt((S[, 1] - S[, 3])^2 + (S[, 2] - S[, 4])^2)) / L0 +
      10 * max(0, yr / xr - 0.75)
  }
  best <- NULL
  try_P <- function(P, s = sgn, bonus = NA) {
    set_sgn(s); P <- spread(leaves(P)); sc <- score(P) - (if (is.na(bonus)) 0 else bonus)
    if (is.null(best) || sc < best$sc - 1e-9) best <<- list(P = P, sc = sc, sgn = s, ring = !is.na(bonus))
  }
  X0 <- if (n >= 3) stats::cmdscale(D * L0, 2) else cbind(seq_len(n) * L0, 0)
  X0 <- cbind(X0, 0, 0)[, 1:2, drop = FALSE]; X0[!is.finite(X0)] <- 0
  P0 <- rowsum(X0 - O0, u) / as.vector(table(u))

  if (is_ring) {
    adj <- lapply(seq_len(nu), function(j) unique(c(ue[ue[, 1] == j, 2], ue[ue[, 2] == j, 1])))
    k <- length(cy); nx <- c(cy[-1], cy[1]); pv <- c(cy[k], cy[-k])
    # within a chain on the ring: which way the loop runs through it
    one <- tabulate(u[nd$type == "stock"], nu) <= 1   # only these turn round
    run <- vapply(seq_len(k), function(i) {
      if (!ch[cy[i]]) return(0)
      a <- e$to[u[match(e$from, nm)] == pv[i] & u[match(e$to, nm)] == cy[i]]
      b <- e$from[u[match(e$from, nm)] == cy[i] & u[match(e$to, nm)] == nx[i]]
      mean(O0[match(b, nm), 1]) - mean(O0[match(a, nm), 1]) }, 1)
    ring <- function(a0, dir, angles = FALSE) {
      th <- a0 - dir * 2 * pi * (seq_len(k) - 1) / k
      for (it in 1:2) {       # room along the ring: a chain's width where it runs across
        ext <- abs(sin(th)) * (bb0[cy, 2] - bb0[cy, 1]) + abs(cos(th)) * (bb0[cy, 4] - bb0[cy, 3]) + 0.6 * L0
        th <- a0 - dir * 2 * pi * (cumsum(ext) - ext / 2 - ext[1] / 2) / sum(ext)
      }
      if (angles) return(structure(list(), th = th))
      r <- sum(ext) / (2 * pi)
      s <- rep(1, nu); tx <- dir * sin(th)       # direction of travel, x part
      s[cy[run * tx < 0 & abs(tx) > 0.3 & one[cy]]] <- -1
      set_sgn(s)
      P <- P0; P[cy, ] <- cbind(r * cos(th), r * sin(th)) - mid()[cy, , drop = FALSE]
      ctr <- c(0, 0); placed <- seq_len(nu) %in% cy
      repeat {               # the rest: beside what it links to, outward from a single link
        todo <- which(!placed & ucmp == main &
                        vapply(adj, function(a) any(placed[a]), TRUE))
        if (!length(todo)) break
        for (j in todo) {
          a <- adj[[j]][placed[adj[[j]]]]
          m <- colMeans(P[a, , drop = FALSE] + mid()[a, , drop = FALSE])
          if (length(a) == 1) m <- m + L0 * (m - ctr) / max(1e-6, sqrt(sum((m - ctr)^2)))
          P[j, ] <- m - mid()[j, ] + 0.05 * c(cos(j), sin(j))
        }
        placed[todo] <- TRUE
      }
      # a chain feeding the ring from upstream at one place runs into it: its
      # stock just left of what it sets, on the same line (as the population
      # and labour productivity chains of Rammelt 2019, model 1)
      feed <- function(P) {
        pin <- rep(FALSE, nu)
        for (j in which(up & ch)) {
          lk <- e[u[match(e$from, nm)] == j & u[match(e$to, nm)] %in% cy, ]
          if (length(unique(u[match(lk$to, nm)])) != 1) next
          sn <- match(lk$from[1], nm); tn <- match(lk$to[1], nm)
          P[j, ] <- P[u[tn], ] + O[tn, ] - c(nd$w[sn] / 2 + 0.75 * L0, 0) - O[sn, ]
          pin[j] <- TRUE
        }
        attr(P, "pin") <- pin; P
      }
      P <- feed(P); pin <- attr(P, "pin")
      P <- stress(P, 300, ok & !seq_len(nu) %in% cy & !pin)
      P <- feed(stress(P, 50, ok & !pin)); attr(P, "pin") <- NULL
      list(P = P, s = s)
    }
    # turned so the reader enters at the top left and runs clockwise: the ring
    # units fed from upstream (what the ring does not feed back to, constants
    # and stocks with no flow aside) at about 135 degrees
    fl_u <- unique(u[nd$type == "flow"])
    still <- tabulate(u[nd$type == "constant"], nu) > 0 | (ch & !seq_len(nu) %in% fl_u)
    reach <- seq_len(nu) %in% cy
    repeat { nw <- reach | seq_len(nu) %in% ue[reach[ue[, 1]], 2]; if (all(nw == reach)) break; reach <- nw }
    up <- !reach & !still & ucmp == main
    ent <- vapply(cy, function(j) sum(up[ue[ue[, 2] == j, 1]]), 1)
    a0s <- seq(0, 2 * pi, length.out = 9)[-9]
    if (any(ent > 0)) {
      th0 <- attr(ring(0, 1, TRUE), "th")
      a0s <- 3 * pi / 4 - atan2(sum(ent * sin(th0)), sum(ent * cos(th0)))
    }
    for (a0 in a0s) { R <- ring(a0, 1); try_P(R$P, R$s, 10) }
  }
  # and plain stress: several starts (the MDS turned and mirrored: chains are
  # horizontal, so these settle differently), then chains in a row or column
  set_sgn(rep(1, nu))
  if (!is_ring) for (th in c(0, 45, 90, 135) * pi / 180) for (fl in c(1, -1)) {
    R <- matrix(c(cos(th), sin(th), -sin(th), cos(th)), 2) %*% diag(c(1, fl))
    try_P(stress(rowsum(X0 %*% R - O0, u) / as.vector(table(u)), 300))
  }
  P1 <- stress(P0, 300)
  if (sum(ch) > 1 && !is_ring) for (ax in 1:2) {
    j <- which(ch)[order(P1[ch, ax] * c(1, -1)[ax])]; P <- P1
    ext <- if (ax == 1) bb[j, 2] - bb[j, 1] else bb[j, 4] - bb[j, 3]
    lo <- if (ax == 1) bb[j, 1] else -bb[j, 4]
    pos <- cumsum(ext) - ext - lo
    P[j, ax] <- if (ax == 1) pos else -pos
    P[j, 3 - ax] <- -(if (ax == 1) bb[j, 3] + bb[j, 4] else bb[j, 1] + bb[j, 2]) / 2
    try_P(stress(P, 300, ok & !ch))
  }
  set_sgn(best$sgn); P <- best$P
  if (!best$ring && any(!ch) && any(ch) &&     # variables mostly above the chains
      mean(P[!ch, 2]) < mean(P[ch, 2] + (bb[ch, 3] + bb[ch, 4]) / 2)) {
    P[, 2] <- -P[, 2] - (bb[, 3] + bb[, 4]); P <- spread(leaves(P)) }
  # parts not linked to the main diagram: stacked down its right-hand side
  m <- ucmp == main
  x0 <- max(P[m, 1] + bb[m, 2]) + 0.6; y0 <- max(P[m, 2] + bb[m, 4])
  for (c0 in setdiff(unique(ucmp), main)) {
    j <- which(ucmp == c0)
    P[j, 1] <- P[j, 1] + x0 - min(P[j, 1] + bb[j, 1])
    P[j, 2] <- P[j, 2] + y0 - max(P[j, 2] + bb[j, 4])
    y0 <- min(P[j, 2] + bb[j, 3]) - 0.3
  }
  X <- P[u, , drop = FALSE] + O
  g <- as.integer(sub("#", "", us[ch]))
  shift <- matrix(0, max(nd$row, na.rm = TRUE), 2); shift[g, ] <- P[ch, , drop = FALSE]
  dir_row <- rep(1, nrow(shift)); dir_row[g] <- sgn[ch]
  list(x = unname(X[, 1]), y = unname(X[, 2]), shift = unname(shift), dir_row = dir_row,
       dir = ifelse(mat, sgn[u], 1),
       chan = c(P[ch, 2] + bb[ch, 4] + 0.25, P[ch, 2] + bb[ch, 3] - 0.25))
}

## Post-placement repair: route the links, then try small moves of the
## variables (never stocks or flows) that touch a bad link (enters a node,
## touches a pipe, crosses another link, or detours), re-routing just the
## links a move affects. A move is kept when it improves (nodes hit, pipes
## touched, crossings, length) lexicographically; constants that feed only the
## moved node move along with it; each unit gained may cost at
## most `len_per_cross` extra length (2.5x that for a node hit). The re-
## routed links are used as they are (each move only ever improved the score).
## ponytail: first-improvement hill climb under an evaluation budget; a real
## crossing-minimising placement if dense models still tangle.
## On a view: `ip0` are the links as routed, only `mov` may move and links
## `lock` (the file's connectors) are never re-routed.
repair_sfd <- function(L, soft, rounds = 4, len_per_cross = 4, arc = FALSE, ip0 = NULL,
                       mov = NULL, lock = integer()) {
  info <- L$info; bx <- L$boxes
  G <- vis_graph(bx)   # reused for the re-routes: it only proposes detours, hits are checked anew
  own <- own_links(L); no <- which(vapply(own, is.null, TRUE)); lock <- c(lock, setdiff(seq_along(own), no))
  ip0 <- ip <- ip0 %||% if (length(no) == length(own)) route_links(bx, info, L$chan, soft = soft, arc = arc, G = G) else
    route_links(bx, info, L$chan, soft = soft, keep = own, redo = no, arc = arc, G = G)
  if (!nrow(info)) return(list(L = L, ip = ip0))
  score <- function(res, bx) {
    q <- link_quality(lapply(res, `[[`, "pts"), bx, info, soft)
    q$v <- c(sum(q$node), sum(q$pipe), q$link, sum(q$len)); q }
  better <- function(a, b) {        # is score a an improvement on b?
    d <- a - b; k <- which(d[1:3] != 0)[1]
    if (is.na(k)) return(d[4] < -0.5)
    d[k] < 0 && d[4] <= -len_per_cross * c(2.5, 1, 1)[k] * d[k]   # capped stretch
  }
  q0 <- q <- score(ip$res, bx)
  away <- do.call(rbind, lapply(Filter(function(z) nrow(z$path) == 4, L$pipes), function(z)   # pipes round stocks
    with(as.data.frame(cbind(z$path[-1, ], z$path[-4, ])), data.frame(x = (V1 + V3) / 2, y = (V2 + V4) / 2,
                                                                      w = abs(V1 - V3), h = abs(V2 - V4)))))
  mov <- mov %||% L$nodes$name[!L$nodes$type %in% c("stock", "flow")]
  budget <- min(16, 4 + nrow(info) %/% 3); moved <- FALSE   # budget: route evaluations
  for (r in seq_len(rounds)) {
    bad <- which(q$node > 0 | q$pipe > 0 | q$len > 1.6 * q$dist + 2 |
                   seq_along(q$len) %in% q$xp)
    who <- c(info$from[bad], info$to[bad])
    who <- who[who %in% mov]
    if (!length(who) || budget <= 0) break
    tab <- table(factor(who, unique(who))); who <- names(tab)[order(-tab)]
    improved <- FALSE
    for (n in who) {
      b <- bx[n, ]
      nb <- c(info$to[info$from == n], info$from[info$to == n])
      # variables hanging off n alone (its constants) travel with it
      leaf <- nb[nb %in% mov & vapply(nb, function(v) all(c(info$to[info$from == v],
                                                             info$from[info$to == v]) == n), TRUE)]
      g <- c(n, unique(leaf)); oth <- rbind(bx[!rownames(bx) %in% g, c("x", "y", "w", "h")], away)
      near <- oth[abs(oth$y - b$y) < 1.5 & abs(oth$x - b$x) < 5, ]
      mat <- nb[L$nodes[nb, "type"] %in% c("stock", "flow")]
      cand <- data.frame(x = c(mean(bx[nb, "x"]), mean(bx[mat, "x"]),
                               near$x - (near$w + b$w) / 2 - 0.5, near$x + (near$w + b$w) / 2 + 0.5,
                               b$x + c(-1, 1, -2, 2, -3, 3)), y = b$y)
      for (dy in c(-1.3, 1.3))      # a step up or down
        cand <- rbind(cand, data.frame(x = c(b$x, mean(bx[nb, "x"])), y = b$y + dy))
      cand$dx <- cand$x - b$x; cand$dy <- cand$y - b$y
      ok <- vapply(seq_len(nrow(cand)), function(j) {
        if (is.na(cand$dx[j]) || (abs(cand$dx[j]) < 0.3 && !cand$dy[j])) return(FALSE)
        m <- bx[g, ]; m$x <- m$x + cand$dx[j]; m$y <- m$y + cand$dy[j]
        !any(abs(outer(oth$x, m$x, "-")) < outer(oth$w, m$w, "+") / 2 + 0.4 &
               abs(outer(oth$y, m$y, "-")) < outer(oth$h, m$h, "+") / 2 + 0.3) }, TRUE)
      cand <- cand[ok, ]; cand <- utils::head(cand[!duplicated(round(cand[, 1:2], 1)), ], 5)
      for (j in seq_len(nrow(cand))) {
        if (budget <= 0) break
        budget <- budget - 1
        bx2 <- bx; bx2[g, "x"] <- bx2[g, "x"] + cand$dx[j]; bx2[g, "y"] <- bx2[g, "y"] + cand$dy[j]
        hit <- vapply(ip$res, function(z) !is.null(z) && box_hits(z$pts, bx2[g, ], 0.08) > 0, TRUE)
        redo <- setdiff(which(info$from %in% g | info$to %in% g | hit), lock)
        ip2 <- route_links(bx2, info, L$chan, soft = soft, keep = ip$res, redo = redo, arc = arc, G = G)
        q2 <- score(ip2$res, bx2)
        if (better(q2$v, q$v)) { bx <- bx2; ip <- ip2; q <- q2; moved <- improved <- TRUE; break }
      }
    }
    if (!improved) break
  }
  if (!moved) return(list(L = L, ip = ip0))
  m <- intersect(mov, rownames(bx))
  L$nodes[m, c("x", "y")] <- bx[m, c("x", "y")]; L$boxes <- bx
  list(L = L, ip = ip)
}

## Where a flow's name keeps links from its valve, so that they end on the name:
## the name tries its other places round the valve, and the links it affects are
## routed again. Kept when nodes hit, crossings, links ended on names, length and
## detours (10 a crossing, as the router has it) add up to less.
name_aside <- function(L, ip, soft) {
  info <- L$info; bx <- L$boxes; fl <- L$nodes$name[L$nodes$type == "flow"]
  free <- vapply(own_links(L), is.null, TRUE)      # a stock's loop to its own valve stays
  on_name <- function(res) vapply(seq_along(res), function(i) { z <- res[[i]]$pts
    !is.null(z) && info$to[i] %in% fl && sum((z[nrow(z), ] - unlist(bx[info$to[i], c("x", "y")]))^2) > 0.25 }, TRUE)
  cost <- function(res, b) { q <- link_quality(lapply(res, `[[`, "pts"), b, info, soft)
    1000 * sum(q$node) + 10 * q$link + 5 * sum(on_name(res)) + sum(q$len) +
      5 * sum(pmax(0, q$len - 1.2 * q$dist), na.rm = TRUE) }
  c0 <- NULL
  for (f in unique(info$to[on_name(ip$res)])) {
    i <- which(bx$lab & bx$name == f); if (!length(i)) next
    c0 <- c0 %||% cost(ip$res, bx)
    dx <- bx$x[i] - bx[f, "x"]; dy <- bx$y[i] - bx[f, "y"]; s <- bx$w[i] / 2 + 0.12
    to <- if (abs(dx) > 0.01) cbind(c(-dx, dx, dx, -dx, -dx), c(0, 0.45, -0.45, 0.45, -0.45)) else   # beside, on a vertical pipe
      cbind(c(0, s, -s, s, -s), c(-dy, dy, dy, -dy, -dy))
    ob <- rbind(bx[-c(i, match(f, rownames(bx))), c("x", "y", "w", "h")], soft[, c("x", "y", "w", "h")]); best <- NULL
    for (j in seq_len(nrow(to))) {
      b <- bx; b$x[i] <- bx[f, "x"] + to[j, 1]; b$y[i] <- bx[f, "y"] + to[j, 2]
      if (any(abs(ob$x - b$x[i]) < (ob$w + b$w[i]) / 2 & abs(ob$y - b$y[i]) < (ob$h + b$h[i]) / 2 - 0.12)) next
      redo <- which(free & (info$to == f | info$from == f | vapply(ip$res, function(z) !is.null(z) && box_hits(z$pts, b[i, ], 0.08) > 0, TRUE)))
      ip2 <- route_links(b, info, L$chan, soft = soft, keep = ip$res, redo = redo); c2 <- cost(ip2$res, b)
      if (c2 < c0 - 1) { c0 <- c2; best <- list(b = b, ip = ip2) }
    }
    if (!is.null(best)) { bx <- best$b; ip <- best$ip; L$nodes[f, c("lx", "ly")] <- bx[i, c("x", "y")] }
  }
  L$boxes <- bx; list(L = L, ip = ip)
}

## Name of each circle (`circ` rows of `nd`) on one of eight sides, the one
## clearest of nodes, pipes, links and the names already placed; longest
## names first. Adds lx, ly (label centre).
## ponytail: greedy, one pass; a joint label placement if names still collide.
place_labels <- function(nd, boxes, paths, soft = NULL, info = NULL) {
  fx <- nd$lab_fixed %||% logical(nrow(nd))     # names already placed (from a view)
  ob <- rbind(boxes[, c("x", "y", "w", "h")], soft[, c("x", "y", "w", "h")],
              data.frame(x = nd$lx, y = nd$ly, w = nd$lw, h = nd$lh)[fx & nd$type != "flow", ])
  wt <- c(rep(20, nrow(boxes)), rep(8, NROW(soft)), rep(20, sum(fx & nd$type != "flow")))
  ids <- which(nd$circ & !fx); g <- 0.09
  ids <- ids[order(-nd$lw[ids] * nd$lh[ids])]
  dirs <- rbind(c(0, 1), c(0, -1), c(1, 0), c(-1, 0), c(1, 1), c(-1, 1), c(1, -1), c(-1, -1))
  pref0 <- c(0, 0.1, 0.2, 0.25, 0.6, 0.6, 0.7, 0.7)
  # where the node's links leave or arrive (the drawn curves, not the chords)
  ends <- if (!is.null(info) && !is.null(paths)) do.call(rbind, lapply(split(paths, paths$id), function(z) {
    i <- z$id[1]; n <- nrow(z); k <- min(n, 4)
    rbind(data.frame(name = info$from[i], a = atan2(z$y[k] - z$y[1], z$x[k] - z$x[1])),
          data.frame(name = info$to[i], a = atan2(z$y[n - k + 1] - z$y[n], z$x[n - k + 1] - z$x[n]))) }))
  for (i in ids) {
    # by hand the name goes in the widest gap between the node's links
    # (Rammelt 2019, model 1: 8 of 12 names); the fixed order breaks ties
    a <- sort(ends$a[ends$name %in% nd$name[i]] %% (2 * pi)); pref <- pref0
    if (length(a)) {
      gap <- diff(c(a, a[1] + 2 * pi)); j <- which.max(gap); bis <- a[j] + gap[j] / 2
      pref <- pref0 / 4 + 0.5 * abs(wrap_pi(atan2(dirs[, 2], dirs[, 1]) - bis)) / pi
    }
    r <- nd$w[i] / 2; lw <- nd$lw[i] * 1.06; lh <- nd$lh[i]   # 6%: hinted small text runs wide
    d0 <- ifelse(rowSums(abs(dirs)) == 2, r * 0.71, r) + g
    cx <- nd$x[i] + dirs[, 1] * (d0 + lw / 2); cy <- nd$y[i] + dirs[, 2] * (d0 + lh / 2)
    sc <- pref + vapply(seq_along(cx), function(j) {
      hw <- lw / 2 + 0.03; hh <- lh / 2 + 0.03
      hit <- abs(ob$x - cx[j]) < ob$w / 2 + hw & abs(ob$y - cy[j]) < ob$h / 2 + hh
      hit[i] <- FALSE                                     # its own circle
      lk <- if (is.null(paths)) 0 else
        length(unique(paths$id[abs(paths$x - cx[j]) < hw & abs(paths$y - cy[j]) < hh]))
      sum(wt[hit]) + 6 * lk }, 0)
    j <- which.min(sc); nd$lx[i] <- cx[j]; nd$ly[i] <- cy[j]
    ob <- rbind(ob, data.frame(x = cx[j], y = cy[j], w = lw, h = lh)); wt <- c(wt, 20)
  }
  nd
}

wrap_pi <- function(a) (a + pi) %% (2 * pi) - pi

## Drawn extent of every node, flow label (`lab`) and cloud, as boxes. A flow's
## own row is its valve; links end there and go around its label.
sfd_boxes <- function(nd, cm = NULL) {
  pad <- c(stock = 0, flow = 0, constant = 0.06)[nd$type]; pad[is.na(pad)] <- 0.14
  f <- nd$type == "flow"; circ <- nd$circ %||% logical(nrow(nd))
  pad[circ] <- 0
  b <- data.frame(name = nd$name, x = nd$x, y = nd$y, w = ifelse(f, 0.5, nd$w + pad),
                  h = ifelse(f, 0.5, nd$h + ifelse(nd$type == "constant", -0.02, 0.02) *
                               (nd$type != "stock" & !circ)), lab = f & FALSE, circ = circ)
  b <- rbind(b, data.frame(name = nd$name[f], x = nd$lx[f], y = nd$ly[f], w = nd$w[f] + 0.16,
                           h = nd$h[f] - 0.02, lab = rep(TRUE, sum(f)), circ = rep(FALSE, sum(f))))
  if (!is.null(cm)) b <- rbind(b, data.frame(name = "", x = cm[, 1], y = cm[, 2], w = 0.6,
                                             h = 0.45, lab = FALSE, circ = FALSE))
  rownames(b) <- make.unique(as.character(ifelse(nzchar(b$name), b$name, "cloud")))
  b
}

## Remove overlaps within each lane, preserving order and centre of mass, then
## step clear of any fixed (material) box that shares the lane.
spread_bands <- function(nd, who, key, fixed = NULL, gap = 0.5) {
  for (b in unique(key)) {
    ids <- who[key == b]; ids <- ids[order(nd[ids, "x"])]
    w <- nd[ids, "w"] + 0.14; want <- nd[ids, "x"]
    x <- pack(want, w, NULL, gap); x <- x - mean(x) + mean(want)
    if (!is.null(fixed)) {
      f <- fixed[abs(fixed$y - b) < fixed$h / 2 + max(nd[ids, "h"]) / 2 + 0.1, ]
      x <- pack(x, w, f, gap)
    }
    nd[ids, "x"] <- x
  }
  nd
}

pack <- function(x, w, f, gap) {
  for (i in seq_along(x)) {
    lo <- if (i > 1) x[i - 1] + (w[i - 1] + w[i]) / 2 + gap else -Inf
    x[i] <- max(x[i], lo)
    for (it in seq_len(if (is.null(f)) 0 else 10)) {
      hit <- abs(f$x - x[i]) < (f$w + w[i]) / 2 + gap / 2
      if (!any(hit)) break
      r <- max(f$x[hit] + f$w[hit] / 2) + w[i] / 2 + gap / 2
      l <- min(f$x[hit] - f$w[hit] / 2) - w[i] / 2 - gap / 2
      x[i] <- if (l >= lo && x[i] - l < r - x[i]) l else r
    }
  }
  x
}

## ---- CLD layout -------------------------------------------------------------------

## Elementary cycles as node vectors, each starting at its smallest node.
find_cycles <- function(ed, max_n = 50) {
  nodes <- sort(unique(c(ed$from, ed$to)), method = "radix")  # C collation: same in every locale
  lapply(rust(td_cycles, match(ed$from, nodes), match(ed$to, nodes), max_n), function(i) nodes[i])
}

## Loops of a CLD edge list, longest first, with polarity R / B / L (unknown).
cld_loops <- function(ed) {
  cyc <- find_cycles(ed)
  cyc <- cyc[order(-lengths(cyc))]
  pair <- paste(ed$from, ed$to)
  edges <- lapply(cyc, function(cy) match(paste(cy, c(cy[-1], cy[1])), pair))
  pol <- vapply(edges, function(e) { s <- ed$sign[e]
    if (anyNA(s)) "L" else if (sum(s == "-") %% 2) "B" else "R" }, "")
  list(cycles = cyc, edges = edges, pol = pol)
}

## Circular order with fewer chord crossings, then less total circular edge span
## (so loops sit on consecutive positions and ride the rim).
untangle <- function(ord, ed) {
  i <- match(ed$from, ord); j <- match(ed$to, ord); ok <- !is.na(i) & !is.na(j)
  ord[rust(td_untangle, length(ord), i[ok], j[ok])]
}

layout_cld <- function(d, k) {
  nd <- as.data.frame(d$nodes, stringsAsFactors = FALSE)
  ed <- as.data.frame(d$edges, stringsAsFactors = FALSE)
  nd <- nd[nd$type != "constant", ]
  ed <- ed[ed$from %in% nd$name & ed$to %in% nd$name, ]
  nd$label <- wrap_label(nd$name)
  st <- nd$type == "stock"
  bx <- label_box(nd$label, k, size = ifelse(st, FONT + 0.4, FONT)); nd$w <- bx$w; nd$h <- bx$h
  nd$w[st] <- nd$w[st] + 0.2; nd$h[st] <- nd$h[st] + 0.12
  fn <- nd$type == "flow"
  if (isTRUE(k$flow_above)) { nd$w[fn] <- nd$w[fn] + 0.5; nd$h[fn] <- nd$h[fn] + 0.3 }
  rownames(nd) <- nd$name
  loops <- cld_loops(ed)
  ord <- character()
  for (cy in loops$cycles) {
    new <- cy[!cy %in% ord]
    if (!length(new)) next
    if (!length(ord)) { ord <- cy; next }
    # splice the new stretch in after the placed node it follows in the loop
    anchor <- cy[max(which(cy %in% ord & seq_along(cy) < match(new[1], cy)), 0)]
    at <- if (length(anchor)) match(anchor, ord) else length(ord)
    ord <- append(ord, new, after = at)
  }
  rest <- setdiff(nd$name, ord)
  for (n in rest[order(-vapply(rest, function(r) sum(ed$from == r | ed$to == r), 1))]) {
    nb <- intersect(c(ed$to[ed$from == n], ed$from[ed$to == n]), ord)
    ord <- if (length(nb)) append(ord, n, after = match(nb[1], ord) - (n %in% ed$from[ed$to == nb[1]])) else c(ord, n)
  }
  ord <- untangle(ord, ed)
  size <- pmax(nd[ord, "w"], nd[ord, "h"]) + 0.9
  perim <- sum(size)
  R <- max(1.6, perim / (2 * pi))
  ang <- pi / 2 - 2 * pi * (cumsum(size) - size / 2) / perim
  nd[ord, "x"] <- R * cos(ang); nd[ord, "y"] <- R * sin(ang); nd[ord, "ang"] <- ang; nd[ord, "idx"] <- seq_along(ord)
  list(nodes = nd, info = ed, R = R, loops = loops)
}

## Influence links, each a smooth curve between box centres clipped to the two
## box edges. Candidates: straight and bowed chords, elbows leaving and entering
## along each side, U-shapes through each horizontal channel `chan`, and the
## shortest way round the other boxes (visibility graph), as a spline and as a
## polyline with round corners; `pref` (quadratic control points, a row per link) is tried first. Scored greedily, shortest link
## first, twice over: boxes entered, then `soft` boxes (pipes) touched, then
## crossings with links already routed, then length.
## ponytail: greedy candidate search, not a real router; a visibility-graph
## router if dense models still show crossings.
## `keep` (a previous `$res`) with `redo` re-routes only those links against the
## others as they were, in one pass (used by repair_sfd()).
## `G` is the visibility graph of the detours to try (repair_sfd() passes its first).
## `arc = TRUE` tries circular arcs only, falling back to the other shapes for a
## link no arc can draw clear of the nodes.
route_links <- function(bx, info, chan = NULL, pref = NULL, soft = NULL, keep = NULL, redo = NULL,
                        arc = FALSE, G = NULL) {
  res <- keep %||% vector("list", nrow(info)); lab <- bx[["lab"]] %||% logical(nrow(bx))
  res[redo] <- list(NULL)
  a <- match(info$from, rownames(bx)); b <- match(info$to, rownames(bx))
  d <- sqrt((bx$x[a] - bx$x[b])^2 + (bx$y[a] - bx$y[b])^2); d[is.na(d)] <- 0
  todo <- order(d); if (!is.null(redo)) todo <- todo[todo %in% redo]
  bx$id <- match(bx$name, bx$name); bx$lab <- lab
  new <- rust(td_route, bx,
              list(a = a, to = match(info$to, bx$name, 0L), own = info[["own"]] %||% logical(nrow(info)), pref = pref),
              list(chan = chan, ctr = colMeans(bx[nzchar(bx$name) & !lab, c("x", "y")], na.rm = TRUE), soft = soft,
                   arc = arc, graph = G, passes = 2 - !is.null(redo), todo = todo),
              lapply(res, `[[`, "seg"))
  res[todo] <- new[todo]
  route_draw(res, info)
}

route_draw <- function(res, info) {
  paths <- list(); signs <- list()
  for (i in seq_along(res)) {
    pts <- res[[i]]$pts; if (is.null(pts)) next
    paths[[length(paths) + 1]] <- data.frame(pts, id = i)
    dir <- pts[nrow(pts), ] - pts[max(1, nrow(pts) - 6), ]
    nrm <- c(-dir[2], dir[1]) / sqrt(sum(dir^2))
    j <- max(1, nrow(pts) - 5)
    signs[[length(signs) + 1]] <- data.frame(x = pts[j, 1] + 0.17 * nrm[1],
                                             y = pts[j, 2] + 0.17 * nrm[2], sign = info$sign[i])
  }
  list(paths = if (length(paths)) do.call(rbind, paths),
       signs = if (length(signs)) do.call(rbind, signs),
       full = lapply(res, `[[`, "full"), res = res)
}

## Objective layout score of a rendered diagram: link segments running through
## a node box other than their own two ends, and link-link crossings (ends
## trimmed by 0.2 so links meeting at a shared node do not count).
layout_quality <- function(p) {
  g <- attr(p, "geom")
  if (is.null(g$paths)) return(c(node = 0, link = 0))
  ps <- lapply(split(g$paths[, c("x", "y")], g$paths$id), as.matrix)
  q <- link_quality(ps, g$boxes, g$info[as.integer(names(ps)), ], g$soft)
  c(node = sum(q$node), link = q$link, pipe = sum(q$pipe), length = sum(q$len))
}

## Per-link scores for a list of link polylines `ps` (row i of `info` each):
## nodes entered, pipe (`soft`) boxes touched, length, straight-line distance,
## and the crossing pairs (`xp`, rows i < j) with their total `link`.
link_quality <- function(ps, boxes, info, soft = NULL) {
  bx <- boxes[nzchar(boxes$name), ]; bx$id <- match(bx$name, bx$name)
  q <- rust(td_quality, ps, bx, match(info$from, bx$name, 0L), match(info$to, bx$name, 0L), soft)
  q$xp <- matrix(q$xp, ncol = 2)
  a <- match(info$from, rownames(boxes)); b <- match(info$to, rownames(boxes))
  q$dist <- sqrt((boxes$x[a] - boxes$x[b])^2 + (boxes$y[a] - boxes$y[b])^2); q
}

## ---- drawing ------------------------------------------------------------------------

xy <- function(...) ggplot2::aes(x = .data$x, y = .data$y, ...)

## rounded-rectangle polygons, one per row. Each corner is a quarter superellipse
## |x|^e + |y|^e = rr^e: e = 2 is a circular arc; e > 2 has zero curvature where it
## meets the straight sides, i.e. Apple's "continuous" corner (squircle).
rrect <- function(x, y, w, h, r, id, n = 10, e = 2) {
  n_ <- length(x); w <- rep_len(w, n_); h <- rep_len(h, n_); y <- rep_len(y, n_)
  r <- rep_len(r, n_); id <- rep_len(id, n_)
  if (e > 2) n <- max(n, 18)
  do.call(rbind, lapply(seq_along(x), function(i) {
    rr <- min(r[i], w[i] / 2, h[i] / 2)
    cx <- x[i] + c(1, -1, -1, 1) * (w[i] / 2 - rr); cy <- y[i] + c(1, 1, -1, -1) * (h[i] / 2 - rr)
    pts <- do.call(rbind, lapply(1:4, function(q) {
      th <- seq((q - 1) * pi / 2, q * pi / 2, length.out = n)
      cs <- cos(th); sn <- sin(th)
      cbind(cx[q] + rr * sign(cs) * abs(cs)^(2 / e), cy[q] + rr * sign(sn) * abs(sn)^(2 / e))
    }))
    data.frame(x = pts[, 1], y = pts[, 2], id = as.character(id[i]))
  }))
}

## card = two soft shadow layers + tinted rounded rect with same-hue hairline
card <- function(p, k, x, y, w, h, r, fill, line, id, lw = 0.45, shadow = TRUE, lty = "solid",
                 adapt = TRUE, circle = FALSE) {
  if (!length(x)) return(p)
  e <- 2; shadow <- shadow && !isTRUE(k$flat)
  if (circle) r <- w / 2
  else if (identical(k$corner, "square") && adapt) r <- 0
  else if (identical(k$corner, "squircle")) {
    # radius adapts to the box: a share of the short side, capped
    if (adapt) r <- pmin(k$corner_k * pmin(w, h), k$corner_max)
    e <- 5 }
  if (shadow) p <- p +
    ggplot2::geom_polygon(data = rrect(x, y - 0.07, w + 0.1, h + 0.08, r + 0.05, id, e = e),
                          xy(group = .data$id), fill = k$shadow, alpha = 0.035) +
    ggplot2::geom_polygon(data = rrect(x, y - 0.035, w + 0.03, h + 0.02, r + 0.015, id, e = e),
                          xy(group = .data$id), fill = k$shadow, alpha = 0.06)
  df <- rrect(x, y, w, h, r, id, e = e)
  i <- match(df$id, as.character(rep_len(id, length(x))))
  df$fill <- rep_len(fill, length(x))[i]; df$line <- rep_len(line, length(x))[i]
  df$lty <- rep_len(lty, length(x))[i]
  lw <- rep_len(lw, length(x))[i]; df$lw <- lw
  p + ggplot2::geom_polygon(data = df, xy(group = .data$id, fill = I(.data$fill),
                                          colour = I(.data$line), linetype = I(.data$lty),
                                          linewidth = I(.data$lw)))
}

## Text in the palette's weights; `halo` rings it in k$text_halo (16 offset copies,
## ponytail: no halo grob in base ggplot; shadowtext if this ever needs to be exact).
txt <- function(p, k, x, y, label, colour, size = FONT, bold = FALSE, const = FALSE,
                halo = FALSE, italic = FALSE, ...) {
  size <- size + (k$txt_up %||% 0)
  fam <- if (bold) k$fam else if (const) k$fam_c %||% k$fam else k$fam_r %||% k$fam
  face <- c("plain", "bold", "italic", "bold.italic")[1 + bold + 2 * italic]
  one <- function(p, x, y, colour) p + ggplot2::annotate("text", x = x, y = y, label = label,
    colour = colour, size = size, family = fam, fontface = face,
    lineheight = 0.92, ...)
  if (halo && !is.null(k$text_halo) && !is.na(k$text_halo)) {
    th <- seq(0, 2 * pi, length.out = 25)[-25]; hw <- k$text_halo_w %||% 0.028
    for (a in th) p <- one(p, x + hw * cos(a), y + hw * sin(a), k$text_halo)
  }
  one(p, x, y, colour)
}

## Pipe with a halo, then its outer wall and inner channel.
draw_pipe <- function(p, k, df, lineend = "round") {
  ws <- c(k$pipe_w_out %||% 4.6, k$pipe_w_in %||% 2.7); p <- halo_path(p, k, df, ws[1])
  p + ggplot2::geom_path(data = df, xy(group = .data$id), colour = k$pipe_out,
                         linewidth = ws[1], lineend = lineend, linejoin = "round") +
    ggplot2::geom_path(data = df, xy(group = .data$id), colour = k$pipe_in,
                       linewidth = ws[2], lineend = lineend, linejoin = "round")
}
valve <- function(p, k, x, y, size = 7.2, hub = 2.1, stroke = 1.1, fill = k$valve_fill) {
  if (!is.null(k$halo) && !is.na(k$halo)) p <- p + ggplot2::annotate("point", x = x, y = y,
    size = size + 1.4, colour = k$halo)
  if (isTRUE(k$valve_tap)) {          # the tap: a stem and a handle on top
    r <- size * ggplot2::.pt / 72 / UNIT_IN / 2; stroke <- stroke * 0.6
    p <- p + ggplot2::annotate("segment", x = x, xend = x, y = y + r, yend = y + r + 0.1,
                               colour = k$valve, linewidth = 0.45) +
      ggplot2::annotate("rect", xmin = x - 0.12, xmax = x + 0.12, ymin = y + r + 0.1,
                        ymax = y + r + 0.17, fill = k$valve_fill, colour = k$valve, linewidth = 0.4)
  }
  p <- p + ggplot2::annotate("point", x = x, y = y, shape = 21, size = size, fill = fill,
                             colour = k$valve, stroke = stroke)
  hub <- k$valve_hub %||% hub
  if (hub > 0) p <- p + ggplot2::annotate("point", x = x, y = y, size = hub, colour = k$valve)
  p
}
## Horizontal pipe x0..x1 at y, valve at cx, bold haloed name just above it.
flow_glyph <- function(p, k, x0, x1, y, cx, label, ly = y + 0.3, lx = cx) {
  p <- draw_pipe(p, k, data.frame(x = c(x0, x1), y = unname(y), id = paste0("fg", x0, y)))
  txt(valve(p, k, cx, y, 6, 1.8, 1), k, lx, ly, label, k$flow_text, bold = TRUE, halo = TRUE)
}

fmt_num <- function(v) format(v, big.mark = ",", trim = TRUE, drop0trailing = TRUE)

## "starts at" chip text per stock; a vector of starts shows its range
chip_lab <- function(initials, stocks) paste("starts at", vapply(initials[stocks], function(v)
  paste(fmt_num(unique(range(unlist(v)))), collapse = " to "), ""))

draw_nodes <- function(p, k, nd, skip = "flow", initials = NULL, cld = FALSE) {
  st <- nd[nd$type == "stock", ]
  # a copy of a node: dashed, its name in italics
  gh <- function(z) z$ghost %||% logical(nrow(z))
  glty <- if (identical(k$const_lty %||% "solid", "solid")) "22" else "11"
  names_ <- function(p, z, dy, colour, ...) {
    for (g in unique(gh(z))) { i <- gh(z) == g
      p <- txt(p, k, (z$lx %||% z$x)[i], ((z$ly %||% z$y) + dy)[i], z$label[i], rep_len(colour, nrow(z))[i], italic = g, ...) }
    p }
  inside_ <- function(z) z[setdiff(names(z), c("lx", "ly"))]
  if (nrow(st)) {
    p <- card(p, k, st$x, st$y, st$w, st$h, if (cld) 0.13 else 0.17,
              fill_of(st, k$stock_fill), k$stock_line, paste0("s_", st$name), lw = k$stock_lw,
              lty = ifelse(gh(st), glty, "solid"))
    has0 <- !cld & st$name %in% names(initials); up <- k$stock_txt %||% 1.3
    p <- names_(p, st, ifelse(has0, 0.15, 0), k$stock_text,
             size = if (cld) FONT + 0.4 else FONT + up, bold = k$stock_bold %||% TRUE)
    if (any(has0)) {    # chip under the (possibly wrapped) name
      s0 <- st[has0, ]; lab <- chip_lab(initials, s0$name)
      cw <- text_w(lab, k, FONT - 0.6) + 0.22
      cy <- s0$y + 0.15 - lengths(strsplit(s0$label, "\n")) * LINE_H * (FONT + up) / FONT / 2 - 0.2
      p <- card(p, k, s0$x, cy, cw, 0.25 + 0.07 * (k$txt_up %||% 0), 0.125, k$chip_fill, k$chip_line,
                paste0("c_", s0$name), lw = 0.35, shadow = FALSE)
      p <- txt(p, k, s0$x, cy, lab, k$chip_text, size = FONT - 0.6)
    }
  }
  circ <- nd$circ %||% logical(nrow(nd))
  if (any(circ)) {                     # small circles, the name outside (at lx, ly)
    q <- nd[circ, ]; kc <- q$type == "constant"
    p <- card(p, k, q$x, q$y, q$w, q$h, 0, fill_of(q, ifelse(kc, k$const_fill, k$aux_fill)),
              ifelse(kc, k$const_line, k$aux_line), paste0("o_", q$name),
              lw = ifelse(kc, k$const_lw, k$aux_lw), lty = ifelse(gh(q), glty, ifelse(kc, k$const_lty %||% "solid", "solid")),
              shadow = FALSE, circle = TRUE)
    p <- names_(p, q, 0, ifelse(kc, k$const_text, k$aux_text), halo = TRUE)
    nd <- nd[!circ, ]
  }
  pill <- nd[!nd$type %in% c("stock", "constant", skip), ]
  for (f in c(TRUE, FALSE)) {
    q <- pill[(pill$type == "flow") == f, ]; if (!nrow(q)) next
    if (f && isTRUE(k$flow_above)) {     # CLD flow node: a short pipe, no card
      for (i in seq_len(nrow(q)))
        p <- flow_glyph(p, k, q$x[i] - q$w[i] / 2, q$x[i] + q$w[i] / 2, q$y[i] - 0.14,
                        q$x[i], q$label[i])
      next
    }
    p <- card(p, k, q$x, q$y, q$w + 0.14, q$h + 0.02, pmin(q$h / 2, 0.17),
              if (f) k$flow_fill else k$aux_fill, if (f) k$flow_line else k$aux_line,
              paste0("p_", q$name), lw = if (f) k$flow_lw else k$aux_lw, lty = ifelse(gh(q), glty, "solid"))
    p <- names_(p, inside_(q), 0, if (f) k$flow_text else k$aux_text)
  }
  cn <- nd[nd$type == "constant", ]
  if (nrow(cn)) {
    p <- card(p, k, cn$x, cn$y, cn$w + 0.06, cn$h - 0.02, pmin(cn$h / 2, 0.14), k$const_fill,
              k$const_line, paste0("k_", cn$name), lw = k$const_lw, shadow = FALSE,
              lty = ifelse(gh(cn), glty, k$const_lty %||% "solid"))
    p <- names_(p, inside_(cn), 0, k$const_text, size = FONT - 0.25, const = TRUE)
  }
  p
}

## a node's own fill (from a view), else the role's
fill_of <- function(df, role) if (is.null(df$fill)) role else ifelse(is.na(df$fill), role, df$fill)

## legend of mini-glyphs under the diagram, left aligned, wrapping at x_max
legend_rows <- function(p, k, x0, y, x_max, items) {
  x <- x0; right <- x0
  for (it in items) {
    iw <- 0.5 + text_w(it$label, k, FONT - 0.35)
    if (x > x0 && x + iw > x_max) { x <- x0; y <- y - 0.42 }
    p <- it$draw(p, x + 0.2, y)
    p <- txt(p, k, x + 0.5, y, it$label, k$muted, size = FONT - 0.35, hjust = 0)
    right <- max(right, x + iw); x <- x + iw + 0.5
  }
  list(p = p, y = y, right = right)
}

## Frame the drawing. The page stays transparent unless `o$background` is set,
## so the legend and the optional title sit on small opaque panels of their own.
finish <- function(p, k, o, title, subtitle, nd, ip, legend = NULL) {
  xs <- c(nd$x - nd$w / 2, nd$x + nd$w / 2, ip$paths$x)
  ys <- c(nd$y - nd$h / 2, nd$y + nd$h / 2, ip$paths$y)
  xr <- range(xs, na.rm = TRUE) + c(-0.3, 0.3); yr <- range(ys, na.rm = TRUE) + c(-0.3, 0.3)
  if (!isFALSE(o$legend)) {
    if (diff(xr) < 8) xr <- mean(xr) + c(-4, 4)          # small models: give the legend room
    y0 <- yr[1] - 0.55
    lg <- legend_rows(p, k, xr[1] + 0.3, y0, xr[2] - 0.3, legend)   # dry run: extent
    p <- card(p, k, (xr[1] + lg$right + 0.3) / 2, (y0 + lg$y) / 2, lg$right + 0.2 - xr[1],
              y0 - lg$y + 0.5, 0.18, k$bg, k$rule, "legend", lw = 0.4, shadow = FALSE)
    p <- legend_rows(p, k, xr[1] + 0.3, y0, xr[2] - 0.3, legend)$p
    yr[1] <- lg$y - 0.4
  }
  if (isTRUE(o$title)) {
    y <- yr[2] + 0.65
    p <- card(p, k, mean(xr), y, diff(xr) - 0.2, 0.9, 0.18, k$bg, k$rule, "title",
              lw = 0.4, shadow = FALSE)
    p <- txt(p, k, xr[1] + 0.3, y + 0.14, title, k$ink, size = FONT + 2.2, bold = TRUE, hjust = 0)
    p <- txt(p, k, xr[1] + 0.3, y - 0.2, subtitle, k$muted, size = FONT - 0.2, hjust = 0)
    yr[2] <- y + 0.55
  }
  p <- p + ggplot2::coord_equal(xlim = xr, ylim = yr, expand = FALSE, clip = "off") +
    ggplot2::theme_void(base_family = k$fam) +
    ggplot2::theme(plot.background = ggplot2::element_rect(fill = o$background %||% NA, colour = NA),
                   plot.margin = ggplot2::margin(8, 8, 8, 8))
  attr(p, "size_in") <- c(diff(xr), diff(yr)) * UNIT_IN + 16 / 72
  attr(p, "bg") <- o$background %||% "transparent"
  p
}

leg_card <- function(k, label, fill, line, w = 0.4, h = 0.2, r = 0.1, lw = 0.4, lty = "solid",
                     circle = FALSE) {
  if (circle) w <- h <- 0.26
  force(list(fill, line, w, h, r, lw, lty))
  list(label = label, draw = function(p, x, y)
    card(p, k, x, y, w, h, r, fill, line, paste0("lg_", label), lw = lw, shadow = FALSE, lty = lty,
         circle = circle))
}

leg_sign <- function(k, label, s, fill, colour)
  list(label = label, draw = function(p, x, y)
    txt(p + ggplot2::annotate("point", x = x, y = y, shape = 21, size = 4.2, fill = fill,
                              colour = k$sign_ring %||% k$bg), k, x, y, s, colour, size = FONT + 0.4, bold = TRUE))

## Links of a diagram drawn on a view: each one the file has a connector for is
## that connector (an arc at the file's take-off angle, from the alias it
## starts at, if any); the rest are routed as arcs, an aliased source drawn
## from its copy nearest the target. Returns the routed links (`ip`), the
## boxes and links with the aliases used (named "@uid") and those aliases.
view_route <- function(L, view, soft) {
  info <- L$info; bx <- L$boxes; nd <- L$nodes
  al <- view$aliases[view$aliases$of %in% nd$name, ]
  ab <- data.frame(name = paste0("@", al$uid, recycle0 = TRUE), x = al$x * VIEW_PX, y = al$y * VIEW_PX,
                   w = al$w * VIEW_PX, h = al$h * VIEW_PX, lab = logical(nrow(al)),
                   circ = nd[al$of, "type"] != "stock", stringsAsFactors = FALSE)
  rownames(ab) <- ab$name
  vl <- view$links
  j <- match(paste(info$from, info$to), paste(vl$from, vl$to))
  from <- info$from
  a <- !is.na(j) & !is.na(vl$from_alias[j]); from[a] <- paste0("@", vl$from_alias[j[a]])
  for (i in which(is.na(j) & info$from %in% al$of)) {
    cand <- c(info$from[i], ab$name[al$of == info$from[i]])
    b <- rbind(bx[info$from[i], c("x", "y")], ab[cand[-1], c("x", "y")])
    from[i] <- cand[which.min((b$x - bx[info$to[i], "x"])^2 + (b$y - bx[info$to[i], "y"])^2)]
  }
  used <- unique(from[startsWith(from, "@")])
  B <- rbind(bx, ab[used, names(bx)])
  ty <- stats::setNames(nd$type, nd$name)
  rad <- function(n) if (n %in% names(ty) && ty[[n]] == "flow") VALVE_R + 0.03 else
    if (isTRUE(B[n, "circ"])) B[n, "w"] / 2 else NA
  info2 <- info; info2$from <- from
  res <- vector("list", nrow(info))
  for (i in which(!is.na(j)))
    res[[i]] <- view_arc(B[from[i], ], B[info$to[i], ], vl$angle[j[i]] * pi / 180,
                         rad(from[i]), rad(info$to[i]))
  miss <- which(is.na(j))
  ip <- if (length(miss)) route_links(B, info2, soft = soft, keep = res, redo = miss, arc = TRUE)
    else route_draw(res, info2)
  ab <- cbind(ab[used, ], al[match(used, paste0("@", al$uid)), c("of", "label_side", "label_angle", "fill")])
  list(ip = ip, boxes = B, info = info2, aliases = ab, fixed = which(!is.na(j)))
}

## Aliases (ghosts: a dashed copy, the name in italics) and loop markers (a
## circling arrow round the loop's name) of a view.
draw_view_extras <- function(p, k, nd, al, loops) {
  if (NROW(al)) {
    st <- !al$circ; o <- nd[al$of, ]
    bs <- label_box(o$label, k, size = ifelse(st, FONT + (k$stock_txt %||% 1.3), FONT))
    lw <- bs$w - 0.2; lh <- bs$h - 0.14
    xy <- view_label_xy(al$x, al$y, al$w / 2, al$h / 2, al$circ, al$label_side, al$label_angle, lw, lh)
    fill <- ifelse(is.na(al$fill), "#FFFFFF", al$fill)
    lty <- if (identical(k$const_lty %||% "solid", "solid")) "22" else "11"   # told apart from constants
    if (any(st)) p <- card(p, k, al$x[st], al$y[st], al$w[st], al$h[st], 0.17, fill[st], k$stock_line,
                           paste0("a_", al$name[st]), lw = k$stock_lw, lty = lty, shadow = FALSE)
    if (any(!st)) p <- card(p, k, al$x[!st], al$y[!st], al$w[!st], al$h[!st], 0, fill[!st], k$aux_line,
                            paste0("a_", al$name[!st]), lw = k$aux_lw, lty = lty, shadow = FALSE,
                            circle = TRUE)
    for (s in unique(st)) p <- txt(p, k, xy[st == s, 1], xy[st == s, 2], o$label[st == s],
                                   if (s) k$stock_text else k$aux_text, italic = TRUE, halo = TRUE,
                                   size = if (s) FONT + (k$stock_txt %||% 1.3) else FONT)
  }
  for (i in seq_len(NROW(loops))) {
    # as STELLA draws it: from east, 250 degrees round its way, a heavy arrowhead
    lp <- loops[i, ]; c0 <- c(lp$x, lp$y) * VIEW_PX; r <- min(lp$w, lp$h) * VIEW_PX * 0.45
    th <- (if (lp$clockwise) -1 else 1) * seq(0, 250, length.out = 40) * pi / 180
    p <- p + ggplot2::annotate("path", x = c0[1] + r * cos(th), y = c0[2] + r * sin(th),
                               colour = k$info, linewidth = 0.9, lineend = "butt",
                               arrow = ggplot2::arrow(length = ggplot2::unit(0.09, "inches"),
                                                      type = "closed", angle = 32))
    p <- txt(p, k, c0[1], c0[2], lp$text, k$ink)
  }
  p
}

render_sfd <- function(d, k, initials = NULL, o = list()) {
  # on a view, text is the file's size (relative to its drawing), stock names too
  if (inherits(o$layout, "sd_view")) {
    k$txt_up <- (o$layout$font_size %||% 11) * VIEW_PT * VIEW_PX * UNIT_IN * 25.4 - FONT; k$stock_txt <- 0 }
  arc <- identical(o$links, "arc")
  lay <- function(state = NULL) {
    L <- layout_sfd(d, k, initials, c(o, list(state = state)))
    soft <- do.call(rbind, lapply(L$pipes, function(pp) { pa <- pp$path; n <- nrow(pa)
      data.frame(x = (pa[-1, 1] + pa[-n, 1]) / 2, y = (pa[-1, 2] + pa[-n, 2]) / 2,
                 w = abs(diff(pa[, 1])) + 0.24, h = abs(diff(pa[, 2])) + 0.24) }))
    R <- if (inherits(o$layout, "sd_view")) NULL
      else if (arc && !is.null(L$bends)) list(L = L, ip = tuned_route(L, L$bends, soft))   # arcs and names as placed
      else repair_sfd(L, soft, arc = arc)
    list(L = R$L %||% L, ip = R$ip, soft = soft)
  }
  # the search scores a sketch: its few best layouts are drawn, the one with the fewest flaws stays
  flaws <- function(A) { L <- A$L; nd <- L$nodes; ps <- lapply(A$ip$res, `[[`, "pts"); if (!length(ps)) return(0)
    q <- link_quality(ps, L$boxes, L$info, A$soft); cn <- if (arc) nd$circ else nd$type == "flow"
    nm <- data.frame(x = nd$lx, y = nd$ly, w = nd$lw, h = nd$lh)[cn, ]
    thru <- vapply(ps, function(z) !is.null(z) && box_hits(z, nm, -0.03) > 0, TRUE)
    q$link + 2 * sum(q$node) + sum(thru) + 0.25 * sum(q$pipe) }
  A <- lay(); best <- Inf
  if (length(A$L$others)) best <- flaws(A)
  for (z in A$L$others) { if (!best) break
    B <- lay(z); f <- flaws(B); if (f < best) { A <- B; best <- f } }
  if (!arc && !inherits(o$layout, "sd_view")) A[c("L", "ip")] <- name_aside(A$L, A$ip, A$soft)
  L <- A$L; nd <- L$nodes; soft <- A$soft; ip <- A$ip
  view <- if (inherits(o$layout, "sd_view")) o$layout
  arcs <- !is.null(L$bends) && arc
  if (!is.null(view)) {      # the file's connectors, nothing moved; fills from the file (white by default)
    R <- view_route(L, view, soft); L$boxes <- R$boxes; L$info <- R$info
    # what the file does not place: moved off links that cross or run through things
    ex <- nd$name[!nd$name %in% view$nodes$name & !nd$type %in% c("stock", "flow")]
    ip <- R$ip
    if (length(ex)) { Q <- repair_sfd(L, soft, arc = TRUE, ip0 = R$ip, mov = ex, lock = R$fixed)
      L <- Q$L; ip <- Q$ip }
    k$aux_fill <- k$const_fill <- k$stock_fill <- "#FFFFFF"
  }
  nd <- L$nodes
  if (any(nd$circ) && !arcs) nd <- place_labels(nd, L$boxes, ip$paths, soft, L$info)
  if (any(nd$circ) && !arcs && is.null(view) && !is.null(ip$paths)) {   # links through a name: routed round it
    lb <- data.frame(name = "", x = nd$lx, y = nd$ly, w = nd$lw, h = nd$lh, lab = FALSE, circ = FALSE)[nd$circ, ]
    thru <- which(vapply(ip$res, function(z) !is.null(z) && box_hits(z$pts, lb, -0.03) > 0, TRUE))
    if (length(thru)) {
      B <- rbind(L$boxes, lb); rownames(B) <- make.unique(c(rownames(L$boxes), rep("name", nrow(lb))))
      ip2 <- route_links(B, L$info, L$chan, soft = soft, keep = ip$res, redo = thru, arc = identical(o$links, "arc"))
      bad <- function(r) { ps <- lapply(r$res, `[[`, "pts")   # names crossed + link crossings
        sum(vapply(ps, function(z) !is.null(z) && box_hits(z, lb, -0.03) > 0, TRUE)) +
          link_quality(ps, L$boxes, L$info, soft)$link }
      if (bad(ip2) < bad(ip)) ip <- ip2
    }
  }
  inpipe <- isTRUE(k$flow_above)
  glyph <- if (inpipe && is.null(view)) nd$name[nd$flat] else character()   # flows drawn by flow_glyph()
  pipe_ends <- list()
  pipe_df <- do.call(rbind, lapply(names(L$pipes), function(f) {
    pa <- L$pipes[[f]]$path
    if (L$pipes[[f]]$into_stock) {
      n <- nrow(pa); dir <- pa[n, ] - pa[n - 1, ]; pa[n, ] <- pa[n, ] - 0.3 * dir / sqrt(sum(dir^2))
    }
    if (f %in% glyph) { pipe_ends[[f]] <<- pa; return(NULL) }
    data.frame(x = pa[, 1], y = pa[, 2], id = f)
  }))
  heads <- do.call(rbind, lapply(names(L$pipes), function(f) {
    pa <- L$pipes[[f]]$path; if (!L$pipes[[f]]$into_stock) return(NULL)
    n <- nrow(pa); dir <- pa[n, ] - pa[n - 1, ]
    arrow_head(pa[n, ] - 0.03 * dir / sqrt(sum(dir^2)), dir, len = 0.3, wid = 0.34, id = f)
  }))
  tails <- do.call(rbind, lapply(names(L$pipes), function(f) {   # a biflow's other way
    pa <- L$pipes[[f]]$path; if (!isTRUE(L$pipes[[f]]$biflow)) return(NULL)
    dir <- pa[1, ] - pa[2, ]
    arrow_head(pa[1, ] - 0.03 * dir / sqrt(sum(dir^2)), dir, len = 0.3, wid = 0.34, id = f)
  }))
  ffill <- if (is.null(nd$fill)) character() else {        # flows the file fills
    z <- stats::setNames(nd$fill, nd$name)[nd$type == "flow"]; z[!is.na(z) & !z %in% c("white", "#FFFFFF")] }
  fl <- nd[nd$type == "flow", ]
  clouds <- if (!is.null(L$clouds)) do.call(rbind, lapply(seq_len(nrow(L$clouds)), function(i)
    cloud_poly(L$clouds[i, 1], L$clouds[i, 2], r = 0.24, id = i)))
  nd$w[nd$type == "flow"] <- 0.4; nd$h[nd$type == "flow"] <- 0.4

  p <- ggplot2::ggplot()
  if (!is.null(pipe_df)) p <- draw_pipe(p, k, pipe_df[!pipe_df$id %in% names(ffill), ])
  for (f in names(ffill)) p <- draw_pipe(p, utils::modifyList(k, list(pipe_in = ffill[[f]])),
                                         pipe_df[pipe_df$id == f, ])
  if (!is.null(tails)) p <- p + ggplot2::geom_polygon(data = tails, xy(group = .data$id),
      fill = k$valve_fill, colour = k$pipe_out, linewidth = 0.45, linetype = "22", linejoin = "round")
  if (!is.null(heads)) p <- halo_poly(p, k, heads, 0.6)
  if (!is.null(heads)) {        # a hollow head takes the flow's fill
    heads$fill <- k$head_fill %||% k$pipe_out
    if (!is.null(k$head_fill)) { i <- heads$id %in% names(ffill); heads$fill[i] <- ffill[heads$id[i]] }
    p <- p + ggplot2::geom_polygon(data = heads, xy(group = .data$id, fill = I(.data$fill)),
                                   colour = k$pipe_out, linewidth = 0.6, linejoin = "round")
  }
  if (!is.null(ip$paths)) p <- halo_path(p, k, ip$paths, k$link_lw %||% 0.42,
      arrow = ggplot2::arrow(length = ggplot2::unit(k$arrow_len %||% 0.075, "inches"), type = "closed", angle = 24))
  if (!is.null(ip$paths)) p <- p + ggplot2::geom_path(data = ip$paths, xy(group = .data$id),
      colour = k$info, linewidth = k$link_lw %||% 0.42, lineend = "round",
      arrow = ggplot2::arrow(length = ggplot2::unit(k$arrow_len %||% 0.075, "inches"), type = "closed", angle = 24))
  if (!is.null(clouds)) p <- halo_poly(p, k, clouds, 0.45)
  if (!is.null(clouds)) p <- p + ggplot2::geom_polygon(data = clouds, xy(group = .data$id),
      fill = k$cloud_fill, colour = k$cloud_line, linewidth = 0.45)
  for (f in glyph) {                 # pipe, valve and name in one piece
    pa <- pipe_ends[[f]]; r <- fl[fl$name == f, ]
    p <- flow_glyph(p, k, min(pa[, 1]), max(pa[, 1]), pa[1, 2], r$x, r$label, r$ly, r$lx)
  }
  if (length(glyph) && !is.null(heads)) p <- p + ggplot2::geom_polygon(data = heads,   # over the glyph pipes
      xy(group = .data$id), fill = k$pipe_out, colour = k$pipe_out, linewidth = 0.6, linejoin = "round")
  fv <- fl[!fl$name %in% glyph, ]
  if (nrow(fv) && !inpipe && !isTRUE(k$flat)) p <- p + ggplot2::annotate("point", x = fv$x, y = fv$y - 0.035,
    size = 8.4, colour = ggplot2::alpha(k$shadow, 0.07))  # valve shadow
  if (nrow(fv)) p <- valve(p, k, fv$x, fv$y, fill = ifelse(fv$name %in% names(ffill),
                                                           ffill[fv$name], k$valve_fill))
  p <- draw_nodes(p, k, nd, initials = initials)
  if (!is.null(view)) p <- draw_view_extras(p, k, nd, R$aliases, view$loops)
  if (nrow(fv) && (inpipe || !is.null(view)))   # bent/vertical pipes or a view: name beside, no card
    p <- txt(p, k, fv$lx, fv$ly, fv$label, k$flow_text, bold = inpipe, halo = TRUE)
  if (nrow(fl) && isTRUE(k$flat) && is.null(view)) p <- txt(p, k, fl$lx, fl$ly, fl$label, k$flow_text, halo = TRUE)
  else if (nrow(fl) && !inpipe && is.null(view)) {
    lw <- fl$w + 0.16; lh <- fl$h - 0.02
    p <- card(p, k, fl$lx, fl$ly, lw, lh, pmin(lh / 2, 0.16), k$flow_fill, k$flow_line,
              paste0("fl_", fl$name), lw = max(0.4, k$flow_lw), shadow = FALSE)
    p <- txt(p, k, fl$lx, fl$ly, fl$label, k$flow_text)
  }
  leg <- list(
    leg_card(k, "Stock", k$stock_fill, k$stock_line, w = 0.36, h = 0.24, r = 0.07, lw = max(0.4, k$stock_lw - 0.4)),
    list(label = "Flow", draw = function(p, x, y) p +
      ggplot2::annotate("segment", x = x - 0.2, xend = x + 0.2, y = y, yend = y,
                        colour = k$pipe_out, linewidth = 2.6) +
      ggplot2::annotate("segment", x = x - 0.2, xend = x + 0.2, y = y, yend = y,
                        colour = k$pipe_in, linewidth = 1.5) +
      ggplot2::annotate("point", x = x, y = y, shape = 21, size = 3, fill = k$valve_fill,
                        colour = k$valve, stroke = 0.9)),
    leg_card(k, "Variable", k$aux_fill, k$aux_line, lw = max(0.4, k$aux_lw), circle = any(nd$circ)),
    leg_card(k, "Constant", k$const_fill, k$const_line, lw = 0.45, lty = k$const_lty %||% "solid",
             circle = any(nd$circ)),
    list(label = "Influence", draw = function(p, x, y) p +
      ggplot2::annotate("segment", x = x - 0.22, xend = x + 0.2, y = y, yend = y,
                        colour = k$info, linewidth = min(k$link_lw %||% 0.45, 0.8),
                        arrow = ggplot2::arrow(length = ggplot2::unit(0.06, "inches"),
                                               type = "closed", angle = 24))))
  p <- finish(p, k, o, gsub("_", " ", d$name %||% ""),
              sprintf("Stock-and-flow diagram%s%d stocks%s%d flows", k$dot,
                      sum(nd$type == "stock" & !(nd$ghost %||% FALSE)), k$dot, nrow(fl)),
              rbind(L$boxes[, c("x", "y", "w", "h")],
                    data.frame(x = nd$lx, y = nd$ly, w = nd$lw, h = nd$lh)[nd$circ | nd$type == "stock", ],
                    if (!is.null(view) && nrow(view$loops)) data.frame(
                      x = view$loops$x, y = view$loops$y, w = view$loops$w, h = view$loops$h) * VIEW_PX),
              ip, legend = leg)
  attr(p, "geom") <- list(paths = ip$paths, boxes = L$boxes, info = L$info, soft = soft,
                          nodes = nd[, c("name", "type", "x", "y", "lx", "ly", "lw", "lh")])
  p
}

render_cld <- function(d, k, o = list()) {
  L <- layout_cld(d, k); nd <- L$nodes; ed <- L$info; lo <- L$loops
  pair <- paste(ed$from, ed$to)
  curve_fn <- function(a, b, e) {
    m <- (c(a$x, a$y) + c(b$x, b$y)) / 2
    n <- nrow(nd); di <- abs(a$idx - b$idx); adj <- min(di, n - di) == 1
    u <- m / max(sqrt(sum(m^2)), 1e-9)
    if (adj) {
      rev_exists <- paste(e$to, e$from) %in% pair
      return(if (rev_exists && sort(c(e$from, e$to), method = "radix")[1] == e$to) 2 * 0.72 * L$R * u - m else 2 * L$R * u - m)
    }
    m * 0.55
  }
  cl <- nd; cl$w <- cl$w + 0.16; cl$h <- cl$h + 0.04
  ip <- route_links(cl, ed, pref = do.call(rbind, lapply(seq_len(nrow(ed)), function(i)
    curve_fn(cl[ed$from[i], ], cl[ed$to[i], ], ed[i, ]))))

  # loops: polarity, badge start position, and the edge ids they run along
  lp <- NULL
  if (length(lo$cycles)) {
    th <- vapply(lo$cycles, function(cy) atan2(mean(sin(nd[cy, "ang"])), mean(cos(nd[cy, "ang"]))), 1)
    r <- L$R * pmax(0.2, 0.75 - 0.08 * lengths(lo$cycles))
    lp <- data.frame(x = r * cos(th), y = r * sin(th), pol = lo$pol)
    lp$lab <- paste0(c(R = "R", B = "B", L = "?")[lp$pol],
                     stats::ave(seq_len(nrow(lp)), lp$pol, FUN = seq_along))
  }
  p <- ggplot2::ggplot()
  if (!is.null(lp) && !is.null(ip$paths)) {
    # one band per edge: reinforcing wins over balancing (overlaps would muddy)
    kR <- unique(unlist(lo$edges[lo$pol == "R"]))
    kB <- setdiff(unique(unlist(lo$edges[lo$pol == "B"])), kR)
    # bands run centre-to-centre (unclipped) so they flow under the opaque nodes
    band <- do.call(rbind, lapply(c(kR, kB), function(i)
      if (!is.null(ip$full[[i]])) data.frame(ip$full[[i]], id = i, pol = if (i %in% kR) "R" else "B")))
    if (!is.null(band)) p <- p +
      ggplot2::geom_path(data = band, xy(group = .data$id, colour = .data$pol, linetype = .data$pol),
                         linewidth = 6.5, alpha = k$band_a, lineend = "butt", linejoin = "round") +
      ggplot2::scale_colour_manual(values = c(R = k$loopR, B = k$loopB), guide = "none") +
      ggplot2::scale_linetype_manual(values = c(R = "solid", B = k$loopB_band_lty %||% "solid"), guide = "none")
  }
  if (!is.null(ip$paths)) p <- halo_path(p, k, ip$paths, k$link_lw %||% 0.5,
      arrow = ggplot2::arrow(length = ggplot2::unit(0.08, "inches"), type = "closed", angle = 24))
  if (!is.null(ip$paths)) p <- p + ggplot2::geom_path(data = ip$paths, xy(group = .data$id),
      colour = k$info, linewidth = k$link_lw %||% 0.5, lineend = "round",
      arrow = ggplot2::arrow(length = ggplot2::unit(0.08, "inches"), type = "closed", angle = 24))
  p <- draw_nodes(p, k, nd, skip = character(), cld = TRUE)
  sg <- ip$signs[!is.na(ip$signs$sign), ]
  if (!is.null(sg) && nrow(sg)) {
    pos <- sg$sign == "+"
    p <- p + ggplot2::annotate("point", x = sg$x, y = sg$y, shape = 21, size = 4.6, stroke = 0.6,
                               fill = ifelse(pos, k$plus_fill, k$minus_fill), colour = k$sign_ring %||% k$bg)
    p <- txt(p, k, sg$x, sg$y + 0.005, ifelse(pos, "+", k$minus),
             ifelse(pos, k$plus_text, k$minus_text), size = FONT + 0.6, bold = TRUE)
  }
  if (!is.null(lp)) {
    # place each badge at the nearest spot (spiral search from its loop centre)
    # clear of link lines, sign dots, node cards and already-placed badges
    bw <- 0.26; bh <- 0.16
    pts <- rbind(data.frame(ip$paths[, c("x", "y")], m = rep(0.07, NROW(ip$paths))),
                 data.frame(ip$signs[, c("x", "y")], m = rep(0.16, NROW(ip$signs))))
    boxes <- data.frame(x = cl$x, y = cl$y, w = cl$w / 2 + 0.1, h = cl$h / 2 + 0.1)
    ok <- function(x, y) all(pmax(abs(pts$x - x) - bw, abs(pts$y - y) - bh) >= pts$m) &&
      !any(abs(boxes$x - x) < boxes$w + bw & abs(boxes$y - y) < boxes$h + bh)
    th <- seq(0, 2 * pi, length.out = 33)[-33]
    cand <- do.call(rbind, lapply(seq(0, 2, by = 0.04), function(r) cbind(r * cos(th), r * sin(th))))
    for (i in seq_len(nrow(lp))) {
      for (j in seq_len(nrow(cand))) {
        x <- lp$x[i] + cand[j, 1]; y <- lp$y[i] + cand[j, 2]
        if (ok(x, y)) { lp$x[i] <- x; lp$y[i] <- y; break }
      }
      boxes <- rbind(boxes, data.frame(x = lp$x[i], y = lp$y[i], w = bw + 0.08, h = bh + 0.08))
    }
    role <- function(s) unlist(k[paste0("loop", lp$pol, s)])
    opt <- function(s, d) vapply(lp$pol, function(z) k[[paste0("loop", z, s)]] %||% d, d)
    p <- card(p, k, lp$x, lp$y, 0.52, 0.32, 0.16, role("_fill"), role("_line"),
              paste0("lp", seq_len(nrow(lp))), lw = opt("_lw", 0.45), lty = opt("_lty", "solid"))
    p <- txt(p, k, lp$x, lp$y, lp$lab, role("_text"), size = FONT, bold = TRUE)
  }
  leg <- list(
    leg_card(k, "Stock", k$stock_fill, k$stock_line, w = 0.36, h = 0.24, r = 0.07, lw = max(0.4, k$stock_lw - 0.4)),
    leg_card(k, "Variable", k$aux_fill, k$aux_line, lw = max(0.4, k$aux_lw)),
    leg_sign(k, "Same direction", "+", k$plus_fill, k$plus_text),
    leg_sign(k, "Opposite direction", k$minus, k$minus_fill, k$minus_text))
  lg_loop <- c(R = "Reinforcing loop", B = "Balancing loop", L = "Loop, polarity unknown")
  for (pl in intersect(c("R", "B", "L"), lp$pol))
    leg[[length(leg) + 1]] <- leg_card(k, lg_loop[[pl]], k[[paste0("loop", pl, "_fill")]],
                                       k[[paste0("loop", pl, "_line")]], h = 0.24, r = 0.12,
                                       lw = k[[paste0("loop", pl, "_lw")]] %||% 0.4,
                                       lty = k[[paste0("loop", pl, "_lty")]] %||% "solid")
  p <- finish(p, k, o, gsub("_", " ", d$name %||% ""),
              sprintf("Causal loop diagram%s%d feedback loops", k$dot, length(lo$cycles)),
              nd, ip, legend = leg)
  attr(p, "geom") <- list(paths = ip$paths, boxes = cl, info = ed)
  attr(p, "loops") <- data.frame(
    label = lp$lab %||% character(),
    polarity = unname(c(R = "reinforcing", B = "balancing", L = "unknown")[lo$pol]),
    path = vapply(lo$cycles, function(cy) paste(c(cy, cy[1]), collapse = " -> "), ""))
  p
}

## The plain layered fallback: stocks on the spine, everything else around them.
plot_plain <- function(object, o = list()) {
  nd <- object$nodes
  rank <- c(stock = 1, flow = 2, aux = 3, lookup = 4, input = 4, constant = 5)
  nd$layer <- unname(rank[nd$type])
  nd$layer[is.na(nd$layer)] <- 3
  nd <- nd[order(nd$layer, nd$name), ]
  nd$x <- unlist(lapply(split(nd$name, nd$layer), function(z) seq_along(z) - mean(seq_along(z))))
  nd$y <- -nd$layer
  pos <- stats::setNames(seq_len(nrow(nd)), nd$name)

  ed <- object$edges
  if (nrow(ed)) {
    ed$x <- nd$x[pos[ed$from]]; ed$y <- nd$y[pos[ed$from]]
    ed$xend <- nd$x[pos[ed$to]]; ed$yend <- nd$y[pos[ed$to]]
    ed <- ed[stats::complete.cases(ed[c("x", "y", "xend", "yend")]), , drop = FALSE]
  }

  p <- ggplot2::ggplot()
  if (nrow(ed))
    p <- p + ggplot2::geom_segment(
      data = ed,
      ggplot2::aes(x = .data$x, y = .data$y, xend = .data$xend, yend = .data$yend,
                   linetype = .data$kind),
      colour = "grey55",
      arrow = ggplot2::arrow(length = ggplot2::unit(0.12, "cm"), type = "closed"))
  p + ggplot2::geom_label(data = nd,
        ggplot2::aes(x = .data$x, y = .data$y, label = .data$name, fill = .data$type),
        size = 2.6, linewidth = 0.15) +
    ggplot2::labs(title = if (isTRUE(o$title)) object$name, x = NULL, y = NULL) +
    ggplot2::theme_void() +
    ggplot2::theme(plot.background = ggplot2::element_rect(fill = o$background %||% NA, colour = NA))
}
