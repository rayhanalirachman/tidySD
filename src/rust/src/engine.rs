//! Running a bound model: initial values, Euler and RK4 steps, and the
//! derivatives handed to deSolve. Follows `sd_run_r()` (R/engine.R) line by line.
use crate::expr::{bin, compile, value, Env, Op, Queue, Scope, E};
use crate::par::parallel;
use crate::r::{self, Guard, List, Out, SEXP};
use crate::val::{vec, zip, Fall, Res, Table, Val, NA};
use std::cell::Cell;
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use Val::*;

/// One step of the initialisation.
enum Init {
    Stock(usize, E),
    Node(usize, E, Option<usize>),
}

pub struct Model {
    names: Vec<String>,
    base: Vec<Val>,
    tables: Vec<Table>,
    /// slots of the stocks, whether each is kept non-negative, its derivative
    stocks: Vec<usize>,
    nonneg: Vec<bool>,
    deriv: Vec<E>,
    nodes: Vec<(usize, E)>,
    init: Vec<Init>,
    /// the node each queue takes in
    feeds: Vec<usize>,
    out: Vec<usize>,
    t: usize,
    dt: f64,
}

pub struct Grid {
    start: f64,
    nsteps: usize,
    save: Vec<usize>,
    euler: bool,
}

fn table(x: SEXP) -> Table {
    let l = List::new(x);
    Table { x: l.num("x"), y: l.num("y"), linear: l.one("linear") == 1.0, beyond: l.one("beyond") as u8 }
}

impl Model {
    /// `None` when an equation needs R itself.
    pub fn new(x: SEXP) -> Option<Model> {
        let l = List::new(x);
        let mut sc = Scope::default();
        let (mut names, mut base) = (vec![], vec![]);
        let slot = |sc: &mut Scope, names: &mut Vec<String>, base: &mut Vec<Val>, nm: &str, v: Val| {
            let i = *sc.slot.entry(nm.to_string()).or_insert_with(|| {
                names.push(nm.to_string());
                base.push(Unset);
                base.len() - 1
            });
            base[i] = v;
            i
        };
        slot(&mut sc, &mut names, &mut base, "pi", N(std::f64::consts::PI));
        for (nm, v) in l.items("constants") {
            slot(&mut sc, &mut names, &mut base, &nm, value(v).unwrap_or(Unset));
        }
        let (stock_names, nodes) = (l.str("stocks"), l.items("nodes"));
        if stock_names.iter().chain(nodes.iter().map(|z| &z.0)).any(|n| matches!(n.as_str(), "t" | "dt" | "pi")) {
            return None;
        }
        let dt = l.one("dt");
        slot(&mut sc, &mut names, &mut base, "dt", N(dt));
        let t = slot(&mut sc, &mut names, &mut base, "t", N(f64::NAN));
        let stocks: Vec<usize> = stock_names.iter().map(|n| slot(&mut sc, &mut names, &mut base, n, Unset)).collect();
        for (n, _) in &nodes {
            slot(&mut sc, &mut names, &mut base, n, Unset);
        }
        let mut tables = vec![];
        for (n, v) in l.items("tables") {
            sc.table.insert(n, tables.len());
            tables.push(table(v));
        }
        let queues = l.str("queues");
        for (i, q) in queues.iter().enumerate() {
            sc.queue.insert(q.clone(), i);
        }
        let find = |v: Vec<(String, SEXP)>, n: &str| v.into_iter().find(|z| z.0 == n).map(|z| z.1);
        let mut plan = vec![];
        for n in l.str("init_order") {
            plan.push(if let Some(s) = n.strip_prefix("init:") {
                Init::Stock(stock_names.iter().position(|z| z == s)?, compile(find(l.items("init"), s)?, &sc)?)
            } else {
                let x = find(l.items("init_only"), &n).or_else(|| find(l.items("nodes"), &n))?;
                Init::Node(sc.slot[&n], compile(x, &sc)?, sc.queue.get(&n).copied())
            });
        }
        let order = l.str("eval_order");
        let nodes = order.iter().map(|n| Some((sc.slot[n], compile(find(l.items("nodes"), n)?, &sc)?)));
        let nodes = nodes.collect::<Option<Vec<_>>>()?;
        let deriv = l.items("deriv").iter().map(|z| compile(z.1, &sc)).collect::<Option<Vec<_>>>()?;
        let at = |v: Vec<String>| v.iter().map(|n| sc.slot.get(n).copied()).collect::<Option<Vec<_>>>();
        Some(Model {
            base, tables, stocks, nonneg: l.lgl("nonneg"), deriv, nodes, init: plan,
            feeds: at(l.str("feeds"))?, out: at(l.str("out"))?, t, dt, names,
        })
    }

    fn env(&self, set: &[(usize, Val)]) -> Env<'_> {
        let mut slots = self.base.clone();
        for (i, v) in set {
            slots[*i] = v.clone();
        }
        let queues = self.feeds.iter().map(|_| Queue { initial: N(0.0), buf: vec![] }).collect();
        Env { slots, queues, tables: &self.tables, dt: self.dt, nan: Cell::new(false) }
    }

    /// constants of one run as (slot, value)
    fn set(&self, x: SEXP) -> Option<Vec<(usize, Val)>> {
        r::names(x).iter().enumerate().map(|(i, n)| {
            Some((self.names.iter().position(|z| z == n)?, value(r::elt(x, i))?))
        }).collect()
    }

    fn start(&self, en: &mut Env, t0: f64) -> Res<Vec<Val>> {
        en.slots[self.t] = N(t0);
        let mut state = vec![Unset; self.stocks.len()];
        for s in &self.init {
            match s {
                Init::Stock(i, e) => {
                    let v = e.eval(en)?.plain();
                    state[*i] = v.clone();
                    en.slots[self.stocks[*i]] = v;
                }
                Init::Node(i, e, q) => {
                    let v = e.eval(en)?.drop1();
                    if let Some(q) = q {
                        en.queues[*q].initial = v.clone();
                    }
                    en.slots[*i] = v;
                }
            }
        }
        Ok(state)
    }

    fn all(&self, en: &mut Env, t: f64, state: &[Val]) -> Res<()> {
        en.slots[self.t] = N(t);
        for (i, v) in self.stocks.iter().zip(state) {
            en.slots[*i] = v.clone();
        }
        for (i, e) in &self.nodes {
            let v = e.eval(en)?;
            en.slots[*i] = v.drop1();
        }
        Ok(())
    }

    fn derivs(&self, en: &Env) -> Res<Vec<Val>> {
        self.deriv.iter().map(|e| Ok(e.eval(en)?.drop1())).collect()
    }

    fn clamp(&self, state: &mut [Val]) {
        for (v, nn) in state.iter_mut().zip(&self.nonneg) {
            if *nn && v.s().iter().any(|x| *x < 0.0) {
                *v = std::mem::replace(v, Unset).map(false, |x| if x < 0.0 { 0.0 } else { x });
            }
        }
    }

    /// One saved row of every output, `out` holding the variables' blocks of
    /// `ns` rows one after the other.
    fn record(&self, en: &Env, lens: &[usize], row: usize, ns: usize, out: &mut [f64]) -> Res<()> {
        let mut at = row;
        for (i, len) in self.out.iter().zip(lens) {
            let v = en.slots[*i].s();
            if v.is_empty() {
                return Err(Fall);
            }
            for j in 0..*len {
                out[at] = v[j % v.len()];
                at += ns;
            }
        }
        Ok(())
    }
    fn lens(&self, en: &Env) -> Vec<usize> {
        self.out.iter().map(|i| en.slots[*i].len().max(1)).collect()
    }

    fn run(&self, en: &mut Env, mut state: Vec<Val>, g: &Grid, lens: &[usize], out: &mut [f64], stop: &AtomicBool) -> Res<()> {
        let (dt, ns) = (self.dt, g.save.len());
        let mut si = 0;
        let step = |y: &[Val], h: f64, k: &[Val]| -> Res<Vec<Val>> {
            y.iter().zip(k).map(|(y, k)| zip(y, k, false, |y, k| y + h * k)).collect()
        };
        for k in 0..=g.nsteps {
            let tk = g.start + k as f64 * dt;
            self.all(en, tk, &state)?;
            if si < ns && g.save[si] == k {
                self.record(en, lens, si, ns, out)?;
                si += 1;
            }
            if k == g.nsteps {
                break;
            }
            if k % 256 == 0 && stop.load(Relaxed) {
                return Err(Fall);
            }
            let pending: Vec<Val> = self.feeds.iter().map(|i| en.slots[*i].clone()).collect();
            let k1 = self.derivs(en)?;
            if g.euler {
                state = step(&state, dt, &k1)?;
            } else {
                self.all(en, tk + dt / 2.0, &step(&state, dt / 2.0, &k1)?)?;
                let k2 = self.derivs(en)?;
                self.all(en, tk + dt / 2.0, &step(&state, dt / 2.0, &k2)?)?;
                let k3 = self.derivs(en)?;
                self.all(en, tk + dt, &step(&state, dt, &k3)?)?;
                let k4 = self.derivs(en)?;
                for i in 0..state.len() {
                    let two = |a: &Val, b: &Val| zip(a, b, false, |a, b| a + 2.0 * b);
                    let s = bin(Op::Add, &two(&two(&k1[i], &k2[i])?, &k3[i])?, &k4[i])?;
                    state[i] = zip(&state[i], &s, false, |y, s| y + (dt / 6.0) * s)?;
                }
            }
            self.clamp(&mut state);
            for (q, v) in en.queues.iter_mut().zip(pending) {
                q.buf.push(v);
            }
        }
        Ok(())
    }
}

/// `sets`: the constants to replace in each run. Gives `value` (runs one after
/// the other; in each, the outputs' columns), the outputs' `lens`, and per run
/// whether it is `ok` (if not, R has to run it) and made `nan`s. NULL if the
/// model as a whole needs R; "interrupted" if the user stopped it.
#[no_mangle]
pub extern "C" fn td_run(model: SEXP, sets: SEXP, grid: SEXP) -> SEXP {
    r::guard(|| {
        let Some(m) = Model::new(model) else { return Out::Null };
        let l = List::new(grid);
        let g = Grid { start: l.one("start"), nsteps: l.one("nsteps") as usize, save: l.int("save"), euler: l.one("euler") == 1.0 };
        let sets: Vec<Option<Vec<(usize, Val)>>> = (0..r::len(sets)).map(|i| m.set(r::elt(sets, i))).collect();
        // the first run's start says how much room each run needs
        let Some(lens) = sets.iter().flatten().find_map(|s| {
            let mut en = m.env(s);
            m.start(&mut en, g.start).ok().map(|_| m.lens(&en))
        }) else { return Out::Null };
        let size = g.save.len() * lens.iter().sum::<usize>();
        let val = Guard::new(r::new_real(size * sets.len()));
        let v = unsafe { r::real_mut(val.0) };
        v.fill(NA);
        let jobs: Vec<_> = sets.iter().zip(v.chunks_mut(size.max(1))).collect();
        let res = parallel(jobs, |(set, out), stop| {
            let Some(set) = set else { return (false, false) };
            let mut en = m.env(set);
            let r = m.start(&mut en, g.start).and_then(|state| {
                if m.lens(&en) != lens { Err(Fall) } else { m.run(&mut en, state, &g, &lens, out, stop) }
            });
            (r.is_ok(), en.nan.get())
        });
        let Some(res) = res else { return Out::Str("interrupted".into()) };
        // built while `val` is still protected
        Out::Raw(Out::Named(vec![
            ("value", Out::Raw(val.0)),
            ("lens", Out::Int(lens.iter().map(|n| *n as i32).collect())),
            ("ok", Out::Lgl(res.iter().map(|z| z.0).collect())),
            ("nan", Out::Lgl(res.iter().map(|z| z.1).collect())),
        ]).sexp())
    })
}

/// A model kept between calls, for solvers that live in R.
struct Engine {
    m: Model,
    lens: Vec<usize>,
    out: Vec<usize>,
    nan: bool,
}
impl Engine {
    fn state(&self, y: &[f64]) -> Vec<Val> {
        let mut at = 0;
        self.lens.iter().map(|n| { at += n; vec(y[at - n..at].to_vec()) }).collect()
    }
}

/// The model behind a pointer, its `init`ial state and that state's `lens`;
/// NULL if it needs R.
#[no_mangle]
pub extern "C" fn td_engine(model: SEXP) -> SEXP {
    r::guard(|| {
        let Some(m) = Model::new(model) else { return Out::Null };
        let mut en = m.env(&[]);
        let t0 = List::new(model).one("start");
        let Ok(state) = m.start(&mut en, t0) else { return Out::Null };
        let (lens, out) = (state.iter().map(|v| v.len()).collect::<Vec<_>>(), m.lens(&en));
        let y: Vec<f64> = state.iter().flat_map(|v| v.s().to_vec()).collect();
        let li = |v: &[usize]| Out::Int(v.iter().map(|n| *n as i32).collect());
        let (a, b) = (li(&lens), li(&out));
        let p = Guard::new(r::boxed(Engine { m, lens, out, nan: false }));
        let r = Out::Named(vec![("ptr", Out::Raw(p.0)), ("init", Out::Num(y)), ("lens", a), ("out", b)]);
        Out::Raw(r.sexp())
    })
}

/// dState/dt at (t, y); NULL if R has to find out what is wrong.
#[no_mangle]
pub extern "C" fn td_deriv(ptr: SEXP, t: SEXP, y: SEXP) -> SEXP {
    r::guard(|| {
        let e: &mut Engine = unsafe { r::unbox(ptr) };
        let (t, y) = (r::nums(t).unwrap()[0], r::nums(y).unwrap());
        let mut en = e.m.env(&[]);
        let d = e.m.all(&mut en, t, &e.state(&y)).and_then(|_| e.m.derivs(&en));
        e.nan |= en.nan.get();
        match d {
            Ok(d) => Out::Num(d.iter().flat_map(|v| v.s().to_vec()).collect()),
            Err(_) => Out::Null,
        }
    })
}

/// Every output at times `t`, the states in the rows of `y`; and whether
/// anything was NaN on the way there.
#[no_mangle]
pub extern "C" fn td_record(ptr: SEXP, t: SEXP, y: SEXP) -> SEXP {
    r::guard(|| {
        let e: &Engine = unsafe { r::unbox(ptr) };
        let (t, y) = (r::nums(t).unwrap(), r::nums(y).unwrap());
        let ns = t.len();
        let mut out = vec![NA; ns * e.out.iter().sum::<usize>()];
        let mut en = e.m.env(&[]);
        for (i, t) in t.iter().enumerate() {
            let row: Vec<f64> = y.iter().skip(i).step_by(ns).copied().collect();
            let mut st = e.state(&row);
            e.m.clamp(&mut st);
            if e.m.all(&mut en, *t, &st).and_then(|_| e.m.record(&en, &e.out, i, ns, &mut out)).is_err() {
                return Out::Null;
            }
        }
        Out::Named(vec![("value", Out::Num(out)), ("nan", Out::Lgl(vec![e.nan || en.nan.get()]))])
    })
}

/// For the phase plots: at time `t`, for each state in the rows of `y`, the
/// value of every node and then every derivative (rows; a state that cannot be
/// evaluated gives NAs).
#[no_mangle]
pub extern "C" fn td_static(ptr: SEXP, t: SEXP, y: SEXP) -> SEXP {
    r::guard(|| {
        let e: &Engine = unsafe { r::unbox(ptr) };
        let (t, y) = (r::nums(t).unwrap()[0], r::nums(y).unwrap());
        let (ks, kn) = (e.m.stocks.len(), e.m.nodes.len());
        let ns = y.len() / ks;
        let mut out = vec![NA; ns * (kn + ks)];
        let mut en = e.m.env(&[]);
        for i in 0..ns {
            let st: Vec<Val> = (0..ks).map(|j| N(y[i + j * ns])).collect();
            let Ok(d) = e.m.all(&mut en, t, &st).and_then(|_| e.m.derivs(&en)) else { continue };
            for (j, (s, _)) in e.m.nodes.iter().enumerate() {
                out[i + j * ns] = en.slots[*s].s().first().copied().unwrap_or(NA);
            }
            for (j, d) in d.iter().enumerate() {
                out[i + (kn + j) * ns] = d.s().first().copied().unwrap_or(NA);
            }
        }
        Out::Mat(out, ns)
    })
}
