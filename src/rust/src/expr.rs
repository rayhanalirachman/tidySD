//! Equations: R's syntax tree turned into one with every name resolved, and
//! its evaluation. An equation using something not covered here does not
//! compile, and the model runs on R's evaluator instead.
use crate::r::{self, SEXP};
use crate::val::{self, arr, lgl, vec, zip, Fall, Res, Table, Val, NA};
use std::cell::Cell;
use std::collections::HashMap;
use Val::*;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Op { Add, Sub, Mul, Div, Pow, Mod, IDiv, Lt, Gt, Le, Ge, Eq, Ne, And, Or, Xor }
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum F1 {
    Neg, Num, Not, IsNa, Abs, Sign, Sqrt, Exp, Log, Log2, Log10, Log1p, Expm1, Sin, Cos, Tan, Asin, Acos, Atan,
    Sinh, Cosh, Tanh, Floor, Ceiling, Round, Trunc,
}
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum F { Min, Max, Sum, Prod, Range, C, Pmin, Pmax }
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum G {
    MatMul, Outer, Crossprod, LogBase, Atan2, Mean, Cumsum, Rev, Length, SeqLen, SeqAlong, Plain, Diag, Which, WhichMax,
    WhichMin, Sd, Var, ColSums, RowSums, ColMeans, RowMeans, T, RepTimes, RepEach, RepLen,
}
#[derive(Debug, Clone)]
pub enum E {
    Const(Val),
    Var(usize),
    Bin(Op, Box<E>, Box<E>),
    /// `&&`, `||`
    Short(bool, Box<E>, Box<E>),
    M1(F1, Box<E>),
    If(Box<E>, Box<E>, Option<Box<E>>),
    IfElse(Box<E>, Box<E>, Box<E>),
    Fold(F, Vec<E>),
    Call(G, Vec<E>),
    Matrix { data: Box<E>, nrow: Option<Box<E>>, ncol: Option<Box<E>>, byrow: bool },
    Index(Box<E>, Vec<Option<E>>),
    Index2(Box<E>, Vec<E>),
    Lookup(usize, Box<E>),
    Step(Box<E>, Box<E>, Box<E>),
    Pulse(Box<E>, Box<E>, Box<E>),
    Ramp(Box<E>, Box<E>, Box<E>, Box<E>),
    /// value of a queue `delay` ago; one step ago
    Hist(usize, Box<E>),
    Prev(usize),
}

/// A pipeline delay's or `previous()`'s memory.
#[derive(Debug, Clone)]
pub struct Queue {
    pub initial: Val,
    pub buf: Vec<Val>,
}

/// What an equation sees while it is evaluated.
pub struct Env<'m> {
    pub slots: Vec<Val>,
    pub queues: Vec<Queue>,
    pub tables: &'m [Table],
    pub dt: f64,
    /// a function made a NaN out of numbers: R warns "NaNs produced"
    pub nan: Cell<bool>,
}

/// Names an equation may use.
#[derive(Default)]
pub struct Scope {
    pub slot: HashMap<String, usize>,
    pub table: HashMap<String, usize>,
    pub queue: HashMap<String, usize>,
}

/// An R number, logical or matrix as a value; `None` for anything else.
pub fn value(x: SEXP) -> Option<Val> {
    let v = r::nums(x)?;
    let dim = match r::dims(x) {
        None => None,
        Some(d) if d.len() == 2 => Some([d[0], d[1]]),
        _ => return None,
    };
    (!v.is_empty()).then(|| arr(v, dim, r::ty(x) == r::LGLSXP))
}

fn args(x: SEXP) -> Vec<(String, SEXP)> {
    let mut out = vec![];
    unsafe {
        let mut a = r::CDR(x);
        while !r::is_null(a) {
            let t = r::TAG(a);
            out.push((if r::is_null(t) { String::new() } else { r::sym(t) }, r::CAR(a)));
            a = r::CDR(a);
        }
    }
    out
}

pub fn compile(x: SEXP, sc: &Scope) -> Option<E> {
    match r::ty(x) {
        r::SYMSXP => {
            let nm = r::sym(x);
            Some(E::Var(*sc.slot.get(&nm)?))
        }
        r::LANGSXP => call(x, sc),
        _ => value(x).map(E::Const),
    }
}

fn call(x: SEXP, sc: &Scope) -> Option<E> {
    let head = unsafe { r::CAR(x) };
    if r::ty(head) != r::SYMSXP {
        return None;
    }
    let f = r::sym(head);
    let a = args(x);
    let n = a.len();
    let bx = |i: usize| compile(a.get(i)?.1, sc).map(Box::new);
    if let Some(t) = sc.table.get(&f) {
        return if n == 1 && a[0].0.is_empty() { Some(E::Lookup(*t, bx(0)?)) } else { None };
    }
    let id = |i: usize| sc.queue.get(r::strs(a.get(i)?.1).first()?).copied();
    // the ones that take named arguments
    match f.as_str() {
        ".sd_hist_get" => return Some(E::Hist(id(0)?, bx(1)?)),
        ".sd_prev_get" => return Some(E::Prev(id(0)?)),
        "rep" => {
            let g = match (n, a.get(1)?.0.as_str()) {
                (2, "" | "times") => G::RepTimes,
                (2, "each") => G::RepEach,
                (2, "length.out") => G::RepLen,
                _ => return None,
            };
            return if a[0].0.is_empty() || a[0].0 == "x" { Some(E::Call(g, vec![*bx(0)?, *bx(1)?])) } else { None };
        }
        "matrix" => {
            let formals = ["data", "nrow", "ncol", "byrow"];
            let mut slot: [Option<SEXP>; 4] = [None; 4];
            for (t, v) in a.iter().filter(|z| !z.0.is_empty()) {
                slot[formals.iter().position(|q| q == t)?] = Some(*v);
            }
            for (_, v) in a.iter().filter(|z| z.0.is_empty()) {
                *slot.iter_mut().find(|z| z.is_none())? = Some(*v);
            }
            let opt = |z: Option<SEXP>| match z {
                None => Some(None),
                Some(v) => compile(v, sc).map(|e| Some(Box::new(e))),
            };
            let byrow = match slot[3] {
                None => false,
                Some(v) => match compile(v, sc)? {
                    E::Const(L(b)) if !b.is_nan() => b == 1.0,
                    _ => return None,
                },
            };
            return Some(E::Matrix { data: opt(slot[0])??, nrow: opt(slot[1])?, ncol: opt(slot[2])?, byrow });
        }
        _ => {}
    }
    if a.iter().any(|z| !z.0.is_empty()) {
        return None;
    }
    if f == "[" && n >= 2 {
        let ix = a[1..].iter().map(|(_, v)| {
            let missing = r::ty(*v) == r::SYMSXP && r::sym(*v).is_empty();
            if missing { Some(None) } else { compile(*v, sc).map(Some) }
        });
        return Some(E::Index(bx(0)?, ix.collect::<Option<_>>()?));
    }
    let all = || (0..n).map(|i| compile(a[i].1, sc)).collect::<Option<Vec<E>>>();
    let bin = |o: Op| if n == 2 { Some(E::Bin(o, bx(0)?, bx(1)?)) } else { None };
    let m1 = |g: F1| if n == 1 { Some(E::M1(g, bx(0)?)) } else { None };
    let fold = |g: F| if n >= 1 { Some(E::Fold(g, all()?)) } else { None };
    let k = |g: G, m: usize| if n == m { Some(E::Call(g, all()?)) } else { None };
    match f.as_str() {
        "(" => bx(0).map(|b| *b),
        "+" if n == 1 => m1(F1::Num),
        "-" if n == 1 => m1(F1::Neg),
        "+" => bin(Op::Add),
        "-" => bin(Op::Sub),
        "*" => bin(Op::Mul),
        "/" => bin(Op::Div),
        "^" => bin(Op::Pow),
        "%%" => bin(Op::Mod),
        "%/%" => bin(Op::IDiv),
        "<" => bin(Op::Lt),
        ">" => bin(Op::Gt),
        "<=" => bin(Op::Le),
        ">=" => bin(Op::Ge),
        "==" => bin(Op::Eq),
        "!=" => bin(Op::Ne),
        "&" => bin(Op::And),
        "|" => bin(Op::Or),
        "xor" => bin(Op::Xor),
        "&&" | "||" if n == 2 => Some(E::Short(f == "&&", bx(0)?, bx(1)?)),
        "if" => Some(E::If(bx(0)?, bx(1)?, if n > 2 { Some(bx(2)?) } else { None })),
        "ifelse" if n == 3 => Some(E::IfElse(bx(0)?, bx(1)?, bx(2)?)),
        "[[" if n >= 2 => Some(E::Index2(bx(0)?, all()?.split_off(1))),
        ".sd_step" if n == 3 => Some(E::Step(bx(0)?, bx(1)?, bx(2)?)),
        ".sd_pulse" if n == 3 => Some(E::Pulse(bx(0)?, bx(1)?, bx(2)?)),
        ".sd_ramp" if n == 4 => Some(E::Ramp(bx(0)?, bx(1)?, bx(2)?, bx(3)?)),
        "min" => fold(F::Min),
        "max" => fold(F::Max),
        "sum" => fold(F::Sum),
        "prod" => fold(F::Prod),
        "range" => fold(F::Range),
        "c" => fold(F::C),
        "pmin" => fold(F::Pmin),
        "pmax" => fold(F::Pmax),
        "!" => m1(F1::Not),
        "is.na" => m1(F1::IsNa),
        "abs" => m1(F1::Abs),
        "sign" => m1(F1::Sign),
        "sqrt" => m1(F1::Sqrt),
        "exp" => m1(F1::Exp),
        "log" if n == 2 => k(G::LogBase, 2),
        "log" => m1(F1::Log),
        "log2" => m1(F1::Log2),
        "log10" => m1(F1::Log10),
        "log1p" => m1(F1::Log1p),
        "expm1" => m1(F1::Expm1),
        "sin" => m1(F1::Sin),
        "cos" => m1(F1::Cos),
        "tan" => m1(F1::Tan),
        "asin" => m1(F1::Asin),
        "acos" => m1(F1::Acos),
        "atan" => m1(F1::Atan),
        "sinh" => m1(F1::Sinh),
        "cosh" => m1(F1::Cosh),
        "tanh" => m1(F1::Tanh),
        "floor" => m1(F1::Floor),
        "ceiling" => m1(F1::Ceiling),
        "round" => m1(F1::Round),
        "trunc" => m1(F1::Trunc),
        "atan2" => k(G::Atan2, 2),
        "%*%" => k(G::MatMul, 2),
        "%o%" | "outer" => k(G::Outer, 2),
        "crossprod" if n == 1 => k(G::Crossprod, 1),
        "crossprod" => k(G::Crossprod, 2),
        "mean" => k(G::Mean, 1),
        "cumsum" => k(G::Cumsum, 1),
        "rev" => k(G::Rev, 1),
        "length" => k(G::Length, 1),
        "seq_len" => k(G::SeqLen, 1),
        "seq_along" => k(G::SeqAlong, 1),
        "as.numeric" | "as.vector" => k(G::Plain, 1),
        "diag" => k(G::Diag, 1),
        "which" => k(G::Which, 1),
        "which.max" => k(G::WhichMax, 1),
        "which.min" => k(G::WhichMin, 1),
        "sd" => k(G::Sd, 1),
        "var" => k(G::Var, 1),
        "colSums" => k(G::ColSums, 1),
        "rowSums" => k(G::RowSums, 1),
        "colMeans" => k(G::ColMeans, 1),
        "rowMeans" => k(G::RowMeans, 1),
        "t" => k(G::T, 1),
        _ => None,
    }
}

impl E {
    pub fn eval(&self, en: &Env) -> Res<Val> {
        Ok(match self {
            E::Const(v) => v.clone(),
            E::Var(i) => match &en.slots[*i] {
                Unset => return Err(Fall),
                v => v.clone(),
            },
            E::Bin(o, a, b) => bin(*o, &a.eval(en)?, &b.eval(en)?)?,
            E::Short(and, a, b) => {
                let x = a.eval(en)?.one()?;
                if *and && x == 0.0 {
                    L(0.0)
                } else if !*and && !x.is_nan() && x != 0.0 {
                    L(1.0)
                } else {
                    let y = b.eval(en)?.one()?;
                    L(if *and { val::and(x, y) } else { val::or(x, y) })
                }
            }
            E::M1(f, a) => m1(*f, a.eval(en)?, en),
            E::If(c, a, b) => {
                let x = c.eval(en)?.one()?;
                if x.is_nan() {
                    return Err(Fall);
                }
                if x != 0.0 { a.eval(en)? } else { b.as_ref().ok_or(Fall)?.eval(en)? }
            }
            E::IfElse(c, a, b) => ifelse(&c.eval(en)?, a, b, en)?,
            E::Fold(f, v) => fold(*f, v, en)?,
            E::Call(g, v) => {
                let a = v.iter().map(|e| e.eval(en)).collect::<Res<Vec<_>>>()?;
                func(*g, &a, en)?
            }
            E::Matrix { data, nrow, ncol, byrow } => {
                let d = data.eval(en)?;
                let n = d.len();
                let get = |z: &Option<Box<E>>| z.as_ref().map(|e| e.eval(en)?.one()).transpose();
                let up = |k: f64| (n as f64 / k).ceil();
                let (r, c) = match (get(nrow)?, get(ncol)?) {
                    (None, None) => (n as f64, 1.0),
                    (Some(r), None) => (r, up(r)),
                    (None, Some(c)) => (up(c), c),
                    (Some(r), Some(c)) => (r, c),
                };
                let (r, c) = (r as usize, c as usize);
                if r * c == 0 || n > r * c || (r * c) % n != 0 {
                    return Err(Fall);
                }
                let x = d.s();
                let v = (0..r * c).map(|k| x[if *byrow { (k % r) * c + k / r } else { k } % n]).collect();
                arr(v, Some([r, c]), d.is_lgl())
            }
            E::Index(x, ix) => index(&x.eval(en)?, ix, en)?,
            E::Index2(x, ix) => {
                let x = x.eval(en)?;
                let k = ix.iter().map(|e| e.eval(en)?.one()).collect::<Res<Vec<f64>>>()?;
                let at = |k: f64, n: usize| if k >= 1.0 && k < n as f64 + 1.0 { Ok(k as usize - 1) } else { Err(Fall) };
                let i = match (k.as_slice(), x.dim()) {
                    ([i], _) => at(*i, x.len())?,
                    ([i, j], Some(d)) => at(*i, d[0])? + d[0] * at(*j, d[1])?,
                    _ => return Err(Fall),
                };
                if x.is_lgl() { L(x.s()[i]) } else { N(x.s()[i]) }
            }
            E::Lookup(t, a) => {
                let t = &en.tables[*t];
                a.eval(en)?.plain().map(false, |v| t.at(v))
            }
            E::Step(h, w, t) => {
                let on = bin(Op::Ge, &t.eval(en)?, &w.eval(en)?)?.plain();
                bin(Op::Mul, &h.eval(en)?, &on)?
            }
            E::Pulse(s, w, t) => {
                let (s, w) = (s.eval(en)?, w.eval(en)?);
                if w.len() == 1 && w.s()[0] <= 0.0 {
                    return Ok(s.map(false, |x| 0.0 * x));
                }
                let t = t.eval(en)?;
                let a = bin(Op::Ge, &t, &s)?;
                bin(Op::And, &a, &bin(Op::Lt, &t, &bin(Op::Add, &s, &w)?)?)?.plain()
            }
            E::Ramp(k, s, e, t) => {
                let s = s.eval(en)?;
                let z = N(0.0);
                let a = val::pext(&bin(Op::Sub, &t.eval(en)?, &s)?, &z, true)?;
                let b = val::pext(&bin(Op::Sub, &e.eval(en)?, &s)?, &z, true)?;
                bin(Op::Mul, &k.eval(en)?, &val::pext(&a, &b, false)?)?
            }
            E::Prev(q) => {
                let q = &en.queues[*q];
                q.buf.last().unwrap_or(&q.initial).clone()
            }
            E::Hist(q, d) => {
                let q = &en.queues[*q];
                let k = q.buf.len();
                if k == 0 {
                    return Ok(q.initial.clone());
                }
                let d = d.eval(en)?;
                // which entry, `None` for the start value
                let back = |d: f64| {
                    let n = (d / en.dt + 0.5).floor();
                    let n = if !n.is_finite() || n < 1.0 { 1.0 } else { n };
                    if n > k as f64 { None } else { Some(k - n as usize) }
                };
                if d.len() == 1 {
                    return Ok(back(d.s()[0]).map_or(&q.initial, |i| &q.buf[i]).clone());
                }
                let v = d.s().iter().enumerate().map(|(j, d)| {
                    let v = back(*d).map_or(&q.initial, |i| &q.buf[i]).s();
                    if v.len() > 1 { v.get(j).copied().ok_or(Fall) } else { Ok(v[0]) }
                });
                vec(v.collect::<Res<_>>()?)
            }
        })
    }
}

fn cmp(a: &Val, b: &Val, f: impl Fn(f64, f64) -> bool) -> Res<Val> {
    zip(a, b, true, |x, y| if x.is_nan() || y.is_nan() { NA } else { lgl(f(x, y)) })
}
pub fn bin(o: Op, a: &Val, b: &Val) -> Res<Val> {
    match o {
        Op::Add => zip(a, b, false, |x, y| x + y),
        Op::Sub => zip(a, b, false, |x, y| x - y),
        Op::Mul => zip(a, b, false, |x, y| x * y),
        Op::Div => zip(a, b, false, |x, y| x / y),
        Op::Pow => zip(a, b, false, val::pow),
        Op::Mod => {
            let bad = Cell::new(false);
            let r = zip(a, b, false, |x, y| val::modulo(x, y).unwrap_or_else(|_| { bad.set(true); x }))?;
            if bad.get() { Err(Fall) } else { Ok(r) }
        }
        Op::IDiv => zip(a, b, false, val::intdiv),
        Op::Lt => cmp(a, b, |x, y| x < y),
        Op::Gt => cmp(a, b, |x, y| x > y),
        Op::Le => cmp(a, b, |x, y| x <= y),
        Op::Ge => cmp(a, b, |x, y| x >= y),
        Op::Eq => cmp(a, b, |x, y| x == y),
        Op::Ne => cmp(a, b, |x, y| x != y),
        Op::And => zip(a, b, true, val::and),
        Op::Or => zip(a, b, true, val::or),
        Op::Xor => zip(a, b, true, |x, y| if x.is_nan() || y.is_nan() { NA } else { lgl((x != 0.0) != (y != 0.0)) }),
    }
}

fn m1(f: F1, a: Val, en: &Env) -> Val {
    // R warns when a function turns a number into a NaN
    let w = |g: fn(f64) -> f64, a: Val| a.map(false, |x| {
        let y = g(x);
        if y.is_nan() && !x.is_nan() {
            en.nan.set(true);
        }
        y
    });
    match f {
        F1::Neg => a.map(false, |x| -x),
        F1::Num => a.map(false, |x| x),
        F1::Not => a.map(true, |x| if x.is_nan() { NA } else { lgl(x == 0.0) }),
        F1::IsNa => a.map(true, |x| lgl(x.is_nan())),
        F1::Abs => a.map(false, f64::abs),
        F1::Sign => a.map(false, |x| if x.is_nan() || x == 0.0 { x + 0.0 } else { x.signum() }),
        F1::Sqrt => w(f64::sqrt, a),
        F1::Exp => w(f64::exp, a),
        F1::Log => w(f64::ln, a),
        F1::Log2 => w(f64::log2, a),
        F1::Log10 => w(f64::log10, a),
        F1::Log1p => w(f64::ln_1p, a),
        F1::Expm1 => w(f64::exp_m1, a),
        F1::Sin => w(f64::sin, a),
        F1::Cos => w(f64::cos, a),
        F1::Tan => w(f64::tan, a),
        F1::Asin => w(f64::asin, a),
        F1::Acos => w(f64::acos, a),
        F1::Atan => w(f64::atan, a),
        F1::Sinh => w(f64::sinh, a),
        F1::Cosh => w(f64::cosh, a),
        F1::Tanh => w(f64::tanh, a),
        F1::Floor => a.map(false, f64::floor),
        F1::Ceiling => a.map(false, f64::ceil),
        F1::Round => a.map(false, f64::round_ties_even),
        F1::Trunc => a.map(false, f64::trunc),
    }
}

fn ifelse(c: &Val, a: &E, b: &E, en: &Env) -> Res<Val> {
    if let N(x) | L(x) = c {
        if x.is_nan() {
            return Ok(L(NA));
        }
        let v = if *x != 0.0 { a.eval(en)? } else { b.eval(en)? };
        return match v.len() {
            0 => Err(Fall),
            1 => Ok(v),
            _ => Ok(N(v.s()[0])),
        };
    }
    let t = c.s();
    let some = |e: &E, w: bool| -> Res<Option<Val>> {
        if t.iter().any(|x| !x.is_nan() && (*x != 0.0) == w) { e.eval(en).map(Some) } else { Ok(None) }
    };
    let (y, n) = (some(a, true)?, some(b, false)?);
    let lg = y.as_ref().is_none_or(|v| v.is_lgl()) && n.as_ref().is_none_or(|v| v.is_lgl());
    let pick = |v: &Option<Val>, i: usize| {
        let s = v.as_ref().map_or(&[][..], |v| v.s());
        if s.is_empty() { Err(Fall) } else { Ok(s[i % s.len()]) }
    };
    let v = t.iter().enumerate().map(|(i, x)| if x.is_nan() { Ok(NA) } else { pick(if *x != 0.0 { &y } else { &n }, i) });
    Ok(arr(v.collect::<Res<_>>()?, c.dim(), lg))
}

fn fold(f: F, v: &[E], en: &Env) -> Res<Val> {
    match f {
        F::Pmin | F::Pmax => {
            let mut a = v[0].eval(en)?;
            if v.len() == 1 {
                return Ok(a);
            }
            for e in &v[1..] {
                a = val::pext(&a, &e.eval(en)?, f == F::Pmax)?;
            }
            Ok(a)
        }
        F::C => {
            let a = v.iter().map(|e| e.eval(en)).collect::<Res<Vec<_>>>()?;
            Ok(arr(a.iter().flat_map(|z| z.s().iter().copied()).collect(), None, a.iter().all(|z| z.is_lgl())))
        }
        F::Range => Ok(vec(vec![fold(F::Min, v, en)?.one()?, fold(F::Max, v, en)?.one()?])),
        _ => {
            let (mut acc, mut nan) = (match f { F::Min => f64::INFINITY, F::Max => f64::NEG_INFINITY, F::Sum => 0.0, _ => 1.0 }, None);
            for e in v {
                let a = e.eval(en)?;
                if a.len() == 0 {
                    return Err(Fall);
                }
                for x in a.s() {
                    match f {
                        F::Sum => acc += x,
                        F::Prod => acc *= x,
                        _ if x.is_nan() => nan = nan.or(Some(*x)),
                        F::Min => if *x < acc { acc = *x },
                        _ => if *x > acc { acc = *x },
                    }
                }
            }
            Ok(N(nan.unwrap_or(acc)))
        }
    }
}

fn index(x: &Val, ix: &[Option<E>], en: &Env) -> Res<Val> {
    let s = x.s();
    match (ix, x.dim()) {
        ([None], _) => Ok(x.clone()),
        ([Some(i)], _) => {
            let p = val::positions(&i.eval(en)?, s.len())?;
            if p.is_empty() {
                return Err(Fall);
            }
            Ok(arr(p.iter().map(|k| k.map_or(NA, |k| s[k])).collect(), None, x.is_lgl()))
        }
        ([i, j], Some(d)) => {
            let get = |e: &Option<E>, n: usize| match e {
                None => Ok((0..n).collect::<Vec<_>>()),
                Some(e) => val::positions(&e.eval(en)?, n)?.into_iter().map(|k| k.ok_or(Fall)).collect(),
            };
            let (i, j) = (get(i, d[0])?, get(j, d[1])?);
            if i.is_empty() || j.is_empty() {
                return Err(Fall);
            }
            let v = j.iter().flat_map(|c| i.iter().map(move |r| s[r + c * d[0]])).collect();
            let dim = if i.len() == 1 || j.len() == 1 { None } else { Some([i.len(), j.len()]) };
            Ok(arr(v, dim, x.is_lgl()))
        }
        _ => Err(Fall),
    }
}

fn func(g: G, a: &[Val], en: &Env) -> Res<Val> {
    let x = &a[0];
    let s = x.s();
    if s.is_empty() || a.iter().any(|z| z.len() == 0) {
        return Err(Fall);
    }
    let mat = |by_row: bool, avg: bool| {
        let [r, c] = x.dim().ok_or(Fall)?;
        let mut o = vec![0.0; if by_row { r } else { c }];
        for (k, v) in s.iter().enumerate() {
            o[if by_row { k % r } else { k / r }] += v;
        }
        let n = if by_row { c } else { r } as f64;
        if avg {
            o.iter_mut().for_each(|v| *v /= n);
        }
        Ok(vec(o))
    };
    let which = |max: bool| {
        let mut best: Option<usize> = None;
        for (i, v) in s.iter().enumerate() {
            if !v.is_nan() && best.is_none_or(|b| if max { *v > s[b] } else { *v < s[b] }) {
                best = Some(i);
            }
        }
        best.map(|i| N(i as f64 + 1.0)).ok_or(Fall)
    };
    let var = || {
        if x.dim().is_some() || s.len() < 2 {
            return Err(Fall);
        }
        let m = val::mean(s);
        Ok(s.iter().map(|v| (v - m) * (v - m)).sum::<f64>() / (s.len() - 1) as f64)
    };
    match g {
        G::MatMul => val::matmul(x, &a[1]),
        G::Crossprod => val::matmul(&val::transpose(x), &match &a[a.len() - 1] {
            y if y.dim().is_none() => arr(y.s().to_vec(), Some([y.len(), 1]), false),
            y => y.clone(),
        }),
        G::Outer => {
            if x.dim().is_some() || a[1].dim().is_some() {
                return Err(Fall);
            }
            let y = a[1].s();
            let v = y.iter().flat_map(|q| s.iter().map(move |p| p * q)).collect();
            Ok(arr(v, Some([s.len(), y.len()]), false))
        }
        G::LogBase => zip(x, &a[1], false, |v, b| {
            let y = if b == 10.0 { v.log10() } else if b == 2.0 { v.log2() } else { v.ln() / b.ln() };
            if y.is_nan() && !v.is_nan() && !b.is_nan() {
                en.nan.set(true);
            }
            y
        }),
        G::Atan2 => zip(x, &a[1], false, f64::atan2),
        G::Mean => Ok(N(val::mean(s))),
        G::Cumsum => Ok(vec(s.iter().scan(0.0, |c, v| { *c += v; Some(*c) }).collect())),
        G::Rev => Ok(arr(s.iter().rev().copied().collect(), None, x.is_lgl())),
        G::Length => Ok(N(s.len() as f64)),
        G::SeqLen => {
            let n = x.one()?;
            if n >= 1.0 { Ok(vec((1..=n as usize).map(|i| i as f64).collect())) } else { Err(Fall) }
        }
        G::SeqAlong => Ok(vec((1..=s.len()).map(|i| i as f64).collect())),
        G::Plain => Ok(x.clone().plain()),
        G::Diag => match x.dim() {
            Some([r, c]) => Ok(arr((0..r.min(c)).map(|i| s[i * (r + 1)]).collect(), None, x.is_lgl())),
            None => {
                let (n, one) = if s.len() == 1 { (s[0] as usize, true) } else { (s.len(), false) };
                if n == 0 {
                    return Err(Fall);
                }
                let mut v = vec![0.0; n * n];
                for i in 0..n {
                    v[i * (n + 1)] = if one { 1.0 } else { s[i] };
                }
                Ok(arr(v, Some([n, n]), false))
            }
        },
        G::Which => {
            let v: Vec<f64> = s.iter().enumerate().filter(|(_, v)| **v == 1.0).map(|(i, _)| i as f64 + 1.0).collect();
            if v.is_empty() || !x.is_lgl() { Err(Fall) } else { Ok(vec(v)) }
        }
        G::WhichMax => which(true),
        G::WhichMin => which(false),
        G::Var => var().map(N),
        G::Sd => var().map(|v| N(v.sqrt())),
        G::ColSums => mat(false, false),
        G::RowSums => mat(true, false),
        G::ColMeans => mat(false, true),
        G::RowMeans => mat(true, true),
        G::T => Ok(val::transpose(x)),
        G::RepTimes => {
            let t = a[1].s();
            if t.iter().any(|v| v.is_nan() || *v < 0.0) {
                return Err(Fall);
            }
            let v: Vec<f64> = if t.len() == 1 {
                (0..t[0] as usize).flat_map(|_| s.iter().copied()).collect()
            } else if t.len() == s.len() {
                s.iter().zip(t).flat_map(|(v, k)| std::iter::repeat_n(*v, *k as usize)).collect()
            } else {
                return Err(Fall);
            };
            if v.is_empty() { Err(Fall) } else { Ok(arr(v, None, x.is_lgl())) }
        }
        G::RepEach | G::RepLen => {
            let k = a[1].one()?;
            if k.is_nan() || k < 1.0 {
                return Err(Fall);
            }
            let k = k as usize;
            let v = if g == G::RepLen { (0..k).map(|i| s[i % s.len()]).collect() } else {
                s.iter().flat_map(|v| std::iter::repeat_n(*v, k)).collect()
            };
            Ok(arr(v, None, x.is_lgl()))
        }
    }
}
