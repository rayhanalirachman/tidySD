//! What the page should look like, as a tree, and the few changes that turn the last one into it.
use crate::app::Msg;
use std::collections::HashMap;

/// What only JavaScript can do; see inst/app/app.js.
#[cfg(target_arch = "wasm32")]
pub mod host {
    #[link(wasm_import_module = "page")]
    extern "C" {
        pub fn element(id: u32, tag: *const u8, len: usize, svg: u32);
        pub fn text(id: u32, s: *const u8, len: usize);
        pub fn append(parent: u32, id: u32);
        pub fn replace(old: u32, new: u32);
        pub fn remove(id: u32);
        pub fn forget(id: u32);
        pub fn attr(id: u32, k: *const u8, kl: usize, v: *const u8, vl: usize);
        pub fn unattr(id: u32, k: *const u8, kl: usize);
        pub fn value(id: u32, s: *const u8, len: usize);
        pub fn listen(id: u32, ev: u32);
        pub fn frame();
        pub fn later(ms: u32);
        pub fn pane_w() -> f64;
        pub fn pane_h() -> f64;
        pub fn post(what: u32, s: *const u8, len: usize);
        pub fn beacon(s: *const u8, len: usize);
        pub fn copy(s: *const u8, len: usize);
        pub fn save(name: *const u8, nl: usize, s: *const u8, len: usize);
    }
}
/// Nothing happens in the tests, which run without a browser.
#[cfg(not(target_arch = "wasm32"))]
#[allow(clippy::missing_safety_doc)]
pub mod host {
    pub unsafe fn element(_: u32, _: *const u8, _: usize, _: u32) {}
    pub unsafe fn text(_: u32, _: *const u8, _: usize) {}
    pub unsafe fn append(_: u32, _: u32) {}
    pub unsafe fn replace(_: u32, _: u32) {}
    pub unsafe fn remove(_: u32) {}
    pub unsafe fn forget(_: u32) {}
    pub unsafe fn attr(_: u32, _: *const u8, _: usize, _: *const u8, _: usize) {}
    pub unsafe fn unattr(_: u32, _: *const u8, _: usize) {}
    pub unsafe fn value(_: u32, _: *const u8, _: usize) {}
    pub unsafe fn listen(_: u32, _: u32) {}
    pub unsafe fn frame() {}
    pub unsafe fn later(_: u32) {}
    pub unsafe fn pane_w() -> f64 { 800.0 }
    pub unsafe fn pane_h() -> f64 { 600.0 }
    pub unsafe fn post(_: u32, _: *const u8, _: usize) {}
    pub unsafe fn beacon(_: *const u8, _: usize) {}
    pub unsafe fn copy(_: *const u8, _: usize) {}
    pub unsafe fn save(_: *const u8, _: usize, _: *const u8, _: usize) {}
}

/// In the order of EVENTS in app.js.
#[derive(Clone, Copy, PartialEq, Debug)]
#[repr(u32)]
pub enum Ev { Click, Input, Change, Key, Down, Blur, Move, Leave }

#[derive(Default)]
pub struct H {
    tag: &'static str, key: String, attrs: Vec<(&'static str, String)>, value: Option<String>,
    on: Vec<(Ev, Msg)>, kids: Vec<N>, id: u32,
}
pub enum N { T(String, u32), E(H) }

pub fn h(tag: &'static str) -> H { H { tag, ..H::default() } }
impl H {
    pub fn a(mut self, k: &'static str, v: impl ToString) -> H { self.attrs.push((k, v.to_string())); self }
    pub fn c(self, v: impl ToString) -> H { self.a("class", v) }
    pub fn key(mut self, k: impl ToString) -> H { self.key = k.to_string(); self }
    pub fn value(mut self, v: impl ToString) -> H { self.value = Some(v.to_string()); self }
    pub fn on(mut self, e: Ev, m: Msg) -> H { self.on.push((e, m)); self }
    pub fn t(mut self, s: impl ToString) -> H { self.kids.push(N::T(s.to_string(), 0)); self }
    pub fn k(mut self, x: H) -> H { self.kids.push(N::E(x)); self }
    /// An absent child keeps its place, so that its neighbours are not rebuilt.
    pub fn o(self, x: Option<H>) -> H { match x { Some(x) => self.k(x), None => self.t("") } }
    pub fn ks(mut self, x: impl IntoIterator<Item = H>) -> H { self.kids.extend(x.into_iter().map(N::E)); self }
    #[cfg(test)]
    pub fn html(&self) -> String {
        let kids: String = self.kids.iter().map(|k| match k { N::T(s, _) => s.clone(), N::E(x) => x.html() }).collect();
        let attrs: String = self.attrs.iter().map(|(k, v)| format!(" {k}=\"{v}\"")).collect();
        format!("<{}{attrs}>{kids}</{}>", self.tag, self.tag)
    }
}

#[derive(Default)]
pub struct Dom { last: Option<N>, ids: u32, pub on: HashMap<u32, Vec<(Ev, Msg)>> }

impl Dom {
    /// The page's root element is number 0.
    pub fn show(&mut self, v: H) {
        let mut new = N::E(v);
        match self.last.take() {
            None => { let id = self.make(&mut new, false); unsafe { host::append(0, id) } }
            Some(old) => self.patch(old, &mut new, false),
        }
        self.last = Some(new);
    }
    fn make(&mut self, v: &mut N, svg: bool) -> u32 {
        self.ids += 1;
        let id = self.ids;
        match v {
            N::T(s, i) => { *i = id; unsafe { host::text(id, s.as_ptr(), s.len()) } }
            N::E(x) => {
                x.id = id;
                let svg = svg || x.tag == "svg";
                unsafe { host::element(id, x.tag.as_ptr(), x.tag.len(), svg as u32) }
                for k in &mut x.kids { let c = self.make(k, svg); unsafe { host::append(id, c) } }
                self.props(&H::default(), x);
            }
        }
        id
    }
    fn patch(&mut self, old: N, new: &mut N, svg: bool) {
        match (old, new) {
            (N::T(a, id), N::T(b, i)) => { *i = id; if a != *b { unsafe { host::text(id, b.as_ptr(), b.len()) } } }
            (N::E(mut a), N::E(b)) if a.tag == b.tag && a.key == b.key => {
                b.id = a.id;
                let svg = svg || a.tag == "svg";
                let mut was = std::mem::take(&mut a.kids).into_iter();
                for k in &mut b.kids {
                    match was.next() {
                        Some(o) => self.patch(o, k, svg),
                        None => { let c = self.make(k, svg); unsafe { host::append(a.id, c) } }
                    }
                }
                for o in was { unsafe { host::remove(id_of(&o)) } self.forget(&o); }
                self.props(&a, b);     // after the children: a select's value needs its options
            }
            (old, new) => {
                let id = self.make(new, svg);
                unsafe { host::replace(id_of(&old), id) }
                self.forget(&old);
            }
        }
    }
    fn props(&mut self, a: &H, b: &H) {
        for (k, _) in &a.attrs {
            if !b.attrs.iter().any(|(n, _)| n == k) { unsafe { host::unattr(b.id, k.as_ptr(), k.len()) } }
        }
        for (k, v) in &b.attrs {
            if !a.attrs.iter().any(|(n, w)| n == k && w == v) { unsafe { host::attr(b.id, k.as_ptr(), k.len(), v.as_ptr(), v.len()) } }
        }
        // always: what was typed may differ from the last value shown
        if let Some(v) = &b.value { unsafe { host::value(b.id, v.as_ptr(), v.len()) } }
        for (e, _) in &b.on {
            if !a.on.iter().any(|(f, _)| f == e) { unsafe { host::listen(b.id, *e as u32) } }
        }
        if b.on.is_empty() { self.on.remove(&b.id); } else { self.on.insert(b.id, b.on.clone()); }
    }
    fn forget(&mut self, v: &N) {
        let id = id_of(v);
        unsafe { host::forget(id) }
        self.on.remove(&id);
        if let N::E(x) = v { x.kids.iter().for_each(|k| self.forget(k)); }
    }
}
fn id_of(v: &N) -> u32 { match v { N::T(_, id) => *id, N::E(x) => x.id } }
