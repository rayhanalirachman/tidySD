//! R's vector arithmetic, as far as model equations use it: recycling, matrix
//! dimensions, missing values. Whatever R would warn or stop about, or that is
//! not covered here, is `Fall`: the caller then runs R's own evaluator.
use std::sync::Arc;

#[derive(Debug, Clone, Copy)]
pub struct Fall;
pub type Res<T> = Result<T, Fall>;

/// R's NA_real_: a NaN with payload 1954
pub const NA: f64 = f64::from_bits(0x7FF0_0000_0000_07A2);

#[derive(Debug, Clone)]
pub struct Arr {
    pub v: Vec<f64>,
    pub dim: Option<[usize; 2]>,
    pub lgl: bool,
}
#[derive(Debug, Clone)]
pub enum Val {
    /// not computed yet
    Unset,
    N(f64),
    /// a logical: 0, 1 or NA
    L(f64),
    A(Arc<Arr>),
}
use Val::*;

pub fn arr(v: Vec<f64>, dim: Option<[usize; 2]>, lgl: bool) -> Val {
    if dim.is_none() && v.len() == 1 {
        return if lgl { L(v[0]) } else { N(v[0]) };
    }
    A(Arc::new(Arr { v, dim, lgl }))
}
pub fn vec(v: Vec<f64>) -> Val {
    arr(v, None, false)
}
pub fn lgl(b: bool) -> f64 {
    if b { 1.0 } else { 0.0 }
}

impl Val {
    pub fn s(&self) -> &[f64] {
        match self {
            N(x) | L(x) => std::slice::from_ref(x),
            A(a) => &a.v,
            Unset => &[],
        }
    }
    pub fn len(&self) -> usize {
        self.s().len()
    }
    pub fn dim(&self) -> Option<[usize; 2]> {
        if let A(a) = self { a.dim } else { None }
    }
    pub fn is_lgl(&self) -> bool {
        match self {
            L(_) => true,
            A(a) => a.lgl,
            _ => false,
        }
    }
    /// one number, or not a scalar at all
    pub fn one(&self) -> Res<f64> {
        match self.s() {
            [x] => Ok(*x),
            _ => Err(Fall),
        }
    }
    /// plain numeric vector (`as.numeric()`)
    pub fn plain(self) -> Val {
        match self {
            L(x) => N(x),
            A(a) if a.dim.is_some() || a.lgl => vec(a.v.clone()),
            z => z,
        }
    }
    /// `drop_matrix()`: a one-column matrix back to a vector
    pub fn drop1(self) -> Val {
        match self {
            A(a) if matches!(a.dim, Some([_, 1])) => arr(a.v.clone(), None, a.lgl),
            z => z,
        }
    }
    pub fn map(self, out_lgl: bool, f: impl Fn(f64) -> f64) -> Val {
        match self {
            N(x) | L(x) => if out_lgl { L(f(x)) } else { N(f(x)) },
            A(mut a) => {
                if let Some(m) = Arc::get_mut(&mut a) {
                    m.v.iter_mut().for_each(|x| *x = f(*x));
                    m.lgl = out_lgl;
                    A(a)
                } else {
                    arr(a.v.iter().map(|x| f(*x)).collect(), a.dim, out_lgl)
                }
            }
            Unset => Unset,
        }
    }
}

/// Element-wise `f` over two operands, recycled as R does.
#[inline]
pub fn zip(a: &Val, b: &Val, out_lgl: bool, f: impl Fn(f64, f64) -> f64) -> Res<Val> {
    if let (N(x) | L(x), N(y) | L(y)) = (a, b) {
        let z = f(*x, *y);
        return Ok(if out_lgl { L(z) } else { N(z) });
    }
    let (x, y) = (a.s(), b.s());
    let n = recycled(x.len(), y.len())?;
    let dim = match (a.dim(), b.dim()) {
        (Some(p), Some(q)) => if p == q { Some(p) } else { return Err(Fall) },
        (p, q) => p.or(q),
    };
    if dim.is_some_and(|d| d[0] * d[1] != n) {
        return Err(Fall);
    }
    Ok(arr(zipped(x, y, n, f), dim, out_lgl))
}
fn recycled(a: usize, b: usize) -> Res<usize> {
    let n = a.max(b);
    if a == 0 || b == 0 || n % a != 0 || n % b != 0 { Err(Fall) } else { Ok(n) }
}
fn zipped(x: &[f64], y: &[f64], n: usize, f: impl Fn(f64, f64) -> f64) -> Vec<f64> {
    match (x.len() == n, y.len() == n) {
        (true, true) => x.iter().zip(y).map(|(p, q)| f(*p, *q)).collect(),
        (true, false) if y.len() == 1 => x.iter().map(|p| f(*p, y[0])).collect(),
        (false, true) if x.len() == 1 => y.iter().map(|q| f(x[0], *q)).collect(),
        _ => (0..n).map(|i| f(x[i % x.len()], y[i % y.len()])).collect(),
    }
}

/// `pmin()`/`pmax()` of two: the shape is the first one's
pub fn pext(a: &Val, b: &Val, max: bool) -> Res<Val> {
    let f = |x: f64, y: f64| if x.is_nan() || y.is_nan() { x + y } else if (x > y) == max { x } else { y };
    if let (N(x) | L(x), N(y) | L(y)) = (a, b) {
        return Ok(N(f(*x, *y)));
    }
    let n = recycled(a.len(), b.len())?;
    Ok(arr(zipped(a.s(), b.s(), n, f), a.dim().filter(|d| d[0] * d[1] == n), false))
}

pub fn and(x: f64, y: f64) -> f64 {
    if x == 0.0 || y == 0.0 { 0.0 } else if x.is_nan() || y.is_nan() { NA } else { 1.0 }
}
pub fn or(x: f64, y: f64) -> f64 {
    if (x != 0.0 && !x.is_nan()) || (y != 0.0 && !y.is_nan()) { 1.0 } else if x.is_nan() || y.is_nan() { NA } else { 0.0 }
}

const EPS: f64 = f64::EPSILON;

/// `a * b + c`, in one rounding where R's own C code is compiled that way
pub fn fma(a: f64, b: f64, c: f64) -> f64 {
    if cfg!(any(target_arch = "aarch64", target_feature = "fma")) { a.mul_add(b, c) } else { a * b + c }
}
/// `x ^ y` (R_pow)
pub fn pow(x: f64, y: f64) -> f64 {
    // as R does, to the last bit
    if y == 2.0 {
        return x * x;
    }
    if y == 3.0 {
        return x * x * x;
    }
    if y == 4.0 {
        return x * x * x * x;
    }
    if x == 1.0 || y == 0.0 {
        return 1.0;
    }
    if x == 0.0 {
        return if y > 0.0 { 0.0 } else if y < 0.0 { f64::INFINITY } else { y };
    }
    if x.is_finite() && y.is_finite() {
        return x.powf(y);
    }
    if x.is_nan() || y.is_nan() {
        return x + y;
    }
    if !x.is_finite() {
        if x > 0.0 {
            return if y < 0.0 { 0.0 } else { f64::INFINITY };
        }
        if y.is_finite() && y == y.floor() {
            return if y < 0.0 { 0.0 } else if y % 2.0 != 0.0 { x } else { -x };
        }
    }
    if !y.is_finite() && x >= 0.0 {
        return if (y > 0.0) == (x >= 1.0) { f64::INFINITY } else { 0.0 };
    }
    f64::NAN
}
/// `x %% y`; `Fall` where R warns of lost accuracy
pub fn modulo(x: f64, y: f64) -> Res<f64> {
    if y == 0.0 {
        return Ok(f64::NAN);
    }
    if y.abs() * EPS > 1.0 && x.is_finite() && x.abs() <= y.abs() {
        return Ok(if x.abs() == y.abs() { 0.0 } else if (x < 0.0 && y > 0.0) || (y < 0.0 && x > 0.0) { x + y } else { x });
    }
    let q = x / y;
    if q.is_finite() && q.abs() * EPS > 1.0 {
        return Err(Fall);
    }
    let t = q.floor().mul_add(-y, x);
    Ok((t / y).floor().mul_add(-y, t))
}
/// `x %/% y`
pub fn intdiv(x: f64, y: f64) -> f64 {
    let q = x / y;
    if y == 0.0 || q.abs() * EPS > 1.0 || !q.is_finite() {
        return q;
    }
    if q.abs() < 1.0 {
        return if q < 0.0 || (x < 0.0 && y > 0.0) || (x > 0.0 && y < 0.0) { -1.0 } else { 0.0 };
    }
    let f = q.floor();
    f + (f.mul_add(-y, x) / y).floor()
}

/// `x %*% y`
pub fn matmul(a: &Val, b: &Val) -> Res<Val> {
    let (la, lb) = (a.len(), b.len());
    let (p, q) = match (a.dim(), b.dim()) {
        (Some(p), Some(q)) => (p, q),
        (Some(p), None) if p[1] == lb => (p, [lb, 1]),
        (Some(p), None) if p[1] == 1 => (p, [1, lb]),
        (None, Some(q)) if q[0] == la => ([1, la], q),
        (None, Some(q)) if q[0] == 1 => ([la, 1], q),
        (None, None) if la == lb => ([1, la], [lb, 1]),
        (None, None) if lb == 1 => ([la, 1], [1, 1]),
        (None, None) if la == 1 => ([1, 1], [1, lb]),
        _ => return Err(Fall),
    };
    if p[1] != q[0] || la == 0 || lb == 0 {
        return Err(Fall);
    }
    let (x, y) = (a.s(), b.s());
    let mut out = vec![0.0; p[0] * q[1]];
    for (j, col) in out.chunks_mut(p[0]).enumerate() {
        for k in 0..p[1] {
            let w = y[k + j * q[0]];
            for (o, z) in col.iter_mut().zip(&x[k * p[0]..(k + 1) * p[0]]) {
                *o += z * w;
            }
        }
    }
    Ok(arr(out, Some([p[0], q[1]]), false))
}

pub fn transpose(a: &Val) -> Val {
    let [r, c] = a.dim().unwrap_or([a.len(), 1]);
    let x = a.s();
    let out = (0..r * c).map(|k| x[(k / c) + (k % c) * r]).collect();
    arr(out, Some([c, r]), a.is_lgl())
}

/// 0-based positions an index picks out of `n` (`None`: past the end)
pub fn positions(ix: &Val, n: usize) -> Res<Vec<Option<usize>>> {
    if ix.dim().is_some() {
        return Err(Fall);
    }
    let v = ix.s();
    if v.iter().any(|x| x.is_nan()) {
        return Err(Fall);
    }
    if ix.is_lgl() {
        if v.is_empty() || v.len() > n || n % v.len() != 0 {
            return Err(Fall);
        }
        return Ok((0..n).filter(|i| v[i % v.len()] != 0.0).map(Some).collect());
    }
    let w: Vec<i64> = v.iter().map(|x| *x as i64).collect();
    if w.iter().any(|i| *i < 0) {
        if w.iter().any(|i| *i > 0) {
            return Err(Fall);
        }
        return Ok((0..n).filter(|i| !w.contains(&-(*i as i64 + 1))).map(Some).collect());
    }
    Ok(w.iter().filter(|i| **i > 0).map(|i| Some(*i as usize - 1).filter(|k| *k < n)).collect())
}

/// `mean()`: with R's second pass
pub fn mean(x: &[f64]) -> f64 {
    let n = x.len() as f64;
    let m = x.iter().sum::<f64>() / n;
    if !m.is_finite() {
        return m;
    }
    m + x.iter().map(|z| z - m).sum::<f64>() / n
}

/// The points of a lookup or input: `stats::approxfun()`
#[derive(Debug, Clone)]
pub struct Table {
    pub x: Vec<f64>,
    pub y: Vec<f64>,
    pub linear: bool,
    /// beyond the ends: 0 NA, 1 hold, 2 extend the end slopes
    pub beyond: u8,
}
impl Table {
    pub fn at(&self, v: f64) -> f64 {
        let (x, y, n) = (&self.x, &self.y, self.x.len());
        if v.is_nan() {
            return v;
        }
        if n == 1 && self.beyond == 1 {
            return y[0];
        }
        let slope = |i: usize| (y[i + 1] - y[i]) / (x[i + 1] - x[i]);
        if v < x[0] {
            return match self.beyond {
                0 => NA,
                2 if n > 1 => y[0] + slope(0) * (v - x[0]),
                _ => y[0],
            };
        }
        if v > x[n - 1] {
            return match self.beyond {
                0 => NA,
                2 if n > 1 => y[n - 1] + slope(n - 2) * (v - x[n - 1]),
                _ => y[n - 1],
            };
        }
        let (mut i, mut j) = (0, n - 1);
        while i + 1 < j {
            let m = (i + j) / 2;
            if v < x[m] { j = m } else { i = m }
        }
        if v == x[j] {
            y[j]
        } else if v == x[i] || !self.linear {
            y[i]
        } else {
            fma(y[j] - y[i], (v - x[i]) / (x[j] - x[i]), y[i])
        }
    }
}
