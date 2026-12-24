// Lends the browser to the editor, which is written in Rust (src/editor) and compiled to editor.wasm.
'use strict';
const EVENTS = ['click', 'input', 'change', 'keydown', 'pointerdown', 'blur', 'pointermove', 'pointerleave'];
const POSTS = ['start', 'run', 'arrange', 'code', 'done'];
const el = new Map([[0, document.getElementById('root')]]);
const pane = () => document.getElementById('pane');
let wasm; let inside = false; let timer;

const str = (p, n) => new TextDecoder().decode(new Uint8Array(wasm.memory.buffer, p, n));
const give = (b) => { const p = wasm.room(b.length); new Uint8Array(wasm.memory.buffer, p, b.length).set(b); return p; };
const utf8 = (s) => new TextEncoder().encode(s);
// Changing the page can itself raise events (a removed field loses focus): those are not the user's.
function call(f, ...a) { if (inside) return 0; inside = true; try { return wasm[f](...a); }
  catch (e) { console.error(e); wasm = new Proxy({}, { get: () => () => 0 }); el.get(0).textContent = 'The editor stopped. Reload this page: R has your changes up to the last run.'; return 0; }
  finally { inside = false; } }

function event(id, k, e) {
  const t = e.currentTarget; const r = t.getBoundingClientRect();
  if (k === 4 && document.activeElement !== document.body) document.activeElement.blur();      // what was typed counts first
  const v = utf8(t.value ?? ''); const key = utf8(e.key || ''); const b = new Uint8Array(v.length + key.length); b.set(v); b.set(key, v.length);
  const x = e.clientX || 0; const y = e.clientY || 0;
  const back = call('event', id, k, give(b), v.length, key.length, x, y, x - r.left, y - r.top, r.width, +!!e.shiftKey, e.button || 0);
  if (back & 1) e.stopPropagation(); if (back & 2) e.preventDefault(); if (back & 4) t.blur();
}

const page = {
  element: (id, p, n, svg) => { const t = str(p, n); el.set(id, svg ? document.createElementNS('http://www.w3.org/2000/svg', t) : document.createElement(t)); },
  text: (id, p, n) => { const s = str(p, n); if (el.has(id)) el.get(id).data = s; else el.set(id, document.createTextNode(s)); },
  append: (a, id) => el.get(a).append(el.get(id)),
  replace: (a, b) => el.get(a).replaceWith(el.get(b)),
  remove: (id) => el.get(id).remove(),
  forget: (id) => el.delete(id),
  attr: (id, k, kn, v, vn) => el.get(id).setAttribute(str(k, kn), str(v, vn)),
  unattr: (id, k, kn) => el.get(id).removeAttribute(str(k, kn)),
  value: (id, p, n) => { const e = el.get(id); const s = str(p, n); if ((e !== document.activeElement || e.type === 'range') && e.value !== s) e.value = s; },   // never under the cursor
  listen: (id, k) => { el.get(id)['on' + EVENTS[k]] = (e) => event(id, k, e); },
  frame: () => {                                                          // with the screen, or at once where the browser holds frames back
    let f; let t; const go = () => { cancelAnimationFrame(f); clearTimeout(t); call('paint'); };
    f = requestAnimationFrame(go); t = setTimeout(go, 50);
  },
  later: (ms) => { clearTimeout(timer); timer = setTimeout(() => call('due'), ms); },
  pane_w: () => pane()?.clientWidth || 0,
  pane_h: () => pane()?.clientHeight || 0,
  post: async (k, p, n) => {
    const body = str(p, n);
    try {
      const r = await fetch(POSTS[k] + location.search, { method: 'POST', body });
      const b = new Uint8Array(await r.arrayBuffer()); const at = give(b); call('reply', k, at, b.length);
    } catch (e) { console.error(e); call('failed', k); }
    if (k === 0) ready();
  },
  beacon: (p, n) => navigator.sendBeacon('bye' + location.search, str(p, n)),
  copy: (p, n) => navigator.clipboard.writeText(str(p, n)).then(() => call('copied')),
  save: (f, fn, p, n) => {
    const a = document.createElement('a'); a.download = str(f, fn); a.href = URL.createObjectURL(new Blob([str(p, n)], { type: 'text/plain' }));
    a.click(); URL.revokeObjectURL(a.href);
  },
};

function ready() {
  if (!pane()) return;
  new ResizeObserver(() => call('resized')).observe(pane());
  pane().addEventListener('wheel', (e) => { e.preventDefault(); const r = pane().getBoundingClientRect();
    call('wheel', e.deltaX, e.deltaY, e.clientX - r.left, e.clientY - r.top, +(e.ctrlKey || e.metaKey)); }, { passive: false });
  addEventListener('pointermove', (e) => call('pointer', e.clientX, e.clientY));
  addEventListener('pointerup', () => call('release')); addEventListener('pointercancel', () => call('release'));
  addEventListener('keydown', (e) => { const k = utf8(e.key || ''); const typing = /INPUT|TEXTAREA|SELECT/.test(e.target.tagName) && e.target.type !== 'range';
    if (call('key', give(k), k.length, +(e.metaKey || e.ctrlKey), +e.shiftKey, +typing) & 2) e.preventDefault(); });
  new WebSocket('ws://' + location.host + '/' + location.search);        // R sees it drop when this page goes
  addEventListener('pagehide', () => call('bye'));                       // with the last changes
}

WebAssembly.instantiateStreaming(fetch('editor.wasm'), { page }).then((w) => {
  wasm = w.instance.exports; call('start', +matchMedia('(prefers-color-scheme: dark)').matches);
}).catch((e) => { document.getElementById('root').textContent = 'The editor could not start: ' + e.message; });
