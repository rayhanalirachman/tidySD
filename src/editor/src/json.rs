//! JSON, as much as the page and R exchange.

#[derive(Clone, Debug, PartialEq)]
pub enum J { Null, Bool(bool), Num(f64), Str(String), Arr(Vec<J>), Obj(Vec<(String, J)>) }

static NULL: J = J::Null;

impl J {
    pub fn get(&self, k: &str) -> &J {
        match self { J::Obj(o) => o.iter().find(|(n, _)| n == k).map_or(&NULL, |(_, v)| v), _ => &NULL }
    }
    pub fn str(&self) -> Option<String> { if let J::Str(s) = self { Some(s.clone()) } else { None } }
    pub fn text(&self) -> String { self.str().unwrap_or_default() }
    pub fn num(&self) -> Option<f64> { if let J::Num(x) = self { Some(*x) } else { None } }
    pub fn yes(&self) -> bool { *self == J::Bool(true) }
    pub fn arr(&self) -> &[J] { if let J::Arr(a) = self { a } else { &[] } }
    /// R writes an empty named list as `[]`.
    pub fn obj(&self) -> &[(String, J)] { if let J::Obj(o) = self { o } else { &[] } }
    pub fn nums(&self) -> Vec<f64> { self.arr().iter().filter_map(J::num).collect() }

    pub fn write(&self, o: &mut String) {
        match self {
            J::Null => o.push_str("null"),
            J::Bool(b) => o.push_str(if *b { "true" } else { "false" }),
            J::Num(x) if x.is_finite() => o.push_str(&format!("{x:?}")),
            J::Num(_) => o.push_str("null"),
            J::Str(s) => quote(s, o),
            J::Arr(a) => { o.push('['); for (i, v) in a.iter().enumerate() { if i > 0 { o.push(','); } v.write(o); } o.push(']'); }
            J::Obj(a) => {
                o.push('{');
                for (i, (k, v)) in a.iter().enumerate() { if i > 0 { o.push(','); } quote(k, o); o.push(':'); v.write(o); }
                o.push('}');
            }
        }
    }
}

fn quote(s: &str, o: &mut String) {
    o.push('"');
    for c in s.chars() {
        match c {
            '"' => o.push_str("\\\""), '\\' => o.push_str("\\\\"), '\n' => o.push_str("\\n"),
            c if (c as u32) < 32 => o.push_str(&format!("\\u{:04x}", c as u32)),
            c => o.push(c),
        }
    }
    o.push('"');
}

pub fn parse(s: &str) -> Option<J> {
    let mut p = P { s: s.as_bytes(), i: 0 };
    let v = p.value()?;
    p.space();
    (p.i == p.s.len()).then_some(v)
}

struct P<'a> { s: &'a [u8], i: usize }
impl P<'_> {
    fn space(&mut self) { while self.s.get(self.i).is_some_and(|c| c.is_ascii_whitespace()) { self.i += 1; } }
    fn peek(&mut self) -> Option<u8> { self.space(); self.s.get(self.i).copied() }
    fn eat(&mut self, w: &str) -> Option<()> {
        self.space();
        self.s[self.i..].starts_with(w.as_bytes()).then(|| self.i += w.len())
    }
    fn value(&mut self) -> Option<J> {
        match self.peek()? {
            b'n' => self.eat("null").map(|_| J::Null),
            b't' => self.eat("true").map(|_| J::Bool(true)),
            b'f' => self.eat("false").map(|_| J::Bool(false)),
            b'"' => self.string().map(J::Str),
            b'[' => {
                self.i += 1;
                let mut a = vec![];
                if self.eat("]").is_some() { return Some(J::Arr(a)); }
                loop { a.push(self.value()?); if self.eat(",").is_none() { self.eat("]")?; return Some(J::Arr(a)); } }
            }
            b'{' => {
                self.i += 1;
                let mut a = vec![];
                if self.eat("}").is_some() { return Some(J::Obj(a)); }
                loop {
                    self.space();
                    let k = self.string()?; self.eat(":")?;
                    a.push((k, self.value()?));
                    if self.eat(",").is_none() { self.eat("}")?; return Some(J::Obj(a)); }
                }
            }
            _ => {
                let b = self.i;
                while self.s.get(self.i).is_some_and(|c| c.is_ascii_digit() || b"+-.eE".contains(c)) { self.i += 1; }
                std::str::from_utf8(&self.s[b..self.i]).ok()?.parse().ok().map(J::Num)
            }
        }
    }
    fn hex(&mut self) -> Option<u32> {
        let h = std::str::from_utf8(self.s.get(self.i..self.i + 4)?).ok()?;
        self.i += 4; u32::from_str_radix(h, 16).ok()
    }
    fn string(&mut self) -> Option<String> {
        if self.s.get(self.i) != Some(&b'"') { return None; }
        self.i += 1;
        let mut o: Vec<u8> = vec![];
        loop {
            let c = *self.s.get(self.i)?; self.i += 1;
            match c {
                b'"' => return String::from_utf8(o).ok(),
                b'\\' => {
                    let e = *self.s.get(self.i)?; self.i += 1;
                    let ch = match e {
                        b'n' => '\n', b't' => '\t', b'r' => '\r', b'b' => '\u{8}', b'f' => '\u{c}',
                        b'u' => {
                            let mut u = self.hex()?;
                            if (0xd800..0xdc00).contains(&u) { self.eat("\\u")?; u = 0x10000 + ((u - 0xd800) << 10) + self.hex()?.checked_sub(0xdc00)?; }
                            char::from_u32(u)?
                        }
                        e => e as char,
                    };
                    o.extend(ch.encode_utf8(&mut [0; 4]).bytes());
                }
                c => o.push(c),
            }
        }
    }
}
