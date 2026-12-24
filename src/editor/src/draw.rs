//! Numbers, lines and the diagram's shapes: circles, pipes, clouds and arcs, as autoplot(theme = "paper") draws them.
use crate::model::{Model, Var, T};
use std::fmt::Write;

pub fn pretty(n: &str) -> String {
    let s = n.replace(['_', '.'], " ").split_whitespace().collect::<Vec<_>>().join(" ");
    if s.is_empty() { n.into() } else { s }
}
fn round_to(x: f64, digits: usize) -> f64 { format!("{:.*e}", digits - 1, x).parse().unwrap_or(x) }
pub fn fmt(v: Option<f64>) -> String {
    let Some(v) = v.filter(|v| v.is_finite()) else { return "–".into() };
    let a = v.abs();
    if a >= 1e7 || (a > 0.0 && a < 1e-3) { return format!("{v:.2e}"); }
    if a < 1000.0 { let r = round_to(v, 3); return if r == 0.0 { "0".into() } else { r.to_string() }; }
    let s = a.round().to_string();
    let mut o = String::from(if v < 0.0 { "-" } else { "" });
    for (i, c) in s.chars().enumerate() { if i > 0 && (s.len() - i) % 3 == 0 { o.push(','); } o.push(c); }
    o
}
pub fn wrap(s: &str) -> Vec<String> {
    let mut out = vec![];
    let mut l = String::new();
    for z in pretty(s).split(' ') {
        if !l.is_empty() && l.chars().count() + 1 + z.chars().count() > 14 { out.push(std::mem::take(&mut l)); }
        if !l.is_empty() { l.push(' '); }
        l.push_str(z);
    }
    out.push(l);
    out
}
/// Always with zero in it.
pub fn range(a: &[Option<&[f64]>]) -> (f64, f64) {
    let (lo, hi) = a.iter().flatten().flat_map(|a| a.iter()).filter(|v| v.is_finite()).fold((0f64, 0f64), |(l, h), &v| (l.min(v), h.max(v)));
    if hi > lo { (lo, hi) } else { (lo, lo + 1.0) }
}
pub fn ticks(lo: f64, hi: f64, n: f64) -> Vec<f64> {
    let r = (hi - lo) / n;
    let p = 10f64.powf(r.log10().floor());
    let q = r / p;
    let s = p * if q < 1.5 { 1.0 } else if q < 3.5 { 2.0 } else if q < 7.5 { 5.0 } else { 10.0 };
    let k = (lo / s + 1e-9).floor();
    (0..50).map(|i| (k + i as f64) * s).take_while(|v| *v < hi + s * 0.999).map(|v| round_to(v, 10) + 0.0).collect()
}
/// Values over time as a path in a w x h box, of at most `most` points; gaps where R gave no number.
#[allow(clippy::too_many_arguments)]
pub fn line(time: &[f64], span: &[f64], a: &[f64], w: f64, h: f64, lo: f64, hi: f64, most: usize) -> String {
    let (Some(t0), Some(t1)) = (span.first(), span.last()) else { return String::new() };
    let len = if t1 > t0 { t1 - t0 } else { 1.0 };
    let mut d = String::new();
    let mut up = true;
    for i in (0..a.len().min(time.len())).step_by(a.len().div_ceil(most).max(1)) {
        if !a[i].is_finite() { up = true; continue; }
        let _ = write!(d, "{}{:.1} {:.1}", if up { 'M' } else { 'L' }, (time[i] - t0) / len * w, h - (a[i] - lo) / (hi - lo) * h);
        up = false;
    }
    d
}

pub const R: f64 = 13.5;
pub const VR: f64 = 11.3;
pub fn size(v: &Var) -> (f64, f64) {
    let l = wrap(&v.name);
    let w = l.iter().map(|z| z.chars().count()).max().unwrap_or(0) as f64;
    ((w * 7.8 + 16.0).max(90.0), (l.len() as f64 * 16.0 + 16.0).max(60.0))
}
/// How far the edge of a w x h box is from its middle, in the direction u.
fn edge(ux: f64, uy: f64, w: f64, h: f64) -> f64 { (w / ux.abs().max(1e-9)).min(h / uy.abs().max(1e-9)) }
fn unit(dx: f64, dy: f64) -> (f64, f64) { let l = dx.hypot(dy); if l > 0.0 { (dx / l, dy / l) } else { (0.0, 0.0) } }

/// Start, control point and end.
pub type Arc = [f64; 6];
fn arc(a: &Var, b: &Var, bend: f64) -> Arc {
    let (dx, dy) = (b.x - a.x, b.y - a.y);
    let (cx, cy) = ((a.x + b.x) / 2.0 - dy * bend * 2.0, (a.y + b.y) / 2.0 + dx * bend * 2.0);
    let off = |v: &Var| {
        let (ux, uy) = unit(cx - v.x, cy - v.y);
        let k = match v.typ { T::Stock => { let (w, h) = size(v); edge(ux, uy, w / 2.0 + 5.0, h / 2.0 + 5.0) } T::Flow => VR + 4.0, _ => R + 5.0 };
        (v.x + ux * k, v.y + uy * k)
    };
    let (s, e) = (off(a), off(b));
    [s.0, s.1, cx, cy, e.0, e.1]
}
fn at(q: &Arc, t: f64) -> (f64, f64) {
    let f = |i: usize| (1.0 - t).powi(2) * q[i] + 2.0 * (1.0 - t) * t * q[i + 2] + t * t * q[i + 4];
    (f(0), f(1))
}
/// The bend that runs over the fewest names and symbols.
fn clear_arc(m: &Model, a: &Var, b: &Var) -> Arc {
    let score = |k: f64, q: &Arc| {
        let mut s = k.abs();
        for i in 1..20 {
            let (x, y) = at(q, i as f64 * 0.05);
            for v in &m.vars {
                let st = v.typ == T::Stock;
                if !st && (x - v.x - v.dx).abs() < 40.0 && (y - v.y - v.dy).abs() < 16.0 { s += 1.0; }
                let (w, h) = if st { (50.0, 34.0) } else { (17.0, 17.0) };
                if v.name != a.name && v.name != b.name && (x - v.x).abs() < w && (y - v.y).abs() < h { s += 2.0; }
            }
        }
        s
    };
    [0.14, -0.14, 0.03, 0.24, -0.24, 0.36, -0.36].into_iter().map(|k| { let q = arc(a, b, k); (score(k, &q), q) })
        .min_by(|a, b| a.0.total_cmp(&b.0)).unwrap().1
}
/// A stock and its own valve: a low arc beside the pipe.
fn own_arc(a: &Var, v: &Var) -> Arc {
    let (ux, uy) = unit(v.x - a.x, v.y - a.y);
    let (px, py) = if ux < 0.0 { (-uy, ux) } else { (uy, -ux) };
    let (w, h) = size(a);
    let k = edge(ux, uy, w / 2.0, h / 2.0) + 3.0;
    let s = (a.x + ux * k + px * 17.0, a.y + uy * k + py * 17.0);
    let e = (v.x - ux * 9.0 + px * 14.0, v.y - uy * 9.0 + py * 14.0);
    [s.0, s.1, (s.0 + e.0) / 2.0 + px * 16.0, (s.1 + e.1) / 2.0 + py * 16.0, e.0, e.1]
}
/// The arrows; R's own while both ends are where R put them.
pub fn arrows(m: &Model, links: &[(String, String)], sel: Option<&str>) -> Vec<(Arc, bool)> {
    let still = |v: &Var| m.geo.at.iter().any(|(id, x, y)| *id == v.id && (x - v.x).abs() + (y - v.y).abs() < 0.5);
    links.iter().filter(|(a, b)| a != b).filter_map(|(a, b)| {
        let (va, vb) = (m.get(a)?, m.get(b)?);
        let given = if still(va) && still(vb) { m.geo.links.iter().find(|l| l.0 == va.id && l.1 == vb.id) } else { None };
        let q = if let Some((_, _, p)) = given { [p[0], p[1], 2.0 * p[2] - (p[0] + p[4]) / 2.0, 2.0 * p[3] - (p[1] + p[5]) / 2.0, p[4], p[5]] }
            else if vb.typ == T::Flow && (vb.from.as_ref() == Some(a) || vb.to.as_ref() == Some(a)) { own_arc(va, vb) }
            else { clear_arc(m, va, vb) };
        Some((q, sel == Some(a) || sel == Some(b)))
    }).collect()
}
pub fn curve(q: &Arc) -> String { format!("M{:.1} {:.1}Q{:.1} {:.1} {:.1} {:.1}", q[0], q[1], q[2], q[3], q[4], q[5]) }
pub fn head(q: &Arc) -> String { tip(q[4], q[5], q[4] - q[2], q[5] - q[3], 10.0, 4.4) }
fn tip(x: f64, y: f64, dx: f64, dy: f64, len: f64, w: f64) -> String {
    let (dx, dy) = unit(dx, dy);
    let (bx, by) = (x - dx * len, y - dy * len);
    format!("M{x:.1} {y:.1}L{:.1} {:.1}L{:.1} {:.1}Z", bx - dy * w, by + dx * w, bx + dy * w, by - dx * w)
}
fn cloud(x: f64, y: f64) -> String {
    let mut d = String::new();
    for i in 0..=7 {
        let a = i as f64 / 7.0 * std::f64::consts::TAU - 0.3;
        let _ = write!(d, "{}{:.1} {:.1}", if i > 0 { "A7 7 0 0 1 " } else { "M" }, x + a.cos() * 14.4, y + a.sin() * 10.6);
    }
    d + "Z"
}
/// The pipes, and what is drawn over them: clouds, arrowheads and valves.
pub fn pipes(m: &Model) -> (String, String) {
    let (mut body, mut over) = (String::new(), String::new());
    for v in m.vars.iter().filter(|v| v.typ == T::Flow) {
        let (a, b) = (v.from.as_ref().and_then(|n| m.get(n)), v.to.as_ref().and_then(|n| m.get(n)));
        let side = |s: &Var| {
            let (dx, dy) = (v.x - s.x, v.y - s.y);
            let (w, h) = size(s);
            if dy.abs() < h / 2.0 && dx.abs() > w / 2.0 { return (s.x + dx.signum() * w / 2.0, v.y); }
            let (ux, uy) = unit(dx, dy);
            let k = edge(ux, uy, w / 2.0, h / 2.0);
            (s.x + ux * k, s.y + uy * k)
        };
        let out = |s: &Var| { let (ux, uy) = unit(v.x - s.x, v.y - s.y); (v.x + ux * 58.0, v.y + uy * 58.0) };
        let p = match (a, b) { (Some(a), _) => side(a), (_, Some(b)) => out(b), _ => (v.x - 58.0, v.y) };
        let q = match (b, a) { (Some(b), _) => side(b), (_, Some(a)) => out(a), _ => (v.x + 58.0, v.y) };
        let (ux, uy) = unit(q.0 - v.x, q.1 - v.y);
        let e = if b.is_some() { (q.0 - ux * 22.0, q.1 - uy * 22.0) } else { q };
        let _ = write!(body, "M{:.1} {:.1}L{:.1} {:.1}L{:.1} {:.1}", p.0, p.1, v.x, v.y, e.0, e.1);
        if a.is_none() { over += &cloud(p.0, p.1); }
        if b.is_some() { over += &tip(q.0 - ux * 2.0, q.1 - uy * 2.0, ux, uy, 22.0, 12.0); } else { over += &cloud(q.0, q.1); }
        let _ = write!(over, "M{:.1} {:.1}v-10M{:.1} {:.1}h18v5h-18Z", v.x, v.y - VR, v.x - 9.0, v.y - VR - 15.0);
    }
    (body, over)
}
/// The corners of everything drawn: left, top, right, bottom.
pub fn bounds(m: &Model) -> Option<[f64; 4]> {
    let mut b = [f64::INFINITY, f64::INFINITY, f64::NEG_INFINITY, f64::NEG_INFINITY];
    for v in &m.vars {
        let (w, h) = match v.typ { T::Stock => { let (w, h) = size(v); (w / 2.0 + 4.0, h / 2.0 + 4.0) } T::Flow => (72.0, 28.0), _ => (20.0, 28.0) };
        for (x, y, w, h) in [(v.x, v.y, w, h), (v.x + v.dx, v.y + v.dy, 48.0, 22.0)] {
            b = [b[0].min(x - w), b[1].min(y - h), b[2].max(x + w), b[3].max(y + h)];
        }
    }
    (!m.vars.is_empty()).then_some(b)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn numbers_read_well() {
        for (x, s) in [(13150.13, "13,150"), (0.0107, "0.0107"), (2.514e-4, "2.51e-4"), (-1234567.0, "-1,234,567"), (999.6, "1000"), (0.0, "0"), (-0.4, "-0.4"), (4.2e9, "4.20e9")] {
            assert_eq!(fmt(Some(x)), s);
        }
        assert_eq!(fmt(Some(f64::NAN)), "–");
        assert_eq!(ticks(0.0, 0.3, 4.0), [0.0, 0.1, 0.2, 0.3]);
        assert_eq!(ticks(-0.5, 2.0, 4.0).first(), Some(&-0.5));
        assert_eq!(wrap("effect_of_pressure_on_hiring"), ["effect of", "pressure on", "hiring"]);
    }
    #[test]
    fn a_missing_value_breaks_the_line() {
        let t = [0.0, 1.0, 2.0, 3.0];
        assert_eq!(line(&t, &t, &[0.0, f64::NAN, 1.0, 1.0], 3.0, 1.0, 0.0, 1.0, 600), "M0.0 1.0M2.0 0.0L3.0 0.0");
        assert_eq!(line(&[], &[], &[], 3.0, 1.0, 0.0, 1.0, 600), "");
    }
}
