//! The page, from the state: list, diagram, behaviour, selected variable.
use crate::app::{list, App, Msg};
use crate::dom::{h, Ev, H};
use crate::draw::{self, fmt, line, pretty, range, ticks};
use crate::model::{End, Var, T};

fn icon(t: Option<T>, s: u32) -> H {
    let d = match t {
        None => "M3 2L13 7.5L8.5 8.8L6.6 13Z",
        Some(T::Stock) => "M2 4H14V12H2Z",
        Some(T::Flow) => "M1 8H5M11 8H15M11 8A3 3 0 1 1 5 8A3 3 0 1 1 11 8M8 5V2M6 2H10",
        Some(T::Aux) => "M13 8A5 5 0 1 1 3 8A5 5 0 1 1 13 8",
        Some(T::Constant) => "M13 8A5 5 0 1 1 3 8A5 5 0 1 1 13 8M8 5.5V10.5",
        Some(T::Lookup) => "M2 13C8 13 8 3 14 3",
        Some(T::Input) => "M2 13V9M6 13V4M10 13V7M14 13V3",
    };
    h("svg").c("ic").a("width", s).a("height", s).a("viewBox", "0 0 16 16").a("aria-hidden", "true").k(path(d))
}
fn path(d: impl ToString) -> H { h("path").a("d", d) }
fn button(class: &str, m: Msg) -> H { h("button").c(class).a("type", "button").on(Ev::Click, m) }
fn small(s: impl ToString) -> H { h("span").c("t4").t(s) }
fn plus(n: String, u: &str) -> String { if u.is_empty() { n } else { format!("{n} {u}") } }
fn pc(x: f64) -> String { format!("{:.2}%", x * 100.0) }
fn field(label: &str, key: String, value: &str, m: Msg, hint: &str) -> H {
    h("label").c("pair").k(small(label))
        .k(h("input").c("f m").a("placeholder", hint).key(key).value(value).on(Ev::Blur, m).on(Ev::Key, Msg::Enter))
}

impl App {
    pub fn view(&self) -> H {
        let root = |k: &str| h("div").c("app").key(k).a("data-theme", if self.dark { "dark" } else { "light" });
        if self.over || !self.ready && self.problem.is_some() {
            let (a, b) = if self.over { ("The model is back in R", "You can close this tab.") } else { ("The model cannot be shown", self.problem.as_deref().unwrap_or("")) };
            return root("over").k(h("div").c("bye").k(h("h1").c("t1").t(a)).k(h("p").c("t4").t(b)));
        }
        root("app").k(self.header())
            .k(h("div").c("cols").k(self.sidebar()).k(h("main").k(self.stage()).k(self.results())).k(self.inspector()))
            .o(self.code_panel())
    }

    fn header(&self) -> H {
        let tools = [None, Some(T::Stock), Some(T::Flow), Some(T::Aux), Some(T::Constant)].map(|t|
            button("b", Msg::Tool(t)).a("aria-pressed", self.tool == t).k(icon(t, 16)).t(t.map_or("Select", T::label)));
        let mut undo = button("b", Msg::Undo).t("Undo");
        if self.hist.is_empty() { undo = undo.a("disabled", ""); }
        h("header")
            .k(h("h1").a("style", "display:contents").k(button("b t2 title", Msg::Select(None)).a("title", "Name, time span and method").t(self.title())))
            .k(h("div").c("tools").a("role", "toolbar").a("aria-label", "Drawing tools").ks(tools))
            .k(h("div").c("acts").k(undo).k(button("b", Msg::Dark).t(if self.dark { "Light" } else { "Dark" }))
                .k(button("b out", Msg::Code).a("style", "margin-left:6px").t("R code"))
                .k(button("b go", Msg::Done).a("style", "margin-left:4px").t("Done")))
    }
    fn title(&self) -> &str { if self.m.name.is_empty() { "Untitled model" } else { &self.m.name } }
    fn state(&self, v: &Var) -> String {
        let bad = if self.err.contains_key(&v.name) { " bad" } else { "" };
        format!("{}{bad}{}", v.typ.id(), if self.sel.as_ref() == Some(&v.name) { " on" } else { "" })
    }

    fn sidebar(&self) -> H {
        let q = self.q.trim().to_lowercase().split_whitespace().collect::<Vec<_>>().join("_");
        let groups = [("Stocks", &[T::Stock][..]), ("Flows", &[T::Flow]), ("Variables", &[T::Aux]), ("Set by you", &[T::Constant, T::Lookup, T::Input])];
        let mut l = h("div").c("list");
        for (title, types) in groups {
            let rows: Vec<H> = self.m.vars.iter().filter(|v| types.contains(&v.typ) && v.name.to_lowercase().contains(&q)).map(|v| {
                let a = if v.typ.is_set() { None } else { self.values(&v.name) };
                let r = button(&format!("row {}", self.state(v)), Msg::Select(Some(v.name.clone()))).a("title", &v.name)
                    .k(icon(Some(v.typ), 13)).k(h("span").c("nm").t(pretty(&v.name)));
                match a {
                    Some(a) => {
                        let (lo, hi) = range(&[Some(&a)]);
                        let t = &self.run.time;
                        r.k(h("svg").c("sp").a("width", 34).a("height", 13).a("viewBox", "0 -1 48 17").a("aria-hidden", "true")
                            .k(path(line(t, t, &a, 48.0, 15.0, lo, hi, 80)).a("stroke-width", if v.typ == T::Stock { "2" } else { "1.4" })))
                    }
                    None => r.k(h("span").c("n").t(if v.typ == T::Constant && v.value.is_some() { fmt(v.value) } else { String::new() })),
                }
            }).collect();
            l = l.o((!rows.is_empty()).then(|| h("div").c(if types.len() > 1 { "g set" } else { "g" }).k(h("div").c("t4").t(title)).ks(rows)));
        }
        h("nav").a("aria-label", "Variables")
            .k(h("div").c("find").k(h("input").c("f").a("type", "search").a("placeholder", "Find a variable").a("aria-label", "Find a variable")
                .value(&self.q).on(Ev::Input, Msg::Search)))
            .k(l)
    }

    fn stage(&self) -> H {
        let arrows = draw::arrows(&self.m, &self.links, self.sel.as_deref());
        let (body, over) = draw::pipes(&self.m);
        let some = |on: bool, f: fn(&draw::Arc) -> String| arrows.iter().filter(|a| a.1 == on).map(|a| f(&a.0)).collect::<String>();
        let svg = h("svg").a("aria-hidden", "true")
            .k(path(&body).a("stroke-width", "8.5")).k(path(&body).a("style", "stroke:var(--bg);stroke-width:5.6"))
            .k(path(over).a("style", "fill:var(--bg);stroke-width:1.35"))
            .k(path(some(false, draw::curve)).a("style", "stroke:var(--wire);stroke-width:1.2")).k(path(some(false, draw::head)).a("style", "fill:var(--wire);stroke:none"))
            .k(path(some(true, draw::curve)).a("style", "stroke:var(--acc);stroke-width:2")).k(path(some(true, draw::head)).a("style", "fill:var(--acc);stroke:none"));
        let bad: Vec<&Var> = self.m.vars.iter().filter(|v| self.err.contains_key(&v.name)).collect();
        let warn = self.problem.clone().or(match &bad[..] {
            [] => self.note.clone(),
            [v] => Some(pretty(&v.name) + if self.err[&v.name] == "needs an equation" { " needs an equation" } else { " has a problem" }),
            b => Some(format!("{} variables to finish", b.len())),
        });
        let hint = match self.tool {
            None if self.m.vars.is_empty() => "Choose Stock above, then click here",
            None => "",
            Some(T::Stock) => "Click where the stock should go",
            Some(T::Constant) => "Click where the constant should go",
            Some(T::Flow) if matches!(self.from, Some(End::Stock(_))) => "Now click the stock it fills, or empty space",
            Some(T::Flow) if self.from.is_some() => "Now click the stock it fills",
            Some(T::Flow) => "Click the stock it drains, or empty space",
            Some(_) => "Click where the variable should go",
        };
        h("div").c("stage")
            .k(h("div").a("id", "pane").c(if self.tool.is_none() { "" } else { "draw" }).on(Ev::Down, Msg::PaneDown).on(Ev::Click, Msg::PaneClick)
                .k(h("div").c("world").a("style", format!("transform:translate({:.1}px,{:.1}px) scale({:.4})", self.ox, self.oy, self.k))
                    .k(svg).k(h("div").ks(self.m.vars.iter().flat_map(|v| self.node(v))))))
            .k(h("div").c("hint").a("role", "status").o(warn.map(|w| button("pill warn", Msg::Pill).t(w))).t(hint))
            .k(h("div").c("zoom n").a("role", "group").a("aria-label", "View")
                .k(button("b", Msg::Zoom(1.0 / 1.2)).a("aria-label", "Zoom out").t("−"))
                .k(small(format!("{:.0}%", self.k * 100.0)).a("style", "width:36px;text-align:center"))
                .k(button("b", Msg::Zoom(1.2)).a("aria-label", "Zoom in").t("+")).k(button("b", Msg::Fit).t("Fit"))
                .k(button("b", Msg::Arrange).a("title", "Lay the diagram out again").t("Arrange")))
    }
    /// The symbol, and its name beside, over or under it (a stock's is inside, its second element empty).
    fn node(&self, v: &Var) -> [H; 2] {
        let st = v.typ == T::Stock;
        let r = if v.typ == T::Flow { draw::VR } else { draw::R };
        let (w, t) = if st { draw::size(v) } else { (2.0 * r, 2.0 * r) };
        let c = self.state(v);
        let text = draw::wrap(&v.name).join("\n");
        let n = &v.name;
        let label = format!("{} {}{}", v.typ.label(), pretty(n), self.err.get(n).map_or(String::new(), |e| format!(", {e}")));
        let node = button(&format!("nd {c}"), Msg::NodeClick(n.clone())).a("aria-label", label)
            .a("style", format!("left:{:.1}px;top:{:.1}px;width:{w}px;height:{t}px", v.x - w / 2.0, v.y - t / 2.0))
            .on(Ev::Down, Msg::NodeDown(n.clone())).on(Ev::Key, Msg::NodeKey(n.clone())).t(if st { &text } else { "" });
        if st { return [node, h("i").a("hidden", "")]; }
        let flow = v.typ == T::Flow;
        let at = if v.dx.abs() > 5.0 && (!flow || v.dy.abs() < 12.0) {
            format!("left:{:.1}px;top:{:.1}px;transform:translate({}%,-50%)", v.x + v.dx.signum() * (r + 5.0), v.y + v.dy, if v.dx > 0.0 { 0 } else { -100 })
        } else {
            let y = if v.dy < 0.0 { v.y - r - if flow { 19.0 } else { 4.0 } } else { v.y + r + 4.0 };
            format!("left:{:.1}px;top:{y:.1}px;transform:translate(-50%,{}%)", v.x + if flow { v.dx } else { 0.0 }, if v.dy < 0.0 { -100 } else { 0 })
        };
        [node, h("div").c(format!("lb {c}")).a("style", at).t(text)]
    }

    fn results(&self) -> H {
        let root = h("section").c("results").a("aria-label", "Results");
        let Some(w) = self.watch.as_ref().and_then(|w| self.m.get(w)) else {
            return root.k(h("div").c("plot").k(small("The behaviour of the variable you select shows here")));
        };
        let (n, time) = (&w.name, &self.run.time);
        let old = |n: &str| self.old.as_ref().and_then(|o| o.get(n, self.el));
        let ot: &[f64] = self.old.as_ref().map_or(&[], |o| &o.time);
        let (a, o) = (self.values(n), old(n));
        let (a, i) = (a.as_deref(), self.hover.unwrap_or(time.len().saturating_sub(1)));
        let now = |a: Option<&[f64]>| a.and_then(|a| a.get(i).copied());
        let (lo, hi) = range(&[a, o]);
        let tk = ticks(lo, hi, 4.0);
        let (lo, hi) = (tk[0], tk[tk.len() - 1]);
        let up = |y: f64| 1.0 - (y - lo) / (hi - lo);
        let (t0, t1) = (time.first().copied().unwrap_or(0.0), time.last().copied().unwrap_or(0.0));
        let tx = |x: f64| if t1 > t0 { (x - t0) / (t1 - t0) } else { 0.0 };
        let changed = match (a, o) { (Some(a), Some(o)) => time != ot || a.iter().zip(o).any(|(a, o)| (o - a).abs() > 1e-9 * (o.abs() + 1.0)), _ => false };
        let tu = &self.m.spec.time_unit;

        let mut top = h("div").c("top").k(h("h2").c("t2").t(pretty(n)));
        top = top.o((w.labels.len() > 1).then(|| h("select").a("aria-label", "Which element").value(self.el.min(w.labels.len() - 1)).on(Ev::Change, Msg::Element)
            .ks(w.labels.iter().enumerate().map(|(j, l)| h("option").a("value", j).t(l)))));
        top = top.k(h("span").c("now n").t(now(a).map_or("–".into(), |x| plus(fmt(Some(x)), &w.unit))))
            .k(h("span").c("t4 n").t(if a.is_some() { format!("{} {}", if tu.is_empty() { "time" } else { tu }, fmt(time.get(i).copied())) } else { String::new() }))
            .k(h("span").a("style", "flex:1"))
            .o(changed.then(|| small(format!("Dashed: {}", self.old.as_ref().map_or("", |o| o.name)))))
            .k(button("b", Msg::Keep).t("Keep this run"));

        let mut grid = h("div");
        if a.or(o).is_some() { grid = grid.ks(tk.iter().map(|&y| h("div").c("y").a("style", format!("top:{}", pc(up(y)))).k(h("span").c("n").t(fmt(Some(y)))))); }
        let mut axis = h("div");
        if t1 > t0 {
            let xt: Vec<f64> = ticks(t0, t1, 4.0).into_iter().filter(|x| *x >= t0 && *x <= t1 + 1e-9).collect();
            axis = axis.ks(xt.iter().enumerate().map(|(j, &x)| {
                let shift = if j == 0 { 0 } else if tx(x) > 0.97 { -100 } else { -50 };
                h("span").c("x n").a("style", format!("left:{};transform:translateX({shift}%)", pc(tx(x)))).t(if j == xt.len() - 1 { plus(x.to_string(), tu) } else { x.to_string() })
            }));
        }
        let mark = now(a).filter(|x| x.is_finite()).map(|x| {
            let l = pc(tx(time[i]));
            h("div").k(h("div").c("at").a("style", format!("left:{l}"))).k(h("div").c("dot").a("style", format!("left:{l};top:{}", pc(up(x)))))
        });
        // both runs in one box; the old one on the new one's time axis
        let two = |a: Option<&[f64]>, o: Option<&[f64]>, w, h_, lo, hi, most| h("svg").a("viewBox", format!("0 0 {w} {h_}")).a("preserveAspectRatio", "none").a("aria-hidden", "true")
            .k(path(o.map_or(String::new(), |o| line(ot, time, o, w, h_, lo, hi, most))).c("old"))
            .k(path(a.map_or(String::new(), |a| line(time, time, a, w, h_, lo, hi, most))).c("now"));
        let chart = h("div").c("chart").a("role", "img")
            .a("aria-label", format!("{} over time{}", pretty(n), a.map_or(String::new(), |a| format!(", ends at {}", fmt(a.last().copied())))))
            .on(Ev::Move, Msg::Hover).on(Ev::Leave, Msg::Leave)
            .k(grid).k(two(a, o.filter(|_| changed), 600.0, 200.0, lo, hi, 600)).k(axis).o(mark);

        let why: Vec<(String, _)> = self.causes(n).into_iter().filter_map(|z| self.values(&z).map(|v| (z, v))).collect();
        let head = if !why.is_empty() { format!("What drives {}", pretty(n)) } else if w.typ == T::Stock { "Nothing fills or drains it yet: add a flow".into() }
            else { "Write its equation and what drives it shows here".into() };
        let rows = why.iter().map(|(z, p)| {
            let p0 = old(z);
            let (l, u) = range(&[Some(p), p0]);
            let way = if w.typ != T::Stock { "" } else if self.m.get(z).is_some_and(|f| f.to.as_ref() == Some(n)) { "fills it" } else { "drains it" };
            button("row", Msg::Select(Some(z.clone()))).k(h("span").t(pretty(z)).k(h("br")).k(small(way)))
                .k(two(Some(p), p0, 100.0, 30.0, l, u, 200)).k(h("span").c("v n").t(fmt(now(Some(p)))))
        });
        root.k(h("div").c("plot").k(top).k(chart)).k(h("div").c("why").k(small(head)).k(h("div").c("rows").ks(rows)))
    }

    fn about(&self, title: &str, names: Vec<String>) -> Option<H> {
        (!names.is_empty()).then(|| h("div").k(h("div").c("t4").a("style", "margin-bottom:3px").t(title))
            .ks(names.iter().map(|n| button("ln", Msg::Select(Some(n.clone()))).k(icon(self.m.get(n).map(|v| v.typ), 13)).t(pretty(n)))))
    }
    fn inspector(&self) -> H {
        let head = |kind: &str, name: &str| h("div").k(small(kind)).k(h("h2").c("t1").t(name));
        let Some(v) = self.sel.as_ref().and_then(|s| self.m.get(s)) else {          // nothing selected: the model itself
            let s = &self.m.spec;
            let f = |l: &str, k: &'static str, v: &str, hint: &str| field(l, k.into(), v, Msg::Spec(k), hint);
            let methods = [("euler", "Euler"), ("rk4", "Runge-Kutta 4"), ("rk45", "Runge-Kutta 4/5"), ("lsoda", "LSODA")];
            return h("aside").key("model").a("aria-label", "The model").k(head("Model", self.title())).k(h("div").c("s")
                .k(field("Name", "name".into(), &self.m.name, Msg::Title, "")).k(f("Starts at", "start", &s.start.to_string(), "")).k(f("Ends at", "stop", &s.stop.to_string(), ""))
                .k(f("Time step", "dt", &s.dt.to_string(), "")).k(f("Time unit", "time_unit", &s.time_unit, "such as week"))
                .k(h("label").c("pair").k(small("Method")).k(h("select").c("f").value(&s.method).on(Ev::Change, Msg::Spec("method"))
                    .ks(methods.map(|(k, l)| h("option").a("value", k).t(l))))));
        };
        let (n, id) = (&v.name, &v.id);
        let start = if v.typ == T::Stock { "Starts at" } else if v.eq.is_some() { "Equation" } else { "Value" };
        let eq = v.eq.as_ref().map(|q| h("label").c("s").k(small(start)).k(h("textarea").c("f m").key(format!("eq{id}")).a("rows", 4).a("spellcheck", "false")
            .a("autocapitalize", "off").value(q).on(Ev::Input, Msg::Eq(n.clone())).on(Ev::Key, Msg::EqKey)));
        let num = v.value.map(|x| {
            let f = v.first.filter(|f| *f != 0.0).unwrap_or(if x != 0.0 { x } else { 1.0 });
            let (a, b) = ((2.0 * f).min(x).min(0.0), (2.0 * f).max(x).max(0.0));
            let slider = h("input").a("type", "range").a("aria-label", format!("Value of {}", pretty(n))).a("min", a).a("max", b)
                .a("step", format!("1e{}", ((b - a) / 100.0).log10().floor())).key(format!("r{id}")).value(x).on(Ev::Input, Msg::Value(n.clone()));
            h("div").c("s").k(h("label").a("for", "val").c("t4").t(start))
                .k(h("div").c("val").k(h("input").a("id", "val").c("big").a("inputmode", "decimal").key(id).value(x).on(Ev::Input, Msg::Value(n.clone()))).t(&v.unit))
                .k(slider).k(h("div").c("ends t4 n").k(h("span").t(fmt(Some(a)))).k(h("span").t(fmt(Some(b)))))
        });
        let curve = (v.typ == T::Lookup).then(|| {
            let (lo, hi) = range(&[Some(&v.py)]);
            let area = |l: &str, k: &str, text: String, out: bool| h("label").c("s").k(small(l)).k(h("textarea").c("f m").key(format!("{k}{id}")).a("rows", 2)
                .a("spellcheck", "false").value(text).on(Ev::Input, Msg::Points(n.clone(), out)));
            let (x, y, bad) = self.ends.clone().unwrap_or((list(&v.px), list(&v.py), String::new()));
            h("div").c("s").k(h("svg").c("curve").a("viewBox", "-6 -6 260 132").a("role", "img").a("aria-label", "The curve")
                    .k(path(line(&v.px, &v.px, &v.py, 248.0, 120.0, lo, hi, 600))))
                .k(area("Input", "px", x, false)).k(area("Output", "py", y, true))
                .o((!bad.is_empty()).then(|| h("p").c("warn").a("role", "status").t(bad)))
        });
        h("aside").key("var").a("aria-label", "Selected variable").k(head(v.typ.label(), &pretty(n)))
            .k(h("div").c("s").o(eq).o(num).o(curve).o(v.fixed.as_ref().map(|f| h("p").c("t4").t(f)))
                .o(self.err.get(n).map(|e| h("p").c("warn").a("role", "status").t(e))))
            .o(self.about(if v.typ == T::Stock { "Filled and drained by" } else { "Reads" }, self.causes(n))).o(self.about("Used by", self.effects(n)))
            .k(h("div").c("more").k(field("Name", format!("n{id}"), n, Msg::Rename(n.clone()), ""))
                .o((v.typ != T::Constant).then(|| field("Unit", format!("u{id}"), &v.unit, Msg::Unit(n.clone()), "none")))
                .k(button("b", Msg::Delete(n.clone())).t(format!("Delete {}", v.typ.label().to_lowercase()))))
    }

    fn code_panel(&self) -> Option<H> {
        self.code.as_ref().map(|c| h("div").c("code").a("role", "dialog").a("aria-label", "The model as R code")
            .k(h("div").c("top").k(h("h2").c("t2").t("The same model as R code")).k(button("b", Msg::Copy).t(if self.copied { "Copied" } else { "Copy" }))
                .k(button("b", Msg::Save).t("Download")).k(button("b", Msg::Code).t("Close")))
            .k(h("pre").c("m").a("tabindex", "0").t(c)))
    }
}
