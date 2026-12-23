//! The few entry points of R's C interface this crate uses, and safe-ish
//! readers and writers on top. Everything here runs on R's own thread.
#![allow(non_snake_case)]
use std::ffi::{c_char, c_int, c_void, CStr};
use std::panic::{catch_unwind, AssertUnwindSafe};

#[repr(C)]
pub struct SexpRec {
    _p: [u8; 0],
}
pub type SEXP = *mut SexpRec;

pub const SYMSXP: c_int = 1;
pub const LANGSXP: c_int = 6;
pub const LGLSXP: c_int = 10;
pub const INTSXP: c_int = 13;
pub const REALSXP: c_int = 14;
pub const STRSXP: c_int = 16;
pub const VECSXP: c_int = 19;

extern "C" {
    pub static R_NilValue: SEXP;
    static R_NamesSymbol: SEXP;
    static R_DimSymbol: SEXP;
    static R_DimNamesSymbol: SEXP;
    static R_NaInt: c_int;
    pub static R_NaReal: f64;
    pub fn TYPEOF(x: SEXP) -> c_int;
    fn Rf_xlength(x: SEXP) -> isize;
    fn REAL(x: SEXP) -> *mut f64;
    fn INTEGER(x: SEXP) -> *mut c_int;
    fn LOGICAL(x: SEXP) -> *mut c_int;
    fn VECTOR_ELT(x: SEXP, i: isize) -> SEXP;
    fn SET_VECTOR_ELT(x: SEXP, i: isize, v: SEXP) -> SEXP;
    fn STRING_ELT(x: SEXP, i: isize) -> SEXP;
    fn SET_STRING_ELT(x: SEXP, i: isize, v: SEXP);
    fn R_CHAR(x: SEXP) -> *const c_char;
    fn PRINTNAME(x: SEXP) -> SEXP;
    pub fn CAR(x: SEXP) -> SEXP;
    pub fn CDR(x: SEXP) -> SEXP;
    pub fn TAG(x: SEXP) -> SEXP;
    fn Rf_getAttrib(x: SEXP, a: SEXP) -> SEXP;
    fn Rf_setAttrib(x: SEXP, a: SEXP, v: SEXP) -> SEXP;
    fn Rf_allocVector(t: c_int, n: isize) -> SEXP;
    fn Rf_mkCharLenCE(s: *const c_char, n: c_int, enc: c_int) -> SEXP;
    fn Rf_protect(x: SEXP) -> SEXP;
    fn Rf_unprotect(n: c_int);
    fn R_MakeExternalPtr(p: *mut c_void, tag: SEXP, prot: SEXP) -> SEXP;
    fn R_ExternalPtrAddr(x: SEXP) -> *mut c_void;
    fn R_ClearExternalPtr(x: SEXP);
    fn R_RegisterCFinalizerEx(x: SEXP, f: extern "C" fn(SEXP), onexit: c_int);
    fn R_ToplevelExec(f: extern "C" fn(*mut c_void), d: *mut c_void) -> c_int;
    fn R_CheckUserInterrupt();
}

pub fn len(x: SEXP) -> usize {
    unsafe { Rf_xlength(x) as usize }
}
pub fn ty(x: SEXP) -> c_int {
    unsafe { TYPEOF(x) }
}
pub fn is_null(x: SEXP) -> bool {
    unsafe { x == R_NilValue }
}
fn chr(x: SEXP) -> String {
    unsafe { CStr::from_ptr(R_CHAR(x)).to_string_lossy().into_owned() }
}
pub fn sym(x: SEXP) -> String {
    unsafe { chr(PRINTNAME(x)) }
}
/// Numbers of a double, integer or logical vector; `None` for anything else.
pub fn nums(x: SEXP) -> Option<Vec<f64>> {
    let n = len(x);
    unsafe {
        match TYPEOF(x) {
            REALSXP => Some((0..n).map(|i| *REAL(x).add(i)).collect()),
            INTSXP | LGLSXP => {
                let p = if TYPEOF(x) == INTSXP { INTEGER(x) } else { LOGICAL(x) };
                Some((0..n).map(|i| *p.add(i)).map(|v| if v == R_NaInt { R_NaReal } else { v as f64 }).collect())
            }
            _ => None,
        }
    }
}
pub fn strs(x: SEXP) -> Vec<String> {
    if ty(x) != STRSXP {
        return vec![];
    }
    (0..len(x)).map(|i| unsafe { chr(STRING_ELT(x, i as isize)) }).collect()
}
pub fn names(x: SEXP) -> Vec<String> {
    strs(unsafe { Rf_getAttrib(x, R_NamesSymbol) })
}
pub fn dims(x: SEXP) -> Option<Vec<usize>> {
    let d = unsafe { Rf_getAttrib(x, R_DimSymbol) };
    if is_null(d) { None } else { nums(d).map(|v| v.iter().map(|z| *z as usize).collect()) }
}
pub fn elt(x: SEXP, i: usize) -> SEXP {
    unsafe { VECTOR_ELT(x, i as isize) }
}

/// A named R list, read by name. A missing name is a bug on the R side.
pub struct List {
    x: SEXP,
    names: Vec<String>,
}
impl List {
    pub fn new(x: SEXP) -> List {
        assert!(ty(x) == VECSXP, "expected a list");
        List { x, names: names(x) }
    }
    pub fn get(&self, nm: &str) -> SEXP {
        let i = self.names.iter().position(|z| z == nm).unwrap_or_else(|| panic!("no element `{nm}`"));
        elt(self.x, i)
    }
    pub fn num(&self, nm: &str) -> Vec<f64> {
        nums(self.get(nm)).unwrap_or_else(|| panic!("`{nm}` is not numeric"))
    }
    pub fn one(&self, nm: &str) -> f64 {
        self.num(nm)[0]
    }
    pub fn int(&self, nm: &str) -> Vec<usize> {
        self.num(nm).iter().map(|v| *v as usize).collect()
    }
    /// 1-based R indices as 0-based ones
    pub fn idx(&self, nm: &str) -> Vec<usize> {
        self.num(nm).iter().map(|v| *v as usize - 1).collect()
    }
    pub fn lgl(&self, nm: &str) -> Vec<bool> {
        self.num(nm).iter().map(|v| *v == 1.0).collect()
    }
    pub fn str(&self, nm: &str) -> Vec<String> {
        strs(self.get(nm))
    }
    /// (name, element) pairs of a list element
    pub fn items(&self, nm: &str) -> Vec<(String, SEXP)> {
        let x = self.get(nm);
        let n = names(x);
        (0..len(x)).map(|i| (n.get(i).cloned().unwrap_or_default(), elt(x, i))).collect()
    }
}

/// Values on their way back to R.
pub enum Out {
    Null,
    Num(Vec<f64>),
    Mat(Vec<f64>, usize),
    /// points, as a matrix with columns x and y
    Xy(Vec<[f64; 2]>),
    Int(Vec<i32>),
    Lgl(Vec<bool>),
    Str(String),
    List(Vec<Out>),
    Named(Vec<(&'static str, Out)>),
    /// already an R object (protected by the caller's guard)
    Raw(SEXP),
}

/// Protects an object until dropped; guards must be dropped in reverse order.
pub struct Guard(pub SEXP);
impl Guard {
    pub fn new(x: SEXP) -> Guard {
        unsafe { Guard(Rf_protect(x)) }
    }
}
impl Drop for Guard {
    fn drop(&mut self) {
        unsafe { Rf_unprotect(1) }
    }
}

pub fn new_real(n: usize) -> SEXP {
    unsafe { Rf_allocVector(REALSXP, n as isize) }
}
/// The storage of a double vector, for as long as the caller keeps it protected.
pub unsafe fn real_mut<'a>(x: SEXP) -> &'a mut [f64] {
    std::slice::from_raw_parts_mut(REAL(x), len(x))
}

fn mkchar(s: &str) -> SEXP {
    unsafe { Rf_mkCharLenCE(s.as_ptr() as *const c_char, s.len() as c_int, 1) }
}

impl Out {
    pub fn sexp(self) -> SEXP {
        unsafe {
            match self {
                Out::Null => R_NilValue,
                Out::Raw(x) => x,
                Out::Num(v) => {
                    let g = Guard::new(new_real(v.len()));
                    real_mut(g.0).copy_from_slice(&v);
                    g.0
                }
                Out::Mat(v, nr) => {
                    let d = [nr as i32, if nr == 0 { 0 } else { (v.len() / nr) as i32 }];
                    let g = Guard::new(Out::Num(v).sexp());
                    let e = Guard::new(Out::Int(d.to_vec()).sexp());
                    Rf_setAttrib(g.0, R_DimSymbol, e.0);
                    drop(e);
                    g.0
                }
                Out::Xy(v) => {
                    let z = v.iter().map(|p| p[0]).chain(v.iter().map(|p| p[1])).collect();
                    let g = Guard::new(Out::Mat(z, v.len()).sexp());
                    let c = Guard::new(Rf_allocVector(STRSXP, 2));
                    SET_STRING_ELT(c.0, 0, mkchar("x"));
                    SET_STRING_ELT(c.0, 1, mkchar("y"));
                    let d = Guard::new(Out::List(vec![Out::Null, Out::Raw(c.0)]).sexp());
                    if !v.is_empty() {
                        Rf_setAttrib(g.0, R_DimNamesSymbol, d.0);
                    }
                    drop(d);
                    drop(c);
                    g.0
                }
                Out::Int(v) => {
                    let g = Guard::new(Rf_allocVector(INTSXP, v.len() as isize));
                    std::slice::from_raw_parts_mut(INTEGER(g.0), v.len()).copy_from_slice(&v);
                    g.0
                }
                Out::Lgl(v) => {
                    let g = Guard::new(Rf_allocVector(LGLSXP, v.len() as isize));
                    for (i, b) in v.iter().enumerate() {
                        *LOGICAL(g.0).add(i) = *b as c_int;
                    }
                    g.0
                }
                Out::Str(s) => {
                    let g = Guard::new(Rf_allocVector(STRSXP, 1));
                    SET_STRING_ELT(g.0, 0, mkchar(&s));
                    g.0
                }
                Out::List(v) => {
                    let g = Guard::new(Rf_allocVector(VECSXP, v.len() as isize));
                    for (i, z) in v.into_iter().enumerate() {
                        SET_VECTOR_ELT(g.0, i as isize, z.sexp());
                    }
                    g.0
                }
                Out::Named(v) => {
                    let g = Guard::new(Rf_allocVector(VECSXP, v.len() as isize));
                    let n = Guard::new(Rf_allocVector(STRSXP, v.len() as isize));
                    for (i, (nm, z)) in v.into_iter().enumerate() {
                        SET_STRING_ELT(n.0, i as isize, mkchar(nm));
                        SET_VECTOR_ELT(g.0, i as isize, z.sexp());
                    }
                    Rf_setAttrib(g.0, R_NamesSymbol, n.0);
                    drop(n);
                    g.0
                }
            }
        }
    }
}

/// Runs `f`; a panic comes back to R as a string, which the R side raises.
pub fn guard(f: impl FnOnce() -> Out) -> SEXP {
    static QUIET: std::sync::Once = std::sync::Once::new();
    QUIET.call_once(|| std::panic::set_hook(Box::new(|_| {})));
    let r = catch_unwind(AssertUnwindSafe(f)).unwrap_or_else(|e| {
        let m = e.downcast_ref::<String>().cloned().or_else(|| e.downcast_ref::<&str>().map(|s| s.to_string()));
        Out::Str(m.unwrap_or_else(|| "unknown error".into()))
    });
    r.sexp()
}

/// An R external pointer that owns `x`.
pub fn boxed<T>(x: T) -> SEXP {
    extern "C" fn drop_box<T>(p: SEXP) {
        unsafe {
            let a = R_ExternalPtrAddr(p) as *mut T;
            if !a.is_null() {
                R_ClearExternalPtr(p);
                drop(Box::from_raw(a));
            }
        }
    }
    unsafe {
        let g = Guard::new(R_MakeExternalPtr(Box::into_raw(Box::new(x)) as *mut c_void, R_NilValue, R_NilValue));
        R_RegisterCFinalizerEx(g.0, drop_box::<T>, 1);
        g.0
    }
}
/// The value behind a pointer made by `boxed()`.
pub unsafe fn unbox<'a, T>(p: SEXP) -> &'a mut T {
    let a = R_ExternalPtrAddr(p) as *mut T;
    assert!(!a.is_null(), "stale pointer");
    &mut *a
}

/// Has the user pressed Ctrl-C (or Stop)?
pub fn interrupted() -> bool {
    extern "C" fn check(_: *mut c_void) {
        unsafe { R_CheckUserInterrupt() }
    }
    unsafe { R_ToplevelExec(check, std::ptr::null_mut()) == 0 }
}
