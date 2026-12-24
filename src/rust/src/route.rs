//! Influence links round the boxes: `route_links()`, `vis_graph()` and
//! `link_quality()` (R/diagram-render.R).
use crate::r::{self, List, Out, SEXP};
use std::f64::consts::PI;

type P = [f64; 2];
type Seg = [f64; 4];

fn dist(a: P, b: P) -> f64 {
    ((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1])).sqrt()
}
fn length(z: &[P]) -> f64 {
    z.windows(2).map(|w| dist(w[1], w[0])).sum()
}

#[derive(Clone, Copy)]
struct Rect {
    x: f64,
    y: f64,
    w: f64,
    h: f64,
    circ: bool,
}
impl Rect {
    /// x, y, w, h and, where given, circ of the rows of a data frame
    fn read(x: SEXP) -> Vec<Rect> {
        if r::is_null(x) {
            return vec![];
        }
        let circ = if r::names(x).iter().any(|n| n == "circ") { List::new(x).lgl("circ") } else { vec![] };
        let l = List::new(x);
        let (y, w, h) = (l.num("y"), l.num("w"), l.num("h"));
        l.num("x").iter().enumerate()
            .map(|(i, x)| Rect { x: *x, y: y[i], w: w[i], h: h[i], circ: circ.get(i) == Some(&true) }).collect()
    }
    fn inside(&self, p: P, pad: f64) -> bool {
        let (dx, dy, r) = (p[0] - self.x, p[1] - self.y, self.w / 2.0 + pad);
        if self.circ { dx * dx + dy * dy <= r * r } else { dx.abs() <= r && dy.abs() <= self.h / 2.0 + pad }
    }
}

/// how many of `bx` (circles as their squares) the polyline enters
fn box_hits<'a>(pts: &[P], bx: impl Iterator<Item = &'a Rect>, pad: f64) -> usize {
    let (mut lo, mut hi) = ([f64::INFINITY; 2], [f64::NEG_INFINITY; 2]);
    for p in pts {
        for k in 0..2 {
            lo[k] = lo[k].min(p[k]);
            hi[k] = hi[k].max(p[k]);
        }
    }
    bx.filter(|b| {
        let (hw, hh) = (b.w / 2.0 + pad, b.h / 2.0 + pad);
        b.x + hw >= lo[0] && b.x - hw <= hi[0] && b.y + hh >= lo[1] && b.y - hh <= hi[1]
            && pts.iter().any(|p| (p[0] - b.x).abs() <= hw && (p[1] - b.y).abs() <= hh)
    }).count()
}

/// does a - b miss every box? (Liang-Barsky clipping)
fn clear<'a>(a: P, b: P, mut bx: impl Iterator<Item = &'a Rect>, pad: f64) -> bool {
    let d = [0, 1].map(|k| if (b[k] - a[k]).abs() < 1e-9 { 1e-9 } else { b[k] - a[k] });
    bx.all(|z| {
        let t = |c: f64, s: f64, k: usize| {
            let (p, q) = ((c - s / 2.0 - pad - a[k]) / d[k], (c + s / 2.0 + pad - a[k]) / d[k]);
            (p.min(q), p.max(q))
        };
        let ((x0, x1), (y0, y1)) = (t(z.x, z.w, 0), t(z.y, z.h, 1));
        x0.max(y0).max(0.0) >= x1.min(y1).min(1.0)
    })
}

fn segs(z: &[P], by: usize) -> Vec<Seg> {
    let mut i: Vec<usize> = (0..z.len()).step_by(by).collect();
    if i.last() != Some(&(z.len() - 1)) {
        i.push(z.len() - 1);
    }
    i.windows(2).map(|w| [z[w[0]][0], z[w[0]][1], z[w[1]][0], z[w[1]][1]]).collect()
}

/// proper crossings of `a` with `b`
fn n_cross<'a>(a: &[Seg], b: impl Iterator<Item = &'a Seg>) -> f64 {
    let (mut lo, mut hi) = ([f64::INFINITY; 2], [f64::NEG_INFINITY; 2]);
    for s in a {
        for k in 0..4 {
            lo[k % 2] = lo[k % 2].min(s[k]);
            hi[k % 2] = hi[k % 2].max(s[k]);
        }
    }
    let side = |p: &Seg, x: f64, y: f64| (p[2] - p[0]) * (y - p[1]) - (p[3] - p[1]) * (x - p[0]);
    b.filter(|q| q[0].max(q[2]) >= lo[0] && q[0].min(q[2]) <= hi[0] && q[1].max(q[3]) >= lo[1] && q[1].min(q[3]) <= hi[1])
        .map(|q| a.iter().filter(|p| {
            side(p, q[0], q[1]) * side(p, q[2], q[3]) < 0.0 && side(q, p[0], p[1]) * side(q, p[2], p[3]) < 0.0
        }).count()).sum::<usize>() as f64
}

fn grid(n: usize) -> impl Iterator<Item = f64> {
    let by = 1.0 / (n as f64 - 1.0);
    (0..n).map(move |i| if i + 1 == n { 1.0 } else { i as f64 * by })
}
fn bez3(p0: P, c1: P, c2: P, p1: P, n: usize) -> impl Iterator<Item = P> {
    grid(n).map(move |t| {
        let u = 1.0 - t;
        [0, 1].map(|k| u * u * u * p0[k] + 3.0 * (u * u) * t * c1[k] + 3.0 * u * (t * t) * c2[k] + t * t * t * p1[k])
    })
}
/// see arc_pts() in R/diagram-render.R
fn arc(p0: P, p1: P, phi: f64) -> Vec<P> {
    let d = [p1[0] - p0[0], p1[1] - p0[1]];
    if phi.abs() < 1e-3 {
        return grid(60).map(|t| [p0[0] + t * d[0], p0[1] + t * d[1]]).collect();
    }
    let r = (d[0] * d[0] + d[1] * d[1]).sqrt() / (2.0 * phi.abs().sin());
    let (th, s) = (d[1].atan2(d[0]) + phi, phi.signum());
    let c = [p0[0] + s * r * th.sin(), p0[1] + s * r * -th.cos()];
    let a0 = (p0[1] - c[1]).atan2(p0[0] - c[0]);
    grid(60).map(|t| a0 - 2.0 * phi * t).map(|a| [c[0] + r * a.cos(), c[1] + r * a.sin()]).collect()
}
/// uniform Catmull-Rom spline through `p`
fn crom(p: &[P]) -> Vec<P> {
    let at = |i: isize| p[i.clamp(0, p.len() as isize - 1) as usize];
    (0..p.len() as isize - 1).flat_map(|i| {
        let (a, b, c, d) = (at(i - 1), at(i), at(i + 1), at(i + 2));
        bez3(b, [0, 1].map(|k| b[k] + (c[k] - a[k]) / 6.0), [0, 1].map(|k| c[k] - (d[k] - b[k]) / 6.0), c, 30)
    }).collect()
}
/// the polyline with its corners rounded, cutting each by 0.9 at most
fn fillet(p: &[P]) -> Vec<P> {
    let (mut at, mut out) = (p[0], vec![]);
    for w in p.windows(3) {
        let v = w[1];
        let (a, b) = ([w[0][0] - v[0], w[0][1] - v[1]], [w[2][0] - v[0], w[2][1] - v[1]]);
        let (la, lb) = (dist(a, [0.0; 2]), dist(b, [0.0; 2]));
        let s = 0.9f64.min(0.45 * la).min(0.45 * lb);
        let (q0, q1) = ([0, 1].map(|k| v[k] + a[k] / la * s), [0, 1].map(|k| v[k] + b[k] / lb * s));
        out.extend(bez3(at, at, q0, q0, 30));
        out.extend(bez3(q0, [0, 1].map(|k| q0[k] + (v[k] - q0[k]) * 2.0 / 3.0), [0, 1].map(|k| q1[k] + (v[k] - q1[k]) * 2.0 / 3.0), q1, 30));
        at = q1;
    }
    let end = p[p.len() - 1];
    out.extend(bez3(at, at, end, end, 30));
    out
}

/// Keep the stretch between leaving the source and entering the target, so
/// arrowheads land on box edges instead of under the box.
fn clip(z: &[P], from: &Rect, to: &Rect) -> Option<(usize, usize)> {
    let i0 = z.iter().position(|p| !from.inside(*p, 0.07))?;
    let i1 = z.iter().rposition(|p| !to.inside(*p, 0.07))?;
    (i1 >= i0 + 2).then_some((i0, i1 + 1))
}

/// Corner points the detours may turn at, and the distances between those that
/// see each other.
struct Graph {
    v: Vec<P>,
    w: Vec<f64>,
}
impl Graph {
    fn new(bx: &[Rect]) -> Graph {
        let pad = 0.35;
        let mut v: Vec<P> = vec![];
        for (sx, sy) in [(-1.0, 1.0), (1.0, 1.0), (-1.0, -1.0), (1.0, -1.0)] {
            v.extend(bx.iter().map(|b| [b.x + sx * (b.w / 2.0 + pad), b.y + sy * (b.h / 2.0 + pad)]));
        }
        v.retain(|p| box_hits(&[*p], bx.iter(), 0.2) == 0);
        let m = v.len();
        let mut w = vec![f64::INFINITY; m * m];
        for j in 0..m {
            for i in 0..j {
                if clear(v[i], v[j], bx.iter(), 0.15) {
                    w[i + j * m] = dist(v[i], v[j]);
                    w[j + i * m] = w[i + j * m];
                }
            }
        }
        Graph { v, w }
    }
    /// Shortest way from `a` to `b` round the boxes `obs`.
    fn route(&self, a: P, b: P, obs: &[&Rect]) -> Option<Vec<P>> {
        let (m, n) = (self.v.len(), self.v.len() + 2);
        let v: Vec<P> = [a, b].into_iter().chain(self.v.iter().copied()).collect();
        let sees = |e: usize| -> Vec<f64> {
            (0..n).map(|k| if k != e && clear(v[e], v[k], obs.iter().copied(), 0.15) { dist(v[k], v[e]) } else { f64::INFINITY }).collect()
        };
        let mut ends = [sees(0), sees(1)];
        let ab = ends[1][0].min(ends[0][1]);
        ends[0][1] = ab;
        ends[1][0] = ab;
        let w = |i: usize, j: usize| if i < 2 { ends[i][j] } else if j < 2 { ends[j][i] } else { self.w[i - 2 + (j - 2) * m] };
        let (mut far, mut prev, mut open) = (vec![f64::INFINITY; n], vec![0; n], vec![true; n]);
        far[0] = 0.0;
        loop {      // Dijkstra, dense
            let u = (0..n).filter(|i| open[*i]).reduce(|u, i| if far[i] < far[u] { i } else { u })?;
            if !far[u].is_finite() {
                return None;
            }
            if u == 1 {
                break;
            }
            open[u] = false;
            for j in (0..n).filter(|j| open[*j]) {
                let d = far[u] + w(u, j);
                if d < far[j] {
                    far[j] = d;
                    prev[j] = u;
                }
            }
        }
        let mut path = vec![b];
        let mut i = 1;
        while i != 0 {
            i = prev[i];
            path.push(v[i]);
        }
        path.reverse();
        Some(path)
    }
}

/// The best curve so far for one link.
struct Best {
    sc: f64,
    pts: Vec<P>,
    full: Vec<P>,
}

/// One link being routed: ends, what it should keep clear of, what is drawn already.
struct Try<'a> {
    a: Rect,
    b: Rect,
    /// ends on its variable's name rather than on the variable
    lab: bool,
    obs: Vec<&'a Rect>,
    soft: &'a [Rect],
    done: Vec<&'a Seg>,
}
impl Try<'_> {
    fn path(&self, full: Vec<P>, pen: f64, best: &mut Best) {
        let Some((i, j)) = clip(&full, &self.a, &self.b) else { return };
        let pts = &full[i..j];
        let l = length(pts) + pen + if self.lab { 4.0 } else { 0.0 };
        let end = |z: &Rect| pts.iter().any(|p| z.inside(*p, -0.03)) as usize;
        let hits = (box_hits(pts, self.obs.iter().copied(), 0.08) + end(&self.a) + end(&self.b)) as f64
            + box_hits(pts, self.soft.iter(), 0.0) as f64 * 0.015;
        if 1000.0 * hits + l >= best.sc {
            return;      // cannot win: skip the crossing count
        }
        let sc = 1000.0 * hits + 10.0 * n_cross(&segs(pts, 3), self.done.iter().copied()) + l + if l < 0.3 { 300.0 } else { 0.0 };
        if sc < best.sc {
            *best = Best { sc, pts: pts.to_vec(), full };
        }
    }
}

/// What route_links() is given; see there.
struct Job {
    bx: Vec<Rect>,
    /// boxes of one variable share an id
    id: Vec<usize>,
    lab: Vec<bool>,
    ctr: P,
    chan: Vec<f64>,
    soft: Vec<Rect>,
    arc: bool,
}

impl Job {
    /// link from box `ia` to the variable `to`; `pref`: a control point to try first
    fn link(&self, ia: usize, to: usize, own: bool, pref: Option<P>, done: Vec<&Seg>, graph: &mut dyn FnMut() -> std::rc::Rc<Graph>) -> Best {
        let mut best = Best { sc: f64::INFINITY, pts: vec![], full: vec![] };
        let a = self.bx[ia];
        let mut t = Try { a, b: a, lab: false, obs: vec![], soft: &self.soft, done };
        // a flow: its valve, else its name (not for arcs)
        for ib in (0..self.bx.len()).filter(|i| self.id[*i] == to && !(self.arc && self.lab[*i])) {
            let b = self.bx[ib];
            if b.x.is_nan() {
                continue;
            }
            let clear_of = |i: &usize| *i != ib && self.id[*i] != self.id[ia];
            t.b = b;
            t.lab = self.lab[ib];
            t.obs = (0..self.bx.len()).filter(clear_of).map(|i| &self.bx[i]).collect();
            let (p0, p1) = ([a.x, a.y], [b.x, b.y]);
            let len = dist(p1, p0);
            let nrm = [(p0[1] - p1[1]) / len, (p1[0] - p0[0]) / len];
            let mid = [(p0[0] + p1[0]) / 2.0, (p0[1] + p1[1]) / 2.0];
            if self.arc {
                // bent as by hand (Rammelt 2019, model 1): ~32 degrees off the chord,
                // never straight; a stock's link to its own valve a tall loop (~85);
                // bulging away from the middle of the diagram rather than into it
                let out = nrm[0] * (mid[0] - self.ctr[0]) + nrm[1] * (mid[1] - self.ctr[1]);
                if own {      // from the stock's top (or bottom) edge, over to the valve
                    for ey in [1.0, -1.0] {
                        for phi in [60.0, 75.0, 90.0, 105.0].map(|z| z * PI / 180.0) {
                            let s = if b.x > a.x { 1.0 } else if b.x < a.x { -1.0 } else { 0.0 };
                            let q0 = [a.x + s * a.w * 0.1, a.y + ey * a.h / 2.0];
                            t.path(arc(q0, p1, ey * s * phi), (phi - 1.48).abs(), &mut best);      // away from the pipe
                        }
                    }
                } else {
                    for phi in [0.0, 15.0, 25.0, 32.0, 40.0, 50.0, 65.0].map(|z| z * PI / 180.0) {
                        for sg in [1.0, -1.0] {
                            let pen = 1.5 * (phi - 0.56).abs() / 0.56 + if sg * out < 0.0 { 0.25 } else { 0.0 };
                            t.path(arc(p0, p1, sg * phi), pen, &mut best);
                        }
                    }
                }
                if best.sc < 1000.0 {
                    continue;      // clear of every node: no other shapes
                }
            }
            let mut cb = |c1: P, c2: P, pen: f64| t.path(bez3(p0, c1, c2, p1, 80).collect(), pen, &mut best);
            let two = 2.0 / 3.0;
            let quad = |c: P| ([0, 1].map(|k| p0[k] + two * (c[k] - p0[k])), [0, 1].map(|k| p1[k] + two * (c[k] - p1[k])));
            if let Some(c) = pref {
                let (c1, c2) = quad(c);
                cb(c1, c2, -1.0);
            }
            for s in [0.0, 0.15, -0.15, 0.3, -0.3, 0.5, -0.5f64] {
                let (c1, c2) = quad([0, 1].map(|k| mid[k] + s * len * nrm[k]));
                cb(c1, c2, s.abs());
            }
            let dirs: [P; 4] = [[0.0, 1.0], [0.0, -1.0], [1.0, 0.0], [-1.0, 0.0]];
            let ext = |z: &Rect, v: P| v[0].abs() * z.w / 2.0 + v[1].abs() * z.h / 2.0;
            for d1 in dirs {
                for d2 in dirs {
                    for s in [0.3 * len + 0.4, 0.6 * len + 0.4] {
                        cb([0, 1].map(|k| p0[k] + d1[k] * (ext(&a, d1) + s)), [0, 1].map(|k| p1[k] + d2[k] * (ext(&b, d2) + s)), 0.5);
                    }
                }
            }
            for y in &self.chan {
                let f = 4.0 / 3.0;
                cb([p0[0], p0[1] + f * (y - p0[1])], [p1[0], p1[1] + f * (y - p1[1])], 0.5);
            }
            let round: Vec<&Rect> = (0..self.bx.len()).filter(|i| clear_of(i) && self.id[*i] != to).map(|i| &self.bx[i]).collect();
            if let Some(way) = graph().route(p0, p1, &round) {      // shortest way round, smoothed or not
                t.path(crom(&way), 1.0, &mut best);
                t.path(fillet(&way), 1.2, &mut best);
            }
        }
        best
    }
}

/// `bx`: list(x, y, w, h, circ, id, lab); `ln`: list(a, to, own, pref), a link per
/// row, `a` the box it leaves (NA: none), `to` an id; `o`: list(chan, ctr, soft,
/// arc, graph, passes, todo); `done`: each link's segments as drawn, or NULL.
#[no_mangle]
pub extern "C" fn td_route(bx: SEXP, ln: SEXP, o: SEXP, done: SEXP) -> SEXP {
    r::guard(|| {
        let (b, l, o) = (List::new(bx), List::new(ln), List::new(o));
        let ctr = o.num("ctr");
        let job = Job {
            bx: Rect::read(bx), id: b.int("id"), lab: b.lgl("lab"), ctr: [ctr[0], ctr[1]],
            chan: r::nums(o.get("chan")).unwrap_or_default(), soft: Rect::read(o.get("soft")), arc: o.one("arc") == 1.0,
        };
        let (a, to, own, pref) = (l.num("a"), l.num("to"), l.lgl("own"), r::nums(l.get("pref")));
        let n = a.len();
        let mut seg: Vec<Vec<Seg>> = (0..n).map(|i| seg_rows(r::elt(done, i))).collect();
        let mut graph = (!r::is_null(o.get("graph"))).then(|| {
            let g = List::new(o.get("graph"));
            let v = g.num("V");
            let m = v.len() / 2;
            std::rc::Rc::new(Graph { v: (0..m).map(|i| [v[i], v[i + m]]).collect(), w: g.num("W") })
        });
        let mut get = || graph.get_or_insert_with(|| std::rc::Rc::new(Graph::new(&job.bx))).clone();
        let mut res: Vec<Option<Best>> = (0..n).map(|_| None).collect();
        for _ in 0..o.one("passes") as usize {
            for i in o.idx("todo") {
                if a[i].is_nan() || job.bx[a[i] as usize - 1].x.is_nan() {
                    continue;
                }
                let others = seg.iter().enumerate().filter(|(j, _)| *j != i).flat_map(|(_, s)| s).collect();
                let p = pref.as_ref().map(|p| [p[i], p[i + n]]);
                let best = job.link(a[i] as usize - 1, to[i] as usize, own[i], p, others, &mut get);
                res[i] = best.sc.is_finite().then_some(best);
                seg[i] = res[i].as_ref().map_or(vec![], |z| segs(&z.pts, 3));
            }
        }
        Out::List(res.into_iter().zip(seg).map(|(z, s)| z.map_or(Out::Null, |z| {
            let m = s.len();
            let v = (0..4).flat_map(|k| s.iter().map(move |q| q[k])).collect();
            Out::Named(vec![("sc", Out::Num(vec![z.sc])), ("pts", Out::Xy(z.pts)), ("full", Out::Xy(z.full)), ("seg", Out::Mat(v, m))])
        })).collect())
    })
}

/// vis_graph(): list(V, W)
#[no_mangle]
pub extern "C" fn td_graph(bx: SEXP) -> SEXP {
    r::guard(|| {
        let g = Graph::new(&Rect::read(bx));
        let m = g.v.len();
        Out::Named(vec![("V", Out::Xy(g.v)), ("W", Out::Mat(g.w, m))])
    })
}

/// link_quality(): `ps` polylines (or NULL), `bx` boxes with `id`, `from` and `to` ids
#[no_mangle]
pub extern "C" fn td_quality(ps: SEXP, bx: SEXP, from: SEXP, to: SEXP, soft: SEXP) -> SEXP {
    r::guard(|| {
        let (b, id, soft) = (Rect::read(bx), List::new(bx).num("id"), Rect::read(soft));
        let (from, to, n) = (r::nums(from).unwrap(), r::nums(to).unwrap(), r::len(ps));
        let (mut node, mut pipe, mut len) = (vec![0.0; n], vec![0.0; n], vec![0.0; n]);
        let mut sg: Vec<Vec<Seg>> = vec![vec![]; n];
        for i in 0..n {
            let v = r::nums(r::elt(ps, i)).unwrap_or_default();
            let m = v.len() / 2;
            if m == 0 {
                continue;
            }
            let z: Vec<P> = (0..m).map(|j| [v[j], v[j + m]]).collect();
            node[i] = box_hits(&z, b.iter().zip(&id).filter(|(_, d)| **d != from[i] && **d != to[i]).map(|b| b.0), 0.0) as f64;
            pipe[i] = box_hits(&z, soft.iter(), 0.0) as f64;
            len[i] = length(&z);
            // links meeting at a shared node do not cross there
            let keep: Vec<P> = z.iter().copied().filter(|p| dist(*p, z[0]) > 0.2 && dist(*p, z[m - 1]) > 0.2).collect();
            if keep.len() > 1 {
                sg[i] = segs(&keep, 1);
            }
        }
        let (mut link, mut xp) = (0.0, vec![]);
        for i in 0..n {
            for j in i + 1..n {
                let c = n_cross(&sg[i], sg[j].iter());
                if c > 0.0 {
                    link += c;
                    xp.push((i as i32 + 1, j as i32 + 1));
                }
            }
        }
        Out::Named(vec![
            ("node", Out::Num(node)), ("pipe", Out::Num(pipe)), ("len", Out::Num(len)), ("link", Out::Num(vec![link])),
            ("xp", Out::Int(xp.iter().map(|z| z.0).chain(xp.iter().map(|z| z.1)).collect())),
        ])
    })
}

fn seg_rows(x: SEXP) -> Vec<Seg> {
    let v = r::nums(x).unwrap_or_default();
    let m = v.len() / 4;
    (0..m).map(|j| [v[j], v[j + m], v[j + 2 * m], v[j + 3 * m]]).collect()
}

/// n_cross(): proper crossings of two sets of segments
#[no_mangle]
pub extern "C" fn td_cross(a: SEXP, b: SEXP) -> SEXP {
    r::guard(|| Out::Num(vec![n_cross(&seg_rows(a), seg_rows(b).iter())]))
}

/// How many straight links `s` run through a unit's box other than those of
/// their own two units `u`, `v` (place_sfd()).
#[no_mangle]
pub extern "C" fn td_through(s: SEXP, u: SEXP, v: SEXP, bx: SEXP) -> SEXP {
    r::guard(|| {
        let (u, v, b) = (r::nums(u).unwrap(), r::nums(v).unwrap(), Rect::read(bx));
        let hits = seg_rows(s).iter().enumerate().map(|(i, s)| {
            let own = |j: usize| u[i] == j as f64 + 1.0 || v[i] == j as f64 + 1.0;
            b.iter().enumerate().filter(|(j, z)| !own(*j) && !clear([s[0], s[1]], [s[2], s[3]], std::iter::once(*z), 0.0)).count()
        }).sum::<usize>();
        Out::Num(vec![hits as f64])
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn detours_have_round_corners() {
        let z = fillet(&[[0.0, 0.0], [4.0, 0.0], [4.0, 4.0], [4.5, 4.0]]);
        let d: Vec<P> = z.windows(2).map(|w| [w[1][0] - w[0][0], w[1][1] - w[0][1]]).filter(|d| dist(*d, [0.0; 2]) > 1e-6).collect();
        let turn = d.windows(2).map(|w| {
            let a = w[1][1].atan2(w[1][0]) - w[0][1].atan2(w[0][0]);
            ((a + PI).rem_euclid(2.0 * PI) - PI).abs()
        }).fold(0.0, f64::max);
        assert!(turn < 0.35, "{turn}");
        // the corner is cut by less than the clearance of Graph
        assert!(z.iter().map(|p| dist(*p, [4.0, 0.0])).fold(f64::INFINITY, f64::min) < 0.35);
        let l = fillet(&[[0.0, 0.0], [4.0, 0.0]]);
        assert_eq!((l[0], l[29]), ([0.0, 0.0], [4.0, 0.0]));
    }
}
