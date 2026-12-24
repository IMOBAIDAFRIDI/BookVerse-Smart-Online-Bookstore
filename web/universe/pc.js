// The computers of the BookVerse library: a small desktop with working programs, shown full screen
// when a reader sits down at one of the PCs in the Computer Room.
// The network is used only when the reader searches: Wikipedia and Wiktionary (open APIs, no key).
// Notes and code stay in this browser. Nothing here can order, pay or change an account.
import { GAMES, GAMES_CSS } from './games.js?v=202612241556';
import { PDF_CSS, reader, warm } from './pdf.js?v=202612241556';
const CSS = `
#pc { position: fixed; inset: var(--pc-top, 62px) 0 var(--pc-bottom, 0px) 0; z-index: 20; display: none; flex-direction: column; background: #050914; color: #e2e8f0; font: 14px/1.5 system-ui, -apple-system, Segoe UI, Roboto, sans-serif; user-select: text; -webkit-user-select: text; touch-action: auto; opacity: 0; transition: opacity .25s; }
#pc.on { opacity: 1; }
#pc * { box-sizing: border-box; }
#pc .desk { position: relative; flex: 1; min-height: 0; overflow: hidden; background: radial-gradient(120% 90% at 15% 0%, #3b1d8f 0%, transparent 55%), radial-gradient(110% 90% at 95% 100%, #0b7285 0%, transparent 55%), #0a0f24; }
#pc .icons { position: absolute; inset: 0; padding: 18px; display: grid; grid-template-columns: repeat(auto-fill, 104px);  gap: 8px; align-content: start; overflow: auto; }
#pc .icons button { height: 100px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 7px; background: none; border: 0; border-radius: 14px; color: #fff; font: 600 12.5px system-ui, sans-serif; cursor: pointer; text-shadow: 0 1px 4px #000; }
#pc .icons button:hover, #pc .icons button:focus-visible { background: #ffffff1f; outline: 2px solid #5eead4; }
#pc .icons i { width: 50px; height: 50px; border-radius: 14px; display: grid; place-items: center; font: 26px system-ui; background: var(--c); box-shadow: 0 6px 16px #0006; }
#pc .icons h4 { grid-column: 1 / -1; margin: 12px 6px 2px; font: 700 14px system-ui, sans-serif; color: #dbeafe; text-shadow: 0 1px 4px #000; }
#pc .shelf { display: grid; grid-template-columns: repeat(auto-fill, minmax(118px, 1fr)); gap: 14px; align-content: start; }
#pc .folder, #pc .book { display: flex; flex-direction: column; align-items: center; gap: 7px; background: none; border: 0; border-radius: 12px; padding: 9px 5px; color: #e2e8f0; font: 600 13px/1.3 system-ui, sans-serif; cursor: pointer; text-align: center; min-width: 0; }
#pc .folder:hover, #pc .book:hover, #pc .folder:focus-visible, #pc .book:focus-visible { background: #ffffff1c; }
#pc .folder i { font: 46px/1 system-ui; } #pc .folder small { font-weight: 400; }
#pc .cover { width: 92px; height: 132px; border-radius: 4px 9px 9px 4px; box-shadow: inset 7px 0 0 #0003, 0 6px 16px #0007; display: flex; flex-direction: column; justify-content: space-between; padding: 12px 8px 9px 14px; overflow: hidden; color: #fff; font: 700 11.5px/1.25 Georgia, serif; text-align: left; background: var(--c) center / cover; }
#pc .cover span { display: -webkit-box; -webkit-line-clamp: 5; -webkit-box-orient: vertical; overflow: hidden; } #pc .cover em { font: 400 9.5px/1.2 Georgia, serif; opacity: .85; max-height: 24px; overflow: hidden; }
#pc .book b { display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; overflow-wrap: anywhere; } #pc .tag { font: 600 11px system-ui, sans-serif; color: #5eead4; }
#pc .bar { height: 46px; flex: none; display: flex; align-items: center; gap: 6px; padding: 0 10px; background: #0b1022f2; border-top: 1px solid #ffffff1a; overflow-x: auto; }
#pc button.b, #pc .bar button { background: #ffffff14; color: #e2e8f0; border: 1px solid #ffffff1f; border-radius: 10px; padding: 7px 12px; font: 600 13px system-ui, sans-serif; cursor: pointer; white-space: nowrap; }
#pc button:focus-visible, #pc input:focus-visible, #pc textarea:focus-visible, #pc select:focus-visible { outline: 2px solid #5eead4; outline-offset: 1px; }
#pc button.b.go { background: #5eead4; color: #04121a; border-color: transparent; }
#pc .bar .off { background: #7f1d1d; } #pc .bar .sp { flex: 1; } #pc .bar time { font-variant-numeric: tabular-nums; padding: 0 6px; }
#pc .bar button.cur { border-color: #5eead4; }
#pc .win { position: absolute; display: flex; flex-direction: column; background: #101730; border: 1px solid #ffffff2b; border-radius: 14px; box-shadow: 0 24px 60px #000a; overflow: hidden; min-width: 280px; }
#pc .win.max { inset: 0 !important; width: auto !important; height: auto !important; border-radius: 0; border: 0; }
#pc .win > header { display: flex; align-items: center; gap: 8px; height: 42px; flex: none; padding: 0 6px 0 14px; background: #1a2342; font-weight: 700; cursor: grab; touch-action: none; user-select: none; -webkit-user-select: none; }
#pc .win > header span { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
#pc .win > header button { width: 34px; height: 30px; border: 0; border-radius: 8px; background: none; color: #cbd5e1; font-size: 16px; cursor: pointer; }
#pc .win > header button:hover { background: #ffffff22; }
#pc .body { flex: 1; min-height: 0; overflow: auto; padding: 14px; display: flex; flex-direction: column; gap: 10px; }
#pc .row { display: flex; gap: 8px; flex-wrap: wrap; align-items: center; }
#pc input, #pc textarea, #pc select { background: #070c1c; color: #f1f5f9; border: 1px solid #ffffff2b; border-radius: 10px; padding: 9px 12px; font: 15px system-ui, sans-serif; min-width: 0; }
#pc input.grow { flex: 1; } #pc textarea { width: 100%; resize: none; line-height: 1.55; }
#pc .list { display: flex; flex-direction: column; gap: 6px; }
#pc .item { display: block; width: 100%; text-align: left; background: #ffffff0d; border: 1px solid #ffffff14; border-radius: 11px; padding: 9px 13px; color: inherit; font: inherit; cursor: pointer; }
#pc .item:hover { background: #ffffff1c; } #pc .item b { display: block; } #pc small, #pc .dim { color: #a7b3c9; }
#pc article { max-width: 760px; } #pc article h2 { margin: 4px 0 8px; font-size: 24px; } #pc article h3 { margin: 18px 0 4px; } #pc article p { margin: 0 0 10px; }
#pc article img { float: right; max-width: 38%; border-radius: 10px; margin: 0 0 10px 16px; } #pc a { color: #7dd3fc; }
#pc .calc { display: grid; grid-template-columns: repeat(5, 1fr); gap: 7px; } #pc .calc button { padding: 13px 0; font-size: 16px; }
#pc .split { flex: 1; min-height: 0; display: grid; grid-template-columns: 190px 1fr; gap: 12px; } #pc .code { grid-template-columns: 1fr 1fr; }
#pc .split > * { min-height: 0; } #pc .split .list { overflow: auto; }
#pc iframe { width: 100%; height: 100%; border: 0; border-radius: 10px; background: #fff; }
#pc .boot { position: absolute; inset: 0; display: grid; place-content: center; justify-items: center; gap: 14px; background: #04060e; z-index: 9; font-weight: 700; letter-spacing: .06em; transition: opacity .35s; }
#pc .boot u { width: 180px; height: 4px; border-radius: 4px; background: linear-gradient(90deg, #5eead4 0 50%, #1f2a4a 50%) 100% 0 / 200% 100%; animation: pcboot .8s linear forwards; }
@keyframes pcboot { to { background-position: 0 0; } }
#pc .bar .off { position: sticky; right: 0; }
#pc .bar time { white-space: nowrap; }
@media (max-width: 700px) { #pc .bar time { display: none; } #pc .icons { grid-template-columns: repeat(auto-fill, minmax(88px, 1fr)); padding: 12px; } #pc .split, #pc .code { grid-template-columns: 1fr; grid-template-rows: 120px 1fr; } #pc .code { grid-template-rows: 1fr 1fr; } #pc article img { float: none; max-width: 100%; margin: 0 0 10px; } }
${GAMES_CSS}
${PDF_CSS}
#pc .bar span button { max-width: 210px; overflow: hidden; text-overflow: ellipsis; flex: none; }
@media (prefers-reduced-motion: reduce) { #pc, #pc .boot { transition: none; } #pc .boot u { animation-duration: .01s; } }`;

const h = (tag, props = {}, ...kids) => {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) { if (k === 'style') e.style.cssText = v; else if (k in e) e[k] = v; else e.setAttribute(k, v); }
  e.append(...kids.filter((x) => x !== null && x !== undefined)); return e;
};
const load = (k, d) => { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch (_) { return d; } };
const save = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); return true; } catch (_) { return false; } };
const plain = (html) => new DOMParser().parseFromString(String(html), 'text/html').body.textContent.trim(); // markup from outside is never put into the page

/** Arrow keys move to the nearest button in that direction, whatever the layout; Enter presses it. */
function arrows(root, sel) {
  root.addEventListener('keydown', (e) => {
    const d = { ArrowRight: [1, 0], ArrowLeft: [-1, 0], ArrowDown: [0, 1], ArrowUp: [0, -1] }[e.key], a = document.activeElement; if (!d || !a || !a.matches(sel)) return;
    const mid = (x) => { const r = x.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; }, [x, y] = mid(a); let b = null, bs = 1e9;
    for (const k of root.querySelectorAll(sel)) { if (k === a) continue; const [u, v] = mid(k), along = (u - x) * d[0] + (v - y) * d[1], off = Math.abs((u - x) * d[1]) + Math.abs((v - y) * d[0]); if (along < 12) continue; const s = along + off * 3; if (s < bs) { bs = s; b = k; } }
    e.preventDefault(); if (b) { b.focus(); b.scrollIntoView({ block: 'nearest' }); }
  });
}

/** Calculator: + - * / ^ % ! ( ) and functions, worked out by a small parser (no eval). */
export function calculate(text, deg = true) {
  const src = text.toLowerCase().replace(/×/g, '*').replace(/÷/g, '/').replace(/−/g, '-').replace(/π/g, 'pi').replace(/√/g, 'sqrt').replace(/,/g, '');
  const T = src.match(/\d*\.?\d+(?:e[+-]?\d+)?|[a-z]+|[-+*/^%!()]/g) || [];
  if (T.join('') !== src.replace(/\s+/g, '')) throw new Error('I do not know that sign');
  let i = 0; const a = deg ? Math.PI / 180 : 1;
  const F = { sin: (x) => Math.sin(x * a), cos: (x) => Math.cos(x * a), tan: (x) => Math.tan(x * a), asin: (x) => Math.asin(x) / a, acos: (x) => Math.acos(x) / a, atan: (x) => Math.atan(x) / a, sqrt: Math.sqrt, ln: Math.log, log: Math.log10, abs: Math.abs, exp: Math.exp, round: Math.round };
  const sum = () => { let v = product(); while (T[i] === '+' || T[i] === '-') v = T[i++] === '+' ? v + product() : v - product(); return v; };
  const product = () => { let v = sign(); for (;;) { if (T[i] === '*') { i++; v *= sign(); } else if (T[i] === '/') { i++; v /= sign(); } else if (T[i] !== undefined && /^[\d.a-z(]/.test(T[i])) v *= power(); else return v; } };
  const sign = () => (T[i] === '-' ? (i++, -sign()) : T[i] === '+' ? (i++, sign()) : power());
  const power = () => { const v = after(); if (T[i] === '^') { i++; return v ** sign(); } return v; };
  const after = () => { let v = atom(); for (;;) { if (T[i] === '!') { i++; if (v < 0 || v > 170 || v % 1) throw new Error('! needs a whole number up to 170'); let r = 1; for (let k = 2; k <= v; k++) r *= k; v = r; } else if (T[i] === '%') { i++; v /= 100; } else return v; } };
  const atom = () => {
    const t = T[i++]; if (t === undefined) throw new Error('Something is missing at the end');
    if (t === '(') { const v = sum(); if (T[i] === ')') i++; else if (T[i] !== undefined) throw new Error('A bracket is missing'); return v; }
    if (/^[\d.]/.test(t)) return parseFloat(t);
    if (t === 'pi') return Math.PI; if (t === 'e') return Math.E;
    if (F[t]) return F[t](atom());
    throw new Error(`I do not know "${t}"`);
  };
  const v = sum(); if (i < T.length) throw new Error('Please check the brackets');
  if (!Number.isFinite(v)) throw new Error('No result (division by zero?)');
  return +v.toPrecision(12);
}

export function createPc({ post, onOpen, onClose, inApp }) {
  let root = null, desk, tabs, icons, z = 1, host = { books: null }; const wins = new Map();
  const small = () => innerWidth < 700;
  const go = (path) => post({ type: 'pcGo', path });

  function build() {
    document.head.append(h('style', { textContent: CSS }));
    icons = h('div', { className: 'icons' }); desk = h('div', { className: 'desk' }, icons); tabs = h('span', { className: 'row', style: 'flex-wrap:nowrap' });
    const clock = h('time'); const tick = () => { clock.textContent = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }); }; tick(); setInterval(tick, 10000);
    root = h('div', { id: 'pc', role: 'dialog', 'aria-label': 'Library computer' }, desk, h('div', { className: 'bar' },
      h('button', { textContent: '🏠 Desktop', onclick: () => { wins.forEach((w) => { w.el.style.display = 'none'; }); mark(null); icons.firstChild.focus(); } }), tabs, h('span', { className: 'sp' }), clock,
      h('button', { className: 'off', textContent: '⏻ Shut down', title: 'Leave the computer (Esc)', onclick: close })));
    document.body.append(root);
    for (const a of APPS) { if (a.title) icons.append(h('h4', { textContent: a.title })); else if (!a.when || a.when()) icons.append(h('button', { onclick: () => open(a), 'data-app': a.id }, h('i', { style: `--c:${a.color}`, textContent: a.icon }), a.name)); }
    arrows(icons, 'button'); // Enter opens (the button's own behaviour), Esc closes
    for (const t of ['keydown', 'keyup']) root.addEventListener(t, (e) => { e.stopPropagation(); if (t === 'keydown' && e.key === 'Escape') { e.preventDefault(); esc(); } });
    for (const t of ['pointerdown', 'pointermove', 'pointerup']) root.addEventListener(t, (e) => e.stopPropagation());
  }
  const top = () => [...wins.values()].filter((w) => w.el.style.display !== 'none').sort((a, b) => b.el.style.zIndex - a.el.style.zIndex)[0];
  const mark = (id) => wins.forEach((w, k) => w.tab.classList.toggle('cur', k === id));
  function front(id) { const w = wins.get(id); w.el.style.display = 'flex'; w.el.style.zIndex = ++z; mark(id); }
  function esc() { const w = top(); if (w) { w.close(); const n = top(); if (n && !n.el.contains(document.activeElement)) focus(); } else close(); }

  function open(app) {
    if (app.run) return app.run();
    if (wins.has(app.id)) { front(app.id); return; }
    const body = h('div', { className: 'body' }), n = wins.size % 5, W = desk.clientWidth, H = desk.clientHeight;
    const head = h('header', {}, h('span', { textContent: `${app.icon}  ${app.name}` }));
    const el = h('section', { className: 'win', 'aria-label': app.name, style: `left:${Math.min(130 + n * 34, W * .3)}px;top:${18 + n * 26}px;width:${Math.min(app.w || 760, W - 40)}px;height:${Math.min(app.h || 520, H - 40)}px` }, head, body);
    const tab = h('button', { textContent: `${app.icon} ${app.name}`, onclick: () => front(app.id) });
    let stop = null; const shut = () => { if (typeof stop === 'function') stop(); el.remove(); tab.remove(); wins.delete(app.id); const w = top(); if (w) mark([...wins].find(([, v]) => v === w)[0]); else icons.querySelector(`[data-app="${app.id}"]`)?.focus(); if (w && app.id.startsWith('pdf-')) (w.el.querySelector(`[data-book="${app.id.slice(4)}"]`) || w.el.querySelector('button')).focus(); };
    head.append(h('button', { textContent: '▢', title: 'Full size', onclick: () => el.classList.toggle('max') }), h('button', { textContent: '✕', title: 'Close (Esc)', onclick: shut }));
    let d = null;
    head.addEventListener('pointerdown', (e) => { if (e.target.tagName === 'BUTTON' || el.classList.contains('max')) return; d = [e.clientX - el.offsetLeft, e.clientY - el.offsetTop]; head.setPointerCapture(e.pointerId); });
    head.addEventListener('pointermove', (e) => { if (d) { el.style.left = `${Math.max(60 - el.offsetWidth, Math.min(desk.clientWidth - 60, e.clientX - d[0]))}px`; el.style.top = `${Math.max(0, Math.min(desk.clientHeight - 42, e.clientY - d[1]))}px`; } });
    for (const t of ['pointerup', 'pointercancel']) head.addEventListener(t, () => { d = null; });
    el.addEventListener('pointerdown', () => front(app.id));
    if (small()) el.classList.add('max');
    desk.append(el); tabs.append(tab); wins.set(app.id, { el, tab, close: shut, app }); front(app.id);
    stop = app.build(body);
    if (!body.contains(document.activeElement)) body.querySelector('button, input, canvas[tabindex]')?.focus(); // the keyboard works in the new window at once
  }

  // ------------------------------------------------------------------ programs
  const note = (t) => h('p', { className: 'dim', textContent: t, style: 'margin:0' });
  async function get(url) { const r = await fetch(url); if (r.status === 404) return null; if (!r.ok) throw new Error(r.status); return r.json(); }
  const offline = (e) => note(e && e.message === '429' ? 'This service is busy right now. Please try again in a minute.' : 'Could not reach the internet. Please check the connection and try again.');

  function catalogue(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'Title, author or subject', 'aria-label': 'Search the books' }), list = h('div', { className: 'list' }), count = note('');
    const show = () => {
      if (!host.books) { list.replaceChildren(h('button', { className: 'b go', textContent: 'Open the book search', onclick: () => go('/search') })); return; }
      const words = q.value.toLowerCase().split(/\s+/).filter(Boolean);
      const hit = host.books.filter((b) => { const s = `${b.t} ${b.a} ${b.c}`.toLowerCase(); return words.every((w) => s.includes(w)); });
      count.textContent = `${hit.length} of ${host.books.length} books${hit.length > 60 ? ' – the first 60 are shown' : ''}`;
      list.replaceChildren(...hit.slice(0, 60).map((b) => h('button', { className: 'item', onclick: () => go(`/book/${b.i}`) }, h('b', { textContent: b.t }), h('small', { textContent: `${b.a} · ${b.c}${b.f ? ' · free to read here' : ''}` }))));
      if (!hit.length) list.append(note('No book found. Try fewer or other words.'));
    };
    q.oninput = show; catalogue.refresh = show; body.append(h('div', { className: 'row' }, q), count, list); show(); q.focus();
  }
  // ---- the Books folder: a folder for every subject, a click on a book opens its free sample
  const COLORS = ['#7b1f2b', '#1f3a5f', '#1f5f4a', '#6d2e46', '#7a4a12', '#3b2a6b', '#0f5c6b', '#5a3a2a'];
  const hash = (t) => { let x = 7; for (const c of String(t)) x = (x * 31 + c.charCodeAt(0)) >>> 0; return x; };
  /** Opens in its own window, like a PDF on a laptop. An older app that gives no address opens its own reader. */
  const openBook = (b) => {
    if (!b.s) return go(`/book/${b.i}`); if (!host.sample) return go(`/sample/${b.i}`);
    open({ id: `pdf-${b.i}`, name: b.t, icon: '📕', w: 1000, h: 2000, build: (body) => reader(body, b, host.sample + encodeURIComponent(b.i), { h, load, save, go }) });
  };
  function books(body) {
    warm().catch(() => {}); // the PDF program is ready by the time a book is chosen
    const at = h('div', { className: 'row' }), shelf = h('div', { className: 'shelf' }); let where = null;
    const link = (t, f) => h('button', { className: 'b', textContent: t, onclick: f });
    const folder = (name, list) => h('button', { className: 'folder', onclick: () => inside(name, list) }, h('i', { textContent: '📁' }), name, h('small', { textContent: `${list.length} book${list.length === 1 ? '' : 's'}` }));
    function top() {
      where = null; at.replaceChildren(h('b', { textContent: '📁 Books' }));
      if (!host.books) { shelf.replaceChildren(note('The books are coming…')); return; }
      const by = new Map(); for (const b of host.books) for (const c of (b.c ? b.c.split(', ') : ['Other'])) (by.get(c) || by.set(c, []).get(c)).push(b);
      shelf.replaceChildren(folder('All books', host.books), ...[...by].sort((a, b) => a[0].localeCompare(b[0])).map(([c, l]) => folder(c, l))); shelf.firstChild.focus();
    }
    function inside(name, list, n = 48) {
      where = name; const q = h('input', { type: 'search', className: 'grow', placeholder: `Search in ${name}`, 'aria-label': `Search in ${name}`, style: 'min-width:120px' }), sorted = list.slice().sort((a, b) => a.t.localeCompare(b.t));
      at.replaceChildren(link('‹ Books', top), h('b', { textContent: `📂 ${name}` }), q);
      const draw = (focus) => {
        const w = q.value.toLowerCase(), hit = w ? sorted.filter((b) => `${b.t} ${b.a}`.toLowerCase().includes(w)) : sorted;
        shelf.replaceChildren(...hit.slice(0, n).map((b) => {
          const cover = h('div', { className: 'cover', style: `--c:${COLORS[hash(b.i) % COLORS.length]}` }, h('span', { textContent: b.t }), h('em', { textContent: b.a }));
          if (b.u) { const im = new Image(); im.onload = () => { cover.replaceChildren(); cover.style.backgroundImage = `url("${im.src.replace(/["\\\n]/g, encodeURIComponent)}")`; cover.style.padding = '0'; }; im.src = b.u; }
          return h('button', { className: 'book', 'data-book': b.i, title: b.s ? `Read the free sample of "${b.t}"` : `About "${b.t}"`, onclick: () => openBook(b) }, cover, h('b', { textContent: b.t }), h('span', { className: 'tag', textContent: b.s ? '▶ Read sample' : 'About this book' }));
        }), hit.length > n ? h('button', { className: 'folder', onclick: () => { const k = n; n += 48; draw(); shelf.children[k].focus(); } }, h('i', { textContent: '➕' }), 'Show more', h('small', { textContent: `${hit.length - n} left` })) : '', hit.length ? '' : note('No book found.'));
        if (focus && shelf.firstChild && shelf.firstChild.focus) shelf.firstChild.focus();
      };
      q.oninput = () => { n = 48; draw(); }; q.onkeydown = (e) => { if (e.key === 'ArrowDown' || e.key === 'Enter') { e.preventDefault(); const f = shelf.querySelector('button'); if (f) f.focus(); } }; draw(true); body.scrollTop = 0;
    }
    books.refresh = () => { if (where === null) top(); }; arrows(shelf, 'button'); body.append(at, note('Click a book to open its free sample as a PDF.'), shelf); top();
  }
  const kit = { h, load, save, inApp, touch: matchMedia('(pointer: coarse)').matches };
  function wiki(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'What do you want to know?', 'aria-label': 'Search the encyclopedia' });
    const lang = h('select', { 'aria-label': 'Language' }, ...[['en', 'English'], ['ur', 'اردو'], ['hi', 'हिन्दी'], ['ar', 'العربية']].map(([v, t]) => h('option', { value: v, textContent: t }))), out = h('div', { className: 'list' });
    const api = (p) => get(`https://${lang.value}.wikipedia.org/w/api.php?${new URLSearchParams({ format: 'json', origin: '*', action: 'query', ...p })}`);
    let turn = 0;
    const article = async (title) => {
      const me = ++turn; out.replaceChildren(note('Opening…'));
      try {
        const r = await api({ prop: 'extracts|pageimages', explaintext: '1', redirects: '1', pithumbsize: '480', titles: title }); if (me !== turn) return;
        const pg = Object.values(r.query.pages)[0], art = h('article', { dir: /ur|ar/.test(lang.value) ? 'rtl' : 'ltr' }, h('h2', { textContent: pg.title }));
        if (pg.thumbnail) art.append(h('img', { src: pg.thumbnail.source, alt: '' }));
        for (const line of (pg.extract || 'This page has no text.').split('\n')) { const m = line.match(/^(=+)\s*(.*?)\s*=+$/); if (m) art.append(h('h3', { textContent: m[2] })); else if (line.trim()) art.append(h('p', { textContent: line })); }
        const url = `https://${lang.value}.wikipedia.org/wiki/${encodeURIComponent(pg.title.replace(/ /g, '_'))}`;
        out.replaceChildren(h('div', { className: 'row' }, h('button', { className: 'b', textContent: '‹ Results', onclick: find })), art, inApp ? note(`Text: Wikipedia, CC BY-SA 4.0 · ${url}`) : h('p', { className: 'dim' }, 'Text: Wikipedia, CC BY-SA 4.0 · ', h('a', { href: url, target: '_blank', rel: 'noopener', textContent: 'open the original page' })));
        body.scrollTop = 0;
      } catch (e) { if (me === turn) out.replaceChildren(offline(e)); }
    };
    const find = async () => {
      if (!q.value.trim()) return; const me = ++turn; out.replaceChildren(note('Searching…'));
      try {
        const r = await api({ list: 'search', srsearch: q.value, srlimit: '12' }); if (me !== turn) return;
        const s = (r.query && r.query.search) || [];
        out.replaceChildren(...(s.length ? s.map((x) => h('button', { className: 'item', onclick: () => article(x.title) }, h('b', { textContent: x.title }), h('small', { textContent: `${plain(x.snippet)}…` }))) : [note('Nothing found. Try other words.')]));
      } catch (e) { if (me === turn) out.replaceChildren(offline(e)); }
    };
    q.onkeydown = (e) => { if (e.key === 'Enter') find(); };
    body.append(h('div', { className: 'row' }, q, lang, h('button', { className: 'b go', textContent: 'Search', onclick: find })), out); q.focus();
  }
  /** The same dictionary page as plain text, for when the definitions service does not answer. */
  async function fromText(w) {
    const r = await get(`https://en.wiktionary.org/w/api.php?${new URLSearchParams({ format: 'json', origin: '*', action: 'query', prop: 'extracts', explaintext: '1', redirects: '1', titles: `${w}|${w.toLowerCase()}` })}`), en = [];
    for (const pg of Object.values((r.query && r.query.pages) || {})) {
      let on = false, part = null, first = false;
      for (const line of (pg.extract || '').split('\n').map((x) => x.trim()).filter(Boolean)) {
        const m = line.match(/^(=+)\s*(.*?)\s*=+$/);
        if (m) { if (m[1].length === 2) on = m[2] === 'English'; part = on && /^(Noun|Verb|Adjective|Adverb|Pronoun|Preposition|Conjunction|Interjection|Determiner|Numeral|Proper noun|Phrase)$/.test(m[2]) ? { partOfSpeech: m[2], definitions: [] } : null; if (part) en.push(part); first = true; } else if (part && !first) part.definitions.push({ definition: line }); else first = false; // the first line only repeats the word
      }
      if (en.length) break;
    }
    return { en: en.filter((p) => p.definitions.length) };
  }
  function dictionary(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'An English word', 'aria-label': 'Word' }), out = h('div', { className: 'list' }); let turn = 0;
    const find = async () => {
      const w = q.value.trim(); if (!w) return; const me = ++turn; out.replaceChildren(note('Looking it up…'));
      try {
        const page = (x) => get(`https://en.wiktionary.org/api/rest_v1/page/definition/${encodeURIComponent(x)}`).catch(() => null);
        const r = (await page(w)) || (w !== w.toLowerCase() ? await page(w.toLowerCase()) : null) || (await fromText(w)); if (me !== turn) return;
        const parts = (r && r.en) || [];
        out.replaceChildren(...(parts.length ? parts.map((p) => { const ol = h('ol', { style: 'margin:4px 0 8px;padding-left:22px' }); p.definitions.map((d) => plain(d.definition)).filter(Boolean).slice(0, 8).forEach((t) => ol.append(h('li', { textContent: t }))); return h('div', {}, h('b', { textContent: p.partOfSpeech }), ol); }) : [note(`"${w}" was not found. Please check the spelling.`)]), parts.length ? note('From Wiktionary, CC BY-SA 4.0') : '');
      } catch (e) { if (me === turn) out.replaceChildren(offline(e)); }
    };
    q.onkeydown = (e) => { if (e.key === 'Enter') find(); };
    body.append(h('div', { className: 'row' }, q, h('button', { className: 'b go', textContent: 'Look up', onclick: find })), out); q.focus();
  }
  function notes(body) {
    let all = load('bv_pc_notes', []); if (!Array.isArray(all) || !all.length) all = [{ id: 1, text: '' }];
    let cur = all[0]; const list = h('div', { className: 'list' }), ta = h('textarea', { placeholder: 'Write here. The first line is the title.', 'aria-label': 'Note' }), state = note('Saved in this browser only');
    const title = (n) => (n.text.split('\n').find((x) => x.trim()) || 'New note').slice(0, 40);
    const draw = () => list.replaceChildren(...all.map((n) => h('button', { className: 'item', style: n === cur ? 'border-color:#5eead4' : '', textContent: title(n), onclick: () => { cur = n; ta.value = n.text; draw(); ta.focus(); } })));
    ta.oninput = () => { cur.text = ta.value; state.textContent = save('bv_pc_notes', all) ? 'Saved in this browser only' : 'Could not be saved: this browser does not keep data'; draw(); };
    const add = () => { cur = { id: Date.now(), text: '' }; all.unshift(cur); ta.value = ''; draw(); ta.focus(); };
    const del = () => { if (cur.text.trim() && del.sure !== cur.id) { del.sure = cur.id; state.textContent = 'Press Delete again to remove this note'; return; } all = all.filter((n) => n !== cur); if (!all.length) all = [{ id: 1, text: '' }]; cur = all[0]; ta.value = cur.text; save('bv_pc_notes', all); state.textContent = 'Saved in this browser only'; draw(); };
    const file = () => { const u = URL.createObjectURL(new Blob([cur.text], { type: 'text/plain' })); h('a', { href: u, download: `${title(cur).replace(/[^\p{L}\p{N} _-]/gu, '') || 'note'}.txt` }).click(); setTimeout(() => URL.revokeObjectURL(u), 5000); };
    ta.value = cur.text; draw();
    body.append(h('div', { className: 'row' }, h('button', { className: 'b go', textContent: '+ New', onclick: add }), inApp ? null : h('button', { className: 'b', textContent: 'Download .txt', onclick: file }), h('button', { className: 'b', textContent: 'Delete', onclick: del }), state), h('div', { className: 'split' }, list, ta)); ta.focus();
  }
  function calculator(body) {
    const inp = h('input', { inputMode: 'text', style: 'font-size:22px;text-align:right', 'aria-label': 'Calculation' }), res = h('div', { style: 'text-align:right;font-size:28px;font-weight:700;min-height:42px;overflow-wrap:anywhere', role: 'status' }), hist = h('div', { className: 'list' });
    let deg = true; const mode = h('button', { className: 'b', textContent: 'Degrees', onclick: () => { deg = !deg; mode.textContent = deg ? 'Degrees' : 'Radians'; live(); } });
    const live = () => { try { res.textContent = inp.value.trim() ? `= ${calculate(inp.value, deg)}` : ''; res.style.color = ''; } catch (_) { res.textContent = ''; } };
    const run = () => { if (!inp.value.trim()) return; try { const v = calculate(inp.value, deg), t = inp.value; hist.prepend(h('button', { className: 'item', textContent: `${t} = ${v}`, onclick: () => { inp.value = t; live(); } })); while (hist.children.length > 6) hist.lastChild.remove(); inp.value = String(v); res.textContent = ''; } catch (e) { res.textContent = e.message; res.style.color = '#fca5a5'; } };
    const put = (t) => { inp.setRangeText(t, inp.selectionStart, inp.selectionEnd, 'end'); live(); };
    const keys = ['7', '8', '9', '÷', 'sin(', '4', '5', '6', '×', 'cos(', '1', '2', '3', '-', 'tan(', '0', '.', '(', ')', '+', '√(', '^', '%', '!', 'π', 'log(', 'ln(', '⌫', 'C', '='];
    inp.oninput = live; inp.onkeydown = (e) => { if (e.key === 'Enter' || e.key === '=') { e.preventDefault(); run(); } };
    body.append(h('div', { className: 'row' }, mode), inp, res, h('div', { className: 'calc' }, ...keys.map((k) => h('button', { className: k === '=' ? 'b go' : 'b', textContent: k.replace('(', k.length > 1 ? '' : '('), onclick: () => { if (k === '=') run(); else if (k === 'C') { inp.value = ''; live(); } else if (k === '⌫') { const s = inp.selectionStart; if (s) { inp.setRangeText('', s - 1, inp.selectionEnd, 'end'); live(); } } else put(k); } }))), hist); if (!small()) inp.focus();
  }
  function code(body) {
    const first = '<h1 id="t">Hello, reader!</h1>\n<button onclick="more()">Read a page</button>\n\n<style>\n  body { font-family: sans-serif; text-align: center; background: #eef2ff }\n  button { padding: 10px 20px; font-size: 16px }\n</style>\n\n<script>\n  let pages = 0;\n  function more() {\n    pages++;\n    t.textContent = "You have read " + pages + " pages";\n  }\n</script>';
    const ta = h('textarea', { value: load('bv_pc_code', first), spellcheck: false, 'aria-label': 'Your code', style: 'font:14px/1.5 ui-monospace,Consolas,monospace;white-space:pre;overflow:auto' }), view = h('div');
    // the reader's own page runs in a closed box: no access to this website, its account or its data
    const run = () => { save('bv_pc_code', ta.value); view.replaceChildren(h('iframe', { sandbox: 'allow-scripts', title: 'Result', srcdoc: ta.value })); };
    ta.onkeydown = (e) => { if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) { e.preventDefault(); run(); } };
    body.append(h('div', { className: 'row' }, h('button', { className: 'b go', textContent: '▶ Run', onclick: run }), h('button', { className: 'b', textContent: 'Start again', onclick: () => { ta.value = first; run(); } }), note('HTML, CSS and JavaScript · Ctrl+Enter runs it')), h('div', { className: 'split code' }, ta, view)); run(); ta.focus();
  }
  function web(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'Search the internet', 'aria-label': 'Search the internet' });
    const to = (u) => window.open(u, '_blank', 'noopener');
    const find = () => { if (q.value.trim()) to(`https://www.google.com/search?q=${encodeURIComponent(q.value.trim())}`); };
    q.onkeydown = (e) => { if (e.key === 'Enter') find(); };
    const sites = [['Google Scholar', 'Research papers', 'https://scholar.google.com'], ['Project Gutenberg', 'Free classic books', 'https://www.gutenberg.org'], ['Open Library', 'A page for every book', 'https://openlibrary.org'], ['Khan Academy', 'Free lessons', 'https://www.khanacademy.org'], ['Rekhta', 'Urdu poetry and books', 'https://www.rekhta.org'], ['MDN Web Docs', 'Learn web programming', 'https://developer.mozilla.org']];
    body.append(h('div', { className: 'row' }, q, h('button', { className: 'b go', textContent: 'Search', onclick: find })), note('Websites open in a new browser tab. Your seat here is kept.'), h('div', { className: 'list' }, ...sites.map(([t, s, u]) => h('button', { className: 'item', onclick: () => to(u) }, h('b', { textContent: t }), h('small', { textContent: s }))))); q.focus();
  }
  const game = (id, name, icon, color, w = 620, hh = 600) => ({ id: `g-${id}`, name, icon, color, w, h: hh, build: (body) => GAMES[id](body, kit) });
  const APPS = [
    { id: 'folder', name: 'Books', icon: '📁', color: '#ca8a04', build: books, w: 860, h: 580 },
    { id: 'books', name: 'Book Search', icon: '🔎', color: '#7c3aed', build: catalogue },
    { id: 'wiki', name: 'Encyclopedia', icon: '🌍', color: '#0e7490', build: wiki, w: 820, h: 580 },
    { id: 'ai', name: 'AI Assistant', icon: '✨', color: '#be185d', run: () => go('/assistant') },
    { id: 'notes', name: 'Notes', icon: '📝', color: '#b45309', build: notes },
    { id: 'dict', name: 'Dictionary', icon: '📖', color: '#15803d', build: dictionary, w: 620 },
    { id: 'code', name: 'Code Lab', icon: '💻', color: '#1d4ed8', build: code, w: 920, h: 580 },
    { id: 'calc', name: 'Calculator', icon: '🧮', color: '#475569', build: calculator, w: 420, h: 640 },
    { id: 'web', name: 'Internet', icon: '🌐', color: '#0369a1', build: web, w: 640, when: () => !inApp },
    { id: 'mine', name: 'My Library', icon: '📚', color: '#9f1239', run: () => go('/library') },
    { title: 'Games for children' },
    game('pairs', 'Find the Pairs', '🃏', '#db2777', 520, 600),
    game('worm', 'Bookworm', '🐛', '#16a34a', 620, 640),
    game('maths', 'Balloon Maths', '🎈', '#2563eb', 660, 600),
    game('word', 'Word Puzzle', '🔤', '#ea580c', 640, 560),
    game('noughts', 'Three in a Row', '⭕', '#7c3aed', 480, 540),
    game('bricks', 'Brick Bounce', '🧱', '#b91c1c', 660, 600),
    game('slide', 'Number Slide', '🔢', '#0d9488', 460, 520),
    game('paint', 'Paint', '🎨', '#9333ea', 900, 640),
  ];

  function openPc() {
    if (pc.open) return; if (!root) build();
    pc.open = true; root.style.display = 'flex'; requestAnimationFrame(() => root.classList.add('on'));
    onOpen(); post({ type: 'pc', on: true });
    try { window.focus(); } catch (_) { /* not allowed */ }
    if (!wins.size) { const b = h('div', { className: 'boot' }, h('div', { textContent: 'BookVerse PC', style: 'font-size:24px' }), h('u')); desk.append(b); setTimeout(() => { b.style.opacity = '0'; setTimeout(() => b.remove(), 350); }, 850); }
    icons.firstChild.focus(); icons.scrollTop = 0;
  }
  function close() {
    if (!pc.open) return; pc.open = false; root.classList.remove('on'); setTimeout(() => { if (!pc.open) root.style.display = 'none'; }, 250);
    if (document.activeElement) document.activeElement.blur();
    post({ type: 'pc', on: false }); onClose();
  }
  /** The app's answer: it has hidden its own buttons (full), and the catalogue. */
  function setHost(d) {
    if (d.full) { document.documentElement.style.setProperty('--pc-top', `${d.top || 0}px`); document.documentElement.style.setProperty('--pc-bottom', `${d.bottom || 0}px`); }
    if (d.sample) host.sample = d.sample;
    if (Array.isArray(d.books)) { host.books = d.books; if (wins.has('books')) catalogue.refresh(); if (wins.has('folder')) books.refresh(); }
  }
  /** Puts the keyboard back on the front program (or the desktop). */
  function focus() { try { window.focus(); } catch (_) { /* not allowed */ } const w = top(); ((w && (w.el.querySelector('[data-focus]') || w.el.querySelector('.body input, .body textarea, .body button'))) || icons.firstChild).focus(); }
  const pc = { open: false, show: openPc, close, setHost, esc, focus };
  return pc;
}
