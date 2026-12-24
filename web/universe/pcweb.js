// The browser of the library computer: tabs, an address line, Google search and favourites. Many websites forbid
// being shown inside another page; those open as a window of the reader's own browser (Chrome, Edge…) that is
// laid exactly over this one, so everything stays on the library computer. On phones that window is a tab.
// Websites run in a locked frame: they cannot move, read or control BookVerse.
import { LINE } from './pcicons.js?v=202612242328';

export const WEB_CSS = `
#pc .web { padding: 0; gap: 0; overflow: hidden; }
#pc .web .tabs { display: flex; align-items: flex-end; gap: 3px; padding: 6px 8px 0; background: color-mix(in srgb, var(--fg) 9%, var(--win)); flex: none; overflow-x: auto; scrollbar-width: none; }
#pc .web .tab { display: flex; align-items: center; min-width: 96px; max-width: 210px; flex: 0 1 210px; height: 34px; border-radius: 8px 8px 0 0; } #pc .web .tab.on { background: var(--win); } #pc .web .tab:not(.on):hover { background: var(--hov); }
#pc .web .tab button { border: 0; background: none; height: 100%; font-size: 12.5px; cursor: default; } #pc .web .tab .t { flex: 1; min-width: 0; text-align: left; padding: 0 4px 0 12px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; } #pc .web .tab .c { width: 28px; display: grid; place-items: center; padding: 0; opacity: .7; } #pc .web .tab .c .ln { width: 13px; height: 13px; }
#pc .web .bar1 input { flex: 1; width: auto; border-radius: 17px !important; margin: 0 4px; padding: 5px 15px; } #pc .web .own { background: var(--acc); color: #fff; } #pc .web .own:hover:not(:disabled) { background: color-mix(in srgb, var(--acc) 86%, #000); } #pc .web .star.on { color: #e8a400; } #pc .web .star.on .ln path { fill: currentColor; }
#pc .web .views { flex: 1; min-height: 0; position: relative; background: var(--body); } #pc .web .views > * { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; border-radius: 0; } #pc .web .pane { display: flex; flex-direction: column; } #pc .web .pane iframe { flex: 1; min-height: 0; border: 0; border-radius: 0; background: #fff; } #pc .web .help { display: flex; align-items: center; gap: 8px; padding: 6px 10px; background: var(--win); border-top: 1px solid var(--line); font-size: 12.5px; flex: none; } #pc .web .help span { flex: 1; min-width: 0; } #pc .web .help .b { padding: 5px 10px; font-size: 12.5px; } #pc .web .out .row { justify-content: center; }
#pc .web .new { overflow: auto; padding: 5vh 18px 24px; } #pc .web .new > div { max-width: 760px; margin: 0 auto; } #pc .web .new h2 { text-align: center; font-size: 30px; font-weight: 600; margin: 0 0 18px; } #pc .web .new form { display: flex; gap: 8px; margin-bottom: 20px; } #pc .web .new form input { flex: 1; border-radius: 24px !important; padding: 13px 22px; font-size: 16px; } #pc .web .new form button { border-radius: 24px; padding: 0 22px; }
#pc .web .sites { display: grid; grid-template-columns: repeat(auto-fill, minmax(116px, 1fr)); gap: 8px; margin: 4px 0 18px; } #pc .web .site { display: flex; flex-direction: column; align-items: center; gap: 7px; padding: 13px 6px; border: 1px solid var(--line); border-radius: 10px; background: var(--win); font-size: 13px; cursor: pointer; text-align: center; } #pc .web .site:hover { background: var(--sel); } #pc .web .site i { width: 38px; height: 38px; border-radius: 50%; display: grid; place-items: center; color: #fff; font: 700 17px inherit; font-size: 17px; font-style: normal; background: var(--c); } #pc .web .site small { font-size: 11.5px; }
#pc .web .out { display: grid; place-content: center; justify-items: center; gap: 14px; text-align: center; padding: 24px; } #pc .web .out h3 { margin: 0; font-size: 21px; overflow-wrap: anywhere; } #pc .web .out p { margin: 0; max-width: 440px; }
@media (max-width: 700px) { #pc .web .own span, #pc .web .fwd, #pc .web .load { display: none; } #pc .web .new h2 { font-size: 23px; } #pc .web .new form { flex-wrap: wrap; } #pc .web .new form input { flex: 1 0 100%; } #pc .web .new form button { flex: 1; height: 42px; } #pc .web .site { padding: 11px 4px; } }`;

/** Sites that allow being shown in a window (checked 24 Dec 2026); all others open as a window of their own. */
const INSIDE = ['wikipedia.org', 'wikibooks.org', 'wikisource.org', 'wiktionary.org', 'commons.wikimedia.org', 'gutenberg.org', 'openlibrary.org', 'archive.org', 'rekhta.org', 'librivox.org', 'desmos.com', 'geogebra.org', 'excalidraw.com', 'tldraw.com', 'photopea.com', 'jspaint.app', 'musiclab.chromeexperiments.com', 'earth.nullschool.net', 'quran.com', 'tanzil.net', 'ptable.com', 'mathsisfun.com', 'kids.kiddle.co', 'bing.com', 'youtube-nocookie.com'];
const inside = (host) => INSIDE.some((d) => host === d || host.endsWith(`.${d}`));
const SITES = [
  ['', [['Google', 'Search', 'https://www.google.com/', '#1a73e8'], ['YouTube', 'Videos', 'https://www.youtube.com/', '#d00'], ['Google Maps', 'The whole world', 'https://www.google.com/maps', '#188038'], ['Wikipedia', 'Encyclopedia', 'https://en.wikipedia.org/', '#495057'], ['Gmail', 'Mail', 'https://mail.google.com/', '#c5221f'], ['Facebook', 'Friends', 'https://www.facebook.com/', '#1864ab']]],
  ['Children', [['Kiddle', 'Safe search', 'https://kids.kiddle.co/', '#e8590c'], ['Music Lab', 'Make music', 'https://musiclab.chromeexperiments.com/', '#ae3ec9'], ['JS Paint', 'Draw', 'https://jspaint.app/', '#0b7285'], ['Maths is Fun', 'Lessons, games', 'https://www.mathsisfun.com/', '#2b8a3e'], ['StoryWeaver', 'Picture stories', 'https://storyweaver.org.in/', '#c2255c'], ['Khan Academy', 'Free lessons', 'https://www.khanacademy.org/', '#0b7a5b']]],
  ['Books and learning', [['Project Gutenberg', 'Free classics', 'https://www.gutenberg.org/', '#7a4a12'], ['Open Library', 'Every book', 'https://openlibrary.org/', '#1864ab'], ['Internet Archive', 'Old books, films', 'https://archive.org/details/texts', '#343a40'], ['Rekhta', 'Urdu poetry', 'https://www.rekhta.org/', '#9c2f4f'], ['Quran.com', 'Read and listen', 'https://quran.com/', '#0f766e'], ['LibriVox', 'Books to hear', 'https://librivox.org/', '#2b8a3e']]],
  ['Tools', [['GeoGebra', 'Maths to touch', 'https://www.geogebra.org/classic', '#6741d9'], ['Desmos', 'Graphs', 'https://www.desmos.com/calculator', '#127a4b'], ['Photopea', 'Edit photos', 'https://www.photopea.com/', '#0ca678'], ['Excalidraw', 'Draw a plan', 'https://excalidraw.com/', '#4263eb'], ['Periodic table', 'Chemistry', 'https://ptable.com/', '#a61e4d'], ['Earth', 'Wind and sea, live', 'https://earth.nullschool.net/', '#1c3d5a']]],
];
export const searchUrl = (q) => `https://www.google.com/search?safe=active&q=${encodeURIComponent(q)}`;
/** What was typed: a web address or words to search for. Only https pages are opened. */
export function address(text) {
  const t = String(text).trim(); if (!t) return null;
  if (/^[a-z][a-z0-9+.-]*:/i.test(t) && !/^https?:\/\//i.test(t) && !/^[a-z0-9.-]+:\d+(\/|$)/i.test(t)) return searchUrl(t);
  if (/^https?:\/\//i.test(t) || /^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}(:\d+)?([/?#].*)?$/i.test(t)) { try { const u = new URL(/^https?:\/\//i.test(t) ? t : `https://${t}`); u.protocol = 'https:'; u.username = u.password = ''; return u.href; } catch (_) { /* then search for it */ } }
  return searchUrl(t);
}
/** How an address is shown: { frame } in the window, { go } a page of BookVerse, or { out } in the reader's own browser. */
export function show(href, home = location.hostname) {
  const u = new URL(href), host = u.hostname.replace(/^www\./, '');
  if (u.hostname === home || /^bookverse-/.test(host) && /\.(web\.app|firebaseapp\.com)$/.test(host)) { const m = u.hash.match(/^#(\/(?:book|sample)\/[A-Za-z0-9_-]+|\/library|\/search)$/); return m ? { go: m[1] } : { out: href }; }
  const v = host === 'youtu.be' ? u.pathname.slice(1) : /^(m\.)?youtube\.com$/.test(host) ? u.searchParams.get('v') || (u.pathname.match(/^\/(?:shorts|embed|live)\/([\w-]+)/) || [])[1] : null;
  if (v && /^[\w-]{6,20}$/.test(v)) return { frame: `https://www.youtube-nocookie.com/embed/${v}` };
  if (/^google\.[a-z.]{2,6}$/.test(host)) { // Google shows its search in a frame when it is asked with igu, and maps as an embedded map
    if (/^\/maps/.test(u.pathname)) { const q = u.searchParams.get('q') || decodeURIComponent((u.pathname.match(/^\/maps\/(?:place|search)\/([^/]+)/) || [])[1] || 'Pakistan').replace(/\+/g, ' '); return { frame: `https://www.google.com/maps?q=${encodeURIComponent(q)}&output=embed` }; }
    if (u.pathname === '/' || u.pathname === '/webhp' || u.pathname === '/search') { u.searchParams.set('igu', '1'); u.searchParams.set('safe', 'active'); if (u.pathname === '/') u.pathname = '/webhp'; return { frame: u.href, search: true }; }
  }
  return inside(host) ? { frame: href } : { out: href };
}

export function browser(body, arg, kit, win) {
  const { h, load, save } = kit, I = (n) => h('i', { className: 'ln', innerHTML: LINE[n] }), ua = navigator.userAgent;
  const own = /Edg\//.test(ua) ? 'Edge' : /OPR\//.test(ua) ? 'Opera' : /Firefox\//.test(ua) ? 'Firefox' : /Chrome\//.test(ua) && !/; wv\)/.test(ua) ? 'Chrome' : /Safari\//.test(ua) && !/Chrome|Android/.test(ua) ? 'Safari' : 'your browser';
  body.classList.add('web'); const tabs = []; let cur = null, later = null;
  const btn = (i, title, f, c = '') => h('button', { className: `tb ${c}`, title, 'aria-label': title, onclick: f }, I(i));
  const line = h('div', { className: 'tabs', role: 'tablist' }), views = h('div', { className: 'views' }), url = h('input', { type: 'text', spellcheck: false, autocapitalize: 'off', placeholder: 'Search Google or type an address', 'aria-label': 'Search or web address' });
  const back = btn('back', 'Back', () => goBack()), next = btn('next', 'Forward', () => step(1), 'fwd'), again = btn('refresh', 'Load again', () => cur.at >= 0 && put(cur), 'load'), home = btn('home', 'Start page', () => visit(null)), star = btn('star', 'Add to favourites', () => mark(), 'star');
  const outside = h('button', { className: 'tb own', title: `Open this page as a window of ${own}, here on this computer`, onclick: () => leave(cur.hist[cur.at] || 'https://www.google.com/') }, I('open'), h('span', { textContent: own === 'your browser' ? 'Own browser' : own }));
  body.append(line, h('div', { className: 'bar1' }, back, next, again, home, url, star, outside), views);
  /** Opens a website as a window of the reader's own browser, exactly over this one. It cannot reach BookVerse, so we cannot close it either. */
  function leave(u) {
    if (kit.inApp) return kit.openUrl(u); // the Android app opens Chrome inside the app
    let at = 'width=1000,height=640'; try { const t = window.top, f = window.frameElement ? window.frameElement.getBoundingClientRect() : { left: 0, top: 0 }, r = views.getBoundingClientRect(), side = Math.max(0, (t.outerWidth - t.innerWidth) / 2), bars = Math.max(0, t.outerHeight - t.innerHeight - side); at = `left=${Math.round(t.screenX + side + f.left + r.left)},top=${Math.round(t.screenY + bars + f.top + r.top)},width=${Math.round(Math.max(420, r.width))},height=${Math.round(Math.max(360, r.height - 40))}`; } catch (_) { /* the usual size */ }
    const pop = window.open('about:blank', '_blank', `popup=yes,${at}`); if (!pop) return kit.toast('Your browser stopped the window. Please allow pop-ups for BookVerse.');
    try { pop.opener = null; pop.location.replace(u); } catch (_) { kit.openUrl(u); }
  }
  const favs = () => load('bv_pc_favs', []), name = (u) => { const x = new URL(u), q = x.searchParams.get('q'); return /(^|\.)(bing|google)\.com$/.test(x.hostname) && q ? q : x.hostname.replace(/^www\./, ''); };
  const mark = () => { const u = cur.hist[cur.at]; if (!u) return; const l = favs(), i = l.findIndex((x) => x.u === u); if (i < 0) l.push({ u, t: name(u) }); else l.splice(i, 1); save('bv_pc_favs', l.slice(-24)); kit.toast(i < 0 ? 'Added to favourites' : 'Taken out of the favourites'); bar(); };
  function visit(u, tab = cur) { if (u) { const s = show(u); if (s.go) return kit.go(s.go); } tab.hist.splice(tab.at + 1); tab.hist.push(u); tab.at = tab.hist.length - 1; put(tab, true); }
  /** Back: first from a page that was clicked inside the frame, then to the address before. */
  const goBack = () => (cur.loads > 1 ? put(cur) : step(-1)), step = (d) => { if (cur.hist[cur.at + d] === undefined) return; cur.at += d; put(cur); };
  /** Puts the address of a tab on the screen. [fresh] = the reader has just asked for it. */
  function put(tab, fresh) {
    const u = tab.hist[tab.at]; if (tab.view) tab.view.remove();
    if (!u) { tab.title = 'New tab'; tab.view = start(); }
    else {
      const s = show(u); tab.title = name(u);
      if (s.frame && !kit.inApp) {
        const f = h('iframe', { title: tab.title, allow: 'fullscreen; autoplay', referrerPolicy: 'strict-origin-when-cross-origin' }); f.setAttribute('sandbox', 'allow-scripts allow-same-origin allow-forms allow-popups allow-popups-to-escape-sandbox allow-presentation'); f.setAttribute('allowfullscreen', ''); f.src = s.frame; tab.loads = 0;
        const help = h('div', { className: 'help', style: 'display:none' }, h('span', { textContent: 'Is the page empty? Some websites open only in a window of their own.' }), h('button', { className: 'b', textContent: '‹ Results', onclick: () => put(tab) }), h('button', { className: 'b go', textContent: `Open in ${own}`, onclick: () => leave(u) }), h('button', { className: 'tb', title: 'Close', 'aria-label': 'Close this line', onclick: () => help.remove() }, I('x')));
        f.addEventListener('load', () => { tab.loads++; if (tab.loads > 1) { help.style.display = ''; bar(); } }); tab.view = h('div', { className: 'pane' }, f, s.search ? help : null);
      } else { tab.loads = 0; tab.view = h('div', { className: 'out' }, h('h3', { textContent: tab.title }), h('p', { textContent: kit.inApp || kit.touch ? 'This website is open in a page of its own. Go back to be at this computer again.' : 'This website is open in a window of its own, over this computer. Close that window with its X to be back here.' }), h('div', { className: 'row' }, h('button', { className: 'b go', textContent: 'Open it again', onclick: () => leave(u) }), h('button', { className: 'b', textContent: '‹ Back', onclick: () => (tab.at > 0 ? step(-1) : visit(null)) }))); if (fresh) later = u; }
    }
    views.append(tab.view); draw(); if (later) { const x = later; later = null; leave(x); } // when the place of the window is known
    if (tab === cur && !u && !kit.touch) tab.view.querySelector('input').focus();
  }
  function start() {
    const q = h('input', { type: 'search', placeholder: 'Search Google or type an address', 'aria-label': 'Search Google', 'data-focus': '1' }), ask = (e) => { e.preventDefault(); const a = address(q.value); if (a) visit(a); };
    const tile = (t, s, u, c) => h('button', { className: 'site', onclick: () => visit(u) }, h('i', { textContent: t[0].toUpperCase(), style: `--c:${c}` }), t, s ? h('small', { textContent: s }) : '');
    const f = h('form', { onsubmit: ask }, q, h('button', { className: 'b go', type: 'submit', textContent: 'Google Search' })), l = favs();
    const e = h('div', { className: 'new' }, h('div', {}, h('h2', { textContent: 'Where do you want to go?' }), f, ...(l.length ? [h('h5', { textContent: 'Favourites' }), h('div', { className: 'sites' }, ...l.map((x) => tile(x.t, '', x.u, '#64748b')))] : []), ...SITES.flatMap(([t, s]) => [t ? h('h5', { textContent: t }) : '', h('div', { className: 'sites' }, ...s.map((x) => tile(...x)))]), h('small', { textContent: 'These websites belong to others and have their own rules. Do not type passwords on a computer that you share.' })));
    kit.arrows(e, '.site'); return e;
  }
  function bar() { const u = cur.hist[cur.at]; if (document.activeElement !== url) url.value = u || ''; back.disabled = cur.at <= 0 && !(cur.loads > 1); next.disabled = cur.at >= cur.hist.length - 1; again.disabled = !u; star.disabled = !u; const f = !!u && favs().some((x) => x.u === u); star.classList.toggle('on', f); star.title = f ? 'Take out of the favourites' : 'Add to favourites'; star.setAttribute('aria-label', star.title); }
  function draw() {
    line.replaceChildren(...tabs.map((t) => h('div', { className: `tab${t === cur ? ' on' : ''}` }, h('button', { className: 't', role: 'tab', 'aria-selected': t === cur, textContent: t.title, title: t.title, onclick: () => pick(t) }), h('button', { className: 'c', title: 'Close tab', 'aria-label': `Close ${t.title}`, onclick: () => shut(t) }, I('x')))), btn('add', 'New tab', () => add()));
    for (const t of tabs) if (t.view) t.view.style.display = t === cur ? '' : 'none'; bar(); win.title(`${cur.title} – Browser`, 'web');
  }
  const pick = (t) => { cur = t; draw(); }, add = (u = null) => { if (tabs.length >= 8) return kit.toast('Please close a tab first'); const t = { hist: [], at: -1, title: 'New tab', view: null }; tabs.push(t); cur = t; visit(u); };
  const shut = (t) => { const i = tabs.indexOf(t); tabs.splice(i, 1); if (t.view) t.view.remove(); if (!tabs.length) return win.close(); if (t === cur) cur = tabs[Math.max(0, i - 1)]; draw(); };
  url.onfocus = () => url.select(); url.onkeydown = (e) => { if (e.key === 'Enter') { e.preventDefault(); const a = address(url.value); url.blur(); if (a) visit(a); } };
  add(arg ? address(arg) : null); win.go = (a) => a && add(address(a));
}
