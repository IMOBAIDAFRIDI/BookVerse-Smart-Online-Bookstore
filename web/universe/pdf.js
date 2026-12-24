// The PDF program of the library computers: opens a book's free sample the way a laptop does, with pages to
// scroll, page numbers, zoom, small page pictures at the side and full size. Drawn by pdf.js (Apache-2.0),
// which is loaded only when the first book is opened. The file stays in memory and is dropped on closing.
const base = new URL('./pdfjs-6.5/', import.meta.url).href;
let lib = null;
export const warm = () => (lib ??= import(`${base}pdf.min.js`).then((m) => { m.GlobalWorkerOptions.workerSrc = `${base}pdf.worker.min.js`; return m; }).catch((e) => { lib = null; throw e; }));

export const PDF_CSS = `
#pc .body.pdf { padding: 0; gap: 0; overflow: hidden; background: #3f4249; }
#pc .pdf .tools { display: flex; align-items: center; gap: 6px; padding: 6px 10px; background: #26282d; color: #f1f5f9; flex: none; overflow-x: auto; }
#pc .pdf .tools button { min-width: 36px; height: 34px; border: 0; border-radius: 8px; background: none; color: #f1f5f9; font: 600 15px system-ui, sans-serif; cursor: pointer; padding: 0 9px; white-space: nowrap; }
#pc .pdf .tools button:hover { background: #ffffff24; } #pc .pdf .tools button:disabled { opacity: .35; cursor: default; }
#pc .pdf .tools input { flex: none; width: 46px; padding: 5px 4px; text-align: center; border-radius: 6px; } #pc .pdf .tools span { white-space: nowrap; } #pc .pdf .tools u { width: 1px; height: 22px; background: #ffffff30; flex: none; margin: 0 4px; }
#pc .pdf .mid { flex: 1; min-height: 0; display: flex; }
#pc .pdf .thumbs { width: 148px; flex: none; overflow: auto; background: #2f3238; padding: 12px 0; display: none; } #pc .pdf.small .thumbs { display: block; }
#pc .pdf .thumbs button { display: block; margin: 0 auto 12px; border: 0; background: none; color: #d8dee9; font: 12px system-ui, sans-serif; cursor: pointer; padding: 4px; border-radius: 6px; } #pc .pdf .thumbs button.cur { background: #5eead4; color: #04121a; font-weight: 700; }
#pc .pdf .thumbs canvas { display: block; width: 92px; min-height: 60px; background: #fff; margin-bottom: 3px; }
#pc .pdf .view { flex: 1; min-width: 0; overflow: auto; outline: none; padding: 16px 0; -webkit-overflow-scrolling: touch; overscroll-behavior: contain; } #pc .pdf .view:focus-visible { box-shadow: inset 0 0 0 2px #5eead4; }
#pc .pdf .page { position: relative; margin: 0 auto 14px; background: #fff; box-shadow: 0 2px 12px #0009; } #pc .pdf .page canvas { position: absolute; inset: 0; width: 100%; height: 100%; display: block; }
#pc .pdf .end { width: min(92%, 520px); margin: 10px auto 24px; text-align: center; background: #26282d; border-radius: 14px; padding: 18px; } #pc .pdf .end p { margin: 0 0 12px; }
#pc .pdf .wait { margin: auto; text-align: center; padding: 24px; }`;

/** book: { i id, t title, f free to read here }; src: address of the sample; go(path) opens a BookVerse page. */
export function reader(body, book, src, { h, load, save, go, keepBook }) {
  let doc = null, task = null, gone = false, zoom = 1, fit = 'width', cur = 1, late = 0, seen = null; const pages = []; const key = `bv_pc_page_${book.i}`;
  body.classList.add('pdf');
  const btn = (t, title, f) => h('button', { textContent: t, title, 'aria-label': title, onclick: f });
  const no = h('input', { value: '1', inputMode: 'numeric', 'aria-label': 'Page number' }), of = h('span', { textContent: '/ –' }), pc = h('span', { textContent: '100%', role: 'status', style: 'min-width:44px;text-align:center' });
  const view = h('div', { className: 'view', tabIndex: 0, 'aria-label': `Pages of ${book.t}`, 'data-focus': '1' }), thumbs = h('div', { className: 'thumbs', 'aria-label': 'All pages' });
  const prev = btn('▲', 'Previous page', () => to(cur - 1)), next = btn('▼', 'Next page', () => to(cur + 1)), wide = btn('↔', 'Fit to width / whole page', () => { fit = fit === 'width' ? 'page' : 'width'; size(); });
  body.append(h('div', { className: 'tools', role: 'toolbar', 'aria-label': 'PDF tools' }, btn('☰', 'Page pictures', () => { body.classList.toggle('small'); size(); }), h('u'), prev, no, of, next, h('u'), btn('−', 'Smaller', () => scale(1 / 1.2)), pc, btn('+', 'Larger', () => scale(1.2)), wide, keepBook ? btn('⬇ Save', 'Save to Downloads', () => keepBook(book)) : null, h('u'), h('span', { textContent: 'Free sample', style: 'color:#5eead4;font-weight:600' })), h('div', { className: 'mid' }, thumbs, view));
  if (innerWidth >= 900) body.classList.add('small');

  const say = (...x) => view.replaceChildren(h('div', { className: 'wait' }, ...x));
  function to(n) { const p = pages[Math.max(1, Math.min(pages.length, n)) - 1]; if (p) view.scrollTop = p.el.offsetTop - view.offsetTop - 10; }
  function where() { // the page that fills most of the window
    if (!pages.length) return; const mid = view.scrollTop + view.clientHeight * .4 + view.offsetTop; let n = 1; for (const p of pages) if (p.el.offsetTop <= mid) n = p.n; if (view.scrollTop + view.clientHeight >= view.scrollHeight - 4) n = Math.max(n, pages.filter((p) => p.el.offsetTop < view.offsetTop + view.scrollTop + view.clientHeight * .8).length);
    if (document.activeElement !== no) no.value = n; if (n === cur && prev.ready) return; prev.ready = true; cur = n; prev.disabled = n === 1; next.disabled = n === pages.length; save(key, n);
    [...thumbs.children].forEach((t, i) => { t.classList.toggle('cur', i === n - 1); if (i === n - 1 && body.classList.contains('small')) thumbs.scrollTop = t.offsetTop - thumbs.offsetTop - thumbs.clientHeight / 3; });
  }
  /** Gives every page its size on the screen; the spot being read stays where it is. */
  function size() {
    if (!pages.length || !view.clientWidth) return; const p = pages[cur - 1], at = (view.scrollTop + view.offsetTop - p.el.offsetTop) / (p.el.offsetHeight || 1);
    if (fit) { const w = (view.clientWidth - (view.clientWidth < 600 ? 12 : 48)) / p.w, t = (view.clientHeight - 28) / p.h; zoom = fit === 'page' ? Math.min(w, t) : Math.min(w, 1.9); }
    for (const x of pages) { x.el.style.width = `${Math.round(x.w * zoom)}px`; x.el.style.height = `${Math.round(x.h * zoom)}px`; }
    pc.textContent = `${Math.round(zoom * 75)}%`; view.scrollTop = p.el.offsetTop - view.offsetTop + at * p.el.offsetHeight; where();
    clearTimeout(late); late = setTimeout(() => pages.forEach((x) => x.near && draw(x)), 140);
  }
  function scale(k) { fit = null; zoom = Math.max(.35, Math.min(5, zoom * k)); size(); }
  async function draw(p) {
    if (gone || !doc) return; const q = Math.min(devicePixelRatio || 1, 2, Math.sqrt(9e6 / (p.w * p.h * zoom * zoom))), s = zoom * q; if (p.at === s) return;
    if (p.job) p.job.cancel(); p.at = s;
    try {
      const pg = await doc.getPage(p.n), v1 = pg.getViewport({ scale: 1 }); if (gone || p.at !== s) return;
      if (Math.abs(v1.width - p.w) > 1 || Math.abs(v1.height - p.h) > 1) { p.w = v1.width; p.h = v1.height; p.at = 0; return size(); }
      const v = pg.getViewport({ scale: s }), c = h('canvas', { width: Math.floor(v.width), height: Math.floor(v.height) }); p.job = pg.render({ canvas: c, viewport: v }); await p.job.promise; p.job = null;
      if (gone || p.at !== s) return; p.el.replaceChildren(c); if (!p.small) thumb(p, c);
    } catch (e) { if (e && e.name !== 'RenderingCancelledException') { p.at = 0; console.warn('pdf page', p.n, e); } }
  }
  function thumb(p, c) { const t = thumbs.children[p.n - 1]; if (!t) return; p.small = true; const s = t.firstChild; s.width = 184; s.height = Math.round(184 * c.height / c.width); s.getContext('2d').drawImage(c, 0, 0, s.width, s.height); }
  /** Small pictures of pages that were not opened yet, one after the other. */
  async function smalls() { for (const p of pages) { if (gone) return; if (p.small || !body.classList.contains('small')) continue; try { const pg = await doc.getPage(p.n), v1 = pg.getViewport({ scale: 1 }), v = pg.getViewport({ scale: 184 / v1.width }), c = h('canvas', { width: 184, height: Math.floor(v.height) }); await pg.render({ canvas: c, viewport: v }).promise; if (!gone && !p.small) thumb(p, c); } catch (_) { /* the number is still there */ } } }

  async function start() {
    say('Opening the book…');
    try {
      const [m, data] = await Promise.all([warm(), fetch(src).then((r) => { if (!r.ok) throw new Error(r.status); return r.arrayBuffer(); })]); if (gone) return;
      task = m.getDocument({ data, isEvalSupported: false, enableXfa: false, standardFontDataUrl: `${base}standard_fonts/`, cMapUrl: `${base}cmaps/`, cMapPacked: true, wasmUrl: `${base}wasm/`, iccUrl: `${base}iccs/` }); doc = await task.promise; if (gone) return;
      const v = (await doc.getPage(1)).getViewport({ scale: 1 }); if (gone) return; view.replaceChildren(); of.textContent = `/ ${doc.numPages}`;
      seen = new IntersectionObserver((es) => { for (const e of es) { const p = pages[e.target.dataset.n - 1]; p.near = e.isIntersecting; if (p.near) draw(p); else if (p.at) { if (p.job) p.job.cancel(); p.at = 0; p.el.replaceChildren(); } } }, { root: view, rootMargin: '90% 0px' });
      for (let n = 1; n <= doc.numPages; n++) {
        const el = h('div', { className: 'page', role: 'img', 'aria-label': `Page ${n}` }); el.dataset.n = n; pages.push({ n, el, w: v.width, h: v.height }); view.append(el);
        const t = h('button', { title: `Page ${n}`, onclick: () => to(n) }, h('canvas', { width: 1, height: 1 }), `${n}`); thumbs.append(t);
      }
      view.append(h('div', { className: 'end' }, h('p', { textContent: book.f ? 'This is the end of the sample. The whole book is free to read in the library.' : 'This is the end of the free sample.' }), h('button', { className: 'b go', textContent: book.f ? 'Read the whole book' : 'See the whole book', onclick: () => go(`/book/${book.i}`) })));
      size(); to(+load(key, 1) || 1); where(); pages.forEach((p) => seen.observe(p.el)); setTimeout(smalls, 900);
    } catch (e) {
      if (gone) return; console.warn('pdf', e);
      say(h('p', { textContent: String(e && e.message) === '404' ? 'This book has no sample.' : 'The book could not be opened. Please check the internet and try again.' }), h('button', { className: 'b go', textContent: 'Try again', onclick: start }), ' ', h('button', { className: 'b', textContent: 'About this book', onclick: () => go(`/book/${book.i}`) }));
    }
  }
  view.addEventListener('scroll', where, { passive: true });
  view.addEventListener('wheel', (e) => { if (e.ctrlKey) { e.preventDefault(); scale(e.deltaY < 0 ? 1.1 : 1 / 1.1); } }, { passive: false });
  let two = 0; const gap = (e) => Math.hypot(e.touches[0].clientX - e.touches[1].clientX, e.touches[0].clientY - e.touches[1].clientY); // two fingers: zoom
  view.addEventListener('touchstart', (e) => { two = e.touches.length === 2 ? gap(e) : 0; }, { passive: true });
  view.addEventListener('touchmove', (e) => { if (two && e.touches.length === 2) { e.preventDefault(); const g = gap(e); if (Math.abs(g / two - 1) > .04) { scale(g / two); two = g; } } }, { passive: false });
  view.addEventListener('dblclick', () => { fit = fit === 'width' ? 'page' : 'width'; size(); });
  no.onkeydown = (e) => { if (e.key === 'Enter') { to(parseInt(no.value, 10) || 1); view.focus(); } }; no.onfocus = () => no.select();
  view.addEventListener('keydown', (e) => {
    const f = { ArrowRight: () => to(cur + 1), ArrowLeft: () => to(cur - 1), '+': () => scale(1.2), '=': () => scale(1.2), '-': () => scale(1 / 1.2), 0: () => { fit = 'width'; size(); }, Home: () => to(1), End: () => { view.scrollTop = view.scrollHeight; } }[e.key];
    if (f) { e.preventDefault(); f(); }
  });
  const ro = new ResizeObserver(() => { if (fit) size(); }); ro.observe(view);
  start(); view.focus();
  return () => { gone = true; clearTimeout(late); ro.disconnect(); if (seen) seen.disconnect(); if (task) task.destroy(); pages.length = 0; };
}
