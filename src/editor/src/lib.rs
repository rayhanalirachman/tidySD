//! The page of `sd_app()`: the model being edited, its drawing and every control, compiled to
//! WebAssembly (inst/app/editor.wasm). inst/app/app.js only lends it the browser: elements,
//! events and requests. R (R/app.R) checks, runs and lays out the model, as `simulate()` and
//! `autoplot()` do, so that the page has no second opinion about what a model means.
mod app;
mod dom;
mod draw;
mod json;
mod model;
mod view;

use app::{App, Ask, Event};
use std::cell::RefCell;

thread_local!(static APP: RefCell<App> = RefCell::default());
fn with<T>(f: impl FnOnce(&mut App) -> T) -> T { APP.with(|a| f(&mut a.borrow_mut())) }

/// Room for `n` bytes, which JavaScript fills and gives back in the next call.
#[no_mangle]
pub extern "C" fn room(n: usize) -> *mut u8 { Box::into_raw(vec![0u8; n].into_boxed_slice()) as *mut u8 }
/// # Safety
/// `p` came from `room(n)` and is used once.
unsafe fn bytes(p: *mut u8, n: usize) -> Vec<u8> { Box::from_raw(std::ptr::slice_from_raw_parts_mut(p, n)).into_vec() }
unsafe fn text(p: *mut u8, n: usize) -> String { String::from_utf8_lossy(&bytes(p, n)).into_owned() }

#[no_mangle]
pub extern "C" fn start(dark: u32) { with(|a| a.dark = dark != 0); unsafe { dom::host::post(Ask::Start as u32, std::ptr::null(), 0) } }
#[no_mangle]
pub extern "C" fn paint() { with(App::paint) }
#[no_mangle]
pub extern "C" fn due() { with(App::sync) }
#[no_mangle]
pub extern "C" fn resized() { with(App::resized) }
#[no_mangle]
pub extern "C" fn release() { with(App::release) }
#[no_mangle]
pub extern "C" fn copied() { with(App::copied) }
#[no_mangle]
pub extern "C" fn bye() { with(|a| a.bye()) }
#[no_mangle]
pub extern "C" fn pointer(x: f64, y: f64) { with(|a| a.pointer(x, y)) }
#[no_mangle]
pub extern "C" fn wheel(dx: f64, dy: f64, x: f64, y: f64, zoom: u32) { with(|a| a.wheel(dx, dy, x, y, zoom != 0)) }

fn ask(w: u32) -> Ask { [Ask::Start, Ask::Run, Ask::Arrange, Ask::Code, Ask::Done][w as usize] }
#[no_mangle]
pub extern "C" fn failed(what: u32) { with(|a| a.failed(ask(what))) }
/// # Safety
/// As `bytes()`.
#[no_mangle]
pub unsafe extern "C" fn reply(what: u32, p: *mut u8, n: usize) { let b = bytes(p, n); with(|a| a.reply(ask(what), &b)) }
/// # Safety
/// As `bytes()`.
#[no_mangle]
pub unsafe extern "C" fn key(p: *mut u8, n: usize, command: u32, shift: u32, typing: u32) -> u32 {
    let k = text(p, n);
    with(|a| a.key(&k, command != 0, shift != 0, typing != 0))
}
/// The text of the element's value (`n` bytes), then the key's name (`k` bytes).
/// # Safety
/// As `bytes()`.
#[allow(clippy::too_many_arguments)]
#[no_mangle]
pub unsafe extern "C" fn event(id: u32, ev: u32, p: *mut u8, n: usize, k: usize, x: f64, y: f64, rx: f64, ry: f64, w: f64, shift: u32, button: u32) -> u32 {
    let b = bytes(p, n + k);
    let s = |b: &[u8]| String::from_utf8_lossy(b).into_owned();
    let e = Event { text: s(&b[..n]), key: s(&b[n..]), x, y, rx, ry, w, shift: shift != 0, button };
    with(|a| a.event(id, ev, e))
}
