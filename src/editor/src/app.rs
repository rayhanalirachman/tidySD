//! The page's state and what each click, key and answer from R does to it.
use crate::dom::{host, Dom, Ev};
use crate::draw;
use crate::json::{self, J};
use crate::model::{curve, number, End, Model, T};
use std::collections::HashMap;

#[derive(Clone, PartialEq, Debug)]
pub enum Msg {
    Select(Option<String>), Tool(Option<T>), Undo, Dark, Code, Copy, Save, Done, Keep, Fit, Arrange, Zoom(f64), Pill,
    Search, Element, Hover, Leave, NodeDown(String), NodeClick(String), NodeKey(String), PaneDown, PaneClick,
    Eq(String), EqKey, Value(String), Points(String, bool), Rename(String), Unit(String), Delete(String), Title, Spec(&'static str), Enter,
}
/// What the page should do with the browser's own reaction to an event.
pub const STOP: u32 = 1;
pub const PREVENT: u32 = 2;
pub const BLUR: u32 = 4;

/// An event: the field's text, the key, the pointer (also relative to the element it is on) and that element's width.
#[derive(Default)]
pub struct Event { pub text: String, pub key: String, pub x: f64, pub y: f64, pub rx: f64, pub ry: f64, pub w: f64, pub shift: bool, pub button: u32 }

/// Requests, in the order of POSTS in app.js.
#[derive(Clone, Copy, PartialEq)]
#[repr(u32)]
pub enum Ask { Start, Run, Arrange, Code, Done }

#[derive(Default, Clone)]
pub struct Run { pub name: &'static str, pub time: Vec<f64>, at: HashMap<String, (usize, usize)>, v: std::rc::Rc<Vec<f64>> }
impl Run {
    /// `series` gives the elements of each variable, `v` the times and then the values, one element after the other.
    fn read(series: &J, nt: usize, v: Vec<f64>) -> Run {
        let mut n = nt;
        let at = series.obj().iter().map(|(k, l)| { let (s, l) = (n, l.num().unwrap_or(0.0) as usize); n += l * nt; (k.clone(), (s, l)) }).collect();
        Run { name: "", time: v.get(..nt).unwrap_or_default().to_vec(), at, v: std::rc::Rc::new(v) }
    }
    pub fn get(&self, n: &str, el: usize) -> Option<&[f64]> {
        let (s, l) = *self.at.get(n)?;
        let s = s + el.min(l.checked_sub(1)?) * self.time.len();
        self.v.get(s..s + self.time.len())
    }
}

enum Drag { Pan(f64, f64), Node(String, Box<Model>, String) }

#[derive(Default)]
pub struct App {
    pub m: Model, pub run: Run, pub old: Option<Run>, pub links: Vec<(String, String)>, pub err: HashMap<String, String>,
    pub problem: Option<String>, pub note: Option<String>, pub sel: Option<String>, pub watch: Option<String>, pub q: String,
    pub tool: Option<T>, pub from: Option<End>, pub hover: Option<usize>, pub el: usize, pub code: Option<String>, pub copied: bool,
    /// A curve's lists as typed, while they are not a curve; and why not.
    pub ends: Option<(String, String, String)>,
    pub hist: Vec<Model>, tag: String, pub k: f64, pub ox: f64, pub oy: f64, own: bool, pub dark: bool, pub over: bool, pub ready: bool,
    busy: bool, again: bool, due: bool, drag: Option<(f64, f64, Drag)>, dragged: bool, drags: u32, pub dom: Dom,
}
const LOST: &str = "R is not answering. Copy anything you need, then run sd_app() again.";

pub fn list(v: &[f64]) -> String { v.iter().map(f64::to_string).collect::<Vec<_>>().join(", ") }

impl App {
    pub fn draw(&mut self) { if !self.due { self.due = true; unsafe { host::frame() } } }
    pub fn paint(&mut self) {
        self.due = false;
        if !self.m.get(self.sel.as_deref().unwrap_or("")).is_none_or(|v| v.typ.is_set()) { self.watch = self.sel.clone(); }
        if self.watch.as_ref().is_none_or(|w| self.m.get(w).is_none()) {
            let v = &self.m.vars;
            self.watch = v.iter().find(|v| v.typ == T::Stock).or(v.iter().find(|v| !v.typ.is_set())).map(|v| v.name.clone());
        }
        let v = self.view();
        self.dom.show(v);
    }

    // ---- talking to R ----
    fn ask(&self, a: Ask) { let s = self.m.json(); unsafe { host::post(a as u32, s.as_ptr(), s.len()) } }
    /// One run at a time; the latest model wins.
    pub fn sync(&mut self) { if self.busy { self.again = true; } else { self.busy = true; self.ask(Ask::Run); } }
    /// An answer: the length of its JSON, that JSON, then numbers.
    pub fn reply(&mut self, a: Ask, b: &[u8]) {
        let n = b.get(..4).map_or(0, |b| u32::from_le_bytes(b.try_into().unwrap()) as usize);
        let Some(j) = b.get(4..4 + n).and_then(|b| std::str::from_utf8(b).ok()).and_then(json::parse) else { return self.failed(a) };
        let v: Vec<f64> = b[4 + n..].chunks_exact(8).map(|b| f64::from_le_bytes(b.try_into().unwrap())).collect();
        match a {
            Ask::Start => {
                if let Some(p) = j.get("problem").str() { self.problem = Some(p); return self.draw(); }
                self.m = Model::read(&j);
                self.k = 1.0;
                self.sel = self.m.vars.iter().find(|v| v.typ == T::Stock).or(self.m.vars.first()).map(|v| v.name.clone());
                self.take(j.get("run"), v);
                self.ready = true;
                self.paint();
                self.fit();
            }
            Ask::Run => {
                self.take(&j, v);
                self.busy = false;
                if std::mem::take(&mut self.again) { self.sync(); } else if self.code.is_some() { self.ask(Ask::Code); }
            }
            Ask::Arrange => {
                if let Some(p) = j.get("problem").str() { self.problem = Some(p); return self.draw(); }
                self.commit("", None, |m| { m.place(&j); m.moved = false; });
                self.fit();
            }
            Ask::Code => { if let Some(p) = j.get("problem").str() { self.problem = Some(p); } else { self.code = Some(j.get("code").text()); self.copied = false; } }
            Ask::Done => {
                self.take(&j, v);
                let first = self.m.vars.iter().find(|v| self.err.contains_key(&v.name)).map(|v| v.name.clone());
                if first.is_some() { self.select(first); } else if self.problem.is_none() { self.over = true; }
            }
        }
        self.draw();
    }
    pub fn failed(&mut self, a: Ask) {
        if a == Ask::Run { self.busy = false; self.again = false; }
        self.problem = Some(LOST.into());
        self.draw();
    }
    fn take(&mut self, j: &J, v: Vec<f64>) {
        self.err = j.get("err").obj().iter().map(|(k, e)| (k.clone(), e.text())).collect();
        self.problem = j.get("problem").str();
        self.note = j.get("note").str();
        if *j.get("links") != J::Null {
            self.links = j.get("links").arr().iter().filter_map(|l| Some((l.arr().first()?.str()?, l.arr().get(1)?.str()?))).collect();
        }
        if let Some(nt) = j.get("nt").num() {
            self.run = Run::read(j.get("series"), nt as usize, v);
            if self.old.is_none() { self.old = Some(Run { name: "first run", ..self.run.clone() }); }
            if self.hover.is_some_and(|t| t >= self.run.time.len()) { self.hover = None; }
        }
    }

    // ---- changing the model ----
    /// Every change comes through here: one step of undo (steps with the same tag are one), then a run after `wait` ms.
    fn commit(&mut self, tag: &str, wait: Option<u32>, f: impl FnOnce(&mut Model)) {
        if tag.is_empty() || self.tag != tag {
            if self.hist.len() > 99 { self.hist.remove(0); }
            self.hist.push(self.m.clone());
        }
        self.tag = tag.into();
        f(&mut self.m);
        if let Some(ms) = wait { unsafe { host::later(ms) } }
        self.draw();
    }
    fn undo(&mut self) {
        let Some(m) = self.hist.pop() else { return };
        self.m = m; self.tag.clear(); self.ends = None;
        if self.sel.as_ref().is_some_and(|s| self.m.get(s).is_none()) { self.sel = None; }
        self.sync();
    }
    fn select(&mut self, n: Option<String>) { self.sel = n; self.tag.clear(); self.ends = None; }
    fn set_tool(&mut self, t: Option<T>) { self.tool = t; self.from = None; }
    fn delete(&mut self, n: &str) { self.commit("", Some(0), |m| m.delete(n)); self.sel = None; }
    fn rename(&mut self, a: &str, text: &str) {
        if text.trim() == a || self.m.get(a).is_none() { return; }
        let b = match self.m.check_name(text) { Ok(b) => b, Err(e) => { self.problem = Some(e); return; } };
        self.commit("", Some(0), |m| m.rename(a, &b));
        for l in &mut self.links { for e in [&mut l.0, &mut l.1] { if e == a { *e = b.clone(); } } }
        for r in [Some(&mut self.run), self.old.as_mut()].into_iter().flatten() { if let Some(x) = r.at.get(a).copied() { r.at.insert(b.clone(), x); } }
        for s in [&mut self.sel, &mut self.watch] { if s.as_deref() == Some(a) { *s = Some(b.clone()); } }
    }
    fn points(&mut self, n: &str, out: bool, text: String) {
        let Some(v) = self.m.get(n) else { return };
        let (mut x, mut y, _) = self.ends.take().unwrap_or((list(&v.px), list(&v.py), String::new()));
        if out { y = text } else { x = text }
        let c = curve(&x, &y);
        self.ends = Some((x, y, c.as_ref().err().cloned().unwrap_or_default()));
        if let Ok((px, py)) = c { self.commit(&format!("points{n}"), Some(200), |m| if let Some(v) = m.get_mut(n) { v.px = px; v.py = py; }); }
    }
    fn spec(&mut self, k: &str, text: &str) {
        let mut s = self.m.spec.clone();
        let x = match k { "method" | "time_unit" => 0.0, _ => match number(text) { Some(x) => x, None => return } };
        match k { "start" => s.start = x, "stop" => s.stop = x, "dt" => s.dt = x, "method" => s.method = text.into(), _ => s.time_unit = text.trim().into() }
        if s == self.m.spec { return; }
        if s.dt <= 0.0 || s.stop <= s.start || (s.stop - s.start) / s.dt > 1e6 {
            self.problem = Some("The run must end after it starts, in at most a million steps".into()); return;
        }
        self.commit("", Some(0), |m| m.spec = s);
    }
    fn place_new(&mut self, t: T, x: f64, y: f64) {
        let mut n = String::new();
        self.commit("", Some(0), |m| { m.moved = true; n = m.add(t, x, y).name.clone(); });
        self.select(Some(n)); self.set_tool(None);
    }
    /// First click: where the flow comes from; second: where it goes.
    fn flow_end(&mut self, e: End) {
        let Some(a) = self.from.take() else { self.from = Some(e); return };
        if a == e { self.from = Some(a); return; }
        if matches!((&a, &e), (End::Space(..), End::Space(..))) { return self.set_tool(None); }
        let mut n = String::new();
        self.commit("", Some(0), |m| { m.moved = true; n = m.add_flow(&a, &e); });
        self.select(Some(n)); self.set_tool(None);
    }

    // ---- the pane ----
    pub fn fit(&mut self) {
        let (w, h) = unsafe { (host::pane_w(), host::pane_h()) };
        if w <= 0.0 { return; }
        self.own = false;
        (self.k, self.ox, self.oy) = match draw::bounds(&self.m) {
            None => (1.0, 0.0, 0.0),
            Some([a, c, r, b]) => {
                let (w, h) = (w - 32.0, h - 32.0);
                let k = (w / (r - a)).min(h / (b - c)).min(1.25);
                (k, 16.0 + (w - k * (r - a)) / 2.0 - a * k, 16.0 + (h - k * (b - c)) / 2.0 - c * k)
            }
        };
        self.draw();
    }
    pub fn resized(&mut self) { if !self.own { self.fit(); } }
    pub fn zoom(&mut self, f: f64, x: f64, y: f64) {
        let k = (self.k * f).clamp(0.2, 2.5);
        self.ox = x - (x - self.ox) * k / self.k; self.oy = y - (y - self.oy) * k / self.k;
        self.k = k; self.own = true;
        self.draw();
    }
    pub fn wheel(&mut self, dx: f64, dy: f64, x: f64, y: f64, zoom: bool) {
        if zoom { return self.zoom((-dy * 0.01).exp(), x, y); }
        self.ox -= dx; self.oy -= dy; self.own = true;
        self.draw();
    }
    pub fn pointer(&mut self, x: f64, y: f64) {
        let Some((x0, y0, d)) = self.drag.take() else { return };
        let (dx, dy) = (x - x0, y - y0);
        if self.dragged || dx.hypot(dy) >= 4.0 {
            self.dragged = true;
            match &d {
                Drag::Pan(ox, oy) => { self.ox = ox + dx; self.oy = oy + dy; self.own = true; }
                Drag::Node(n, m0, tag) => { let k = self.k; self.commit(tag, None, |m| { m.moved = true; m.shift(m0, n, dx / k, dy / k); }); }
            }
            self.draw();
        }
        self.drag = Some((x0, y0, d));
    }
    pub fn release(&mut self) { self.drag = None; }

    // ---- events ----
    pub fn key(&mut self, key: &str, command: bool, shift: bool, typing: bool) -> u32 {
        if command && key == "z" && !shift && !typing { self.undo(); self.draw(); return PREVENT; }
        if key == "Escape" { self.set_tool(None); self.code = None; self.draw(); }
        0
    }
    pub fn event(&mut self, id: u32, ev: u32, e: Event) -> u32 {
        let Some(m) = self.dom.on.get(&id).and_then(|l| l.iter().find(|(k, _)| *k as u32 == ev)).map(|x| x.1.clone()) else { return 0 };
        debug_assert!(ev <= Ev::Leave as u32);
        let r = self.update(m, e);
        self.draw();
        r
    }
    pub fn update(&mut self, m: Msg, e: Event) -> u32 {
        match m {
            Msg::Select(n) => self.select(n),
            Msg::Tool(t) => self.set_tool(t),
            Msg::Undo => self.undo(),
            Msg::Dark => self.dark = !self.dark,
            Msg::Code => if self.code.take().is_none() { self.ask(Ask::Code) },
            Msg::Copy => { let c = self.code.clone().unwrap_or_default(); unsafe { host::copy(c.as_ptr(), c.len()) } }
            Msg::Save => {
                let c = self.code.clone().unwrap_or_default() + "\n";
                let n = self.m.name.to_lowercase().split(|c: char| !c.is_ascii_alphanumeric()).filter(|s| !s.is_empty()).collect::<Vec<_>>().join("-");
                let n = if n.is_empty() { "model.R".into() } else { n + ".R" };
                unsafe { host::save(n.as_ptr(), n.len(), c.as_ptr(), c.len()) }
            }
            Msg::Done => self.ask(Ask::Done),
            Msg::Keep => self.old = Some(Run { name: "kept run", ..self.run.clone() }),
            Msg::Fit => self.fit(),
            Msg::Arrange => self.ask(Ask::Arrange),
            Msg::Zoom(f) => { let (w, h) = unsafe { (host::pane_w(), host::pane_h()) }; self.zoom(f, w / 2.0, h / 2.0) }
            Msg::Pill => {
                self.problem = None;
                if let Some(n) = self.m.vars.iter().find(|v| self.err.contains_key(&v.name)).map(|v| v.name.clone()) { self.select(Some(n)); }
            }
            Msg::Search => self.q = e.text,
            Msg::Element => self.el = e.text.parse().unwrap_or(0),
            Msg::Hover => {
                let t = &self.run.time;
                if let (Some(a), Some(b)) = (t.first(), t.last()) {
                    let x = a + e.rx / e.w * (b - a);
                    self.hover = (0..t.len()).min_by(|&i, &j| (t[i] - x).abs().total_cmp(&(t[j] - x).abs()));
                }
            }
            Msg::Leave => self.hover = None,
            Msg::NodeDown(n) => {
                if e.button != 0 { return STOP; }
                self.dragged = false; self.drags += 1;
                self.drag = Some((e.x, e.y, Drag::Node(n, Box::new(self.m.clone()), format!("move{}", self.drags))));
                return STOP | PREVENT;
            }
            Msg::PaneDown => {
                if e.button != 0 { return 0; }
                self.dragged = false;
                self.drag = Some((e.x, e.y, Drag::Pan(self.ox, self.oy)));
                return PREVENT;
            }
            Msg::NodeClick(_) | Msg::PaneClick if std::mem::take(&mut self.dragged) => return STOP,     // the end of a drag
            Msg::NodeClick(n) => {
                if self.tool == Some(T::Flow) && self.m.get(&n).is_some_and(|v| v.typ == T::Stock) { self.flow_end(End::Stock(n)) } else { self.select(Some(n)) }
                return STOP;
            }
            Msg::PaneClick => {
                let (x, y) = ((e.rx - self.ox) / self.k, (e.ry - self.oy) / self.k);
                match self.tool { None => {} Some(T::Flow) => self.flow_end(End::Space(x, y)), Some(t) => self.place_new(t, x, y) }
                return STOP;
            }
            Msg::NodeKey(n) => {
                let (dx, dy) = match e.key.as_str() { "ArrowLeft" => (-10.0, 0.0), "ArrowRight" => (10.0, 0.0), "ArrowUp" => (0.0, -10.0), "ArrowDown" => (0.0, 10.0),
                    "Backspace" | "Delete" => { self.delete(&n); return PREVENT; } _ => return 0 };
                let m0 = self.m.clone();
                self.commit(&format!("key{n}"), None, |m| { m.moved = true; m.shift(&m0, &n, dx, dy); });
                return PREVENT;
            }
            Msg::Eq(n) => self.commit(&format!("eq{n}"), Some(150), |m| if let Some(v) = m.get_mut(&n) { v.eq = Some(e.text) }),
            Msg::EqKey => return if e.key == "Enter" && !e.shift { PREVENT | BLUR } else { 0 },
            Msg::Enter => return if e.key == "Enter" { BLUR } else { 0 },
            Msg::Value(n) => if let Some(x) = number(&e.text) { self.commit(&format!("value{n}"), Some(0), |m| if let Some(v) = m.get_mut(&n) { v.value = Some(x) }) },
            Msg::Points(n, out) => self.points(&n, out, e.text),
            Msg::Rename(n) => self.rename(&n, &e.text),
            Msg::Unit(n) => {
                let u = e.text.trim().to_string();
                if self.m.get(&n).is_some_and(|v| v.unit != u) { self.commit("", Some(0), |m| if let Some(v) = m.get_mut(&n) { v.unit = u }) }
            }
            Msg::Delete(n) => self.delete(&n),
            Msg::Title => { let t = e.text.trim().to_string(); if t != self.m.name { self.commit("", Some(0), |m| m.name = t) } }
            Msg::Spec(k) => self.spec(k, &e.text),
        }
        0
    }
    pub fn copied(&mut self) { self.copied = true; self.draw(); }
    /// The page goes away: R gets the last changes.
    pub fn bye(&self) { if self.ready && !self.over { let s = self.m.json(); unsafe { host::beacon(s.as_ptr(), s.len()) } } }

    // ---- what the view asks ----
    pub fn values(&self, n: &str) -> Option<std::borrow::Cow<'_, [f64]>> {
        if let Some(a) = self.run.get(n, self.el) { return Some(a.into()); }
        self.m.get(n).filter(|v| v.typ == T::Constant).and_then(|v| v.value).map(|x| vec![x; self.run.time.len()].into())
    }
    pub fn causes(&self, n: &str) -> Vec<String> {
        if self.m.get(n).is_some_and(|v| v.typ == T::Stock) {
            return self.m.vars.iter().filter(|f| f.from.as_deref() == Some(n) || f.to.as_deref() == Some(n)).map(|f| f.name.clone()).collect();
        }
        self.links.iter().filter(|l| l.1 == n && self.m.get(&l.0).is_some()).map(|l| l.0.clone()).collect()
    }
    pub fn effects(&self, n: &str) -> Vec<String> {
        let mut o: Vec<String> = self.links.iter().filter(|l| l.0 == n && self.m.get(&l.1).is_some()).map(|l| l.1.clone()).collect();
        if let Some(v) = self.m.get(n) { for e in [&v.from, &v.to].into_iter().flatten() { if !o.contains(e) { o.push(e.clone()); } } }
        o
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn click(rx: f64, ry: f64) -> Event { Event { rx, ry, ..Event::default() } }
    fn typed(s: &str) -> Event { Event { text: s.into(), ..Event::default() } }
    fn answer(j: &str, v: &[f64]) -> Vec<u8> {
        let mut b = (j.len() as u32).to_le_bytes().to_vec();
        b.extend(j.bytes()); b.extend(v.iter().flat_map(|x| x.to_le_bytes()));
        b
    }
    /// A stock filled by a flow from empty space, as a user would draw them.
    fn drawn() -> App {
        let mut a = App { k: 1.0, ..App::default() };
        a.update(Msg::Tool(Some(T::Stock)), Event::default()); a.update(Msg::PaneClick, click(300.0, 200.0));
        a.update(Msg::Tool(Some(T::Flow)), Event::default()); a.update(Msg::PaneClick, click(100.0, 210.0));
        a.update(Msg::NodeClick("New_stock".into()), Event::default());
        a
    }
    #[test]
    fn drawing_naming_and_undoing() {
        let mut a = drawn();
        assert_eq!(a.sel.as_deref(), Some("new_flow"));
        assert_eq!(a.m.get("new_flow").unwrap().to.as_deref(), Some("New_stock"));
        for s in ["N", "New_stock", "New_stock * 0.1"] { a.update(Msg::Eq("new_flow".into()), typed(s)); }
        a.update(Msg::Rename("New_stock".into()), typed("People"));
        assert_eq!(a.m.get("new_flow").unwrap().eq.as_deref(), Some("People * 0.1"));
        a.update(Msg::Rename("People".into()), typed("new_flow"));
        assert!(a.problem.is_some() && a.m.get("People").is_some());
        a.update(Msg::Undo, Event::default());
        assert!(a.m.get("New_stock").is_some());
        a.update(Msg::Undo, Event::default());                       // all the typing is one step
        assert_eq!(a.m.get("new_flow").unwrap().eq.as_deref(), Some(""));
        for _ in 0..5 { a.update(Msg::Undo, Event::default()); }
        assert!(a.m.vars.is_empty());
    }
    #[test]
    fn a_drag_moves_and_is_not_a_click() {
        let mut a = drawn();
        a.sel = None;
        a.update(Msg::NodeDown("New_stock".into()), Event { x: 5.0, y: 5.0, ..Event::default() });
        a.pointer(7.0, 5.0);
        assert_eq!(a.m.get("New_stock").unwrap().x, 300.0);
        for x in [20.0, 45.0] { a.pointer(x, 5.0); }
        a.release(); a.pointer(900.0, 5.0);
        a.update(Msg::NodeClick("New_stock".into()), Event::default());
        assert_eq!((a.m.get("New_stock").unwrap().x, a.sel.is_none()), (340.0, true));
        a.update(Msg::Undo, Event::default());
        assert_eq!(a.m.get("New_stock").unwrap().x, 300.0);
    }
    #[test]
    fn answers_are_read_and_shown() {
        let mut a = drawn();
        a.reply(Ask::Run, &answer(r#"{"err":[],"links":[["New_stock","new_flow"]],"nt":2,"series":{"New_stock":1,"pop":2,"new_flow":1}}"#,
                                  &[0.0, 1.0, 10.0, 20.0, 1.0, 2.0, 3.0, 4.0, 10.0, 10.0]));
        assert_eq!(a.run.get("New_stock", 5), Some(&[10.0, 20.0][..]));
        assert_eq!(a.run.get("pop", 1), Some(&[3.0, 4.0][..]));
        assert_eq!(a.old.as_ref().unwrap().name, "first run");
        a.update(Msg::Select(Some("New_stock".into())), Event::default());
        a.paint();
        let html = a.view().html();
        assert!(html.contains("What drives New stock") && html.contains("fills it"));
        // an error keeps the last run; a broken answer is said, not a crash
        a.reply(Ask::Run, &answer(r#"{"err":{"new_flow":"needs an equation"}}"#, &[]));
        assert!(a.run.get("New_stock", 0).is_some() && a.view().html().contains("new flow needs an equation"));
        for b in [&[][..], &[9, 0, 0, 0, 1], &[1, 0, 0, 0, b'{']] { a.problem = None; a.reply(Ask::Run, b); assert_eq!(a.problem.as_deref(), Some(LOST)); }
        a.reply(Ask::Done, &answer(r#"{"err":[]}"#, &[]));
        assert!(a.over);
    }
    #[test]
    fn runs_wait_for_each_other() {
        let mut a = drawn();
        a.sync(); a.sync();
        assert!(a.busy && a.again);
        a.reply(Ask::Run, &answer("{}", &[]));
        assert!(a.busy && !a.again);
        a.reply(Ask::Run, &answer("{}", &[]));
        assert!(!a.busy);
    }
}
