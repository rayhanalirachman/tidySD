## Algebra behind sd_steady_state(): the law of motion of a stock or of a
## stock/stock ratio, its closed-form steady state, and display tidying.

## Law of motion of k = N/D (or of the stock N itself when D is NULL) and its
## closed-form steady state; a tidysd_error says why there is none. `linear`
## adds rungs for laws linear in k (dT/dt = (Room - T)/tau) and polynomial in
## k (r*S*(1 - S/C)); several positive roots come back in `roots`.
steady_core <- function(structure, eq, consts, N, D, kn, assume = NULL, y = NULL,
                        linear = FALSE) {
  stocks <- struct_names(structure, "stock")
  ND <- c(N, D)
  ## Assumed relations replace the constant they name, everywhere.
  amap <- lapply(assume, function(a) call("(", str2lang(a)))
  expand <- function(e) inline(e, eq, c(ND, names(consts)), stocks, amap)
  deriv <- function(s) {
    f <- flows_of(structure, s)
    c(lapply(f$ins, function(f) list(s = 1, e = expand(as.name(f)))),
      lapply(f$outs, function(f) list(s = -1, e = expand(as.name(f)))))
  }
  dN <- deriv(N); dD <- if (is.null(D)) list() else deriv(D)

  k <- as.name(kn); Dn <- if (is.null(D)) 1 else as.name(D)
  kd <- stats::setNames(list(k, 1)[seq_along(ND)], ND)
  mk_terms <- function()
    c(lapply(unlist(lapply(dN, function(t) split_terms(t$e, t$s)), FALSE),
             function(t) list(s = t$s, e = call("/", t$e, Dn))),
      lapply(unlist(lapply(dD, function(t) split_terms(t$e, t$s)), FALSE),
             function(t) list(s = -t$s, e = call("/", call("*", k, t$e), Dn))))
  side <- function(sg) {
    tt <- Filter(function(t) t$s == sg, terms)
    if (!length(tt)) {
      if (linear) return(0)
      sd_abort(sprintf("No interior steady state: d%s/dt has no %s terms.", kn,
                       if (sg > 0) "positive" else "negative"))
    }
    Reduce(function(a, b) call("+", a, b), lapply(tt, `[[`, "e"))
  }
  terms <- mk_terms()
  law <- call("-", side(1), call("(", side(-1)))

  ## Constant returns: when D doesn't cancel as written, tie the stock exponents
  ## if they add to 1 at your values.
  if (!is.null(D) && is.null(assume) && !cancels(law, N, D, kn, consts)) {
    pw <- function(st) unique(unlist(lapply(dN, function(t) powers(t$e, st))))
    pN <- pw(N); pD <- pw(D)
    if (length(pN) == 1L && length(pD) == 1L &&
        isTRUE(abs(eval(pN[[1]], consts, baseenv()) + eval(pD[[1]], consts, baseenv()) - 1) < 1e-9)) {
      tie <- if (is.symbol(pD[[1]])) list(pD[[1]], pN[[1]]) else
        if (is.symbol(pN[[1]])) list(pN[[1]], pD[[1]])
      if (!is.null(tie)) {
        assume <- stats::setNames(paste("1 -", deparse1_(tie[[2]])), deparse1_(tie[[1]]))
        attr(assume, "auto") <- TRUE
        amap <- lapply(assume, function(a) call("(", str2lang(a)))
        dN <- deriv(N); dD <- deriv(D)
        terms <- mk_terms()
        law <- call("-", side(1), call("(", side(-1)))
      }
    }
  }

  reduce <- function(e, what) {
    if (!is.null(D) && !cancels(e, N, D, kn, consts))
      sd_abort(sprintf("`%s` does not cancel from %s: the ratio doesn't reduce.", D, what),
               i = "If parameters are tied (e.g. constant returns), pass `assume = c(beta = \"1 - alpha\")`.")
    subst(e, kd)
  }
  reduce(law, sprintf("d%s/dt", kn))

  io <- yacas_io(c(names(consts), all.vars(law), unlist(lapply(y, function(e)
    all.vars(str2lang(e))))), kn)
  to_y <- io$to_y; from_y <- io$from_y; yac <- io$yac
  ## Pull a factor k out of a side when the rest is free of k: (n + delta)*k.
  tidy <- function(s) {
    q <- yac("Simplify((", s, ")/vk)")
    if (grepl("vk", q, fixed = TRUE)) from_y(s) else call("*", from_y(q), k)
  }
  sp <- side(1); sm <- side(-1)
  loglin <- function() {
    if (identical(sp, 0) || identical(sm, 0))
      sd_abort(sprintf("No closed form: d%s/dt is one-sided.", kn))
    P <- yac("Simplify(", to_y(subst(sp, kd)), ")")
    M <- yac("Simplify(", to_y(subst(sm, kd)), ")")
    ## P = M  <=>  log(P/M) = 0, linear in x = log(k) when each side is a power of k.
    ## LnExpand can't open Ln(Sqrt(x)) (and Yacas turns x^(1/2) into Sqrt(x)), so a rule does.
    lf <- yac("Simplify(Subst(vk, Exp(lx)) LnExpand(Ln(Simplify((", P, ")/(", M,
              ")))) /:: { Ln(Sqrt(_x)) <- LnExpand(Ln(x))/2 })")
    B <- yac("Simplify(D(lx) ", lf, ")")
    if (grepl("lx", B, fixed = TRUE) || B == "0")
      sd_abort(sprintf("No closed form: the positive and negative terms of d%s/dt are not single powers of %s.", kn, kn),
               i = sprintf("Yacas reduced log(positive/negative) to %s.", lf))
    A <- yac("Simplify(Subst(lx, 0) ", lf, ")")
    base <- from_y(yac("Simplify(Exp(LnCombine(", A, ")))"))
    ex <- yac("Simplify(-(", B, "))")
    ## A numeric exponent is inverted: 1/(1/2) prints as 2.
    inv <- if (grepl("v", ex, fixed = TRUE)) call("/", 1, from_y(ex)) else
      from_y(yac("Simplify(1/(", ex, "))"))
    list(kstar = if (ex == "1" || identical(inv, 1)) base else call("^", base, inv),
         pos = tidy(P), neg = tidy(M))
  }
  ## dk/dt = a + b*k  =>  k* = -a/b.
  lin <- function() {
    f <- to_y(subst(law, kd))
    B <- yac("Simplify(D(vk) ", f, ")")
    if (grepl("vk", B, fixed = TRUE) || B == "0")
      sd_abort(sprintf("No closed form: d%s/dt is neither a balance of single powers of %s nor linear in it.", kn, kn))
    A <- yac("Simplify(Subst(vk, 0) ", f, ")")
    list(kstar = from_y(yac("Simplify((", A, ")/Simplify(-(", B, ")))")))
  }
  ## dk/dt = 0 by Yacas Solve; keep the real roots k > 0 at your constants.
  ## (`vk Where Solve(...)` silently drops roots, so the list is parsed here.)
  ## ponytail: polynomial/rational laws only (Solve's reach); no numeric root finding.
  poly <- function() {
    rs <- yac("Solve(", to_y(subst(law, kd)), " == 0, vk)")
    rs <- as.list(from_y(sub("^\\{(.*)\\}$", "list(\\1)", gsub("vk==", "", rs, fixed = TRUE))))[-1]
    rs <- Filter(function(r) !any(c(kn, "Complex", "Arg", "Abs", "Pi", "I") %in% all.names(r)), rs)
    if (!length(rs))
      sd_abort(sprintf("No closed form: d%s/dt is neither a balance of single powers of %s, linear nor polynomial in it.", kn, kn))
    rs <- lapply(rs, ysimplify)
    val <- vapply(rs, function(r) tryCatch(as.numeric(eval(r, consts, baseenv())),
                                           error = function(err) NA_real_), 0)
    pos <- is.finite(val) & val > 0
    if (!any(pos))
      sd_abort(sprintf("No closed form: d%s/dt = 0 has no root %s > 0.", kn, kn))
    list(kstar = rs[pos][[1]], roots = if (sum(pos) > 1L) rs[pos],
         excluded = val[is.finite(val) & !pos])
  }
  res <- if (!linear) loglin() else tryCatch(loglin(), tidysd_error = function(err)
    tryCatch(lin(), tidysd_error = function(err) poly()))

  at <- lapply(y, function(e) {
    e <- reduce(expand(str2lang(e)), e)
    from_y(yac("Simplify(", to_y(e), ")"))
  })
  ## P, M: the two sides of the reduced law, as written (pos, neg: tidied, loglin only).
  list(kstar = res$kstar, pos = res$pos, neg = res$neg, at = at, assume = assume,
       roots = res$roots, excluded = res$excluded, P = subst(sp, kd), M = subst(sm, kd))
}

## An assumed relation (beta = 1 - alpha) must hold at `consts`, or the closed
## forms would describe another model.
check_assume <- function(assume, consts) {
  for (nm in names(assume)) {
    if (!nm %in% names(consts))
      sd_abort(sprintf("`assume` names `%s`, which is not a constant.", nm))
    rhs <- str2lang(assume[[nm]])
    bad <- setdiff(all.vars(rhs), names(consts))
    if (length(bad))
      sd_abort(sprintf("`assume` %s = %s uses %s, which %s not a constant.", nm, assume[[nm]],
                       comma(bad), if (length(bad) > 1L) "are" else "is"))
    v <- eval(rhs, consts, baseenv())
    if (!isTRUE(abs(consts[[nm]] - v) <= 1e-9 * max(1, abs(consts[[nm]]))))
      sd_abort(sprintf("`assume` %s = %s gives %s but %s = %s in your constants.", nm,
                       assume[[nm]], format(v), nm, format(consts[[nm]])))
  }
}

## Replace auxiliaries and flows in `e` by their equations until only `keep`
## names (stocks, constants) are left; `amap` swaps a constant for a relation.
inline <- function(e, eq, keep, stocks, amap = list(), seen = character(0)) {
  if (is.symbol(e)) {
    nm <- as.character(e)
    if (nm %in% names(amap)) return(amap[[nm]])
    if (nm %in% keep) return(e)
    if (nm %in% stocks)
      sd_abort(sprintf("No closed form: the law of motion depends on stock `%s`.", nm),
               i = sprintf("Only models whose %s depend on themselves alone are supported.",
                           paste0("`", intersect(keep, stocks), "`", collapse = " and ")))
    if (nm %in% seen) sd_abort(sprintf("Circular equations through `%s`.", nm))
    if (is.null(eq[[nm]]))
      sd_abort(sprintf("No closed form: `%s` is neither a constant nor an equation.", nm))
    return(call("(", inline(eq[[nm]]$rhs, eq, keep, stocks, amap, c(seen, nm))))
  }
  if (is.call(e)) {
    fn <- deparse1_(e[[1]])
    if (!fn %in% c("+", "-", "*", "/", "^", "(", "sqrt", "exp", "log"))
      sd_abort(sprintf("No closed form for this model; it contains `%s()`.", fn))
    for (i in seq_along(e)[-1]) e[[i]] <- inline(e[[i]], eq, keep, stocks, amap, seen)
  }
  e
}

## Names of the flows into and out of stock `s`.
flows_of <- function(structure, s) {
  fl <- Filter(function(v) v$type == "flow", structure$vars)
  list(ins = names(Filter(function(v) identical(v$to, s), fl)),
       outs = names(Filter(function(v) identical(v$from, s), fl)))
}

## Yacas round trip through placeholder names (Yacas dislikes dots and reserves
## some letters); `kn`, if given, becomes `vk`.
yacas_io <- function(syms, kn = NULL) {
  syms <- setdiff(unique(syms), kn)
  ph <- stats::setNames(c(if (!is.null(kn)) "vk", paste0("v", seq_along(syms))), c(kn, syms))
  back <- stats::setNames(lapply(names(ph), as.name), ph)
  list(
    to_y = function(e) {
      s <- deparse1_(subst(e, lapply(ph, as.name)))
      s <- gsub("\\bexp\\(", "Exp(", s); s <- gsub("\\blog\\(", "Ln(", s)
      gsub("\\bsqrt\\(", "Sqrt(", s)
    },
    from_y = function(s) {
      s <- gsub("\\bExp\\(", "exp(", s); s <- gsub("\\bLn\\(", "log(", s)
      subst(str2lang(gsub("\\bSqrt\\(", "sqrt(", s)), back)
    },
    yac = function(...) tryCatch(Ryacas::yac_str(paste0(...)), error = function(err)
      sd_abort("No closed form: Yacas could not do the algebra.", x = conditionMessage(err)))
  )
}

## Yacas Simplify() of an R expression; `f` wraps it in another Yacas call.
ysimplify <- function(e, f = "Simplify(%s)") {
  io <- yacas_io(all.vars(e))
  io$from_y(io$yac(sprintf(f, io$to_y(e))))
}

## Display tidying of a verified closed form: sqrt(a^2*b^2) and (x^2)^(1/2)
## -> a*b, x^0 -> 1, x^1 -> x, exp(a/2)^2 -> exp(a) with logs combined, then
## Simplify; an integer exponent written 1/0.5 prints as 2. All model
## quantities are taken as positive (sqrt(x^2) = x needs x > 0); the result is
## checked at `env` and the untidied form kept if the two differ.
tidy_expr <- function(e, env) {
  strip <- function(x) { while (is.call(x) && identical(x[[1]], as.name("("))) x <- x[[2]]; x }
  num <- function(x) { x <- strip(x); if (!length(all.vars(x))) eval(x, baseenv()) }
  ## Through logs, kept only when no exp/log is left: sqrt(a^2*b^2) -> a*b.
  viaLn <- function(x, f, orig) {
    r <- tryCatch(ysimplify(x, f), tidysd_error = function(err) orig)
    if (any(c("exp", "log") %in% all.names(r))) orig else r
  }
  rt <- function(x, orig) viaLn(x, "Simplify(Exp(LnCombine(Simplify(LnExpand(Ln(%s))/2))))", orig)
  ex <- function(a, orig) tryCatch(ysimplify(a, "Simplify(Exp(LnCombine(%s)))"),
                                   tidysd_error = function(err) orig)
  rw <- function(e) {
    if (!is.call(e)) return(e)
    for (i in seq_along(e)[-1]) e[[i]] <- rw(e[[i]])
    f <- deparse1_(e[[1]])
    if (f == "sqrt") return(rt(e[[2]], e))
    if (f == "exp" && "log" %in% all.names(e)) return(ex(e[[2]], e))
    if (f != "^") return(e)
    b <- strip(e[[2]]); p <- num(e[[3]])
    if (is.null(p)) return(e)
    if (p == 0) return(1)
    if (p == 1) return(e[[2]])
    if (p == 0.5) return(rt(b, e))
    if (is.call(b) && identical(b[[1]], as.name("exp"))) {
      a <- strip(b[[2]])
      if (is.call(a) && identical(a[[1]], as.name("/")) && identical(num(a[[3]]), p))
        return(ex(a[[2]], e))
    }
    e
  }
  fold <- function(e) {
    if (!is.call(e)) return(e)
    for (i in seq_along(e)[-1]) e[[i]] <- fold(e[[i]])
    p <- if (identical(e[[1]], as.name("^")) && !is.numeric(e[[3]])) num(e[[3]])
    if (length(p) && p == round(p)) e[[3]] <- p
    e
  }
  t <- rw(e)
  if (!identical(t, e)) t <- tryCatch(ysimplify(t), tidysd_error = function(err) t)
  t <- fold(t)
  if (identical(t, e)) return(e)
  a <- tryCatch(eval(e, env, baseenv()), error = function(err) NA)
  b <- tryCatch(eval(t, env, baseenv()), error = function(err) NA)
  if (isTRUE(abs(a - b) <= 1e-9 * max(abs(a), 1e-300))) t else e
}

has_ryacas <- function() requireNamespace("Ryacas", quietly = TRUE)

## Substitute symbols in `e` by the named list `map`.
subst <- function(e, map) do.call(substitute, list(e, map))

## Exponents applied directly to stock `st` in `e`.
powers <- function(e, st) {
  if (!is.call(e)) return(NULL)
  b <- e[[2]]
  while (is.call(b) && identical(b[[1]], as.name("("))) b <- b[[2]]
  here <- if (identical(e[[1]], as.name("^")) && identical(b, as.name(st))) list(e[[3]])
  c(here, unlist(lapply(as.list(e)[-1], powers, st), recursive = FALSE))
}

## Signed additive terms of `e`.
## ponytail: a term's sign is its leading +/-; constants are taken as positive.
split_terms <- function(e, s = 1) {
  if (is.call(e)) {
    f <- deparse1_(e[[1]])
    if (f == "(") return(split_terms(e[[2]], s))
    if (f == "+" && length(e) == 3L) return(c(split_terms(e[[2]], s), split_terms(e[[3]], s)))
    if (f == "-" && length(e) == 3L) return(c(split_terms(e[[2]], s), split_terms(e[[3]], -s)))
    if (f == "-") return(split_terms(e[[2]], -s))
    if (f == "+") return(split_terms(e[[2]], s))
  }
  list(list(s = s, e = e))
}

## Does `e` (over N, D, k and constants) stay the same when N = k*D and D moves?
## Checked at your constants and at perturbed ones, so a numeric fluke can't pass.
## ponytail: numeric check, not a proof; Yacas can't cancel (k*L)^a * L^(1-a) / L.
cancels <- function(e, N, D, kn, consts) {
  e <- subst(e, stats::setNames(list(call("*", as.name(kn), as.name(D))), N))
  at <- function(d, f) eval(e, c(lapply(consts, `*`, f), stats::setNames(list(1.7, d), c(kn, D))),
                            baseenv())
  all(vapply(c(1, 1.13), function(f) isTRUE(all.equal(at(1, f), at(3.7, f), tolerance = 1e-9)), NA))
}

fmt_expr <- function(e) gsub(" ([*/]) ", "\\1", deparse1_(e))
star <- function(s, kn) gsub(sprintf("(?<![[:alnum:]._])%s(?![[:alnum:]._])", kn),
                             paste0(kn, "*"), s, perl = TRUE)

