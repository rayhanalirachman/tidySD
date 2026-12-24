#' Diagrams as functions of the model
#'
#' `sd_diagram()` reads the wiring out of the bound model rather than asking
#' you to draw it. `type = "sfd"` gives the stock-and-flow diagram (stocks,
#' flows, and the variables that set each rate); `type = "cld"` gives the causal
#' loop diagram (every variable, one edge per dependency, signed where the sign
#' is unambiguous). In a CLD each flow also links to the stocks it moves:
#' `+` into the stock it fills, `-` into the stock it drains, so loops through
#' stocks close.
#'
#' @param structure An [sd_structure()] object.
#' @param equations An [sd_equations()] object. Defaults to an empty layer,
#'   which gives the stock-and-flow wiring alone.
#' @param parameters An [sd_parameters()] object; needed only so that lookups
#'   and inputs resolve. Defaults to an empty layer.
#' @param type `"sfd"` or `"cld"`.
#' @return An object of class `sd_diagram`: a list of `nodes` and `edges`
#'   tibbles, with [autoplot()] and `plot()` methods.
#' @export
sd_diagram <- function(structure, equations = sd_equations(),
                       parameters = sd_parameters(),
                       type = c("sfd", "cld")) {
  type <- match.arg(type)
  if (!inherits(structure, "sd_structure"))
    sd_abort(sprintf("`structure` must be an `sd_structure()`, not <%s>.", class(structure)[1]),
             i = "From a model list such as `ex <- sd_example(\"sir\")`, pass its layers: `sd_diagram(ex$structure, ex$equations, ex$parameters)`.")
  if (!length(structure$vars))
    sd_abort("`structure` has no variables to draw.",
             i = "Add `stock()`, `flow()` or `aux()` to `sd_structure()`.")
  if (!inherits(equations, "sd_equations"))
    sd_abort(sprintf("`equations` must be an `sd_equations()`, not <%s>.", class(equations)[1]),
             i = "Pass the model's equations layer, e.g. `ex$equations`, or leave it out.")
  if (!inherits(parameters, "sd_parameters"))
    sd_abort(sprintf("`parameters` must be an `sd_parameters()`, not <%s>.", class(parameters)[1]),
             i = "Pass the model's parameters layer, e.g. `ex$parameters`, or leave it out.")
  struct <- structure
  vars <- struct$vars
  eq <- equations$eqns

  nodes <- tibble::tibble(
    name = names(vars),
    type = vapply(vars, function(v) v$type, character(1)),
    units = vapply(vars, function(v) v$units %||% NA_character_, character(1))
  )
  consts <- setdiff(names(parameters$constants), nodes$name)
  if (length(consts))
    nodes <- rbind(nodes, tibble::tibble(name = consts, type = "constant",
                                         units = NA_character_))

  edges <- list()
  add <- function(from, to, kind, sign = NA_character_) {
    edges[[length(edges) + 1L]] <<- tibble::tibble(from = from, to = to,
                                                   kind = kind, sign = sign)
  }

  if (type == "sfd") {
    for (v in vars) {
      if (v$type != "flow") next
      if (!is_boundary(v$from)) add(v$from, v$name, "outflow")
      if (!is_boundary(v$to)) add(v$name, v$to, "inflow")
    }
  }
  for (e in eq) {
    if (e$is_init) next
    deps <- intersect(expr_vars(e$rhs), nodes$name)
    heads <- intersect(expr_calls(e$rhs), nodes$name[nodes$type == "lookup"])
    for (d in unique(c(deps, heads))) {
      if (identical(d, e$name)) next
      if (type == "sfd" && !d %in% nodes$name[nodes$type %in%
            c("stock", "flow", "aux", "lookup", "input", "constant")]) next
      add(d, e$name, "information", edge_sign(e$rhs, d))
    }
  }
  # a constant used only in starting values: linked to those stocks, not left on its own
  if (type == "sfd") {
    alone <- setdiff(consts, unlist(lapply(edges, function(z) c(z$from, z$to))))
    for (e in eq) if (e$is_init) for (d in intersect(expr_vars(e$rhs), alone))
      add(d, e$name, "information", edge_sign(e$rhs, d))
  }
  if (type == "cld") {
    for (v in vars) {
      if (v$type != "flow") next
      if (!is_boundary(v$from)) add(v$name, v$from, "information", "-")
      if (!is_boundary(v$to)) add(v$name, v$to, "information", "+")
    }
  }
  out <- list(nodes = nodes,
              edges = if (length(edges)) tibble::as_tibble(do.call(rbind, edges)) else
                tibble::tibble(from = character(), to = character(),
                               kind = character(), sign = character()),
              type = type, name = struct$meta$name %||% NULL)
  class(out) <- "sd_diagram"
  out
}

## A crude but honest polarity read: "+" when the variable appears only in
## positive positions, "-" when only in a denominator or behind a unary minus,
## NA when it is genuinely ambiguous.
edge_sign <- function(expr, var) {
  s <- sign_walk(expr, var, 1L)
  if (length(s) != 1L || is.na(s)) NA_character_ else if (s > 0) "+" else "-"
}

sign_walk <- function(e, var, pol) {
  if (is.symbol(e)) return(if (identical(as.character(e), var)) pol else NA_integer_)
  if (!is.call(e)) return(NA_integer_)
  op <- if (is.symbol(e[[1]])) as.character(e[[1]]) else ""
  args <- as.list(e)[-1]
  res <- switch(op,
    "(" = sign_walk(args[[1]], var, pol),
    "+" = if (length(args) == 1L) sign_walk(args[[1]], var, pol) else
      merge_sign(sign_walk(args[[1]], var, pol), sign_walk(args[[2]], var, pol)),
    "-" = if (length(args) == 1L) sign_walk(args[[1]], var, -pol) else
      merge_sign(sign_walk(args[[1]], var, pol), sign_walk(args[[2]], var, -pol)),
    "*" = merge_sign(sign_walk(args[[1]], var, pol), sign_walk(args[[2]], var, pol)),
    "/" = merge_sign(sign_walk(args[[1]], var, pol), sign_walk(args[[2]], var, -pol)),
    {
      hits <- lapply(args, sign_walk, var = var, pol = pol)
      hits <- Filter(function(h) !is.na(h), hits)
      if (!length(hits)) NA_integer_ else NA_integer_
    }
  )
  res
}

merge_sign <- function(a, b) {
  if (is.na(a)) return(b)
  if (is.na(b)) return(a)
  if (identical(a, b)) a else NA_integer_
}

#' @export
print.sd_diagram <- function(x, ...) {
  cat(sprintf("<sd_diagram: %s>%s\n", x$type,
              if (!is.null(x$name)) paste0(" ", x$name) else ""))
  cat(sprintf("  %d nodes, %d edges\n", nrow(x$nodes), nrow(x$edges)))
  invisible(x)
}

#' Plot a model diagram
#'
#' Stocks and flows run left to right in material chains. The main feedback loop
#' is drawn as a clockwise ring, and chains and variables are placed so that
#' links are short, seldom cross and keep clear of names (see `layout`). A
#' causal loop diagram is laid out on a circle ordered to keep each feedback
#' loop on consecutive positions, with loops shaded and badged `R`
#' (reinforcing), `B` (balancing) or `?` (polarity unknown).
#'
#' Text uses the first installed of Inter, Avenir Next, Helvetica Neue,
#' Helvetica, Arial and DejaVu Sans when 'systemfonts' is installed, and
#' `"sans"` otherwise, or when the open device is `pdf()` or `postscript()`.
#' Semibold weights need a 'ragg' (or RStudio, 'svglite', 'httpgd') device.
#' With no device open, the default device decides; if it is not one of those,
#' the plot uses plain `"sans"` so it prints anywhere, and [save_diagram()]
#' redraws it with the full fonts. Diagrams of more than 30 variables warn
#' once per session that text may be small.
#'
#' @param object An [sd_diagram()].
#' @param theme `"black"` (the default: black ink on light cards, semibold
#'   text, flow names above their valves, a thin white halo so it also reads on
#'   dark pages), `"soft"` (a restrained slate palette with one blue accent),
#'   `"oi"` (Okabe-Ito, colour-blind safe), `"paper"` (monochrome print style
#'   of a journal figure: hairline black on white, plain rectangles, hollow
#'   pipes and arrowheads, tapped valves, regular-weight text, no shadows;
#'   best with `shape = "circle", links = "arc"`) or `"plain"` (a bare
#'   layered layout for quick reading).
#' @param initials Optional named numeric (or list) of stock start values,
#'   shown as a chip on each stock of a stock-and-flow diagram, e.g.
#'   `parameters$initials`.
#' @param title If `TRUE`, a header panel with the model name and a one-line
#'   summary.
#' @param legend If `TRUE` (the default), a key of the glyphs used, on its own
#'   small panel under the diagram.
#' @param background `NULL` (the default) for a transparent page, or a colour.
#'   Nodes, legend and title carry their own opaque fills, so the diagram
#'   reads on light and dark pages alike.
#' @param colors Optional named list of overrides merged onto the palette, e.g.
#'   `list(stock_fill = "#FFF4D6", link = "grey40")`. Names are palette roles
#'   (`stock_fill`, `stock_line`, `stock_lw`, `info`, ...); `text` sets every
#'   text colour and `link` the influence links. Unknown names are an error.
#' @param shape `"box"` (the default) draws variables and constants of a
#'   stock-and-flow diagram as labelled cards; `"circle"` draws them as small
#'   circles with the name outside, on the side with the most free room, as
#'   STELLA and Vensim do. Stock-and-flow diagrams only.
#' @param links `"curve"` (the default) routes each influence link as the
#'   cleanest of several smooth curves; `"arc"` draws it as a circular arc of
#'   constant bend (a STELLA connector), the bend chosen to keep clear of
#'   other nodes and links. Stock-and-flow diagrams only.
#' @param layout `NULL` (the default) for the automatic layout of a
#'   stock-and-flow diagram, modelled on hand-drawn ones (Rammelt 2019). The
#'   feedback loop most of the others share is drawn as a clockwise ring, the
#'   other loops as round as they can be beside it; a chain that only feeds
#'   the loops runs into them from the left; constants sit round what they
#'   set. In a diagram of 20 links or more, a link from far off that is part
#'   of no loop starts from a dashed copy of its source, name in italics. The
#'   layout is found by a search (same result each time; some seconds for 30
#'   variables or more). `"loops"` is kept as another name for the default.
#'   Or a data frame with columns `name`, `x`, `y` giving positions
#'   (y up, any unit; rescaled so linked nodes sit about as far apart as in the
#'   automatic layout), e.g. read from a STELLA file. Missing names are placed
#'   next to their neighbours; a boundary flow's cloud goes on the side of the
#'   valve away from its stock. Or the `view` of a STELLA/XMILE file,
#'   `sd_import(path)$view`, to draw the diagram as its author laid it out:
#'   positions, sizes and line breaks, label sides, each connector's take-off
#'   angle (an arc, as STELLA draws it), pipes with their clouds and a dashed
#'   second arrowhead on a biflow, aliases (dashed copies, names in italics),
#'   loop markers and the file's fills, at the file's scale (text at its font
#'   size; `shape` defaults to `"circle"`). Variables the file does not place
#'   are put by their neighbours (at the copy nearest the rest of an aliased
#'   one), off the file's connectors; links it has no connector for are routed
#'   as arcs. Use [sd_view_rename()] to apply one model's view to another.
#' @param ... Unused.
#' @return A `ggplot` object (also of class `sd_diagram_plot`); see
#'   [save_diagram()] to write it at its natural size. Printed on a smaller
#'   device or viewport (a plot pane, a knitr chunk), text, lines and arrow
#'   heads shrink with the drawing (to at most half size), so it reads as a
#'   scaled-down copy; at or above the natural size it is drawn as is.
#' @examples
#' ex <- sd_example("sir")
#' d <- sd_diagram(ex$structure, ex$equations, ex$parameters, type = "cld")
#' p <- autoplot(d)
#' p2 <- autoplot(d, theme = "soft", colors = list(link = "grey40"))
#' # a journal-style stock-and-flow diagram: circles, arcs, monochrome
#' sfd <- sd_diagram(ex$structure, ex$equations, ex$parameters)
#' p3 <- autoplot(sfd, theme = "paper", shape = "circle", links = "arc")
#' @method autoplot sd_diagram
#' @export
autoplot.sd_diagram <- function(object, theme = c("black", "soft", "oi", "paper", "plain"),
                                initials = NULL, title = FALSE, legend = TRUE,
                                background = NULL, colors = NULL,
                                shape = c("box", "circle"), links = c("curve", "arc"),
                                layout = NULL, ...) {
  view <- inherits(layout, "sd_view")
  # a view is the STELLA look: circles, unless asked otherwise
  shape <- if (view && missing(shape)) "circle" else match.arg(shape)
  theme <- match.arg(theme); links <- match.arg(links)
  if (!is.null(layout) && !identical(layout, "loops") && !view &&
      !(is.data.frame(layout) && all(c("name", "x", "y") %in% names(layout))))
    sd_abort("`layout` must be NULL, \"loops\", an `sd_view` (`sd_import(path)$view`), or a data frame with columns `name`, `x` and `y`.")
  if (view && !identical(object$type, "sfd"))
    sd_abort("A view (`layout = sd_import(path)$view`) draws stock-and-flow diagrams only.")
  if (view && !any(object$nodes$name %in% layout$nodes$name))
    sd_abort("No variable of the diagram is in the view.",
             i = "Rename the view's variables with `sd_view_rename()`.")
  n <- nrow(object$nodes)
  if (n > 30)
    rlang::warn(c(sprintf("Large diagram (%d variables): layout may take a while and text may be small.", n),
                  i = "`save_diagram()` sizes the image to the layout, so text stays legible there."),
                class = "tidysd_warning", .frequency = "once",
                .frequency_id = "tidysd_large_diagram")
  o <- list(title = title, legend = legend, background = background, shape = shape,
            links = links, layout = layout)
  if (theme == "plain") return(plot_plain(object, o))
  pal <- apply_colors(PALETTES[[c(soft = "mono", oi = "oi", black = "black", paper = "paper")[[theme]]]], colors)
  draw <- function(ragg) {
    k <- font_weights(c(pal, diagram_fonts(ragg, pal$fonts %||% FONT_CHAIN)), ragg)
    p <- if (identical(object$type, "cld")) render_cld(object, k, o) else
      render_sfd(object, k, initials, o)
    attr(p, "ragg_fonts") <- ragg
    attr(p, "n_layers") <- length(p$layers)
    attr(p, "redraw") <- function() draw(TRUE)
    class(p) <- c("sd_diagram_plot", class(p))
    p
  }
  draw(ragg_device())
}

## Printing: a grob that rebuilds the plot each time it is drawn (so also on a
## pane resize), with text, strokes and arrow heads scaled down by
## s = min(1, area / natural size) when the area is smaller than `size_in`:
## the diagram then shrinks like a vector drawing instead of its text
## overflowing the boxes. At or above the natural size it draws as before.
#' @export
print.sd_diagram_plot <- function(x, newpage = is.null(vp), vp = NULL, ...) {
  ggplot2::set_last_plot(x)
  if (newpage) grid::grid.newpage()
  grDevices::recordGraphics(requireNamespace("tidysd", quietly = TRUE), list(),
                            getNamespace("tidysd"))
  g <- grid::gTree(plot = x, cl = "sd_diagram_grob")
  if (!is.null(vp)) {
    if (is.character(vp)) grid::seekViewport(vp) else grid::pushViewport(vp)
    on.exit(grid::upViewport())
  }
  grid::grid.draw(g)
  invisible(x)
}

#' @exportS3Method grid::makeContent
makeContent.sd_diagram_grob <- function(x) {
  p <- x$plot
  class(p) <- setdiff(class(p), "sd_diagram_plot")
  area <- c(grid::convertWidth(grid::unit(1, "npc"), "in", TRUE),
            grid::convertHeight(grid::unit(1, "npc"), "in", TRUE))
  s <- diagram_scale(attr(p, "size_in"), area)
  # small fallback-"sans" text vanishes on ragg devices: shrink the full fonts
  if (s < 1 && isFALSE(attr(p, "ragg_fonts")) && ragg_device() &&
      length(p$layers) == attr(p, "n_layers")) {
    p <- attr(p, "redraw")()
    class(p) <- setdiff(class(p), "sd_diagram_plot")
    s <- diagram_scale(attr(p, "size_in"), area)
  }
  grid::setChildren(x, grid::gList(ggplot2::ggplotGrob(scale_diagram(p, s))))
}

## ponytail: 2% slack absorbs pixel rounding (save_diagram stays exact); the
## 0.5 floor keeps the smallest text near 4 pt, below that it overflows instead.
diagram_scale <- function(size_in, area) {
  s <- min(1, area / size_in)
  if (!is.finite(s) || s > 0.98) 1 else max(s, 0.5)
}

## Multiply every layer's size, linewidth and stroke (set, mapped from the
## `lw` column, or the geom default) and arrow length by `s`, on clones.
scale_diagram <- function(p, s) {
  if (s == 1) return(p)
  p$layers <- lapply(p$layers, function(l0) {
    l <- ggplot2::ggproto(NULL, l0)   # a clone: the original plot keeps its sizes
    for (a in c("size", "linewidth", "stroke")) {
      if (a %in% names(l$mapping)) {
        if (is.data.frame(l$data) && "lw" %in% names(l$data)) l$data$lw <- l$data$lw * s
        next
      }
      v <- l$aes_params[[a]] %||% l$geom$default_aes[[a]]
      if (is.numeric(v)) l$aes_params[[a]] <- v * s
    }
    if (inherits(l$geom_params$arrow, "arrow"))
      l$geom_params$arrow$length <- l$geom_params$arrow$length * s
    l
  })
  p
}

#' @rdname autoplot.sd_diagram
#' @param x An [sd_diagram()].
#' @export
plot.sd_diagram <- function(x, ...) {
  if (grDevices::dev.cur() == 1L) grDevices::dev.new()
  print(autoplot(x, ...))
}

#' Save a diagram at its natural size
#'
#' Writes a PNG sized from the diagram's own layout, so that text keeps the
#' same size whatever the model. Uses 'ragg' when installed, redrawing the plot
#' with its full fonts if it was built for a device that lacks them. The PNG is
#' transparent unless a background was given here or to [autoplot()].
#'
#' @param p A plot from [autoplot()] on an [sd_diagram()].
#' @param file Path of the PNG to write; must end in `.png`. For PDF or SVG,
#'   open that device yourself and `print(p)`.
#' @param dpi Resolution.
#' @param background `NULL` to keep the plot's own (transparent by default),
#'   or a colour.
#' @return `file`, invisibly.
#' @examples
#' ex <- sd_example("sir")
#' p <- autoplot(sd_diagram(ex$structure, ex$equations, ex$parameters))
#' save_diagram(p, tempfile(fileext = ".png"))
#' @export
save_diagram <- function(p, file, dpi = 200, background = NULL) {
  if (!grepl("\\.png$", file, ignore.case = TRUE))
    sd_abort(sprintf("`save_diagram()` writes PNG only, but `file` is \"%s\".", file),
             i = "Use a `.png` name, or open `pdf()`/`svglite::svglite()` yourself and `print(p)`.")
  ragg <- requireNamespace("ragg", quietly = TRUE)
  # built with fallback fonts (no ragg-capable device at the time): redraw with
  # the full ones. ponytail: skipped if layers were added after autoplot() (keeps
  # them, with fallback fonts); theme()/labs() edits are not carried over
  if (ragg && isFALSE(attr(p, "ragg_fonts")) && length(p$layers) == attr(p, "n_layers"))
    p <- attr(p, "redraw")()
  s <- attr(p, "size_in") %||% c(7, 5)
  dev <- if (ragg) ragg::agg_png else grDevices::png
  ggplot2::ggsave(file, p, width = max(s[1], 5), height = max(s[2], 3), dpi = dpi,
                  bg = background %||% attr(p, "bg") %||% "transparent", device = dev)
  invisible(file)
}
