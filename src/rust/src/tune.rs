//! The search behind `place_tuned()` (R/diagram-tune.R): annealed moves of whole
//! units (a chain with its clouds and names, or a variable; the variables
//! hanging off it travel along) on a score that sees what is drawn. The best
//! state met wins; lower is better.
use crate::par::parallel;
use crate::r::{self, List, Out, SEXP};
use crate::rng::Rng;
use crate::val::modulo;
use std::f64::consts::PI;

// Weights, set by eye on the Rammelt models and checked on the shipped examples.
const OVER: f64 = 10.0; // boxes overlapping, and how deeply
const DEPTH: f64 = 12.0;
const HIT: f64 = 12.0; // a link through a body or pipe, through a name
const HITLAB: f64 = 9.0;
const CROSS: f64 = 12.0;
const LEN: f64 = 0.5;
const SHORT: f64 = 5.0;
const PHI: f64 = 0.5;
const LEFT: f64 = 1.0; // a loop's link bent the wrong way
const ANG: f64 = 4.0; // links bunched at a node
const CYC: f64 = 34.0; // loops as round clockwise rings
const BOX: f64 = 0.25;
const ASP: f64 = 6.0;
const FEED: f64 = 2.0;
const ROW: f64 = 0.6;
const PULL: f64 = 0.02;

/// The bends a link may take: radians off its chord, + bulging left of its direction.
const ARC_PHI: [f64; 10] = [0.22, 0.45, 0.7, 1.0, 1.3, -0.22, -0.45, -0.7, -1.0, -1.3];

type P = [f64; 2];

fn wrap(a: f64) -> f64 {
    modulo(a + PI, 2.0 * PI).unwrap_or(f64::NAN) - PI
}

struct Cyc {
    n: Vec<usize>,
    w: f64,
    main: bool,
}
/// `tune_model()`, 0-based.
struct Model {
    n: usize,
    nu: usize,
    nl: usize,
    nb: usize,
    u: Vec<usize>,
    f: Vec<usize>,
    t: Vec<usize>,
    // boxes to keep clear: node, half sizes, kinds, name slots (dx, dy, penalty)
    at: Vec<usize>,
    dx: Vec<f64>,
    dy: Vec<f64>,
    hw: Vec<f64>,
    hh: Vec<f64>,
    body: Vec<bool>,
    lab: Vec<bool>,
    pipe: Vec<bool>,
    slots: Vec<Vec<[f64; 3]>>,
    circ: Vec<bool>,
    rad: Vec<f64>,
    flow: Vec<bool>,
    round: Vec<bool>,
    nhw: Vec<f64>,
    nhh: Vec<f64>,
    root: Vec<usize>,
    flip: Vec<bool>,
    own: Vec<(usize, f64)>,
    onc: Vec<f64>,
    cyc: Vec<Cyc>,
    feed: Vec<[usize; 3]>,
}

impl Model {
    fn new(x: SEXP) -> Model {
        let l = List::new(x);
        let b = List::new(l.get("B"));
        let (n, u) = (l.one("n") as usize, l.idx("u"));
        let rows = |x: SEXP, k: usize| {
            let v = r::nums(x).unwrap_or_default();
            let n = v.len() / k;
            (0..n).map(|i| (0..k).map(|j| v[i + j * n]).collect::<Vec<f64>>()).collect::<Vec<_>>()
        };
        let mut circ = vec![false; n];
        l.idx("circ").iter().for_each(|i| circ[*i] = true);
        let cyc = l.items("cyc").into_iter().map(|z| {
            let z = List::new(z.1);
            Cyc { n: z.idx("n"), w: z.one("w"), main: z.one("main") == 1.0 }
        });
        let (f, at) = (l.idx("from"), b.idx("at"));
        Model {
            n, nu: u.iter().max().unwrap() + 1, nl: f.len(), nb: at.len(), u, f, t: l.idx("to"), at,
            dx: b.num("dx"), dy: b.num("dy"), hw: b.num("hw"), hh: b.num("hh"),
            body: b.lgl("body"), lab: b.lgl("lab"), pipe: b.lgl("pipe"),
            slots: l.items("slots").iter().map(|z| rows(z.1, 3).iter().map(|s| [s[0], s[1], s[2]]).collect()).collect(),
            circ, rad: l.num("rad"), flow: l.lgl("flow"), round: l.lgl("round"), nhw: l.num("hw"), nhh: l.num("hh"),
            root: l.idx("root"), flip: l.lgl("flip"),
            own: rows(l.get("ownend"), 2).iter().map(|z| (z[0] as usize - 1, z[1])).collect(),
            onc: l.num("onc"), cyc: cyc.collect(),
            feed: rows(l.get("feed"), 3).iter().map(|z| [z[0] as usize - 1, z[1] as usize - 1, z[2] as usize - 1]).collect(),
        }
    }
    fn weight(&self, b: usize) -> f64 {
        if self.lab[b] { HITLAB } else { HIT }
    }
    /// from a node's centre to its edge along (ux, uy), both >= 0
    fn edge(&self, i: usize, ux: f64, uy: f64) -> f64 {
        if self.round[i] { self.rad[i] } else { 1.0 / (ux / self.nhw[i]).max(uy / self.nhh[i]) }
    }
}

/// Points of an arc as multiples of its chord: p = mid + al * d + be * left(d)
struct Bend {
    phi: f64,
    al: Vec<f64>,
    be: Vec<f64>,
    /// centre offset and radius, in chords
    k: f64,
    r: f64,
}
impl Bend {
    fn new(phi: f64, s: usize) -> Bend {
        let two = 2.0 * phi.abs().sin();
        let a: Vec<f64> = (1..=s).map(|i| phi.abs() * ((i as f64 - 0.5) / s as f64 * 2.0 - 1.0)).collect();
        Bend {
            phi,
            al: a.iter().map(|a| a.sin() / two).collect(),
            be: a.iter().map(|a| phi.signum() * (a.cos() - phi.cos()) / two).collect(),
            k: phi.cos() / (2.0 * phi.sin()),
            r: 1.0 / two,
        }
    }
}

/// A link as drawn: ends, circle, sample points and their bounding box.
#[derive(Clone)]
struct Arc {
    a: P,
    b: P,
    phi: f64,
    ra: f64,
    rb: f64,
    c: P,
    r: f64,
    th: f64,
    ch: f64,
    pts: Vec<P>,
    lo: P,
    hi: P,
}
impl Arc {
    fn new(a: P, b: P, ra: f64, rb: f64) -> Arc {
        let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
        Arc {
            a, b, phi: 0.0, ra, rb, c: a, r: 0.0, th: dy.atan2(dx), ch: (dx * dx + dy * dy).sqrt(),
            pts: Vec::with_capacity(24), lo: a, hi: b,
        }
    }
    fn bend(&mut self, z: &Bend) {
        let (a, b) = (self.a, self.b);
        let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
        let m = [(a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0];
        self.phi = z.phi;
        self.c = [m[0] + z.k * dy, m[1] - z.k * dx];
        self.r = self.ch * z.r;
        self.pts.clear();
        self.lo = [f64::INFINITY; 2];
        self.hi = [f64::NEG_INFINITY; 2];
        for (al, be) in z.al.iter().zip(&z.be) {
            let p = [m[0] + al * dx - be * dy, m[1] + al * dy + be * dx];
            for q in 0..2 {
                self.lo[q] = self.lo[q].min(p[q]);
                self.hi[q] = self.hi[q].max(p[q]);
            }
            self.pts.push(p);
        }
    }
    /// Is (x, y), a point of the circle, on the visible stretch of the arc?
    fn on(&self, x: f64, y: f64) -> bool {
        let (a, b) = (self.a, self.b);
        let d = |p: P| (x - p[0]) * (x - p[0]) + (y - p[1]) * (y - p[1]);
        ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])) * self.phi > 0.0
            && d(a) > self.ra * self.ra && d(b) > self.rb * self.rb
    }
    /// visible crossings with another arc: the circles' two intersections, kept
    /// when on both arcs and outside the end nodes
    fn cross(&self, o: &Arc) -> f64 {
        let (dx, dy) = (o.c[0] - self.c[0], o.c[1] - self.c[1]);
        let d2 = (dx * dx + dy * dy).max(1e-9);
        let k = (self.r * self.r - o.r * o.r + d2) / (2.0 * d2);
        let h2 = self.r * self.r / d2 - k * k;
        if h2 <= 0.0 {
            return 0.0;
        }
        let h = h2.sqrt();
        let (mx, my) = (self.c[0] + k * dx, self.c[1] + k * dy);
        [1.0, -1.0].iter().filter(|s| {
            let (x, y) = (mx - *s * h * dy, my + *s * h * dx);
            self.on(x, y) && o.on(x, y)
        }).count() as f64
    }
    /// does it run through a box around (x, y)? Near the valve a link may be over its `pipe`.
    fn hits(&self, x: f64, y: f64, hw: f64, hh: f64, pipe: bool) -> bool {
        if self.lo[0] >= x + hw || self.hi[0] <= x - hw || self.lo[1] >= y + hh || self.hi[1] <= y - hh {
            return false;
        }
        self.pts.iter().any(|p| {
            let near = |e: P| (p[0] - e[0]) * (p[0] - e[0]) + (p[1] - e[1]) * (p[1] - e[1]) < 0.13;
            (p[0] - x).abs() < hw && (p[1] - y).abs() < hh && !(pipe && (near(self.a) || near(self.b)))
        })
    }
    /// its direction out of its start (0) or its end (1)
    fn off(&self, end: usize, phi: f64) -> f64 {
        self.th + if end == 0 { phi } else { PI - phi }
    }
}

/// A link's end at a node: angle, node, and whether an arrow comes in there.
type End = (f64, usize, bool);

#[derive(Clone)]
struct State {
    e: f64,
    x: Vec<P>,
    phi: Vec<f64>,
    sgn: Vec<f64>,
    bdx: Vec<f64>,
    bdy: Vec<f64>,
}

struct Tuner<'m> {
    m: &'m Model,
    s: State,
    links: Vec<Arc>,
    arcs: &'m [Bend],
    last: bool,
}

// Two shortcuts the weights were set with, kept because doing without them drew
// worse (174 crossings against 152 over 30 published models): whole states are
// judged on how round their loops are but single moves are not, and links crowd
// a node by their direction at one common bend rather than each at its own.
impl<'m> Tuner<'m> {
    fn new(m: &'m Model, s: State, arcs: &'m [Bend], last: bool) -> Tuner<'m> {
        let mut z = Tuner { m, s, links: vec![], arcs, last };
        z.links = (0..m.nl).map(|i| z.link(i)).collect();
        z
    }
    fn link(&self, i: usize) -> Arc {
        let (m, f, t) = (self.m, self.m.f[i], self.m.t[i]);
        let mut a = Arc::new(self.s.x[f], self.s.x[t], m.rad[f], m.rad[t]);
        match self.arcs.iter().find(|z| z.phi == self.s.phi[i]) {
            Some(z) => a.bend(z),
            None => a.bend(&Bend::new(self.s.phi[i], 8)),
        }
        a
    }
    fn box_at(&self, b: usize) -> P {
        let x = self.s.x[self.m.at[b]];
        [x[0] + self.s.bdx[b], x[1] + self.s.bdy[b]]
    }
    /// weight of the boxes `b` (centres `c`) link i runs through
    fn hits(&self, a: &Arc, i: usize, bs: &[(usize, P)]) -> f64 {
        let m = self.m;
        bs.iter().filter(|(b, c)| {
            a.hits(c[0], c[1], m.hw[*b] + 0.05, m.hh[*b] + 0.05, m.pipe[*b])
                && !(m.body[*b] && (m.at[*b] == m.f[i] || m.at[*b] == m.t[i]))
        }).map(|(b, _)| m.weight(*b)).sum()
    }
    /// what a link costs by itself: length, bend, showing at all
    fn own_cost(&self, a: &Arc, i: usize) -> f64 {
        let (m, fr, to, ph) = (self.m, self.m.f[i], self.m.t[i], a.phi);
        let ch = a.ch + 1e-6;
        let l = ch * ph.abs() / ph.abs().sin();
        let (ux, uy) = ((a.b[0] - a.a[0]).abs() / ch, (a.b[1] - a.a[1]).abs() / ch);
        let vis = ch - m.edge(fr, ux, uy) - m.edge(to, ux, uy);
        // into (and out of) a valve beside its tap, not over it, and not up through its name
        let over = |a: f64, on: bool| if on { (1.0 - wrap(a).abs() / 0.5).max(0.0) } else { 0.0 };
        let tap = over(a.th - ph + PI / 2.0, m.flow[to]) + over(a.th + ph - PI / 2.0, m.flow[fr]);
        let up = if m.flow[to] && a.a[1] < a.b[1] - 0.4 { 1.0 } else { 0.0 };
        let left = if ph < 0.0 { m.onc[i] } else { 0.0 };
        3.0 * tap + 1.2 * up + LEN * l / 1.8 + PULL * (l * l) + SHORT * (1.0 - vis).max(0.0) + PHI * (ph.abs() - 0.6).abs() + LEFT * left
    }
    /// A link's end against others at its node; one link out where another
    /// comes in reads as a two-headed arrow.
    fn crowd(&self, (a, v, i): End, ends: &[End]) -> f64 {
        let mut s = 0.0;
        for (b, w, j) in ends {
            if *w == v {
                s += (1.0 - wrap(a - b).abs() / 0.55).max(0.0) * if *j == i { 1.0 } else { 2.5 };
            }
        }
        ANG * s
    }
    /// where the links of stocks to their own valves come in (`tuned_route()`)
    fn own_ends(&self) -> impl Iterator<Item = End> + '_ {
        self.m.own.iter().map(|(v, s)| (if s * self.s.sgn[self.m.u[*v]] > 0.0 { 0.6 } else { PI - 0.6 }, *v, true))
    }
    /// ends of the links `of`, starts first, then `own_ends()`
    fn ends(&self, of: &[usize]) -> Vec<End> {
        let phi = of.first().map_or(0.0, |i| self.s.phi[*i]);
        let e = |k: usize| of.iter().map(move |i| (self.links[*i].off(k, phi), if k == 0 { self.m.f[*i] } else { self.m.t[*i] }, k == 1));
        e(0).chain(e(1)).chain(self.own_ends()).collect()
    }
    fn feed(&self, x: &dyn Fn(usize) -> P) -> f64 {
        self.m.feed.iter().map(|z| {
            let (a, b, c) = (x(z[0]), x(z[1]), x(z[2]));
            FEED * (1.0 - (b[0] - a[0])).max(0.0) + ROW * (b[1] - a[1]).abs().min(3.0) + if c[0] > a[0] { 3.0 } else { 0.0 }
        }).sum()
    }
    fn total(&self) -> f64 {
        let m = self.m;
        let bs: Vec<(usize, P)> = (0..m.nb).map(|b| (b, self.box_at(b))).collect();
        let mut over = 0.0;
        for (j, q) in &bs {
            for (i, p) in &bs[..*j] {
                let d = (m.hw[*i] + m.hw[*j] + 0.1 - (p[0] - q[0]).abs()).min(m.hh[*i] + m.hh[*j] + 0.1 - (p[1] - q[1]).abs());
                let same = m.u[m.at[*i]] == m.u[m.at[*j]] && !(m.lab[*i] || m.lab[*j]);
                if d > 0.0 && !same && m.at[*i] != m.at[*j] {
                    over += OVER + DEPTH * d;
                }
            }
        }
        let (mut cross, mut hit, mut own) = (0.0, 0.0, 0.0);
        for (i, a) in self.links.iter().enumerate() {
            cross += self.links[i + 1..].iter().map(|b| a.cross(b)).sum::<f64>();
            hit += self.hits(a, i, &bs);
            own += self.own_cost(a, i);
        }
        let ends = self.ends(&(0..m.nl).collect::<Vec<_>>());
        let (e, o) = ends.split_at(2 * m.nl);
        let ang = (e.iter().map(|z| self.crowd(*z, e)).sum::<f64>() - ANG * e.len() as f64) / 2.0
            + e.iter().map(|z| self.crowd(*z, o)).sum::<f64>();
        let cyc = m.cyc.iter().map(|z| z.w * roundness(z, &|i| self.s.x[i])).sum::<f64>();
        let ext = bs.iter().fold(EMPTY, |e, (b, p)| grow(e, *p, m.hw[*b], m.hh[*b]));
        over + CROSS * cross + hit + own + ang - CYC * cyc + page(ext) + self.feed(&|i| self.s.x[i])
    }
    /// each link, longest first, to its best bend
    fn rebend(&mut self, tab: &[Bend]) {
        let m = self.m;
        let bs: Vec<(usize, P)> = (0..m.nb).map(|b| (b, self.box_at(b))).collect();
        let d2 = |i: usize| {
            let (a, b) = (self.s.x[m.f[i]], self.s.x[m.t[i]]);
            (a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1])
        };
        let mut order: Vec<usize> = (0..m.nl).collect();
        order.sort_by(|i, j| d2(*j).total_cmp(&d2(*i)));
        for i in order {
            let o: Vec<usize> = (0..m.nl).filter(|j| *j != i).collect();
            let ends = self.ends(&o);
            let mut a = self.links[i].clone();
            let mut best = (f64::INFINITY, self.s.phi[i]);
            for z in tab {
                a.bend(z);
                let mut e = self.hits(&a, i, &bs) + self.own_cost(&a, i);
                if !o.is_empty() {
                    e = e + CROSS * o.iter().map(|j| a.cross(&self.links[*j])).sum::<f64>()
                        + (self.crowd((a.off(0, tab[0].phi), m.f[i], false), &ends) + self.crowd((a.off(1, tab[0].phi), m.t[i], true), &ends));
                }
                if e < best.0 {
                    best = (e, z.phi);
                }
            }
            self.s.phi[i] = best.1;
            self.links[i] = self.link(i);
        }
    }
    /// each name to its cheapest side
    fn relabel(&mut self) {
        let m = self.m;
        let fine: Vec<Arc> = (0..m.nl).map(|i| {
            let mut a = self.links[i].clone();
            a.bend(&Bend::new(a.phi, 24));
            a
        }).collect();
        for b in (0..m.nb).filter(|b| !m.slots[*b].is_empty()) {
            let at = self.s.x[m.at[b]];
            let others: Vec<(usize, P)> = (0..m.nb).filter(|o| m.at[*o] != m.at[b]).map(|o| (o, self.box_at(o))).collect();
            let mut best = (f64::INFINITY, [0.0; 3]);
            for s in &m.slots[b] {
                let c = [at[0] + s[0], at[1] + s[1]];
                let mut e = 0.0;
                for (o, p) in &others {
                    let d = (-(c[0] - p[0]).abs() + (m.hw[*o] + m.hw[b] + 0.1)).min(-(c[1] - p[1]).abs() + (m.hh[*o] + m.hh[b] + 0.08));
                    if d > 0.0 {
                        e += OVER + DEPTH * d;
                    }
                }
                e += s[2];
                e += HITLAB * fine.iter().filter(|a| a.hits(c[0], c[1], m.hw[b] + 0.06, m.hh[b] + 0.05, false)).count() as f64;
                if m.circ[m.at[b]] {      // in the widest gap between its links
                    let ends = (0..m.nl).filter(|i| m.f[*i] == m.at[b]).map(|i| fine[i].off(0, self.s.phi[0]))
                        .chain((0..m.nl).filter(|i| m.t[*i] == m.at[b]).map(|i| fine[i].off(1, self.s.phi[0])));
                    let gap = ends.map(|a| wrap(s[1].atan2(s[0]) - a).abs()).fold(f64::INFINITY, f64::min);
                    if gap.is_finite() {
                        e -= 0.8 * gap;
                    }
                }
                if e < best.0 {
                    best = (e, *s);
                }
            }
            self.s.bdx[b] = best.1[0];
            self.s.bdy[b] = best.1[1];
        }
    }

    /// One move of unit `j` with what travels with it: a dozen candidates scored
    /// at once, one of them (staying put included) drawn at temperature `tt`.
    fn hop(&mut self, j: usize, tt: f64, rng: &mut Rng) {
        let m = self.m;
        let leaf = m.root[j] != j;
        let goes: Vec<bool> = (0..m.nu).map(|k| k == j || m.root[k] == j).collect();
        let ex: Vec<usize> = (0..m.nl).filter(|i| goes[m.u[m.f[*i]]] != goes[m.u[m.t[*i]]]).collect();
        if ex.is_empty() && !leaf {
            return;
        }
        let gi: Vec<bool> = m.u.iter().map(|u| goes[*u]).collect();
        let a = m.u.iter().position(|u| *u == j).unwrap();
        let x = |i: usize| self.s.x[i];
        // candidates: shift, mirror
        let sc = 0.25 + tt * 0.45;
        let mut c: Vec<(f64, f64, bool)> = vec![(0.0, 0.0, false)];
        let dx: Vec<f64> = (0..9).map(|_| sc * rng.norm()).collect();
        c.extend(dx.into_iter().map(|d| (d, sc * rng.norm(), false)));
        let (inn, out): (Vec<usize>, Vec<usize>) =
            ex.iter().map(|i| if gi[m.f[*i]] { (m.f[*i], m.t[*i]) } else { (m.t[*i], m.f[*i]) }).unzip();
        if leaf {     // round what it sets; in the end, a thorough look
            let v = out[0];
            let (q, far): (usize, &[f64]) = if self.last { (72, &[0.75, 1.1, 1.6]) } else { (12, &[0.75, 1.1]) };
            let th0 = rng.unif();
            c.truncate(6);
            for i in 0..q {
                let th = th0 + (i + 1) as f64 / q as f64 * 2.0 * PI;
                let (ux, uy) = (th.cos().abs(), th.sin().abs());
                let r = m.edge(v, ux, uy) + m.edge(inn[0], ux, uy) + far[i % far.len()];
                c.push((x(v)[0] + r * th.cos() - x(a)[0], x(v)[1] + r * th.sin() - x(a)[1], false));
            }
        } else {      // on a line with a neighbour; the middle of the neighbours
            let few = || inn.iter().zip(&out).take(3);
            c.extend(few().map(|(i, o)| (0.0, x(*o)[1] - x(*i)[1], false)));
            c.extend(few().map(|(i, o)| (x(*o)[0] - x(*i)[0], 0.0, false)));
            let mean = |v: &[usize], k: usize| v.iter().map(|i| x(*i)[k]).sum::<f64>() / v.len() as f64;
            c.push(((mean(&out, 0) - mean(&inn, 0)) * 0.5, (mean(&out, 1) - mean(&inn, 1)) * 0.5, false));
            if m.flip[j] {
                c.push((0.0, 0.0, true));
                for i in 1..4 {
                    c.push((c[i].0, c[i].1, true));
                }
            }
        }
        let ax = x(a)[0];
        let mv = |p: P, k: &(f64, f64, bool)| [if k.2 { 2.0 * ax - p[0] } else { p[0] } + k.0, p[1] + k.1];
        let (mine, rest): (Vec<_>, Vec<_>) = (0..m.nb).map(|b| (b, self.box_at(b))).partition(|(b, _)| gi[m.at[*b]]);
        let oth: Vec<usize> = (0..m.nl).filter(|i| !ex.contains(i)).collect();
        let ends: Vec<End> = if oth.is_empty() { vec![] } else {
            self.ends(&oth).into_iter().filter(|e| ex.iter().any(|i| e.1 == m.f[*i] || e.1 == m.t[*i])).collect()
        };
        let through: Vec<usize> = oth.iter().copied().filter(|i| !(gi[m.f[*i]] && gi[m.t[*i]])).collect();
        let ext = rest.iter().fold(EMPTY, |e, (b, p)| grow(e, *p, m.hw[*b], m.hh[*b]));
        let feeds = m.feed.iter().any(|z| z.iter().any(|i| gi[*i]));

        let mut es = Vec::with_capacity(c.len());
        let mut bends = Vec::with_capacity(c.len() * ex.len());
        for k in &c {
            let boxes: Vec<(usize, P)> = mine.iter().map(|(b, p)| (*b, mv(*p, k))).collect();
            // boxes on boxes
            let mut e = 0.0;
            for (b, p) in &boxes {
                let mut s = 0.0;
                for (o, q) in &rest {
                    let d = (m.hw[*b] + m.hw[*o] + 0.1 - (p[0] - q[0]).abs()).min(m.hh[*b] + m.hh[*o] + 0.1 - (p[1] - q[1]).abs());
                    if d > 0.0 {
                        s += OVER + DEPTH * d;
                    }
                }
                e += s;
            }
            // its links, each at its best bend
            let mut sum = 0.0;
            for i in &ex {
                let (f, t) = (m.f[*i], m.t[*i]);
                let (p, q) = if gi[f] { (mv(x(f), k), x(t)) } else { (x(f), mv(x(t), k)) };
                let mut arc = Arc::new(p, q, m.rad[f], m.rad[t]);
                let mut best = (f64::INFINITY, 0);
                for (z, bend) in self.arcs.iter().enumerate() {
                    arc.bend(bend);
                    let mut v = self.own_cost(&arc, *i) + self.hits(&arc, *i, &rest) + self.hits(&arc, *i, &boxes);
                    if v >= best.0 {
                        continue;      // the rest only adds
                    }
                    if !oth.is_empty() {
                        v += CROSS * oth.iter().map(|j| arc.cross(&self.links[*j])).sum::<f64>();
                        v = v + self.crowd((arc.off(0, ARC_PHI[0]), f, false), &ends) + self.crowd((arc.off(1, ARC_PHI[0]), t, true), &ends);
                    }
                    if v < best.0 {
                        best = (v, z);
                    }
                }
                sum += best.0;
                bends.push(best.1);
            }
            if !ex.is_empty() {
                e += sum;
            }
            // the other links through its boxes
            let mut hit = 0.0;
            for i in &through {
                for (b, p) in &boxes {
                    if self.links[*i].hits(p[0], p[1], m.hw[*b] + 0.05, m.hh[*b] + 0.05, false) {
                        hit += m.weight(*b);
                    }
                }
            }
            e += hit;
            let at = |i: usize| if gi[i] { mv(x(i), k) } else { x(i) };
            // loops as they are now: the same for every candidate, but its rounding
            // settles ties, so dropping it redraws some diagrams
            for z in m.cyc.iter().filter(|z| z.n.iter().any(|i| gi[*i])) {
                e -= CYC * z.w * roundness(z, &x);
            }
            if !rest.is_empty() {
                e += page(boxes.iter().fold(ext, |e, (b, p)| grow(e, *p, m.hw[*b], m.hh[*b])));
            }
            if feeds {
                e += self.feed(&at);
            }
            es.push(e);
        }
        let k = if tt < 0.02 {
            (0..es.len()).fold(0, |b, i| if es[i] < es[b] - if b == 0 { 1e-6 } else { 0.0 } { i } else { b })
        } else {
            let lo = es.iter().copied().fold(f64::INFINITY, f64::min);
            rng.pick(es.iter().map(|e| (-(e - lo) / tt.max(1e-3)).exp()).collect())
        };
        if k > 0 {
            let z = c[k];
            for i in (0..m.n).filter(|i| gi[*i]) {
                let p = self.s.x[i];
                self.s.x[i] = [if z.2 { 2.0 * ax - p[0] } else { p[0] } + z.0, p[1] + z.1];
            }
            if z.2 {
                for (b, _) in &mine {
                    self.s.bdx[*b] = -self.s.bdx[*b];
                }
                for g in (0..m.nu).filter(|g| goes[*g]) {
                    self.s.sgn[g] = -self.s.sgn[g];
                }
            }
        }
        for (i, b) in ex.iter().zip(&bends[k * ex.len()..]) {
            self.s.phi[*i] = ARC_PHI[*b];
        }
        for i in (0..m.nl).filter(|i| gi[m.f[*i]] || gi[m.t[*i]]) {
            self.links[i] = self.link(i);
        }
    }
}

/// left, right, bottom, top
type Ext = [f64; 4];
const EMPTY: Ext = [f64::INFINITY, f64::NEG_INFINITY, f64::INFINITY, f64::NEG_INFINITY];
fn grow(e: Ext, p: P, hw: f64, hh: f64) -> Ext {
    [e[0].min(p[0] - hw), e[1].max(p[0] + hw), e[2].min(p[1] - hh), e[3].max(p[1] + hh)]
}
/// size and shape of the drawing; a small one may be any shape
fn page(e: Ext) -> f64 {
    let (w, h) = (e[1] - e[0], e[3] - e[2]);
    let r = w / h;
    BOX * (w + h) + if w.max(h) > 10.0 { ASP * ((r - 1.5).max(0.0) + (0.8 - r).max(0.0)) } else { 0.0 }
}
/// how round a loop is drawn: 1 a circle, clockwise positive (either way round if not a main one)
fn roundness(z: &Cyc, x: &dyn Fn(usize) -> P) -> f64 {
    let (mut a, mut p) = (0.0, 0.0);
    for (i, n) in z.n.iter().enumerate() {
        let (q, r) = (x(*n), x(z.n[(i + 1) % z.n.len()]));
        a += r[0] * q[1] - q[0] * r[1];
        p += ((r[0] - q[0]) * (r[0] - q[0]) + (r[1] - q[1]) * (r[1] - q[1])).sqrt();
    }
    let p = p.max(1e-6);
    let q = 4.0 * PI * (a / 2.0) / (p * p);
    if z.main { q } else { q.abs() }
}

/// Temperature of sweep `s` of `n` (from 0); the last two only go downhill.
fn heat(s: usize, n: usize, t0: f64) -> f64 {
    if s + 2 >= n { 0.0 } else { let q = 1.0 - s as f64 / (n as f64 - 1.0); t0 * (q * q) }
}

/// Move `rng` past what one `tune()` draws, without the work: how much that is
/// depends on the diagram's structure alone.
fn skip(m: &Model, sweeps: usize, t0: f64, rng: &mut Rng) {
    let draws: Vec<usize> = (0..m.nu).map(|j| {
        let goes = |k: usize| k == j || m.root[k] == j;
        if m.root[j] != j { 37 } else if (0..m.nl).any(|i| goes(m.u[m.f[i]]) != goes(m.u[m.t[i]])) { 36 } else { 0 }
    }).collect();
    for s in 0..sweeps {
        let hot = heat(s, sweeps, t0) >= 0.02;
        for j in rng.perm(m.nu) {
            rng.skip(draws[j] + (hot && draws[j] > 0) as usize);
        }
    }
}

/// `sweeps` rounds of moves from `s`: a fresh start (`s.e` is NaN) or an earlier
/// result to go on from, never to end worse than.
fn tune(m: &Model, s: State, sweeps: usize, t0: f64, last: bool, mut rng: Rng) -> State {
    let fresh = s.e.is_nan();
    let arcs: Vec<Bend> = ARC_PHI.iter().map(|p| Bend::new(*p, 8)).collect();
    let mut best = s.clone();
    let mut z = Tuner::new(m, s, &arcs, last);
    if fresh {
        best.e = f64::INFINITY;
        z.relabel();
        z.rebend(&arcs);
    }
    for s in 0..sweeps {
        let tt = heat(s, sweeps, t0);
        for j in rng.perm(m.nu) {
            z.hop(j, tt, &mut rng);
        }
        z.relabel();
        z.rebend(&arcs);
        z.s.e = z.total();
        if z.s.e < best.e {
            best = z.s.clone();
        }
    }
    if last {      // finer bends, checked at more points
        let e = best.e;
        let tab: Vec<Bend> = [1.0, -1.0].iter().flat_map(|s| (0..9).map(move |i| Bend::new(s * (0.15 + 0.15 * i as f64), 24))).collect();
        let mut z = Tuner::new(m, best, &arcs, true);
        for _ in 0..2 {
            z.rebend(&tab);
            z.relabel();
        }
        best = z.s;
        best.e = e;
    }
    best
}

/// `m`: `with_loop()`'s model; `starts`: list(x, y, sgn) each; `runs`, `sweeps`:
/// how many runs of how many rounds, then how many of the best go on; the best
/// `runs[2]` of those come back, best first.
#[no_mangle]
pub extern "C" fn td_tune(m: SEXP, starts: SEXP, runs: SEXP, sweeps: SEXP, t0: SEXP) -> SEXP {
    r::guard(|| {
        let m = &Model::new(m);
        let (runs, sweeps, t0) = (r::nums(runs).unwrap(), r::nums(sweeps).unwrap(), r::nums(t0).unwrap()[0]);
        let starts: Vec<State> = (0..r::len(starts)).map(|i| {
            let l = List::new(r::elt(starts, i));
            let sgn = l.num("sgn");
            let bdx = (0..m.nb).map(|b| m.dx[b] * if m.lab[b] { 1.0 } else { sgn[m.u[m.at[b]]] }).collect();
            State {
                e: f64::NAN, x: l.num("x").iter().zip(l.num("y")).map(|(x, y)| [*x, y]).collect(),
                phi: vec![0.45; m.nl], sgn, bdx, bdy: m.dy.clone(),
            }
        }).collect();
        let mut rng = Rng::new(1);
        let mut round = |from: Vec<State>, n: usize, t0: f64| {
            let jobs: Vec<_> = from.into_iter().map(|s| {
                let mine = rng.clone();
                skip(m, n, t0, &mut rng);
                (s, mine)
            }).collect();
            let mut out = parallel(jobs, |(s, r), stop| {
                if stop.load(std::sync::atomic::Ordering::Relaxed) { s } else { tune(m, s, n, t0, false, r) }
            })?;
            out.sort_by(|a, b| a.e.total_cmp(&b.e));
            Some(out)
        };
        // many short cool runs find better layouts than a few long hot ones; the best go on
        let first = (0..runs[0] as usize).map(|i| starts[i % starts.len()].clone()).collect();
        let Some(mut a) = round(first, sweeps[0] as usize, t0) else { return Out::Str("interrupted".into()) };
        a.truncate(runs[1] as usize);
        let Some(mut a) = round(a, sweeps[1] as usize, t0 / 2.0) else { return Out::Str("interrupted".into()) };
        a.truncate(runs[2] as usize);
        let Some(a) = parallel(a, |s, _| tune(m, s, 4, 0.0, true, rng.clone())) else { return Out::Str("interrupted".into()) };
        Out::List(a.into_iter().map(|s| Out::Named(vec![
            ("x", Out::Num(s.x.iter().map(|p| p[0]).collect())),
            ("y", Out::Num(s.x.iter().map(|p| p[1]).collect())),
            ("phi", Out::Num(s.phi)), ("sgn", Out::Num(s.sgn)),
            ("Bdx", Out::Num(s.bdx)), ("Bdy", Out::Num(s.bdy)), ("e", Out::Num(vec![s.e])),
        ])).collect())
    })
}
