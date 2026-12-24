// The library computer's own files: where they are kept, the Explorer, Photos, the music player and Settings.
// Everything a reader makes (notes, drawings, saved samples) stays in this browser, nothing is sent anywhere.
import { ICON, LINE, WALLS, PHOTOS, SOUNDS } from './pcicons.js?v=202612242328';

// ---------------------------------------------------------------- files (IndexedDB; in memory when it is not allowed)
export function createFiles(load) {
  const mem = new Map(), subs = new Set(); let db = null, urls = new Map();
  const tell = () => subs.forEach((f) => f());
  const tx = (f) => { if (db) try { f(db.transaction('files', 'readwrite').objectStore('files')); } catch (_) { /* kept in memory */ } };
  const ready = new Promise((ok) => {
    let q; try { q = indexedDB.open('bv_pc', 1); } catch (_) { return ok(); }
    q.onupgradeneeded = () => q.result.createObjectStore('files', { keyPath: 'id' }); q.onerror = q.onblocked = () => ok();
    q.onsuccess = () => { db = q.result; const all = db.transaction('files').objectStore('files').getAll(); all.onerror = () => ok(); all.onsuccess = () => { for (const r of all.result) if (!mem.has(r.id)) mem.set(r.id, r); for (const r of mem.values()) tx((s) => s.put(r)); ok(); }; };
  }).then(() => { // notes written before this computer had folders
    const old = load('bv_pc_notes', null); if (Array.isArray(old) && !load('bv_pc_moved', 0)) { for (const n of old) if (n && n.text && String(n.text).trim()) add({ parent: 'documents', kind: 'txt', name: `${title(n.text)}.txt`, text: String(n.text) }); try { localStorage.setItem('bv_pc_moved', '1'); } catch (_) { /* no storage */ } } tell();
  });
  const title = (t) => (String(t).split('\n').find((x) => x.trim()) || 'New text').trim().replace(/[\\/:*?"<>|]/g, '').slice(0, 40) || 'New text';
  const list = (parent) => [...mem.values()].filter((r) => r.parent === parent && !r.bin);
  function free(parent, name, id) { const m = name.match(/^(.*?)(\.[a-z0-9]+)?$/i), has = (n) => list(parent).some((r) => r.id !== id && r.name.toLowerCase() === n.toLowerCase()); let n = name; for (let k = 2; has(n); k++) n = `${m[1]} (${k})${m[2] || ''}`; return n; }
  const put = (r) => { mem.set(r.id, r); tx((s) => s.put(r)); tell(); return r; };
  const size = (r) => (r.blob ? r.blob.size : r.text !== undefined ? new Blob([r.text]).size : 0);
  function add(r) { const x = { date: Date.now(), ...r, id: `f${Date.now().toString(36)}${Math.random().toString(36).slice(2, 7)}` }; x.name = free(x.parent, x.name); return put(x); }
  function gone(id) { for (const r of [...mem.values()]) if (r.parent === id) gone(r.id); const u = urls.get(id); if (u) { URL.revokeObjectURL(u); urls.delete(id); } mem.delete(id); tx((s) => s.delete(id)); }
  const lost = (r) => { for (let x = r, k = 0; x && k < 40; x = mem.get(x.parent), k++) if (x.bin) return true; return false; };
  return {
    ready, add, title, list, size, get: (id) => mem.get(id), on: (f) => { subs.add(f); return () => subs.delete(f); },
    all: () => [...mem.values()].filter((r) => !lost(r)), bin: () => [...mem.values()].filter((r) => r.bin),
    set(id, patch) { const r = mem.get(id); if (!r) return null; const x = { ...r, ...patch }; if (patch.name || patch.parent) x.name = free(x.parent, x.name, id); return put(x); },
    inside(id, folder) { for (let x = mem.get(folder), k = 0; x && k < 40; x = mem.get(x.parent), k++) if (x.id === id) return true; return false; },
    copy(id, parent) { const r = mem.get(id); if (!r) return; const kids = list(id), x = add({ ...r, parent, bin: undefined, date: Date.now() }); for (const k of kids) this.copy(k.id, x.id); },
    trash(id) { const r = mem.get(id); if (r) put({ ...r, bin: Date.now() }); },
    restore(id) { const r = mem.get(id); if (!r) return; const p = mem.get(r.parent), parent = /^f/.test(r.parent) && (!p || lost(p)) ? 'documents' : r.parent; const { bin, ...x } = r; void bin; put({ ...x, parent, name: free(parent, x.name, id) }); },
    wipe(id) { gone(id); tell(); }, empty() { for (const r of this.bin()) gone(r.id); tell(); }, clear() { for (const id of [...mem.keys()]) gone(id); tell(); },
    url(r) { if (!urls.has(r.id)) urls.set(r.id, URL.createObjectURL(r.blob)); return urls.get(r.id); },
  };
}
export const bytes = (n) => (n < 1024 ? `${n} B` : n < 1048576 ? `${Math.round(n / 1024)} KB` : n < 1073741824 ? `${(n / 1048576).toFixed(1)} MB` : `${(n / 1073741824).toFixed(1)} GB`);
const day = (t) => new Date(t).toLocaleString([], { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' });
const TYPE = { folder: 'File folder', txt: 'Text document', img: 'Picture', pdf: 'PDF document', mp3: 'Sound', app: 'Program', drive: 'Disk' };
const COLORS = ['#7b1f2b', '#1f3a5f', '#1f5f4a', '#6d2e46', '#7a4a12', '#3b2a6b', '#0f5c6b', '#5a3a2a'];
const hash = (t) => { let x = 7; for (const c of String(t)) x = (x * 31 + c.charCodeAt(0)) >>> 0; return x; };

// ---------------------------------------------------------------- places and what is in them
export function createPlaces(kit) {
  const { files } = kit;
  const P = {
    home: ['Home', 'home', null], pc: ['This PC', 'pc', null], c: ['BookVerse (C:)', 'drive', 'pc'], d: ['Books (D:)', 'drivebooks', 'pc'], users: ['Users', 'folder', 'c'], reader: [null, 'folder', 'users'], programs: ['Programs', 'folder', 'c'], games: ['Games', 'games', 'c'],
    desktop: ['Desktop', 'desktop', 'reader'], documents: ['Documents', 'documents', 'reader'], downloads: ['Downloads', 'downloads', 'reader'], pictures: ['Pictures', 'pictures', 'reader'], music: ['Music', 'music', 'reader'], libs: ['Our libraries', 'folder', 'pictures'], bin: ['Recycle Bin', 'bin', 'desktop'],
  };
  const own = (loc) => /^f/.test(loc) || ['desktop', 'documents', 'downloads', 'pictures', 'music'].includes(loc); // the reader can write here
  function place(loc) {
    if (P[loc]) return { name: P[loc][0] ?? kit.user(), icon: loc === 'bin' && files.bin().length ? 'binfull' : P[loc][1], up: P[loc][2] };
    if (loc.startsWith('d:')) return { name: loc.slice(2), icon: 'folder', up: 'd' };
    const r = files.get(loc); return r ? { name: r.name, icon: 'folder', up: r.parent } : null;
  }
  const go = (loc, x = {}) => { const p = place(loc); return { key: loc, loc, name: p.name, icon: p.icon, kind: 'folder', ...x }; };
  const app = (a) => ({ key: `a:${a.id}`, name: a.name, icon: a.icon, kind: 'app', tags: a.tags, run: () => kit.open(a.id) });
  const book = (b) => ({ key: `b:${b.i}`, name: b.t, sub: b.a, icon: 'pdf', kind: 'pdf', book: b, run: () => kit.openBook(b) });
  const photo = (p) => ({ key: `p:${p.id}`, name: p.name, icon: 'img', kind: 'img', img: p.url, wall: p.id });
  const sound = (m) => ({ key: `m:${m.id}`, name: m.name, icon: 'mp3', kind: 'mp3', run: () => kit.open('player', m.id) });
  function file(r) {
    const x = { key: r.id, rec: r, name: r.name, kind: r.kind, date: r.date, size: files.size(r), icon: { txt: 'txt', pdf: 'pdf', img: 'img', folder: 'folder' }[r.kind] };
    if (r.kind === 'folder') x.loc = r.id; if (r.kind === 'txt') x.run = () => kit.open('notes', r.id); if (r.kind === 'pdf') { x.run = () => kit.openBook(r.book); x.cover = false; } if (r.kind === 'img') { x.img = files.url(r); x.wall = r.id; } return x;
  }
  const cats = () => { const by = new Map(); for (const b of kit.host.books || []) for (const c of (b.c ? b.c.split(', ') : ['Other'])) (by.get(c) || by.set(c, []).get(c)).push(b); return by; };
  const sorted = (l) => l.slice().sort((a, b) => (b.kind === 'folder') - (a.kind === 'folder') || a.name.localeCompare(b.name, undefined, { numeric: true }));
  const mine = (loc) => sorted(files.list(loc).map(file));
  const recent = () => kit.load('bv_pc_recent', []).map((x) => { if (x.b) { const b = (kit.host.books || []).find((y) => y.i === x.b.i) || x.b; return { ...book(b), date: x.d }; } const r = files.get(x.f); return r && !r.bin ? { ...file(r), date: x.d } : null; }).filter(Boolean);
  function list(loc) {
    switch (loc) {
      case 'home': return [...['desktop', 'downloads', 'documents', 'pictures', 'music', 'd'].map((l) => go(l, { group: 'Quick access' })), ...recent().map((x) => ({ ...x, group: 'Recent' }))];
      case 'pc': return [...['desktop', 'documents', 'downloads', 'music', 'pictures'].map((l) => go(l, { group: 'Folders' })), go('c', { group: 'Devices and drives', kind: 'drive', disk: 'c' }), go('d', { group: 'Devices and drives', kind: 'drive', disk: 'd' })];
      case 'c': return [go('games'), go('programs'), go('users')]; case 'users': return [go('reader')]; case 'reader': return ['desktop', 'documents', 'downloads', 'music', 'pictures'].map((l) => go(l));
      case 'programs': return kit.apps().filter((a) => !a.game).map(app); case 'games': return kit.apps().filter((a) => a.game).map(app);
      case 'music': return [...mine('music'), ...SOUNDS.map(sound)]; case 'pictures': return [go('libs'), ...mine('pictures')]; case 'libs': return PHOTOS.map(photo);
      case 'bin': return files.bin().sort((a, b) => b.bin - a.bin).map((r) => ({ ...file(r), date: r.bin, loc: undefined, run: undefined, binned: true }));
      case 'd': return [go2('All books', (kit.host.books || []).length), ...[...cats()].sort((a, b) => a[0].localeCompare(b[0])).map(([c, l]) => go2(c, l.length))];
      default: if (loc.startsWith('d:')) return (loc === 'd:All books' ? kit.host.books || [] : cats().get(loc.slice(2)) || []).slice().sort((a, b) => a.t.localeCompare(b.t)).map(book); return mine(loc);
    }
  }
  const go2 = (c, n) => go(`d:${c}`, { icon: 'folderbooks', sub: `${n} book${n === 1 ? '' : 's'}` });
  /** Searching a place looks inside its folders too. */
  function find(loc, text) {
    const w = text.toLowerCase().split(/\s+/).filter(Boolean), ok = (x) => { const s = `${x.name} ${x.sub || ''} ${x.tags || ''}`.toLowerCase(); return w.every((y) => s.includes(y)); };
    if (loc === 'd') return list('d:All books').filter(ok); if (loc.startsWith('d:') || ['bin', 'libs', 'programs', 'games', 'music'].includes(loc)) return list(loc).filter(ok);
    const mineAll = files.all().filter((r) => ['home', 'pc', 'c', 'users', 'reader'].includes(loc) || r.parent === loc || files.inside(loc, r.parent)).map(file).filter(ok);
    if (['home', 'pc'].includes(loc)) return [...kit.apps().map(app).filter(ok), ...mineAll, ...list('d:All books').filter(ok)]; if (loc === 'pictures') return [...mineAll, ...PHOTOS.map(photo).filter(ok)]; return mineAll;
  }
  return { place, list, find, own, file, book, app, recent, go };
}

// ---------------------------------------------------------------- one item (used on the desktop and in the Explorer)
export function itemButton(it, kit, { onOpen, onPick, onMenu }) {
  const { h } = kit; let pic;
  if (it.img) pic = h('img', { className: 'th', src: it.img, alt: '', loading: 'lazy', draggable: false });
  else if (it.book && it.cover !== false) {
    pic = h('div', { className: 'cover', style: `--c:${COLORS[hash(it.book.i) % COLORS.length]}` }, h('span', { textContent: it.book.t }), h('em', { textContent: it.book.a }));
    if (it.book.u) { const im = new Image(); im.onload = () => { pic.replaceChildren(); pic.style.backgroundImage = `url("${im.src.replace(/["\\\n]/g, encodeURIComponent)}")`; pic.style.padding = '0'; }; im.src = it.book.u; }
  } else pic = h('i', { className: 'ic', innerHTML: ICON[it.icon] || ICON.txt });
  const e = h('button', { className: 'it', title: it.sub ? `${it.name}\n${it.sub}` : it.name, 'data-k': it.key }, pic, h('span', { className: 'nm', textContent: it.name }));
  const finger = (x) => (x.pointerType ? x.pointerType !== 'mouse' : kit.touch); let held = 0, hold = 0;
  e.onclick = (x) => { if (held && Date.now() - held < 900) { held = 0; return; } e.focus(); onPick(it, e); if (finger(x) || kit.S.single) onOpen(it); };
  e.ondblclick = (x) => { if (!finger(x) && !kit.S.single) onOpen(it); };
  e.onfocus = () => onPick(it, e);
  e.addEventListener('keydown', (x) => { if (x.key === 'Enter') { x.preventDefault(); if (!x.repeat) onOpen(it); } });
  const menu = (px, py) => { held = Date.now(); e.focus({ preventScroll: true }); onPick(it, e); onMenu(it, px, py); };
  e.oncontextmenu = (x) => { x.preventDefault(); x.stopPropagation(); clearTimeout(hold); if (Date.now() - held > 900) menu(x.clientX, x.clientY); held = finger(x) ? held : 0; };
  e.addEventListener('pointerdown', (x) => { if (finger(x)) hold = setTimeout(() => menu(x.clientX, x.clientY), 600); });
  for (const t of ['pointerup', 'pointercancel', 'pointermove']) e.addEventListener(t, (x) => { if (t !== 'pointermove' || Math.abs(x.movementX) + Math.abs(x.movementY) > 4) clearTimeout(hold); });
  return e;
}
/** What can be done with an item, for its menu and the Explorer's buttons. */
export function itemMenu(it, kit, open) {
  const r = it.rec, f = kit.files;
  if (it.binned) return [{ icon: 'refresh', text: 'Restore', run: () => f.restore(r.id) }, { icon: 'del', text: 'Delete for ever', run: () => wipe(kit, [r]) }, '-', { icon: 'list', text: 'Properties', run: () => props(it, kit) }];
  return [{ icon: 'open', text: 'Open', run: () => open(it) }, it.key === 'bin' && { icon: 'del', text: 'Empty Recycle Bin', off: !f.bin().length, run: () => wipe(kit, f.bin()) },
    it.img && { icon: 'brush', text: 'Set as desktop background', run: () => { kit.set({ wall: it.wall }); kit.toast('This is your new background'); } }, it.book && !r && { icon: 'store', text: 'Save to Downloads', run: () => kit.keepBook(it.book) },
    r && '-', r && { icon: 'cut', text: 'Cut', run: () => { kit.clip = { id: r.id, cut: true }; f.set(r.id, {}); } }, r && { icon: 'copy', text: 'Copy', run: () => { kit.clip = { id: r.id }; f.set(r.id, {}); } }, r && { icon: 'ren', text: 'Rename', run: () => rename(it, kit) }, r && { icon: 'del', text: 'Delete', run: () => trash(it, kit) },
    '-', { icon: 'list', text: 'Properties', run: () => props(it, kit) }].filter(Boolean);
}
export async function rename(it, kit) { const m = it.rec.name.match(/^(.*?)(\.[a-z0-9]+)?$/i), ext = it.kind === 'folder' ? '' : m[2] || ''; const v = await kit.ask({ title: 'Rename', input: ext ? m[1] : it.rec.name, ok: 'Rename' }); const n = v && v.replace(/[\\/:*?"<>|]/g, '').trim().slice(0, 60); if (n) kit.files.set(it.rec.id, { name: n + ext }); }
export function trash(it, kit) { kit.files.trash(it.rec.id); kit.toast(`"${it.name}" is in the Recycle Bin`); }
async function wipe(kit, l) { if (l.length && await kit.ask({ title: l.length === 1 ? 'Delete for ever?' : `Delete ${l.length} items for ever?`, text: l.length === 1 ? `"${l[0].name}" cannot be brought back.` : 'They cannot be brought back.', ok: 'Delete' })) l.forEach((r) => kit.files.wipe(r.id)); }
export function paste(loc, kit) { const c = kit.clip, r = c && kit.files.get(c.id); if (!r) return; if (kit.files.inside(r.id, loc)) return kit.toast('A folder cannot go into itself'); if (c.cut) { kit.clip = null; kit.files.set(r.id, { parent: loc, bin: undefined }); } else kit.files.copy(r.id, loc); }
export async function newFile(kind, loc, kit) { if (kind === 'folder') { const v = await kit.ask({ title: 'New folder', input: 'New folder', ok: 'Create' }); const n = v && v.replace(/[\\/:*?"<>|]/g, '').trim().slice(0, 60); if (n) kit.files.add({ parent: loc, kind, name: n }); } else kit.open('notes', kit.files.add({ parent: loc, kind: 'txt', name: 'New text document.txt', text: '' }).id); }
function props(it, kit) {
  const n = it.loc && kit.places.list(it.loc).length, path = it.rec ? trail(kit.places.place, it.rec.parent).map((x) => x[1]).join(' › ') : it.book ? 'Books (D:)' : '';
  kit.ask({ title: it.name, rows: [['Type', it.key === 'bin' ? 'Deleted files' : TYPE[it.kind] || 'File'], it.book && ['Author', it.book.a], it.book && it.kind === 'pdf' && ['Contains', 'Free sample of the book'], path && [it.binned ? 'Was in' : 'Place', path], n !== undefined && ['Contains', `${n} item${n === 1 ? '' : 's'}`], it.size ? ['Size', bytes(it.size)] : null, it.date && [it.binned ? 'Deleted' : 'Changed', day(it.date)]].filter(Boolean), ok: 'OK', only: true });
}
const trail = (place, loc) => { const t = []; for (let l = loc, k = 0; l && k < 20; k++) { const p = place(l); if (!p) break; t.unshift([l, p.name]); l = p.up; } return t; };

// ---------------------------------------------------------------- Explorer
export function explorer(body, start, kit, win) {
  const { h, places, files } = kit, I = (n) => h('i', { className: 'ln', innerHTML: LINE[n] }), hist = [start || 'home']; let at = 0, sel = null, view = kit.load('bv_pc_view', 'grid'), shown = 60, est = null, last = [];
  body.classList.add('xp');
  const btn = (icon, title, f, text) => h('button', { className: 'tb', title, 'aria-label': title, onclick: f }, I(icon), text ? h('span', { textContent: text }) : '');
  const back = btn('back', 'Back (Alt+Left)', () => move(-1)), fwd = btn('next', 'Forward', () => move(1)), up = btn('up', 'Up one folder (Backspace)', () => goUp()), crumbs = h('nav', { className: 'crumbs', 'aria-label': 'Where you are' });
  const q = h('input', { type: 'search', 'aria-label': 'Search in this folder' }), side = h('div', { className: 'side' }), main = h('div', { className: 'main' }), foot = h('span', { role: 'status' });
  const here = () => hist[at], rec = () => sel && sel.rec;
  const add = btn('plus', 'New', () => { const r = add.getBoundingClientRect(); kit.menu(r.left, r.bottom + 4, [{ icon: 'store', text: 'Folder', run: () => newFile('folder', here(), kit) }, { icon: 'list', text: 'Text document', run: () => newFile('txt', here(), kit) }]); }, 'New');
  const cut = btn('cut', 'Cut (Ctrl+X)', () => take(true)), copy = btn('copy', 'Copy (Ctrl+C)', () => take(false)), pst = btn('paste', 'Paste (Ctrl+V)', () => paste(here(), kit)), ren = btn('ren', 'Rename (F2)', () => rename(sel, kit)), del = btn('del', 'Delete', () => (here() === 'bin' ? wipe(kit, [rec()]) : trash(sel, kit)));
  const opn = btn('open', 'Open (Enter)', () => sel && open(sel), 'Open'), vw = btn('list', 'Change the view', () => { view = view === 'grid' ? 'list' : 'grid'; kit.save('bv_pc_view', view); draw(); }), rst = btn('refresh', 'Restore', () => files.restore(rec().id), 'Restore'), emp = btn('del', 'Empty Recycle Bin', () => wipe(kit, files.bin()), 'Empty Recycle Bin');
  const take = (c) => { if (rec()) { kit.clip = { id: rec().id, cut: c }; draw(true); } };
  body.append(h('div', { className: 'bar1' }, h('button', { className: 'tb more', title: 'Folders', 'aria-label': 'Folders', onclick: () => body.classList.toggle('open') }, I('menu')), back, fwd, up, crumbs, q), h('div', { className: 'bar2', role: 'toolbar', 'aria-label': 'File tools' }, add, cut, copy, pst, ren, del, rst, emp, h('u'), opn, h('u'), vw), h('div', { className: 'cols' }, side, main), h('div', { className: 'foot' }, foot));
  win.at = here;
  const go = (loc) => { if (!places.place(loc)) return; if (loc !== here()) { hist.splice(++at); hist.push(loc); } fresh(); }, move = (d) => { if (hist[at + d] !== undefined) { at += d; fresh(); } }, goUp = () => { const p = places.place(here()); if (p && p.up) { const from = here(); go(p.up); main.querySelector(`[data-k="${CSS.escape(from)}"]`)?.focus(); } };
  const fresh = () => { q.value = ''; sel = null; shown = 60; body.classList.remove('open'); if (here() === 'pc') disk(); draw(); main.scrollTop = 0; (main.querySelector('.it') || back).focus({ preventScroll: true }); };
  const disk = () => { try { navigator.storage.estimate().then((e) => { est = e; if (here() === 'pc') draw(true); }).catch(() => {}); } catch (_) { /* not offered */ } };
  const open = (it) => { if (it.binned) return kit.toast('Restore it first, then you can open it'); if (it.loc) return go(it.loc); if (it.img) return kit.open('photos', { key: it.key, list: last.filter((x) => x.img) }); it.run(); };
  const pick = (it, e) => { sel = it; main.querySelectorAll('.it.on').forEach((x) => x.classList.remove('on')); if (e) e.classList.add('on'); tools(); };
  const none = () => pick(null);
  function tools() {
    const l = here(), w = places.own(l), b = l === 'bin', r = !!rec(); at > 0 ? back.removeAttribute('disabled') : back.setAttribute('disabled', ''); fwd.disabled = at >= hist.length - 1; up.disabled = !places.place(l)?.up;
    add.disabled = !w; cut.disabled = copy.disabled = ren.disabled = !r || b; pst.disabled = !w || !kit.clip || !files.get(kit.clip.id); del.disabled = !r; opn.disabled = !sel || b; rst.style.display = emp.style.display = b ? '' : 'none'; rst.disabled = !r; emp.disabled = !files.bin().length; add.style.display = cut.style.display = copy.style.display = pst.style.display = ren.style.display = b ? 'none' : '';
    foot.textContent = `${last.length} item${last.length === 1 ? '' : 's'}${sel ? `   |   ${sel.name}${sel.size ? ` · ${bytes(sel.size)}` : ''}` : l.startsWith('d:') ? '   |   Double-click a book to read its free sample' : ''}`;
  }
  function draw(keep) {
    const l = here(), p = places.place(l); if (!p) { at = 0; hist.splice(0, hist.length, 'home'); return draw(); }
    const k = keep && sel ? sel.key : null, had = main.contains(document.activeElement); win.title(p.name, p.icon); q.placeholder = `Search ${p.name}`;
    crumbs.replaceChildren(h('i', { className: 'ic', innerHTML: ICON[p.icon] }), ...trail(places.place, l).flatMap(([x, n], i) => [i ? h('small', { textContent: '›' }) : '', h('button', { textContent: n, onclick: () => go(x) })])); crumbs.scrollLeft = 9999;
    side.replaceChildren(...['home', '-', 'desktop', 'downloads', 'documents', 'pictures', 'music', '-', 'pc', 'c', 'd', '-', 'bin'].map((x) => { if (x === '-') return h('hr'); const y = places.place(x); return h('button', { className: x === l ? 'on' : '', onclick: () => go(x) }, h('i', { className: 'ic', innerHTML: ICON[y.icon] }), h('span', { textContent: y.name })); }));
    const all = q.value.trim() ? places.find(l, q.value) : places.list(l), mode = l === 'pc' || l === 'home' ? 'grid' : view, kids = []; last = all; sel = null; let group = null, box = null;
    vw.disabled = l === 'pc' || l === 'home'; vw.firstChild.innerHTML = LINE[view === 'grid' ? 'list' : 'grid'];
    if (mode === 'list' && all.length) kids.push(h('div', { className: 'heads' }, h('span', { textContent: 'Name' }), h('span', { textContent: l === 'bin' ? 'Deleted' : l.startsWith('d') && l !== 'desktop' && l !== 'documents' && l !== 'downloads' ? 'Author' : 'Changed' }), h('span', { textContent: 'Type' }), h('span', { textContent: 'Size' })));
    for (const it of all.slice(0, shown)) {
      if (!box || (it.group || '') !== group) { group = it.group || ''; if (group) kids.push(h('h5', { textContent: group })); box = h('div', { className: `items ${mode}${it.disk ? ' disks' : ''}` }); kids.push(box); }
      const e = itemButton(it, kit, { onOpen: open, onPick: pick, onMenu: (x, a, b) => kit.menu(a, b, itemMenu(x, kit, open)) });
      if (it.disk) { const c = it.disk === 'c', full = c && est && est.quota ? Math.max(1, est.usage / est.quota * 100) : 0; e.append(c && est && est.quota ? h('span', { className: 'meter' }, h('b', { style: `width:${full}%` })) : '', h('small', { textContent: c ? (est && est.quota ? `${bytes(est.quota - est.usage)} free of ${bytes(est.quota)}` : 'Your files') : `${(kit.host.books || []).length} books · read only` })); }
      else if (mode === 'list') e.append(h('small', { textContent: it.sub || (it.date ? day(it.date) : '') }), h('small', { textContent: TYPE[it.kind] || '' }), h('small', { textContent: it.size ? bytes(it.size) : '' })); else if (it.sub) e.append(h('small', { textContent: it.sub }));
      if (kit.clip && kit.clip.cut && it.rec && kit.clip.id === it.rec.id) e.style.opacity = '.5'; box.append(e);
    }
    if (all.length > shown) kids.push(h('button', { className: 'b', style: 'margin:10px', textContent: `Show more (${all.length - shown} left)`, onclick: () => { const n = shown; shown += 60; draw(); main.querySelectorAll('.it')[n]?.focus(); } }));
    if (!all.length) kids.push(h('p', { className: 'dim empty', textContent: l.startsWith('d') && !kit.host.books && (l === 'd' || l.startsWith('d:')) ? 'The books are coming…' : q.value ? 'Nothing found.' : { bin: 'The Recycle Bin is empty.', downloads: 'Nothing here yet. In a book, press "Save" and it comes here.', documents: 'Nothing here yet. Press "New" to write something.' }[l] || 'This folder is empty.' }));
    main.replaceChildren(...kids); tools(); if (k) { const e = main.querySelector(`[data-k="${CSS.escape(k)}"]`); if (e) { if (had) e.focus({ preventScroll: true }); else pick(all.find((x) => x.key === k), e); } }
  }
  q.oninput = () => { shown = 60; draw(); }; q.onkeydown = (e) => { if (e.key === 'ArrowDown' || e.key === 'Enter') { e.preventDefault(); main.querySelector('.it')?.focus(); } };
  main.onclick = (e) => { if (!e.target.closest('.it')) none(); }; kit.arrows(main, '.it');
  main.oncontextmenu = (e) => { e.preventDefault(); none(); const l = here(), w = places.own(l); kit.menu(e.clientX, e.clientY, [w && { icon: 'store', text: 'New folder', run: () => newFile('folder', l, kit) }, w && { icon: 'list', text: 'New text document', run: () => newFile('txt', l, kit) }, w && { icon: 'paste', text: 'Paste', off: pst.disabled, run: () => paste(l, kit) }, { icon: 'refresh', text: 'Refresh', run: () => draw() }].filter(Boolean)); };
  body.addEventListener('keydown', (e) => {
    if (e.target.tagName === 'INPUT') return; const c = e.ctrlKey || e.metaKey, k = e.key.toLowerCase(); let f = null;
    if (e.altKey && k === 'arrowleft') f = () => move(-1); else if (e.altKey && k === 'arrowright') f = () => move(1); else if (k === 'backspace') f = goUp; else if (k === 'f2' && rec() && here() !== 'bin') f = () => rename(sel, kit); else if (k === 'delete' && rec()) f = () => del.onclick(); else if (c && k === 'c') f = () => take(false); else if (c && k === 'x') f = () => take(true); else if (c && k === 'v' && !pst.disabled) f = () => paste(here(), kit); else if (c && k === 'f') f = () => q.focus();
    if (f) { e.preventDefault(); e.stopImmediatePropagation(); f(); }
  }, true);
  const offF = files.on(() => draw(true)), offH = kit.onHost(() => draw(true)); fresh(); win.go = go; return () => { offF(); offH(); };
}

// ---------------------------------------------------------------- Photos
export function photos(body, arg, kit, win) {
  const { h } = kit, I = (n) => h('i', { className: 'ln', innerHTML: LINE[n] }); body.classList.add('ph'); let list = arg && arg.list ? arg.list : kit.places.list('libs'), n = Math.max(0, list.findIndex((x) => arg && x.key === arg.key)), zoom = 1;
  const im = h('img', { alt: '', draggable: false }), box = h('div', { className: 'stage', tabIndex: 0, 'data-focus': '1' }, im), name = h('span'), b = (i, t, f) => h('button', { className: 'tb', title: t, 'aria-label': t, onclick: f }, I(i));
  const show = () => { const x = list[n]; if (!x) return; im.src = x.img; im.alt = x.name; name.textContent = `${n + 1} / ${list.length}`; zoom = 1; size(); win.title(x.name, 'photos'); }, size = () => { im.style.transform = `scale(${zoom})`; }, step = (d) => { n = (n + d + list.length) % list.length; show(); };
  body.append(h('div', { className: 'bar2' }, b('back', 'Previous picture', () => step(-1)), name, b('next', 'Next picture', () => step(1)), h('u'), b('search', 'Larger', () => { zoom = zoom >= 3 ? 1 : zoom + .5; size(); }), h('button', { className: 'tb', onclick: () => { kit.set({ wall: list[n].wall }); kit.toast('This is your new background'); } }, I('brush'), h('span', { textContent: 'Set as background' }))), box);
  box.addEventListener('keydown', (e) => { const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (d) { e.preventDefault(); step(d); } }); box.addEventListener('wheel', (e) => { e.preventDefault(); zoom = Math.max(1, Math.min(5, zoom * (e.deltaY < 0 ? 1.12 : 1 / 1.12))); size(); }, { passive: false });
  win.go = (a) => { list = a.list; n = Math.max(0, list.findIndex((x) => x.key === a.key)); show(); }; show(); box.focus();
}
// ---------------------------------------------------------------- music player
export function player(body, arg, kit, win) {
  const { h } = kit, I = (n) => h('i', { className: 'ln', innerHTML: LINE[n] }), a = new Audio(); a.loop = true; let cur = SOUNDS.find((x) => x.id === arg) || SOUNDS[0]; body.classList.add('mu');
  const art = h('i', { className: 'ic art', innerHTML: ICON.player }), name = h('b'), sub = h('small', { role: 'status', textContent: 'Made for BookVerse' }), bar = h('input', { type: 'range', min: 0, max: 100, value: 0, 'aria-label': 'Position' }), go = h('button', { className: 'b go', 'data-focus': '1' }), list = h('div', { className: 'list' });
  const mark = () => { name.textContent = cur.name.replace('.mp3', ''); go.textContent = a.paused ? '▶  Play' : '❚❚  Pause'; art.classList.toggle('spin', !a.paused); [...list.children].forEach((x, i) => x.classList.toggle('on', SOUNDS[i] === cur)); };
  const play = (m) => { if (m !== cur || !a.src) { cur = m; a.src = m.url; } a.play().catch(() => { sub.textContent = 'This sound could not be played.'; }); };
  const vol = () => { a.volume = kit.S.vol / 100; }; vol(); a.onplay = a.onpause = mark; a.ontimeupdate = () => { if (a.duration) bar.value = a.currentTime / a.duration * 100; }; bar.oninput = () => { if (a.duration) a.currentTime = bar.value / 100 * a.duration; };
  go.onclick = () => (a.paused ? play(cur) : a.pause()); list.append(...SOUNDS.map((m) => h('button', { className: 'item', onclick: () => play(m) }, m.name.replace('.mp3', '')))); const step = (d) => play(SOUNDS[(SOUNDS.indexOf(cur) + d + SOUNDS.length) % SOUNDS.length]);
  body.append(h('div', { className: 'now' }, art, h('div', {}, name, sub, bar, h('div', { className: 'row' }, h('button', { className: 'tb', title: 'Previous', 'aria-label': 'Previous', onclick: () => step(-1) }, I('back')), go, h('button', { className: 'tb', title: 'Next', 'aria-label': 'Next', onclick: () => step(1) }, I('next'))))), list); kit.arrows(list, '.item');
  mark(); if (arg) play(cur); go.focus(); win.go = (id) => play(SOUNDS.find((x) => x.id === id) || cur); const off = kit.onSet(vol); return () => { off(); a.pause(); a.removeAttribute('src'); };
}

// ---------------------------------------------------------------- Settings (every switch really changes this computer)
export const DEFAULTS = { mode: 'light', wall: 'pages', acc: '#2563eb', align: 'center', bright: 100, night: false, text: 100, vol: 70, h24: false, secs: false, calm: false, single: false };
export const ACCENTS = ['#2563eb', '#0f766e', '#15803d', '#b45309', '#c2410c', '#be123c', '#a21caf', '#6d28d9'];
export function wallCss(id, files) { const w = WALLS.find((x) => x.id === id); if (w) return w.css; const p = PHOTOS.find((x) => x.id === id); if (p) return `url("${p.url}")`; const r = files.get(id); return r && r.blob ? `url("${files.url(r)}")` : WALLS[0].css; }
export const PAGES = [['system', 'System', 'sys', 'screen brightness night light sound volume storage about'], ['look', 'Personalisation', 'brush', 'wallpaper background dark light mode colour theme taskbar'], ['net', 'Network & internet', 'wifi', 'wifi online connection'], ['time', 'Time & language', 'clock', 'clock date 24 hour'], ['ease', 'Accessibility', 'acc', 'text size motion double click'], ['keys', 'Keyboard', 'keys', 'shortcuts keys']];
export function settings(body, page, kit, win) {
  const { h, S } = kit, I = (n) => h('i', { className: 'ln', innerHTML: LINE[n] }), nav = h('div', { className: 'side' }), main = h('div', { className: 'main set' }); let cur = page || 'system'; body.classList.add('xp', 'st');
  const line = (icon, t, sub, ...ctl) => h('div', { className: 'card' }, I(icon), h('div', { className: 'tx' }, h('b', { textContent: t }), sub ? h('small', { textContent: sub }) : ''), ...ctl);
  const sw = (k, t, on = true, off = false) => { const e = h('button', { className: 'sw', role: 'switch', 'aria-label': t, onclick: () => { kit.set({ [k]: S[k] === on ? off : on }); e.setAttribute('aria-checked', S[k] === on); } }); e.setAttribute('aria-checked', S[k] === on); return e; };
  const range = (k, t, min, max, step = 5) => { const o = h('span', { textContent: `${S[k]}%`, style: 'min-width:44px;text-align:right' }), e = h('input', { type: 'range', 'aria-label': t }); Object.assign(e, { min, max, step }); e.value = S[k]; e.oninput = () => { kit.set({ [k]: +e.value }); o.textContent = `${e.value}%`; }; return h('div', { className: 'row', style: 'flex-wrap:nowrap' }, e, o); };
  const but = (t, f, go) => h('button', { className: `b${go ? ' go' : ''}`, textContent: t, onclick: f }), H = (t) => h('h5', { textContent: t });
  const V = {
    system() {
      const n = kit.files.all().filter((r) => r.kind !== 'folder'), used = n.reduce((a, r) => a + kit.files.size(r), 0), disk = h('small', { textContent: `${n.length} files, ${bytes(used)}` });
      try { navigator.storage.estimate().then((e) => { if (e.quota) disk.textContent = `${n.length} files, ${bytes(used)} · ${bytes(e.quota - e.usage)} free`; }).catch(() => {}); } catch (_) { /* not offered */ }
      const st = line('store', 'Storage', ' ', but('Open', () => kit.open('files', 'c')), but('Empty bin', () => { kit.files.empty(); kit.toast('The Recycle Bin is empty'); })); st.querySelector('small').replaceWith(disk);
      return [h('div', { className: 'hero' }, h('i', { className: 'ic', innerHTML: ICON.pc }), h('div', {}, h('b', { textContent: 'BookVerse PC' }), h('small', { textContent: 'Computer Room of the library' }))), H('Display'), line('sun', 'Brightness', '', range('bright', 'Brightness', 40, 100)), line('eye', 'Night light', 'Warmer colours, easier on the eyes in the evening', sw('night', 'Night light')), H('Sound'), line('vol', 'Volume', 'For the music player', range('vol', 'Volume', 0, 100)), H('Storage'), st, H('About'),
        line('sys', 'BookVerse OS 1.0', [`Screen ${innerWidth} × ${innerHeight}`, navigator.hardwareConcurrency && `${navigator.hardwareConcurrency} processor threads`, 'your files stay in this browser'].filter(Boolean).join(' · ')), line('power', 'Reset this PC', 'Deletes your files here and brings every setting back', but('Reset', async () => { if (await kit.ask({ title: 'Reset this PC?', text: 'Your notes, pictures and saved books on this computer are deleted and cannot be brought back. Your BookVerse account is not changed.', ok: 'Reset' })) { kit.files.clear(); kit.save('bv_pc_recent', []); kit.set(DEFAULTS); draw(); } }))];
    },
    look() {
      const pic = (id, name, css) => h('button', { className: `wall${S.wall === id ? ' on' : ''}`, title: name, 'aria-label': name, style: `background-image:${css}`, onclick: () => { kit.set({ wall: id }); draw(true); } });
      return [H('Background'), h('div', { className: 'walls' }, ...WALLS.map((w) => pic(w.id, w.name, '')), ...PHOTOS.map((p) => pic(p.id, p.name.replace('.webp', ''), '')), ...kit.files.all().filter((r) => r.kind === 'img').map((r) => pic(r.id, r.name, ''))), H('Colours'), line('moon', 'Dark mode', '', sw('mode', 'Dark mode', 'dark', 'light')), line('brush', 'Accent colour', '', h('div', { className: 'row' }, ...ACCENTS.map((c) => h('button', { className: `dot${S.acc === c ? ' on' : ''}`, 'aria-label': `Colour ${c}`, style: `background:${c}`, onclick: () => { kit.set({ acc: c }); draw(true); } })))), H('Taskbar'), line('sys', 'Icons in the middle', '', sw('align', 'Icons in the middle', 'center', 'left'))];
    },
    net() { const c = navigator.connection; return [h('div', { className: 'hero' }, I(navigator.onLine ? 'wifi' : 'off'), h('div', {}, h('b', { textContent: navigator.onLine ? 'Connected' : 'Not connected' }), h('small', { textContent: navigator.onLine ? 'This computer uses the internet of your own device' : 'Please check the internet of your own device' }))), c && c.effectiveType ? line('refresh', 'Speed', `${{ '4g': 'Fast', '3g': 'Medium', '2g': 'Slow', 'slow-2g': 'Very slow' }[c.effectiveType] || c.effectiveType}${c.downlink ? ` · about ${c.downlink} Mbit/s` : ''}`) : '']; },
    time() { return [h('div', { className: 'hero' }, I('clock'), h('div', {}, h('b', { textContent: kit.clock() }), h('small', { textContent: `${new Date().toLocaleDateString([], { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })} · ${Intl.DateTimeFormat().resolvedOptions().timeZone}` }))), line('clock', '24-hour clock', '', sw('h24', '24-hour clock')), line('clock', 'Show seconds', '', sw('secs', 'Show seconds'))]; },
    ease() { return [line('acc', 'Text size', 'In programs and folders', range('text', 'Text size', 90, 150, 10)), line('eye', 'Less movement', 'Windows open without animation', sw('calm', 'Less movement')), line('open', 'Open with one click', 'Off: click chooses, double-click opens', sw('single', 'Open with one click'))]; },
    keys() { return [['Arrow keys', 'Go from icon to icon'], ['Enter', 'Open'], ['Esc', 'Close the window; on the desktop: leave the computer'], ['Tab', 'Next button'], ['F2', 'Rename a file'], ['Delete', 'Put a file in the Recycle Bin'], ['Backspace', 'Up one folder'], ['Ctrl + C, X, V', 'Copy, cut and paste files'], ['Ctrl + Space', 'Open the Start menu']].map(([a, b]) => line('keys', a, b)); },
  };
  function draw(keep) {
    const y = main.scrollTop, f = keep && [...main.querySelectorAll('button')].indexOf(document.activeElement);
    nav.replaceChildren(h('div', { className: 'who' }, h('i', { className: 'face', textContent: kit.user()[0].toUpperCase() }), h('b', { textContent: kit.user() })), ...PAGES.map(([id, name, icon]) => h('button', { className: id === cur ? 'on' : '', onclick: () => { cur = id; draw(); } }, I(icon), h('span', { textContent: name }))));
    main.replaceChildren(h('h2', { textContent: PAGES.find((p) => p[0] === cur)[1] }), ...V[cur]()); main.querySelectorAll('.wall').forEach((e, i) => { const l = [...WALLS.map((w) => w.id), ...PHOTOS.map((p) => p.id), ...kit.files.all().filter((r) => r.kind === 'img').map((r) => r.id)]; e.style.backgroundImage = wallCss(l[i], kit.files); });
    main.scrollTop = keep ? y : 0; if (f >= 0) main.querySelectorAll('button')[f]?.focus({ preventScroll: true });
  }
  body.append(h('div', { className: 'cols' }, nav, main)); draw(); nav.querySelector('.on').focus(); win.go = (p) => { cur = p || cur; draw(); }; kit.arrows(nav, 'button');
}
