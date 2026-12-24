//! The model as the page holds it, and the changes a user can make to it.
use crate::json::J;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum T { Stock, Flow, Aux, Constant, Lookup, Input }
impl T {
    pub fn id(self) -> &'static str { ["stock", "flow", "aux", "constant", "lookup", "input"][self as usize] }
    pub fn label(self) -> &'static str { ["Stock", "Flow", "Variable", "Constant", "Curve", "Data series"][self as usize] }
    pub fn is_set(self) -> bool { matches!(self, T::Constant | T::Lookup | T::Input) }
    fn of(s: &str) -> T { [T::Stock, T::Flow, T::Aux, T::Constant, T::Lookup, T::Input].into_iter().find(|t| t.id() == s).unwrap_or(T::Aux) }
}

/// `was` is the variable's name in the model R holds, `id` stays the same for as long as the page is open.
#[derive(Clone, Debug, PartialEq)]
pub struct Var {
    pub name: String, pub id: String, pub was: Option<String>, pub typ: T, pub unit: String, pub labels: Vec<String>,
    pub x: f64, pub y: f64, pub dx: f64, pub dy: f64, pub value: Option<f64>, pub first: Option<f64>,
    pub eq: Option<String>, pub fixed: Option<String>, pub from: Option<String>, pub to: Option<String>,
    pub input: Option<String>, pub px: Vec<f64>, pub py: Vec<f64>,
}
impl Var {
    pub fn new(name: String, id: String, typ: T, x: f64, y: f64) -> Var {
        let value = match typ { T::Stock => Some(100.0), T::Constant => Some(1.0), _ => None };
        Var { name, id, was: None, typ, unit: String::new(), labels: vec![], x, y, dx: 0.0, dy: if typ == T::Flow { 28.0 } else { 34.0 },
              value, first: value, eq: value.is_none().then(String::new), fixed: None, from: None, to: None, input: None, px: vec![], py: vec![] }
    }
    pub fn read(j: &J) -> Var {
        let n = |k: &str, d: f64| j.get(k).num().unwrap_or(d);
        let value = j.get("value").num();
        Var { name: j.get("name").text(), id: j.get("id").str().unwrap_or(j.get("name").text()), was: j.get("ref").str(), typ: T::of(&j.get("type").text()),
              unit: j.get("unit").text(), labels: j.get("labels").arr().iter().map(J::text).collect(),
              x: n("x", 0.0), y: n("y", 0.0), dx: n("dx", 0.0), dy: n("dy", 34.0), value, first: j.get("first").num().or(value),
              eq: j.get("eq").str(), fixed: j.get("fixed").str(), from: j.get("from").str(), to: j.get("to").str(), input: j.get("input").str(),
              px: j.get("px").nums(), py: j.get("py").nums() }
    }
    fn json(&self) -> J {
        let mut o = vec![];
        let mut s = |k: &str, v: &Option<String>| if let Some(v) = v { o.push((k.to_string(), J::Str(v.clone()))) };
        s("name", &Some(self.name.clone())); s("id", &Some(self.id.clone())); s("ref", &self.was); s("type", &Some(self.typ.id().into()));
        s("unit", &Some(self.unit.clone())); s("eq", &self.eq); s("fixed", &self.fixed); s("from", &self.from); s("to", &self.to); s("input", &self.input);
        for (k, v) in [("x", Some(self.x)), ("y", Some(self.y)), ("dx", Some(self.dx)), ("dy", Some(self.dy)), ("value", self.value), ("first", self.first)] {
            if let Some(v) = v { o.push((k.to_string(), J::Num(v))); }
        }
        o.push(("labels".into(), J::Arr(self.labels.iter().cloned().map(J::Str).collect())));
        if self.typ == T::Lookup {
            for (k, v) in [("px", &self.px), ("py", &self.py)] { o.push((k.into(), J::Arr(v.iter().copied().map(J::Num).collect()))); }
        }
        J::Obj(o)
    }
    fn touches(&self, n: &str) -> bool { self.from.as_deref() == Some(n) || self.to.as_deref() == Some(n) }
}

#[derive(Clone, Default, PartialEq, Debug)]
pub struct Spec { pub start: f64, pub stop: f64, pub dt: f64, pub method: String, pub time_unit: String }

/// Where R put things, and its arrows (from, to, [start, middle, end]), by the variables' ids.
#[derive(Default)]
pub struct Geo { pub at: Vec<(String, f64, f64)>, pub links: Vec<(String, String, Vec<f64>)> }

#[derive(Clone, Default)]
pub struct Model { pub vars: Vec<Var>, pub name: String, pub spec: Spec, pub moved: bool, pub geo: std::rc::Rc<Geo> }

const WORDS: [&str; 20] = ["t", "dt", "pi", "if", "else", "repeat", "while", "function", "for", "next", "break", "in",
                           "TRUE", "FALSE", "NULL", "NA", "NaN", "Inf", "T", "F"];

impl Model {
    pub fn read(j: &J) -> Model {
        let s = j.get("spec");
        let n = |k: &str| s.get(k).num().unwrap_or(0.0);
        let mut m = Model { vars: j.get("vars").arr().iter().map(Var::read).collect(), name: j.get("name").text(), moved: j.get("moved").yes(), geo: Default::default(),
                            spec: Spec { start: n("start"), stop: n("stop"), dt: n("dt"), method: s.get("method").text(), time_unit: s.get("time_unit").text() } };
        let was = if m.moved { Some(m.vars.clone()) } else { None };
        m.place(j.get("geometry"));
        for v in was.into_iter().flatten() { if let Some(u) = m.get_mut(&v.name) { u.x = v.x; u.y = v.y; } }     // as it was left
        m
    }
    /// What R's side reads back with `app_model()`.
    pub fn json(&self) -> String {
        let s = &self.spec;
        let spec = J::Obj(vec![("start".into(), J::Num(s.start)), ("stop".into(), J::Num(s.stop)), ("dt".into(), J::Num(s.dt)),
                               ("method".into(), J::Str(s.method.clone())), ("time_unit".into(), J::Str(s.time_unit.clone()))]);
        let mut o = String::new();
        J::Obj(vec![("name".into(), J::Str(self.name.clone())), ("spec".into(), spec), ("moved".into(), J::Bool(self.moved)),
                    ("vars".into(), J::Arr(self.vars.iter().map(Var::json).collect()))]).write(&mut o);
        o
    }
    pub fn get(&self, n: &str) -> Option<&Var> { self.vars.iter().find(|v| v.name == n) }
    pub fn get_mut(&mut self, n: &str) -> Option<&mut Var> { self.vars.iter_mut().find(|v| v.name == n) }

    pub fn place(&mut self, g: &J) {
        for n in g.get("nodes").arr() {
            let f = |k: &str| n.get(k).num().unwrap_or(0.0);
            if let Some(v) = self.get_mut(&n.get("name").text()) { v.x = f("x"); v.y = f("y"); v.dx = f("dx"); v.dy = f("dy"); }
        }
        let id = |n: String| self.get(&n).map_or(String::new(), |v| v.id.clone());
        let links = g.get("links").arr().iter().map(|l| (id(l.get("from").text()), id(l.get("to").text()), l.get("p").nums()))
            .filter(|l| l.2.len() == 6).collect();
        self.geo = std::rc::Rc::new(Geo { at: self.vars.iter().map(|v| (v.id.clone(), v.x, v.y)).collect(), links });
    }

    pub fn add(&mut self, typ: T, x: f64, y: f64) -> &mut Var {
        let base = match typ { T::Stock => "New_stock", T::Flow => "new_flow", T::Constant => "new_constant", _ => "new_variable" };
        let name = (1..).map(|i| if i == 1 { base.to_string() } else { format!("{base}_{i}") }).find(|n| self.get(n).is_none()).unwrap();
        let id = (0..).map(|i| format!("+{i}")).find(|i| !self.vars.iter().any(|v| v.id == *i) && !self.geo.at.iter().any(|a| a.0 == *i)).unwrap();
        self.vars.push(Var::new(name, id, typ, x, y));
        self.vars.last_mut().unwrap()
    }
    pub fn delete(&mut self, n: &str) {
        self.vars.retain(|v| v.name != n);
        for v in &mut self.vars { for e in [&mut v.from, &mut v.to] { if e.as_deref() == Some(n) { *e = None; } } }
    }
    /// The name to use, or what is wrong with it.
    pub fn check_name(&self, text: &str) -> Result<String, String> {
        let b = text.split_whitespace().collect::<Vec<_>>().join("_");
        let ok = b.starts_with(|c: char| c.is_ascii_alphabetic()) && b.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '.');
        if !ok || WORDS.contains(&b.as_str()) { return Err(format!("“{b}” cannot be a name: use letters, numbers and _, starting with a letter")); }
        if self.get(&b).is_some() { return Err(format!("There is already a variable called {b}")); }
        Ok(b)
    }
    pub fn rename(&mut self, a: &str, b: &str) {
        for v in &mut self.vars {
            if v.name == a { v.name = b.into(); }
            for e in [&mut v.from, &mut v.to, &mut v.input] { if e.as_deref() == Some(a) { *e = Some(b.into()); } }
            if let Some(q) = &mut v.eq { *q = swap_word(q, a, b); }
        }
    }
    /// A stock takes its flows along.
    pub fn shift(&mut self, from: &Model, n: &str, dx: f64, dy: f64) {
        let stock = from.get(n).is_some_and(|v| v.typ == T::Stock);
        for (v, o) in self.vars.iter_mut().zip(&from.vars) {
            let part = if o.name == n { 1.0 } else if stock && o.typ == T::Flow && o.touches(n) { if o.from.is_some() && o.to.is_some() { 0.5 } else { 1.0 } } else { continue };
            v.x = o.x + dx * part; v.y = o.y + dy * part;
        }
    }
    /// A flow from a stock or point to a stock or point.
    pub fn add_flow(&mut self, a: &End, b: &End) -> String {
        let at = |e: &End| match e { End::Stock(n) => self.get(n).map_or((0.0, 0.0), |v| (v.x, v.y)), End::Space(x, y) => (*x, *y) };
        let ((ax, ay), (bx, by)) = (at(a), at(b));
        let name = |e: &End| if let End::Stock(n) = e { Some(n.clone()) } else { None };
        let (from, to) = (name(a), name(b));
        let both = from.is_some() && to.is_some();
        let level = !both && (ay - by).abs() < 60.0;
        let part = if both { 0.5 } else if from.is_some() { 0.6 } else { 0.4 };
        let y = if level { if from.is_some() { ay } else { by } } else { ay + (by - ay) * part };
        let up = if level { 0.0 } else { (by - ay) / (bx - ax).hypot(by - ay).max(1.0) * if bx < ax { 1.0 } else { -1.0 } };
        let v = self.add(T::Flow, ax + (bx - ax) * part, y);
        v.dx = up * 46.0;                                // the name beside a slanted pipe
        v.from = from; v.to = to;
        v.name.clone()
    }
}

#[derive(Clone, Debug, PartialEq)]
pub enum End { Stock(String), Space(f64, f64) }

/// `a` as a whole word in an equation, not as a part of a longer name.
fn swap_word(q: &str, a: &str, b: &str) -> String {
    let mut o = String::new();
    let mut w = String::new();
    for c in q.chars().chain(['\0']) {
        if c.is_alphanumeric() || c == '_' || c == '.' { w.push(c); continue; }
        o.push_str(if w == a { b } else { &w });
        w.clear();
        if c != '\0' { o.push(c); }
    }
    o
}

/// The numbers in a list a user typed; None when something else is among them.
pub fn numbers(text: &str) -> Option<Vec<f64>> {
    text.split(|c: char| c.is_whitespace() || c == ',' || c == ';').filter(|s| !s.is_empty()).map(number).collect()
}
pub fn number(text: &str) -> Option<f64> { text.trim().parse::<f64>().ok().filter(|x| x.is_finite()) }

/// A curve needs as many outputs as inputs, and inputs that rise.
pub fn curve(px: &str, py: &str) -> Result<(Vec<f64>, Vec<f64>), String> {
    let (Some(x), Some(y)) = (numbers(px), numbers(py)) else { return Err("Numbers only, with commas between".into()) };
    if x.len() != y.len() { return Err(format!("{} inputs but {} outputs", x.len(), y.len())); }
    if x.len() < 2 || x.windows(2).any(|w| w[1] <= w[0]) { return Err("Inputs must go up from left to right".into()); }
    Ok((x, y))
}

#[cfg(test)]
mod tests {
    use super::*;
    fn model() -> Model {
        let mut m = Model::default();
        m.add(T::Stock, 0.0, 0.0); m.add(T::Constant, 0.0, 0.0);
        let f = m.add_flow(&End::Stock("New_stock".into()), &End::Space(200.0, 10.0));
        m.get_mut(&f).unwrap().eq = Some("New_stock * new_constant / New_stock_2".into());
        m
    }
    #[test]
    fn renaming_reaches_flows_and_whole_words_only() {
        let mut m = model();
        m.rename("New_stock", "Pop");
        let f = m.get("new_flow").unwrap();
        assert_eq!((f.from.as_deref(), f.eq.as_deref()), (Some("Pop"), Some("Pop * new_constant / New_stock_2")));
        assert!(m.check_name("Pop").is_err() && m.check_name("pi").is_err() && m.check_name("2x").is_err());
        assert_eq!(m.check_name(" birth  rate "), Ok("birth_rate".into()));
    }
    #[test]
    fn deleting_a_stock_leaves_its_flow_open() {
        let mut m = model();
        m.delete("New_stock");
        assert_eq!(m.get("new_flow").unwrap().from, None);
    }
    #[test]
    fn a_dragged_stock_takes_its_flow() {
        let (a, mut m) = (model(), model());
        m.shift(&a, "New_stock", 10.0, 5.0);
        assert_eq!(m.get("new_flow").unwrap().x, a.get("new_flow").unwrap().x + 10.0);
        assert_eq!(m.get("new_constant").unwrap().x, 0.0);
    }
    #[test]
    fn the_model_survives_json() {
        let mut m = model();
        m.moved = true; m.name = "a \"b\"\n\u{e9}\u{1F600}".into(); m.spec.dt = 0.1;
        let b = Model::read(&crate::json::parse(&m.json()).unwrap());
        assert_eq!((b.vars, b.name, b.spec, b.moved), (m.vars, m.name, m.spec, m.moved));
        assert_eq!(crate::json::parse(r#"{"a":[1e-5,"\ud83d\ude00"],"b":[]}"#).unwrap().get("a").arr()[1].text(), "\u{1F600}");
        assert!(crate::json::parse("[1,").is_none() && crate::json::parse("{} x").is_none());
    }
    #[test]
    fn curves_are_checked() {
        assert!(curve("0, 1", "2; 3").is_ok());
        for (x, y) in [("0, 1", "2"), ("1, 1", "2, 3"), ("0, inf", "2, 3"), ("0, a", "1, 2"), ("", "")] { assert!(curve(x, y).is_err(), "{x} {y}"); }
    }
}
