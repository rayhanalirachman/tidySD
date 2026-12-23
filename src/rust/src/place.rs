//! The inner loops of `place_sfd()` and `layout_cld()` (R/diagram-render.R).
use crate::r::{self, Out, SEXP};
use crate::val::fma;

fn num(x: SEXP) -> Vec<f64> {
    r::nums(x).expect("not numeric")
}
fn idx(x: SEXP) -> Vec<usize> {
    num(x).iter().map(|v| *v as usize - 1).collect()
}

/// Stress majorisation (SMACOF), each unit moved rigidly. `p`: unit positions
/// (nu x 2); `off`: offsets of the n nodes in their units `u`; `w`, `dl`: weights
/// and wanted distances (n x n); units not `free` stay.
#[no_mangle]
pub extern "C" fn td_stress(p: SEXP, off: SEXP, u: SEXP, w: SEXP, dl: SEXP, free: SEXP, iters: SEXP) -> SEXP {
    r::guard(|| {
        let (mut p, o, u, w, dl) = (num(p), num(off), idx(u), num(w), num(dl));
        let (free, iters) = (num(free), num(iters)[0] as usize);
        let (n, nu) = (u.len(), free.len());
        let wd: Vec<f64> = w.iter().zip(&dl).map(|(w, d)| w * d).collect();
        let mut sw = vec![0.0; n];
        w.iter().enumerate().for_each(|(k, w)| sw[k % n] += w);
        let mut den = vec![0.0; nu];
        (0..n).for_each(|i| den[u[i]] += sw[i]);
        for _ in 0..if free.contains(&1.0) { iters } else { 0 } {
            let x: Vec<f64> = (0..2 * n).map(|k| p[u[k % n] + k / n * nu] + o[k]).collect();
            let (x, y) = x.split_at(n);
            let (mut wx, mut wy, mut bx, mut by) = (vec![0.0; n], vec![0.0; n], vec![0.0; n], vec![0.0; n]);
            for j in 0..n {
                for i in 0..n {
                    let (k, dx, dy) = (i + j * n, x[i] - x[j], y[i] - y[j]);
                    let d = (dx * dx + dy * dy).sqrt().max(1e-3);
                    wx[i] = fma(x[j], w[k], wx[i]);
                    wy[i] = fma(y[j], w[k], wy[i]);
                    bx[i] += wd[k] * dx / d;
                    by[i] += wd[k] * dy / d;
                }
            }
            let mut t = vec![0.0; 2 * nu];
            for i in 0..n {
                t[u[i]] += wx[i] + bx[i] - sw[i] * o[i];
                t[u[i] + nu] += wy[i] + by[i] - sw[i] * o[i + n];
            }
            for k in (0..2 * nu).filter(|k| free[k % nu] == 1.0) {
                p[k] = t[k] / den[k % nu];
            }
        }
        Out::Mat(p, nu)
    })
}

/// Pushes overlapping units apart along the axis they overlap least on. `bb`:
/// left, right, bottom, top of each from its anchor; a heavy one moves less.
#[no_mangle]
pub extern "C" fn td_spread(p: SEXP, bb: SEXP, mass: SEXP) -> SEXP {
    r::guard(|| {
        let (mut p, bb, mass) = (num(p), num(bb), num(mass));
        let n = mass.len();
        let over = |p: &[f64], a: usize, b: usize, ax: usize| {
            let (lo, hi) = (2 * ax * n, (2 * ax + 1) * n);
            let (pa, pb) = (p[a + ax * n], p[b + ax * n]);
            (pa + bb[a + hi]).min(pb + bb[b + hi]) - (pa + bb[a + lo]).max(pb + bb[b + lo])
        };
        for _ in 0..300 {
            let q = p.clone();
            let hit: Vec<(usize, usize)> = (0..n).flat_map(|b| (0..b).map(move |a| (a, b)))
                .filter(|(a, b)| over(&q, *a, *b, 0) > 0.0 && over(&q, *a, *b, 1) > 0.0).collect();
            if hit.is_empty() {
                break;
            }
            for (a, b) in hit {
                let ov = [over(&p, a, b, 0), over(&p, a, b, 1)];
                if ov[0] <= 0.0 || ov[1] <= 0.0 {
                    continue;
                }
                let ax = (ov[1] < ov[0]) as usize;
                let c = |i: usize| p[i + ax * n] + (bb[i + 2 * ax * n] + bb[i + (2 * ax + 1) * n]) / 2.0;
                let s = if c(b) < c(a) { -1.0 } else { 1.0 };
                let m = (ov[ax] + 0.01) / (mass[a] + mass[b]);
                p[a + ax * n] -= s * m * mass[b];
                p[b + ax * n] += s * m * mass[a];
            }
        }
        Out::Mat(p, n)
    })
}

/// find_cycles(): cycles of the graph `from` -> `to` (ids), each from its
/// smallest node, at most `max`.
/// shortcut: exhaustive search, capped at `max`; Johnson's algorithm if models get dense
#[no_mangle]
pub extern "C" fn td_cycles(from: SEXP, to: SEXP, max: SEXP) -> SEXP {
    r::guard(|| {
        let (from, to, max) = (idx(from), idx(to), num(max)[0] as usize);
        let n = from.iter().chain(&to).max().map_or(0, |m| m + 1);
        let mut adj = vec![vec![]; n];
        from.iter().zip(&to).for_each(|(a, b)| adj[*a].push(*b));
        let mut out = vec![];
        for s in 0..n {
            let mut stack = vec![vec![s]];
            while out.len() < max {
                let Some(top) = stack.pop() else { break };
                for x in &adj[*top.last().unwrap()] {
                    if *x == s {
                        out.push(Out::Int(top.iter().map(|i| *i as i32 + 1).collect()));
                    } else if *x > s && !top.contains(x) {
                        stack.push(top.iter().copied().chain([*x]).collect());
                    }
                }
            }
        }
        Out::List(out)
    })
}

/// What `n` nodes in a circle cost, node i at place `at[i]`: crossings of the
/// chords, then how far round they go.
fn circle_cost(at: &[usize], ed: &[(usize, usize)]) -> f64 {
    let n = at.len();
    let ab: Vec<(usize, usize)> = ed.iter().map(|(i, j)| (at[*i].min(at[*j]), at[*i].max(at[*j]))).collect();
    let mut cross = 0;
    for (e, (a, b)) in ab.iter().enumerate() {
        cross += ab[..e].iter().filter(|(c, d)| (c > a && c < b) != (d > a && d < b) && c != a && c != b && d != a && d != b).count();
    }
    10.0 * cross as f64 + ab.iter().map(|(a, b)| (b - a).min(n - (b - a))).sum::<usize>() as f64
}

/// untangle(): an order round the circle with fewer crossings, by swapping
/// pairs while that helps. `from`, `to`: places in the order given.
/// shortcut: a hill climb, O(n^2 E^2) a pass; a real layout if loop diagrams pass 100 variables
#[no_mangle]
pub extern "C" fn td_untangle(n: SEXP, from: SEXP, to: SEXP) -> SEXP {
    r::guard(|| {
        let n = num(n)[0] as usize;
        let ed: Vec<(usize, usize)> = idx(from).into_iter().zip(idx(to)).collect();
        let (mut ord, mut at): (Vec<usize>, Vec<usize>) = ((0..n).collect(), (0..n).collect());
        let mut best = circle_cost(&at, &ed);
        let mut better = true;
        while better && !r::interrupted() {
            better = false;
            for i in 0..n {
                for j in i + 1..n {
                    at.swap(ord[i], ord[j]);
                    let c = circle_cost(&at, &ed);
                    if c < best - 1e-9 {
                        ord.swap(i, j);
                        best = c;
                        better = true;
                    } else {
                        at.swap(ord[i], ord[j]);
                    }
                }
            }
        }
        Out::Int(ord.iter().map(|i| *i as i32 + 1).collect())
    })
}
