sir <- function() list(
  st = sd_structure(
    meta(name = "SIR"),
    stock("S"), stock("I"), stock("R"), aux("lambda"),
    flow("infection", from = "S", to = "I"),
    flow("recovery", from = "I", to = "R")),
  eq = sd_equations(lambda ~ beta * I / (S + I + R),
                    infection ~ lambda * S,
                    recovery ~ I / dur),
  pa = sd_parameters(constant(beta = 0.5, dur = 5), initial(S = 999, I = 1, R = 0)))

test_that("sfd and cld build, and the cld links flows to their stocks", {
  m <- sir()
  sfd <- sd_diagram(m$st, m$eq, m$pa, type = "sfd")
  expect_true(any(sfd$edges$kind == "outflow"))
  expect_equal(nrow(sd_diagram(m$st)$edges), 4L)   # structure-only wiring

  e <- sd_diagram(m$st, m$eq, m$pa, type = "cld")$edges
  has <- function(f, t, s) any(e$from == f & e$to == t & e$sign == s)
  expect_true(has("infection", "I", "+"))
  expect_true(has("infection", "S", "-"))
  expect_true(has("recovery", "R", "+"))
  expect_true(has("recovery", "I", "-"))
})

test_that("autoplot returns a ggplot for every theme", {
  m <- sir()
  for (type in c("sfd", "cld")) for (th in c("black", "soft", "oi", "plain")) {
    p <- autoplot(sd_diagram(m$st, m$eq, m$pa, type = type), theme = th,
                  initials = m$pa$initials)
    expect_s3_class(p, "ggplot")
    expect_silent(ggplot2::ggplot_build(p))
  }
})

test_that("the SIR cld finds the infection loop through I, lambda and infection", {
  m <- sir()
  loop_through <- function(eq) {
    lp <- attr(autoplot(sd_diagram(m$st, eq, m$pa, type = "cld")), "loops")
    lp[vapply(strsplit(lp$path, " -> "), function(v)
      setequal(v, c("I", "lambda", "infection")), TRUE), ]
  }
  ## I sits in both numerator and denominator of beta * I / (S + I + R), so the
  ## syntactic sign read cannot call the I -> lambda link, nor the loop
  expect_equal(loop_through(m$eq)$polarity, "unknown")
  ## with an unambiguous force of infection the loop is reinforcing
  r <- loop_through(update(m$eq, lambda ~ beta * I / N))
  expect_equal(r$polarity, "reinforcing")
  expect_match(r$label, "^R")
})

test_that("every catalogue model draws in both types", {
  for (id in sd_example_ids()$name) {
    ex <- sd_example(id)
    for (type in c("sfd", "cld")) {
      p <- autoplot(sd_diagram(ex$structure, ex$equations, ex$parameters, type = type))
      expect_s3_class(p, "ggplot")
      expect_no_error(ggplot2::ggplot_build(p))
    }
  }
})

test_that("diagrams are transparent unless given a background", {
  m <- sir()
  d <- sd_diagram(m$st, m$eq, m$pa)
  p <- autoplot(d)
  expect_equal(attr(p, "bg"), "transparent")
  expect_true(is.na(ggplot2::calc_element("plot.background", ggplot2::theme_get() + p$theme)$fill))
  expect_equal(attr(autoplot(d, background = "white"), "bg"), "white")
  f <- save_diagram(p, tempfile(fileext = ".png"))
  expect_true(file.exists(f))
})

test_that("no title by default; title = TRUE and legend = FALSE are honoured", {
  m <- sir()
  d <- sd_diagram(m$st, m$eq, m$pa)
  labs_of <- function(p) unlist(lapply(p$layers, function(l) l$aes_params$label))
  expect_false("SIR" %in% labs_of(autoplot(d)))
  expect_true("SIR" %in% labs_of(autoplot(d, title = TRUE)))
  expect_false("Influence" %in% labs_of(autoplot(d, legend = FALSE)))
  expect_null(autoplot(d, theme = "plain")$labels$title)
})

test_that("influence links never run through another node", {
  for (id in c("sales_agents", "lotka_volterra", "capability_trap", "workforce")) {
    ex <- sd_example(id)
    q <- layout_quality(autoplot(sd_diagram(ex$structure, ex$equations, ex$parameters)))
    expect_equal(q[["node"]], 0, label = id)
  }
})

test_that("stock labels wrap at CamelCase and underscores", {
  expect_equal(wrap_label("TotalCumulativeSales", 16), "TotalCumulative\nSales")
  expect_equal(wrap_label("months_of_expenses_per_sale"), "months of\nexpenses per\nsale")
})

test_that("black is the default theme, and colors= overrides roles", {
  expect_equal(eval(formals(autoplot.sd_diagram)$theme)[1], "black")
  m <- sir()
  d <- sd_diagram(m$st, m$eq, m$pa)
  cols <- function(p) unlist(lapply(p$layers, function(l) l$aes_params$colour))
  expect_false("#FF0000" %in% cols(autoplot(d)))
  expect_true("#FF0000" %in% cols(autoplot(d, colors = list(link = "#FF0000"))))
  expect_s3_class(autoplot(d, theme = "soft", colors = list(stock_fill = "#FFF4D6")), "ggplot")
  expect_error(autoplot(d, colors = list(not_a_role = "red")), "Unknown colour role")
  expect_error(autoplot(d, colors = list("red")), "named list")
})

test_that("a plot built with no device open prints on pdf() and png() without warnings", {
  m <- sir()
  d <- sd_diagram(m$st, m$eq, m$pa, type = "cld")
  rlang::local_options(device = grDevices::pdf)   # a default that is not ragg-capable
  while (grDevices::dev.cur() > 1L) grDevices::dev.off()
  p <- autoplot(d)
  expect_false(attr(p, "ragg_fonts"))
  for (open in list(grDevices::pdf, grDevices::png)) {
    f <- tempfile()
    open(f)
    expect_no_warning(print(p))
    grDevices::dev.off()
  }
  # save_diagram() still redraws with the full fonts
  skip_if_not_installed("ragg")
  expect_true(file.exists(save_diagram(p, tempfile(fileext = ".png"))))
})

test_that("sd_diagram() rejects the wrong kind of input", {
  m <- sir()
  ex <- list(structure = m$st, equations = m$eq, parameters = m$pa)
  expect_error(sd_diagram(ex), "must be an `sd_structure\\(\\)`", class = "tidysd_error")
  expect_error(sd_diagram(sd_structure()), "no variables", class = "tidysd_error")
  expect_error(sd_diagram(m$st, m$pa), "`equations` must be", class = "tidysd_error")
  expect_error(sd_diagram(m$st, m$eq, m$eq), "`parameters` must be", class = "tidysd_error")
})

test_that("colors= values are checked", {
  d <- sd_diagram(sir()$st)
  for (v in list("notacolor", 3, NA, c("red", "blue")))
    expect_error(autoplot(d, colors = list(stock_fill = v)), "colors\\$stock_fill", class = "tidysd_error")
  expect_error(autoplot(d, colors = list(stock_lw = "thick")), "colors\\$stock_lw", class = "tidysd_error")
  expect_s3_class(autoplot(d, colors = list(stock_fill = "grey90", stock_lw = 1)), "ggplot")
})

test_that("save_diagram() writes PNG only", {
  p <- autoplot(sd_diagram(sir()$st))
  expect_error(save_diagram(p, tempfile(fileext = ".pdf")), "PNG only", class = "tidysd_error")
  expect_true(file.exists(save_diagram(p, tempfile(fileext = ".PNG"))))
})

test_that("large diagrams warn that text may be small", {
  rlang::local_options(rlib_warning_verbosity = "verbose")
  st <- do.call(sd_structure, lapply(paste0("a", 1:35), aux))
  d <- sd_diagram(st, type = "cld")
  expect_warning(autoplot(d, theme = "plain"), "Large diagram \\(35 variables\\)")
  expect_no_warning(autoplot(sd_diagram(sir()$st), theme = "plain"))
})

test_that("layout repair moves a variable to remove a link crossing", {
  m <- sd_structure(stock("K"), stock("L"), flow("pop.growth", to = "L"), flow("investment", to = "K"),
                    flow("depreciation", from = "K"), aux("Y"))
  eq <- sd_equations(Y ~ K^alpha * L^beta, investment ~ s*Y, depreciation ~ delta*K, pop.growth ~ n*L)
  pa <- sd_parameters(constant(alpha = 0.5, beta = 0.5, s = 0.2, delta = 0.05, n = 0.02), initial(K = 100, L = 100))
  q <- layout_quality(autoplot(sd_diagram(m, eq, pa, "sfd"), initials = c(K = 100, L = 100)))
  expect_equal(q[["node"]] + q[["link"]], 0)
})

test_that("a font family without the palette's weight falls back to regular", {
  skip_if_not_installed("systemfonts")
  k <- font_weights(list(fam = "tidysd no such family", sf = TRUE,
                         font_w = "semibold", font_w_const = "medium"), ragg = TRUE)
  expect_identical(c(k$fam_r, k$fam_c), rep("tidysd no such family", 2))
})

test_that("a diagram printed smaller than its natural size scales text and lines", {
  skip_if_not_installed("ragg")
  ex <- sd_example("workforce")
  d <- sd_diagram(ex$structure, ex$equations, ex$parameters, "sfd")
  p <- autoplot(d)
  expect_s3_class(p, "sd_diagram_plot")
  expect_s3_class(p + ggplot2::labs(caption = "x"), "sd_diagram_plot")
  # the scale: proportional below the natural size, floored, 1 at or above it
  sz <- attr(p, "size_in")
  expect_equal(diagram_scale(sz, sz * 0.7), 0.7)
  expect_equal(diagram_scale(sz, sz * 0.1), 0.5)
  expect_equal(diagram_scale(sz, sz * c(2, 0.6)), 0.6)
  expect_equal(diagram_scale(sz, sz * 1.5), 1)
  # every set size/linewidth/stroke and arrow halves, on a copy
  q <- scale_diagram(p, 0.5)
  sizes <- function(x) unlist(Map(function(l, l0)   # the ones p sets, read from x
    unlist(l$aes_params[intersect(names(l0$aes_params), c("size", "linewidth", "stroke"))]),
    x$layers, p$layers))
  expect_gt(length(sizes(p)), 50)
  expect_equal(sizes(q), sizes(p) / 2)
  expect_identical(scale_diagram(p, 1), p)
  # small and large devices both draw without warnings
  for (wh in list(c(600, 450), c(3000, 3000))) {
    f <- tempfile(fileext = ".png")
    ragg::agg_png(f, width = wh[1], height = wh[2], res = 96)
    expect_silent(print(p))
    grDevices::dev.off()
    expect_true(file.exists(f))
  }
  # save_diagram() (device at the natural size) draws exactly the unscaled plot
  a <- save_diagram(p, tempfile(fileext = ".png"))
  b <- tempfile(fileext = ".png")
  p0 <- if (isFALSE(attr(p, "ragg_fonts"))) attr(p, "redraw")() else p
  class(p0) <- setdiff(class(p0), "sd_diagram_plot"); sz <- attr(p0, "size_in")
  ggplot2::ggsave(b, p0, width = max(sz[1], 5), height = max(sz[2], 3), dpi = 200,
                  bg = "transparent", device = ragg::agg_png)
  expect_identical(unname(tools::md5sum(a)), unname(tools::md5sum(b)))
})

test_that("a constant that sets one flow sits just above its valve, out toward the cloud", {
  ex <- sd_example("town_population")
  b <- attr(autoplot(sd_diagram(ex$structure, ex$equations, ex$parameters)), "geom")$boxes
  dx <- b["birthrate", "x"] - b["births", "x"]; dy <- b["birthrate", "y"] - b["births", "y"]
  cl <- b[startsWith(rownames(b), "cloud"), ]
  cloud_side <- sign(cl$x[which.min(abs(cl$x - b["births", "x"]) + abs(cl$y - b["births", "y"]))] - b["births", "x"])
  expect_equal(sign(dx), cloud_side)            # toward the cloud, ~30 degrees off vertical
  expect_gt(dy, 0.8); expect_lt(abs(dx), dy)
})

test_that("shape = \"circle\" draws variables as circles named outside, and links can be arcs", {
  m <- sir()
  d <- sd_diagram(m$st, m$eq, m$pa)
  for (th in c("black", "paper")) {
    p <- autoplot(d, theme = th, shape = "circle", links = "arc")
    expect_no_error(ggplot2::ggplot_build(p))
    b <- attr(p, "geom")$boxes
    expect_true(all(b[c("lambda", "beta", "dur"), "circ"]))
    expect_equal(b["lambda", "w"], 2 * CIRC_R)
    expect_equal(layout_quality(p)[["node"]], 0)
  }
  expect_false(any(attr(autoplot(d), "geom")$boxes$circ))   # boxes stay the default
  expect_error(autoplot(d, shape = "hexagon"))
  # an arc leaves at phi to the chord and ends on its target
  a <- arc_pts(c(0, 0), c(3, 1), 0.5)
  expect_equal(unname(a[nrow(a), ]), c(3, 1))
  expect_equal(unname(atan2(a[2, 2], a[2, 1]) - atan2(1, 3)), 0.5, tolerance = 0.02)
})

test_that("layout = a data frame places the named nodes and the rest beside them", {
  m <- sir()
  d <- sd_diagram(m$st, m$eq, m$pa)
  lay <- data.frame(name = c("S", "infection", "I", "recovery", "R"),
                    x = c(0, 2, 4, 2, 0), y = c(0, 0, 0, -3, -3))   # I -> R runs right to left
  p <- autoplot(d, layout = lay, shape = "circle", links = "arc")
  b <- attr(p, "geom")$boxes
  expect_equal(b["S", "y"], b["I", "y"])
  expect_lt(b["S", "x"], b["infection", "x"]); expect_lt(b["infection", "x"], b["I", "x"])
  expect_gt(b["I", "y"], b["R", "y"]); expect_lt(b["R", "x"], b["recovery", "x"])
  expect_true(all(is.finite(b[c("lambda", "beta", "dur"), "x"])))   # not given: placed
  expect_error(autoplot(d, layout = data.frame(name = "nope", x = 0, y = 0)), "No name")
  expect_error(autoplot(d, layout = "grid"), "`layout` must be")
  # layout = "loops" draws every catalogue sfd
  ex <- sd_example("lotka_volterra")
  p <- autoplot(sd_diagram(ex$structure, ex$equations, ex$parameters), layout = "loops")
  expect_no_error(ggplot2::ggplot_build(p))
})

# Goodwin's growth cycle as Rammelt (2019, Fig 1) draws it: production a flow
goodwin <- function() list(
  st = sd_structure(
    stock("capital"), stock("population"), stock("labour_productivity"), stock("wage"),
    flow("production", from = .source, to = .sink),
    flow("investment", from = .source, to = "capital"),
    flow("depreciation", from = "capital", to = .sink),
    flow("reproduction", from = .source, to = "population"),
    flow("productivity_change", from = .source, to = "labour_productivity"),
    flow("wage_adjustment", from = .source, to = "wage"),
    aux("employed_population"), aux("employment_rate"), aux("employment_rate_gap"),
    aux("wage_bill"), aux("profits")),
  eq = sd_equations(
    production ~ capital * output_per_unit_capital,
    employed_population ~ production / labour_productivity,
    employment_rate ~ employed_population / population,
    employment_rate_gap ~ employment_rate - employment_rate_threshold,
    wage_bill ~ wage * employed_population,
    profits ~ production * price_of_commodities - wage_bill,
    investment ~ profits / price_of_capital,
    depreciation ~ capital * depreciation_rate,
    reproduction ~ population * reproduction_rate,
    productivity_change ~ labour_productivity * productivity_change_rate,
    wage_adjustment ~ employment_rate_gap * wage / wage_adjustment_delay),
  pa = sd_parameters(constant(output_per_unit_capital = 0.4, price_of_commodities = 3,
                              price_of_capital = 0.5, depreciation_rate = 0.018,
                              reproduction_rate = 8e-4, productivity_change_rate = 8e-4,
                              employment_rate_threshold = 0.8, wage_adjustment_delay = 10,
                              unused = 1)))

test_that("a flow used in an equation is a link of the stock-and-flow diagram", {
  m <- goodwin()
  e <- sd_diagram(m$st, m$eq, m$pa)$edges
  expect_true(any(e$from == "production" & e$to == "employed_population" & e$kind == "information"))
})

test_that("the main loop is drawn as a ring, constants beside what they set", {
  m <- goodwin()
  p <- autoplot(sd_diagram(m$st, m$eq, m$pa), shape = "circle")
  q <- layout_quality(p)
  expect_equal(q[["node"]], 0)
  expect_lte(q[["link"]], 1)
  b <- attr(p, "geom")$boxes; b <- b[!b$lab & nzchar(b$name), ]
  # the loop production -> ... -> capital goes once round its centre, in order
  loop <- c("production", "employed_population", "employment_rate", "employment_rate_gap",
            "wage", "wage_bill", "profits", "capital")
  a <- atan2(b[loop, "y"] - mean(b[loop, "y"]), b[loop, "x"] - mean(b[loop, "x"]))
  turn <- diff(c(a, a[1])); turn <- (turn + pi) %% (2 * pi) - pi
  expect_equal(abs(sum(turn)), 2 * pi, tolerance = 1e-6)
  # each rate constant right by its valve
  near <- function(a, z) sqrt((b[a, "x"] - b[z, "x"])^2 + (b[a, "y"] - b[z, "y"])^2)
  expect_lt(near("reproduction_rate", "reproduction"), 2.5)
  expect_lt(near("depreciation_rate", "depreciation"), 2.5)
  expect_lt(near("employment_rate_threshold", "employment_rate_gap"), 2.5)
  # a constant used nowhere stays by the diagram, not flung far off
  ext <- range(b$x[b$name != "unused"])
  expect_lt(b["unused", "x"], ext[2] + 4)
})

test_that("layout = still overrides the automatic placement; \"loops\" is the default", {
  m <- goodwin(); d <- sd_diagram(m$st, m$eq, m$pa)
  lay <- data.frame(name = c("capital", "wage"), x = c(0, 10), y = c(0, 0))
  b <- attr(autoplot(d, layout = lay), "geom")$boxes
  expect_equal(b["capital", "y"], b["wage", "y"])
  expect_lt(b["capital", "x"], b["wage", "x"])
  expect_equal(attr(autoplot(d, layout = "loops"), "geom")$boxes, attr(autoplot(d), "geom")$boxes)
})

# a STELLA-style file with a hand-drawn view: S filled by the biflow f; a = S * k,
# drawn from an alias of k; g is in the model but not in the view
view_file <- function() {
  f <- tempfile(fileext = ".stmx")
  writeLines(c(
    '<xmile version="1.0" xmlns="http://docs.oasis-open.org/xmile/ns/XMILE/v1.0" xmlns:isee="http://iseesystems.com/XMILE">',
    '<sim_specs><start>0</start><stop>2</stop><dt>1</dt></sim_specs><model><variables>',
    '<stock name="S"><eqn>1</eqn><inflow>f</inflow></stock>',
    '<flow name="f"><eqn>a</eqn></flow>',
    '<aux name="a"><eqn>S * k</eqn></aux><aux name="k"><eqn>2</eqn></aux>',
    '<aux name="g"><eqn>S + 1</eqn></aux>',
    '</variables><views><view type="stock_flow"><style><aux font_size="11pt" label_side="bottom"/></style>',
    '<stock x="200" y="100" name="S" label_side="center"/>',
    '<flow x="120" y="100" name="f"><pts><pt x="60" y="100"/><pt x="177.5" y="100"/></pts></flow>',
    '<aux x="150" y="40" name="a" label_side="right" label_angle="45"/>',
    '<aux x="100" y="30" width="18" height="18" name="k" label_side="top"/>',
    '<connector uid="1" angle="120"><from>S</from><to>a</to></connector>',
    '<connector uid="2" angle="200"><from>a</from><to>f</to></connector>',
    '<connector uid="3" angle="180"><from><alias uid="9"/></from><to>a</to></connector>',
    '<alias uid="9" x="291" y="31" width="18" height="18"><of>k</of></alias>',
    '<isee:loop_indicator text="R1" orientation="clockwise" x="140" y="60" width="25" height="30"/>',
    '</view></views></model></xmile>'), f)
  f
}

test_that("sd_import() keeps the file's diagram as an sd_view", {
  v <- sd_import(view_file())$view
  expect_s3_class(v, "sd_view")
  n <- v$nodes; rownames(n) <- n$name
  expect_equal(unlist(n["k", c("x", "y")]), c(x = 109, y = -39))   # top-left corner -> centre, y up
  expect_equal(n["a", "label_side"], "right"); expect_equal(n["a", "label_angle"], 45)
  expect_equal(n["S", "label_side"], "center"); expect_true(n["f", "biflow"])
  expect_equal(v$pipes$x, c(60, 177.5))
  expect_equal(v$links$from[3], "k"); expect_equal(v$links$from_alias[3], "9")
  expect_equal(v$loops$text, "R1"); expect_equal(v$font_size, 11)
  expect_output(print(v), "3 connectors")
  sv <- sd_import(system.file("extdata", "sir.xmile", package = "tidysd"))$view   # a bare <view>
  expect_equal(nrow(sv$nodes), 1); expect_equal(nrow(sv$links), 0)
})

test_that("layout = a view draws the author's diagram: places, arcs, sides, aliases", {
  m <- sd_import(view_file())
  d <- sd_diagram(m$structure, m$equations, m$parameters)
  p <- autoplot(d, layout = m$view, theme = "paper")
  expect_no_error(ggplot2::ggplot_build(p))
  g <- attr(p, "geom"); b <- g$boxes; px <- VIEW_PX
  expect_equal(unlist(b["S", c("x", "y")]), c(x = 200, y = -100) * px)
  expect_equal(unlist(b["k", c("x", "y")]), c(x = 109, y = -39) * px)
  expect_true(all(is.finite(unlist(b["g", c("x", "y")]))))         # not in the view: placed
  # each connector leaves at the file's angle (degrees anticlockwise from east)
  ang <- function(from, to) { i <- which(g$info$from == from & g$info$to == to)
    z <- g$paths[g$paths$id == i, ]; atan2(z$y[3] - z$y[1], z$x[3] - z$x[1]) * 180 / pi }
  expect_equal(ang("S", "a"), 120, tolerance = 2 / 120)
  expect_equal(ang("a", "f") %% 360, 200, tolerance = 2 / 200)
  # k -> a starts at k's alias, not at k
  expect_true(any(g$info$from == "@9" & g$info$to == "a"))
  expect_equal(unlist(b["@9", c("x", "y")]), c(x = 300, y = -40) * px)
  # names on the file's sides: a's up and to the right, k's above, S's inside
  nd <- g$nodes; rownames(nd) <- nd$name
  expect_gt(nd["a", "lx"], nd["a", "x"]); expect_gt(nd["a", "ly"], nd["a", "y"])
  expect_equal(nd["k", "lx"], nd["k", "x"]); expect_gt(nd["k", "ly"], nd["k", "y"])
  expect_equal(unlist(nd["S", c("lx", "ly")]), unlist(nd["S", c("x", "y")]), ignore_attr = TRUE)
  expect_equal(layout_quality(p)[["node"]], 0)
  # the black theme and boxes draw too; renaming carries a view to another model
  expect_no_error(ggplot2::ggplot_build(autoplot(d, layout = m$view, shape = "box")))
  v2 <- sd_view_rename(m$view, c(stock_s = "S"))
  expect_true("stock_s" %in% v2$nodes$name); expect_true(is.na(v2$nodes$label[v2$nodes$name == "stock_s"]))
  expect_error(sd_view_rename(m$view, "S"), "named character")
  expect_error(autoplot(sd_diagram(m$structure, m$equations, m$parameters, "cld"), layout = m$view),
               "stock-and-flow")
  d0 <- d; d0$nodes$name <- paste0(d0$nodes$name, "_x")
  expect_error(autoplot(d0, layout = m$view), "sd_view_rename")
})

# rules learned from the hand layouts of Rammelt (2019), model 1
ring_model <- function() {
  st <- sd_structure(stock("a"), stock("b"), stock("c"), stock("s"),
    flow("fa", from = .source, to = "a"), flow("fb", from = .source, to = "b"),
    flow("fc", from = .source, to = "c"), flow("fs", from = .source, to = "s"),
    flow("g", from = .source, to = .sink))
  eq <- sd_equations(fa ~ c * k, fb ~ a * s * k, fc ~ b * k, fs ~ s * k, g ~ a * k)
  sd_diagram(st, eq, sd_parameters(constant(k = 0.1), initial(a = 1, b = 1, c = 1, s = 1)))
}

test_that("a loop through three chains is a clockwise ring entered at the top left", {
  p <- autoplot(ring_model(), shape = "circle", links = "arc")
  n <- attr(p, "geom")$nodes; rownames(n) <- n$name
  P <- as.matrix(n[c("a", "b", "c"), c("x", "y")])     # the loop runs a -> b -> c -> a
  area <- sum(P[, 1] * P[c(2, 3, 1), 2] - P[c(2, 3, 1), 1] * P[, 2])
  expect_lt(area, 0)                                     # clockwise
  expect_gt(n["b", "y"], mean(P[, 2]))                   # b, fed from upstream, near the top
  # the upstream chain runs into the ring: its stock left of what it sets, on its line
  expect_lt(n["s", "x"], n["fb", "x"]); expect_lt(abs(n["s", "y"] - n["fb", "y"]), 0.6)
  # a stock's link to its own valve is a low arc over the pipe, as in Fig 4
  g <- attr(p, "geom"); i <- which(g$info$from == "s" & g$info$to == "fs"); y <- g$paths$y[g$paths$id == i]
  expect_gt(min(y), n["s", "y"]); expect_lt(max(y), n["s", "y"] + 0.5)
  # links are bent arcs, as by hand, never straight chords
  expect_equal(layout_quality(p)[["node"]], 0)
})

test_that("chains are short, and a cloud-to-cloud flow has its pipe", {
  k <- font_weights(c(PALETTES$black, diagram_fonts(FALSE)), FALSE)
  L <- layout_sfd(ring_model(), k, o = list(shape = "circle"))
  n <- L$nodes
  expect_lt(n["fs", "x"] - (n["s", "x"] - n["s", "w"] / 2), 0)        # valve left of the stock
  expect_lt(abs(n["s", "x"] - n["s", "w"] / 2 - n["fs", "x"]), 1.2)  # and close to its edge
  pa <- L$pipes$g$path
  expect_gt(abs(pa[nrow(pa), 1] - pa[1, 1]), 1)                      # from one cloud to the other
})

test_that("the main loop is the one without a detour", {
  # a -> b -> c -> a, and a -> b -> d -> c -> a by a detour through d
  M <- list(cy = list(c(1, 2, 4, 3), 1:3), u = 1:4)
  expect_equal(main_loop(M), 2)
  expect_true(is.na(main_loop(list(cy = list(), u = 1:4))))
})

test_that("a far link that is on no loop starts from a copy of its source", {
  # s sets the first variable of a long chain of links, which closes a loop, and one far along it
  v <- paste0("v", 1:20); e <- data.frame(from = c(v, "s", "s"), to = c(v[-1], v[1], "v1", "w"), kind = "information")
  e <- rbind(e, data.frame(from = "v10", to = "w", kind = "information"))
  nd <- data.frame(name = c(v, "s", "w"), type = "aux", row = NA_integer_); rownames(nd) <- nd$name
  G <- ghost_sfd(nd, e)
  expect_equal(G$nd$name[G$nd$ghost], "@s@w")
  expect_equal(G$ed$from[G$ed$to == "w"], c("@s@w", "v10"))
  expect_equal(G$ed$from[G$ed$to == "v1"], c("v20", "s"))      # nearest the loop: the original
  expect_false(any(ghost_sfd(nd, e[1:15, ])$nd$ghost))           # not in a small diagram
})

test_that("the layout search is repeatable and leaves the random numbers alone", {
  set.seed(42); s0 <- .Random.seed
  n1 <- attr(autoplot(ring_model()), "geom")$nodes
  expect_identical(.Random.seed, s0)
  stats::runif(3)
  expect_identical(attr(autoplot(ring_model()), "geom")$nodes, n1)
})

# a diagram of nothing but stocks and flows: "f: A > B", "." a cloud
pipes <- function(...) {
  z <- do.call(rbind, strsplit(c(...), "[:>] *")); z[] <- trimws(z); st <- setdiff(c(z[, 2], z[, 3]), ".")
  e <- rbind(data.frame(from = z[, 2], to = z[, 1], kind = "outflow"),
             data.frame(from = z[, 1], to = z[, 3], kind = "inflow"))
  e <- e[e$from != "." & e$to != ".", ]
  own <- data.frame(from = z[, 2], to = z[, 1], kind = "information")[z[, 2] != ".", ]
  list(nodes = data.frame(name = c(st, z[, 1]), type = rep(c("stock", "flow"), c(length(st), nrow(z)))),
       edges = transform(rbind(e, own), sign = NA_character_), type = "sfd", flows = z)
}

test_that("every flow's pipe runs between its own stocks and clouds, whatever the shape", {
  k <- font_weights(c(PALETTES$paper, diagram_fonts(FALSE)), FALSE)
  shapes <- list(
    branch = c("f1: A > B", "f2: A > C", "f3: A > D"),
    two_way = c("go: A > B", "back: B > A", "again: A > B"),
    self = c("f1: A > B", "turn: A > A"),
    sirs = c("births: . > S", "infect: S > I", "recover: I > R", "wane: R > S", "death_s: S > .", "death_i: I > ."),
    mesh = c("ab: A > B", "ba: B > A", "bc: B > C", "cb: C > B", "ac: A > C", "ca: C > A"),
    many = c("in1: . > A", "in2: . > A", "in3: . > A", "in4: . > A", "o1: A > .", "o2: A > .", "o3: A > .", "o4: A > ."))
  for (s in names(shapes)) {
    d <- pipes(shapes[[s]]); L <- layout_sfd(d, k, o = list(shape = "circle", links = "arc")); n <- L$nodes
    expect_equal(NROW(L$clouds), sum(d$flows == "."), info = s)          # none loose
    fl <- n[n$type == "flow", ]
    expect_gt(min(stats::dist(fl[, c("x", "y")])), 2 * VALVE_R)          # no valve on another
    on_edge <- function(p, b) abs(max(abs(p[1] - b$x) / b$w, abs(p[2] - b$y) / b$h) - 0.5) < 1e-6
    for (i in seq_len(nrow(d$flows))) {
      z <- d$flows[i, ]; pa <- L$pipes[[z[1]]]$path; lb <- paste(s, z[1])
      at <- function(p, name) if (name != ".") on_edge(p, n[name, ]) else
        any(abs(L$clouds[, 1] - p[1]) + abs(L$clouds[, 2] - p[2]) < 1e-6)
      expect_true(at(pa[1, ], z[2]), info = lb); expect_true(at(pa[nrow(pa), ], z[3]), info = lb)
      # the valve is on the pipe
      v <- unlist(n[z[1], c("x", "y")]); m <- nrow(pa)
      expect_true(any(vapply(seq_len(m - 1), function(j) { a <- pa[j, ]; b <- pa[j + 1, ]
        all(v > pmin(a, b) - 1e-6 & v < pmax(a, b) + 1e-6) }, TRUE)), info = lb)
    }
  }
})

test_that("stocks are ordered so that few flows go round others", {
  o <- function(ord, ...) { z <- pipes(...)$flows; chain_order(ord, stats::setNames(z[, 2], z[, 1]), stats::setNames(z[, 3], z[, 1])) }
  expect_equal(o(c("A", "B", "C"), "f: A > B", "g: B > C", "h: C > A"), c("A", "B", "C"))    # as it flows
  expect_equal(o(c("A", "B", "C"), "f: A > B", "g: A > C"), c("B", "A", "C"))                # the branching one between
})

test_that("a view with one element and no aliases draws", {
  m <- sd_import(system.file("extdata", "sir.xmile", package = "tidysd"))
  expect_s3_class(autoplot(sd_diagram(m$structure, m$equations, m$parameters), layout = m$view), "ggplot")
})

test_that("flows placed by hand keep apart", {
  k <- font_weights(c(PALETTES$paper, diagram_fonts(FALSE)), FALSE)
  lay <- data.frame(name = c("A", "B", "go"), x = c(0, 4, 2), y = 0)
  n <- layout_sfd(pipes("go: A > B", "back: B > A", "extra: B > A"), k, o = list(layout = lay))$nodes
  expect_gt(abs(n["back", "y"] - n["extra", "y"]), 0.8)
})

test_that("names are drawn where the links were told they are", {
  e <- sd_example("workforce"); d <- sd_diagram(e$structure, e$equations, e$parameters)
  p <- autoplot(d, legend = FALSE); n <- attr(p, "geom")$nodes; n <- n[n$type == "flow", ]
  tx <- do.call(rbind, lapply(p$layers, function(l) if (inherits(l$geom, "GeomText"))
    data.frame(x = l$data$x, y = l$data$y)))
  expect_true(all(vapply(seq_len(nrow(n)), function(i)
    any(abs(tx$x - n$lx[i]) + abs(tx$y - n$ly[i]) < 1e-6), TRUE)))
})

test_that("in the circle style a copy of a flow is a circle, and names go inside stocks when they fit", {
  nd <- data.frame(name = c(paste0("v", 1:20), "s", "w"), type = "aux", row = NA_integer_, circ = TRUE, h = 1)
  nd$type[21] <- "flow"; nd$circ[21] <- FALSE; rownames(nd) <- nd$name; v <- nd$name[1:20]
  e <- data.frame(from = c(v, "s", "s", "v10"), to = c(v[-1], v[1], "v1", "w", "w"), kind = "information")
  expect_true(ghost_sfd(nd, e)$nd["@s@w", "circ"])
  d <- sd_diagram(sd_structure(stock("expected_orders"), flow("f", from = .source, to = "expected_orders")),
                  sd_equations(f ~ 1), sd_parameters(initial(expected_orders = 1)))
  g <- attr(autoplot(d, theme = "paper", shape = "circle", links = "arc"), "geom")$nodes
  s <- g[g$name == "expected_orders", ]
  expect_equal(c(s$lx, s$ly), c(s$x, s$y))
})

test_that("arrows reach the valve, not the flow's name", {
  e <- sd_example("workforce"); d <- sd_diagram(e$structure, e$equations, e$parameters)
  g <- attr(autoplot(d, legend = FALSE), "geom")
  end <- g$paths[!duplicated(g$paths$id, fromLast = TRUE), ]
  v <- g$nodes[match(g$info$to[end$id], g$nodes$name), ]; f <- v$type == "flow"
  expect_gt(sum(f), 0)
  expect_true(all(sqrt((end$x - v$x)^2 + (end$y - v$y)^2)[f] < 0.5))
})

test_that("the search hands back several layouts, and each can be drawn again as it is", {
  e <- sd_example("workforce"); d <- sd_diagram(e$structure, e$equations, e$parameters)
  k <- font_weights(c(PALETTES$paper, diagram_fonts(FALSE)), FALSE); o <- list(shape = "circle", links = "arc")
  L <- layout_sfd(d, k, o = o); expect_gt(length(L$others), 0)
  B <- layout_sfd(d, k, o = c(o, list(state = L$others[[1]])))
  expect_length(B$others, 0)
  expect_identical(B$nodes, layout_sfd(d, k, o = c(o, list(state = L$others[[1]])))$nodes)
})

test_that("a constant used only in starting values is linked to those stocks", {
  a <- list(sd_structure(stock("S"), stock("I"), flow("f", from = "S", to = "I")),
            sd_equations(f ~ b * S, init(S) ~ pop - I0 - b, init(I) ~ I0),
            sd_parameters(constant(b = 0.1, pop = 100, I0 = 1)))
  e <- do.call(sd_diagram, a)$edges; e <- e[e$to %in% c("S", "I") & e$kind == "information", ]
  expect_setequal(paste(e$from, e$to), c("pop S", "I0 S", "I0 I"))   # b has its link already
  e <- do.call(sd_diagram, c(a, type = "cld"))$edges
  expect_false(any(c("pop", "I0") %in% e$from))
})
