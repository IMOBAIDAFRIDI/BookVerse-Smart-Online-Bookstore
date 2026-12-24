// Small games for children on the library computers. Written for BookVerse, no pictures or sounds from
// elsewhere, nothing is sent anywhere; the best score of each game is kept in this browser.
// Every game works with the keyboard (arrows, Enter, Space) and with a finger or the mouse.
// start(body, kit) builds the game and returns a function that stops it.

const shuffle = (a) => { a = a.slice(); for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
const pick = (a) => a[Math.floor(Math.random() * a.length)];

export const GAMES_CSS = `
#pc .game { display: flex; flex-direction: column; align-items: center; gap: 12px; margin: auto; width: 100%; touch-action: manipulation; user-select: none; -webkit-user-select: none; }
#pc .game .top { display: flex; gap: 10px; align-items: center; justify-content: center; flex-wrap: wrap; font-weight: 700; min-height: 34px; }
#pc .game .msg { font-size: 17px; min-height: 26px; text-align: center; }
#pc .game .grid { display: grid; gap: 8px; }
#pc .game .cell { border: 0; border-radius: 14px; background: #26335f; color: #fff; font: 700 30px system-ui, sans-serif; cursor: pointer; display: grid; place-items: center; padding: 0; aspect-ratio: 1; transition: transform .12s, background .2s; }
#pc .game .cell:hover { transform: scale(1.04); } #pc .game .cell.open { background: #f8fafc; color: #111; } #pc .game .cell.ok { background: #16a34a; color: #fff; } #pc .game .cell.no { background: #b91c1c; }
#pc .game canvas { background: #0b1224; border-radius: 14px; border: 1px solid #ffffff2b; max-width: 100%; max-height: max(200px, calc(100cqh - var(--rest, 90px))); touch-action: none; }
#pc .body:has(> .game) { container-type: size; } #pc .game:has(.pad) { --rest: 240px; }
#pc .pad { display: grid; grid-template-columns: repeat(3, 58px); gap: 6px; } #pc .pad button { height: 50px; font-size: 20px; border-radius: 12px; border: 1px solid #ffffff2b; background: #26335f; color: #fff; }
@media (prefers-reduced-motion: reduce) { #pc .game .cell { transition: none; } }`;

/** Arrow keys between the buttons of a grid; Enter presses them (the button's own behaviour). */
function gridKeys(grid, cols) {
  grid.addEventListener('keydown', (e) => {
    const c = [...grid.children], i = c.indexOf(document.activeElement), n = { ArrowRight: i + 1, ArrowLeft: i - 1, ArrowDown: i + cols, ArrowUp: i - cols }[e.key];
    if (n === undefined || i < 0) return; e.preventDefault(); if (c[n]) c[n].focus();
  });
}
const best = (kit, id, v, less = false) => { const o = kit.load(`bv_pc_best_${id}`, null); if (v !== undefined && (o === null || (less ? v < o : v > o))) { kit.save(`bv_pc_best_${id}`, v); return v; } return o; };

// ---------------------------------------------------------------- pairs
function pairs(body, kit) {
  const { h } = kit, all = ['🦁', '🐘', '🐼', '🦊', '🐸', '🦉', '🐢', '🦋', '🍎', '🍓', '🚀', '🌈', '⚽', '🎈', '🐳', '🌻'];
  const info = h('span'), msg = h('div', { className: 'msg', role: 'status' }), grid = h('div', { className: 'grid' }); let stopT = [];
  function round(n) {
    stopT.forEach(clearTimeout); stopT = []; const cols = 4, cards = shuffle([...shuffle(all).slice(0, n), ...[]].flatMap((x) => [x, x])); let open = [], moves = 0, left = n, busy = false;
    grid.style.cssText = `grid-template-columns:repeat(${cols},minmax(54px,84px))`; msg.textContent = 'Find the two cards that are the same.';
    const say = () => { info.textContent = `Moves: ${moves} · Best: ${best(kit, `pairs${n}`) ?? '–'}`; }; say();
    grid.replaceChildren(...cards.map((x, i) => {
      const b = h('button', { className: 'cell', textContent: '❔', 'aria-label': `Card ${i + 1}` });
      b.onclick = () => {
        if (busy || b.classList.contains('open')) return; b.textContent = x; b.classList.add('open'); b.setAttribute('aria-label', `Card ${i + 1}: ${x}`); open.push([b, x]);
        if (open.length < 2) return; moves++; const [[p, u], [q, v]] = open; open = [];
        if (u === v) { p.classList.add('ok'); q.classList.add('ok'); msg.textContent = pick(['Well done!', 'A pair!', 'Super!', 'You remembered!']); if (!--left) { best(kit, `pairs${n}`, moves, true); msg.textContent = `🎉 All pairs found in ${moves} moves!`; } } else { busy = true; stopT.push(setTimeout(() => { for (const c of [p, q]) { c.textContent = '❔'; c.classList.remove('open'); } busy = false; }, 850)); }
        say();
      };
      return b;
    })); grid.firstChild.focus();
  }
  body.append(h('div', { className: 'game' }, h('div', { className: 'top' }, info, ...[[6, 'Easy'], [8, 'Medium'], [10, 'Hard']].map(([n, t]) => h('button', { className: 'b', textContent: t, onclick: () => round(n) }))), msg, grid));
  gridKeys(grid, 4); round(6); return () => stopT.forEach(clearTimeout);
}

// ---------------------------------------------------------------- bookworm (a worm that eats letters)
function worm(body, kit) {
  const { h } = kit, N = 16, c = h('canvas', { width: 480, height: 480, tabIndex: 0, 'aria-label': 'Bookworm playing field' }), g = c.getContext('2d'), info = h('span'), msg = h('div', { className: 'msg', role: 'status' });
  let w, dir, next, food, word, got, words, timer = 0, on = false;
  const LIST = ['BOOK', 'READ', 'PAGE', 'STORY', 'POEM', 'TALE', 'WORD', 'LETTER', 'PENCIL', 'SCHOOL'];
  const free = () => { let p; do p = [Math.floor(Math.random() * N), Math.floor(Math.random() * N)]; while (w.some((q) => q[0] === p[0] && q[1] === p[1])); return p; };
  const show = () => { info.textContent = `Word: ${word.split('').map((x, i) => (i < got ? x : '·')).join(' ')}   ·   Words: ${words} · Best: ${best(kit, 'worm') ?? 0}`; };
  function draw() {
    const s = 480 / N; g.fillStyle = '#0b1224'; g.fillRect(0, 0, 480, 480); g.fillStyle = '#ffffff08'; for (let i = 0; i < N; i++) for (let j = i % 2; j < N; j += 2) g.fillRect(i * s, j * s, s, s);
    w.forEach((p, i) => { g.fillStyle = i ? (i % 2 ? '#4ade80' : '#22c55e') : '#fde047'; g.beginPath(); g.arc((p[0] + .5) * s, (p[1] + .5) * s, s * (i ? .44 : .52), 0, 7); g.fill(); });
    const [x, y] = [(w[0][0] + .5) * s, (w[0][1] + .5) * s]; g.fillStyle = '#111'; for (const k of [-1, 1]) { g.beginPath(); g.arc(x + dir[0] * 6 + dir[1] * 6 * k, y + dir[1] * 6 + dir[0] * 6 * k, 3, 0, 7); g.fill(); }
    g.fillStyle = '#f472b6'; g.beginPath(); g.roundRect(food[0] * s + 2, food[1] * s + 2, s - 4, s - 4, 7); g.fill(); g.fillStyle = '#fff'; g.font = `800 ${s * .68}px system-ui`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(word[got], (food[0] + .5) * s, (food[1] + .56) * s);
  }
  function tick() {
    dir = next; const n = [(w[0][0] + dir[0] + N) % N, (w[0][1] + dir[1] + N) % N]; // the walls are open, only the worm itself is in the way
    if (w.slice(0, -1).some((q) => q[0] === n[0] && q[1] === n[1])) { on = false; clearInterval(timer); best(kit, 'worm', words); show(); msg.textContent = `Oh, the worm bit itself! ${words} word${words === 1 ? '' : 's'}. Press Enter to play again.`; return; }
    w.unshift(n);
    if (n[0] === food[0] && n[1] === food[1]) { got++; if (got === word.length) { words++; msg.textContent = `⭐ ${word}! Now the next word.`; word = pick(LIST.filter((x) => x !== word)); got = 0; clearInterval(timer); timer = setInterval(tick, Math.max(95, 210 - words * 10)); } food = free(); show(); } else w.pop();
    draw();
  }
  const go = () => { clearInterval(timer); w = [[5, 8], [4, 8], [3, 8]]; dir = next = [1, 0]; word = pick(LIST); got = 0; words = 0; food = free(); on = true; msg.textContent = 'Eat the letters to write the word.'; show(); draw(); timer = setInterval(tick, 210); c.focus(); };
  const turn = (d) => { if (!on) return go(); if (d[0] !== -dir[0] || d[1] !== -dir[1]) next = d; };
  const D = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] };
  c.addEventListener('keydown', (e) => { if (D[e.key]) { e.preventDefault(); turn(D[e.key]); } else if ((e.key === 'Enter' || e.key === ' ') && !on) { e.preventDefault(); go(); } });
  let s0 = null; c.addEventListener('pointerdown', (e) => { s0 = [e.clientX, e.clientY]; if (!on) go(); }); c.addEventListener('pointermove', (e) => { if (!s0) return; const x = e.clientX - s0[0], y = e.clientY - s0[1]; if (Math.max(Math.abs(x), Math.abs(y)) > 22) { turn(Math.abs(x) > Math.abs(y) ? [Math.sign(x), 0] : [0, Math.sign(y)]); s0 = [e.clientX, e.clientY]; } }); c.addEventListener('pointerup', () => { s0 = null; });
  const key = (t, d) => h('button', { textContent: t, 'aria-label': d, onclick: () => turn(D[d]) });
  body.append(h('div', { className: 'game' }, h('div', { className: 'top' }, info), c, msg, kit.touch ? h('div', { className: 'pad' }, h('span'), key('▲', 'ArrowUp'), h('span'), key('◀', 'ArrowLeft'), key('▼', 'ArrowDown'), key('▶', 'ArrowRight')) : null));
  go(); return () => clearInterval(timer);
}

// ---------------------------------------------------------------- noughts and crosses
export const LINES = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]];
export function bestMove(b, me = 'O') { // looks at every way the game can go
  const you = me === 'O' ? 'X' : 'O', win = (p) => LINES.some((l) => l.every((i) => b[i] === p));
  const look = (p, d) => { if (win(me)) return 10 - d; if (win(you)) return d - 10; const f = b.map((x, i) => (x ? -1 : i)).filter((i) => i >= 0); if (!f.length) return 0; const s = f.map((i) => { b[i] = p; const v = look(p === me ? you : me, d + 1); b[i] = ''; return v; }); return p === me ? Math.max(...s) : Math.min(...s); };
  let r = -1, m = -99; b.forEach((x, i) => { if (x) return; b[i] = me; const v = look(you, 1); b[i] = ''; if (v > m) { m = v; r = i; } }); return r;
}
function noughts(body, kit) {
  const { h } = kit, grid = h('div', { className: 'grid', style: 'grid-template-columns:repeat(3,96px)' }), msg = h('div', { className: 'msg', role: 'status' }), info = h('span'); let b, over, level = .55, t = 0, me = 0, pc = 0;
  const mark = (i, p) => { b[i] = p; const c = grid.children[i]; c.textContent = p === 'X' ? '❌' : '⭕'; const l = LINES.find((q) => q.every((k) => b[k] === p)); if (l) { over = true; l.forEach((k) => grid.children[k].classList.add('ok')); if (p === 'X') { me++; msg.textContent = '🎉 You win! Well played.'; } else { pc++; msg.textContent = 'The computer wins this time. Try again!'; } } else if (b.every(Boolean)) { over = true; msg.textContent = 'A draw – both played well!'; } info.textContent = `You ${me} : ${pc} Computer`; };
  const go = () => { clearTimeout(t); b = Array(9).fill(''); over = false; let wait = false; msg.textContent = 'You are ❌. Three in a row wins!'; info.textContent = `You ${me} : ${pc} Computer`; grid.replaceChildren(...b.map((_, i) => h('button', { className: 'cell', 'aria-label': `Field ${i + 1}`, onclick: () => { if (over) return go(); if (b[i] || wait) return; mark(i, 'X'); if (over) return; wait = true; t = setTimeout(() => { const f = b.map((x, k) => (x ? -1 : k)).filter((k) => k >= 0); mark(Math.random() < level ? bestMove(b) : pick(f), 'O'); wait = false; }, 420); } }))); grid.children[4].focus(); };
  const lv = h('select', { 'aria-label': 'Level', onchange: () => { level = +lv.value; me = pc = 0; go(); } }, ...[['0.2', 'Easy'], ['0.55', 'Medium'], ['1', 'Hard']].map(([v, x]) => h('option', { value: v, textContent: x, selected: v === '0.55' })));
  body.append(h('div', { className: 'game' }, h('div', { className: 'top' }, info, lv, h('button', { className: 'b go', textContent: 'New game', onclick: go })), msg, grid)); gridKeys(grid, 3); go(); return () => clearTimeout(t);
}

// ---------------------------------------------------------------- balloon maths
export function question(level) {
  const r = (a, b) => a + Math.floor(Math.random() * (b - a + 1)), kind = pick(level < 5 ? ['+'] : level < 10 ? ['+', '-'] : ['+', '-', '×']);
  let a, b, v; if (kind === '+') { a = r(1, 5 + level); b = r(1, 5 + level); v = a + b; } else if (kind === '-') { a = r(4, 8 + level); b = r(1, a); v = a - b; } else { a = r(2, 9); b = r(2, 5); v = a * b; }
  const s = new Set([v]); while (s.size < 4) { const x = v + r(-5, 5); if (x >= 0) s.add(x); } return { text: `${a} ${kind} ${b}`, value: v, choices: shuffle([...s]) };
}
function maths(body, kit) {
  const { h } = kit, c = h('canvas', { width: 560, height: 420, tabIndex: 0, 'aria-label': 'Balloons with numbers' }), g = c.getContext('2d'), info = h('span'), msg = h('div', { className: 'msg', role: 'status' }); let q, bal = [], pts = 0, lives = 5, raf = 0, last = 0, sel = 0, on = true;
  const colors = ['#ef4444', '#f59e0b', '#22c55e', '#3b82f6'];
  const ask = () => { q = question(pts); bal = q.choices.map((v, i) => ({ v, x: 82 + i * 132, y: 470 + Math.random() * 60, s: 26 + pts * 1.1 + Math.random() * 8, c: colors[i], k: Math.random() * 6 })); msg.textContent = `How much is ${q.text}?`; info.textContent = `Points: ${pts} · Best: ${best(kit, 'maths') ?? 0} · ${'❤️'.repeat(lives)}`; };
  const lose = (t) => { lives--; if (lives <= 0) { on = false; best(kit, 'maths', pts); msg.textContent = `${t} Game over with ${pts} points. Press Enter to play again.`; info.textContent = `Points: ${pts} · Best: ${best(kit, 'maths') ?? 0}`; } else { const x = q; ask(); msg.textContent = `${t} ${x.text} = ${x.value}. Now: ${q.text}?`; } };
  const pop = (b) => { if (!on) return restart(); if (!b) return; if (b.v === q.value) { pts++; ask(); msg.textContent = `✅ ${pick(['Right!', 'Great!', 'Clever!'])} And ${q.text}?`; } else lose('Not quite.'); };
  const restart = () => { pts = 0; lives = 5; on = true; ask(); c.focus(); };
  function frame(t) {
    raf = requestAnimationFrame(frame); const dt = Math.min(.05, (t - last) / 1000 || 0); last = t; const sky = g.createLinearGradient(0, 0, 0, 420); sky.addColorStop(0, '#1e3a8a'); sky.addColorStop(1, '#7dd3fc'); g.fillStyle = sky; g.fillRect(0, 0, 560, 420);
    bal.forEach((b, i) => { if (on) b.y -= b.s * dt; const x = b.x + Math.sin(t / 700 + b.k) * 8; g.strokeStyle = '#ffffff99'; g.beginPath(); g.moveTo(x, b.y + 50); g.quadraticCurveTo(x + 8, b.y + 72, x, b.y + 96); g.stroke(); g.fillStyle = b.c; g.beginPath(); g.ellipse(x, b.y, 42, 50, 0, 0, 7); g.fill(); g.fillStyle = '#ffffff55'; g.beginPath(); g.ellipse(x - 14, b.y - 18, 8, 13, .5, 0, 7); g.fill(); if (i === sel && !kit.touch) { g.strokeStyle = '#fff'; g.lineWidth = 4; g.beginPath(); g.ellipse(x, b.y, 47, 55, 0, 0, 7); g.stroke(); g.lineWidth = 1; } g.fillStyle = '#fff'; g.font = '800 30px system-ui'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(b.v, x, b.y); });
    if (on && bal.length && bal.every((b) => b.y < -60)) lose('They flew away!');
  }
  c.addEventListener('pointerdown', (e) => { const r = c.getBoundingClientRect(), x = (e.clientX - r.left) * 560 / r.width, y = (e.clientY - r.top) * 420 / r.height; const b = bal.find((k) => Math.hypot(k.x - x, (k.y - y) * .85) < 52); if (b || !on) pop(b); });
  c.addEventListener('keydown', (e) => { if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') { sel = (sel + (e.key === 'ArrowRight' ? 1 : 3)) % 4; e.preventDefault(); } else if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); pop(bal[sel]); } });
  body.append(h('div', { className: 'game' }, h('div', { className: 'top' }, info), msg, c)); restart(); raf = requestAnimationFrame(frame); return () => cancelAnimationFrame(raf);
}

// ---------------------------------------------------------------- word puzzle
export const WORDS = [['🐱', 'CAT'], ['🐶', 'DOG'], ['🐟', 'FISH'], ['🌙', 'MOON'], ['🌳', 'TREE'], ['🍎', 'APPLE'], ['📖', 'BOOK'], ['⭐', 'STAR'], ['🏠', 'HOUSE'], ['🚌', 'BUS'], ['🐝', 'BEE'], ['🍌', 'BANANA'], ['🌧️', 'RAIN'], ['🐘', 'ELEPHANT'], ['🚀', 'ROCKET'], ['🦁', 'LION'], ['🧀', 'CHEESE'], ['🌹', 'FLOWER'], ['🐰', 'RABBIT'], ['⏰', 'CLOCK'], ['🔑', 'KEY'], ['🥛', 'MILK'], ['🌞', 'SUN'], ['🐦', 'BIRD'], ['🎈', 'BALLOON'], ['✏️', 'PENCIL']];
function word(body, kit) {
  const { h } = kit, pic = h('div', { style: 'font-size:76px;line-height:1.1' }), line = h('div', { className: 'grid' }), keys = h('div', { className: 'grid' }), msg = h('div', { className: 'msg', role: 'status' }), info = h('span'); let list = [], w, at, stars = 0, t = 0, slips = 0;
  const cell = (x) => h('div', { className: 'cell', style: 'width:52px', textContent: x });
  function next() {
    if (!list.length) list = shuffle(WORDS); w = list.pop(); at = 0; slips = 0; pic.textContent = w[0]; let m; do m = shuffle(w[1].split('')); while (m.join('') === w[1] && new Set(m).size > 1);
    line.style.cssText = `grid-template-columns:repeat(${w[1].length},minmax(30px,52px))`; line.replaceChildren(...w[1].split('').map(() => cell('')));
    keys.style.cssText = `grid-template-columns:repeat(${m.length},minmax(34px,60px))`; keys.replaceChildren(...m.map((x) => h('button', { className: 'cell', textContent: x, onclick: (e) => put(x, e.currentTarget) }))); keys.firstChild.focus(); msg.textContent = 'What is it? Choose the letters in the right order.'; info.textContent = `⭐ ${stars} · Best: ${best(kit, 'word') ?? 0}`;
  }
  function put(x, b) {
    if (at >= w[1].length) return; if (!b) b = [...keys.children].find((k) => k.textContent === x && !k.disabled); if (!b || b.disabled) return;
    if (w[1][at] !== x) { slips++; b.classList.add('no'); setTimeout(() => b.classList.remove('no'), 350); msg.textContent = slips > 2 ? `The next letter is ${w[1][at]}.` : 'Not that one yet – try another letter.'; return; }
    const c = line.children[at++]; c.textContent = x; c.classList.add('ok'); b.disabled = true; b.style.opacity = .25; const f = [...keys.children].find((k) => !k.disabled); if (f) f.focus();
    if (at === w[1].length) { stars++; best(kit, 'word', stars); info.textContent = `⭐ ${stars} · Best: ${best(kit, 'word')}`; msg.textContent = `🎉 ${w[1]}! Very good.`; t = setTimeout(next, 1400); }
  }
  const root = h('div', { className: 'game' }, h('div', { className: 'top' }, info, h('button', { className: 'b', textContent: 'Another word', onclick: () => { clearTimeout(t); next(); } })), pic, line, msg, keys);
  root.addEventListener('keydown', (e) => { if (/^[a-z]$/i.test(e.key) && !e.ctrlKey && !e.metaKey) { e.preventDefault(); put(e.key.toUpperCase()); } });
  body.append(root); gridKeys(keys, 99); next(); return () => clearTimeout(t);
}

// ---------------------------------------------------------------- brick bounce
function bricks(body, kit) {
  const { h } = kit, W = 560, H = 420, c = h('canvas', { width: W, height: H, tabIndex: 0, 'aria-label': 'Ball and bricks' }), g = c.getContext('2d'), info = h('span'), msg = h('div', { className: 'msg', role: 'status' }), keys = new Set(); let px, ball, wall, pts, lives, level, raf = 0, last = 0, state = 'ready';
  const build = () => { wall = []; for (let r = 0; r < 3 + Math.min(3, level); r++) for (let i = 0; i < 9; i++) wall.push({ x: 14 + i * 59.5, y: 38 + r * 24, w: 55, h: 19, c: ['#ef4444', '#f97316', '#eab308', '#22c55e', '#3b82f6', '#a855f7'][r % 6] }); };
  const serve = () => { state = 'ready'; ball = { x: px, y: H - 34, vx: 0, vy: 0 }; msg.textContent = kit.touch ? 'Tap to start, slide your finger to move.' : 'Space starts the ball, ← → or the mouse moves.'; };
  const go = () => { pts = 0; lives = 3; level = 0; px = W / 2; build(); serve(); say(); c.focus(); };
  const say = () => { info.textContent = `Points: ${pts} · Best: ${best(kit, 'bricks') ?? 0} · ${'❤️'.repeat(lives)}`; };
  const fire = () => { if (state === 'over') go(); else if (state === 'ready') { state = 'on'; const v = 250 + level * 30; ball.vx = v * .5 * (Math.random() < .5 ? -1 : 1); ball.vy = -v; msg.textContent = 'Hit all the bricks!'; } };
  function frame(t) {
    raf = requestAnimationFrame(frame); const dt = Math.min(.03, (t - last) / 1000 || 0); last = t; if (keys.has('ArrowLeft')) px -= 460 * dt; if (keys.has('ArrowRight')) px += 460 * dt; px = Math.max(50, Math.min(W - 50, px)); if (state === 'ready') ball.x = px;
    if (state === 'on') {
      ball.x += ball.vx * dt; ball.y += ball.vy * dt; if (ball.x < 9 || ball.x > W - 9) { ball.vx *= -1; ball.x = Math.max(9, Math.min(W - 9, ball.x)); } if (ball.y < 9) { ball.vy = Math.abs(ball.vy); }
      if (ball.vy > 0 && ball.y > H - 30 && ball.y < H - 12 && Math.abs(ball.x - px) < 56) { const v = Math.hypot(ball.vx, ball.vy), a = (ball.x - px) / 56 * 1.05; ball.vx = Math.sin(a) * v; ball.vy = -Math.cos(a) * v; }
      const i = wall.findIndex((b) => ball.x > b.x - 8 && ball.x < b.x + b.w + 8 && ball.y > b.y - 8 && ball.y < b.y + b.h + 8);
      if (i >= 0) { const b = wall[i]; if (ball.x < b.x || ball.x > b.x + b.w) ball.vx *= -1; else ball.vy *= -1; wall.splice(i, 1); pts += 10; say(); if (!wall.length) { level++; build(); serve(); msg.textContent = `⭐ Level ${level + 1}!`; } }
      if (ball.y > H + 12) { lives--; if (lives > 0) serve(); else { state = 'over'; best(kit, 'bricks', pts); msg.textContent = `Good game: ${pts} points. ${kit.touch ? 'Tap' : 'Press Space'} to play again.`; } say(); }
    }
    g.fillStyle = '#0b1224'; g.fillRect(0, 0, W, H); for (const b of wall) { g.fillStyle = b.c; g.beginPath(); g.roundRect(b.x, b.y, b.w, b.h, 5); g.fill(); } g.fillStyle = '#5eead4'; g.beginPath(); g.roundRect(px - 48, H - 24, 96, 12, 6); g.fill(); if (state !== 'over') { g.fillStyle = '#fff'; g.beginPath(); g.arc(ball.x, ball.y, 8, 0, 7); g.fill(); }
  }
  const at = (e) => { const r = c.getBoundingClientRect(); px = (e.clientX - r.left) * W / r.width; }; c.addEventListener('pointermove', at); c.addEventListener('pointerdown', (e) => { at(e); fire(); });
  c.addEventListener('keydown', (e) => { if (e.key.startsWith('Arrow')) { keys.add(e.key); e.preventDefault(); } if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); fire(); } }); c.addEventListener('keyup', (e) => keys.delete(e.key)); c.addEventListener('blur', () => keys.clear());
  body.append(h('div', { className: 'game' }, h('div', { className: 'top' }, info), c, msg)); go(); raf = requestAnimationFrame(frame); return () => cancelAnimationFrame(raf);
}

// ---------------------------------------------------------------- number slide
export function slideStart(n = 3, steps = 90) { let a = [...Array(n * n - 1).keys()].map((x) => x + 1).concat(0), z = n * n - 1, was = -1; for (let k = 0; k < steps; k++) { const o = [z - 1, z + 1, z - n, z + n].filter((i) => i >= 0 && i < n * n && i !== was && (Math.abs(i - z) === n || Math.floor(i / n) === Math.floor(z / n))), i = pick(o); a[z] = a[i]; a[i] = 0; was = z; z = i; } return a; }
function slide(body, kit) {
  const { h } = kit, n = 3, grid = h('div', { className: 'grid', style: 'grid-template-columns:repeat(3,92px)', tabIndex: 0, 'aria-label': 'Sliding numbers' }), info = h('span'), msg = h('div', { className: 'msg', role: 'status' }); let a, moves, done;
  const draw = () => { grid.replaceChildren(...a.map((v, i) => h('button', { className: `cell${v && v === i + 1 ? ' ok' : ''}`, tabIndex: -1, textContent: v || '', style: v ? '' : 'visibility:hidden', onclick: () => move(i) }))); info.textContent = `Moves: ${moves} · Best: ${best(kit, 'slide') ?? '–'}`; };
  const move = (i) => { const z = a.indexOf(0); if (done || i < 0 || i > 8 || !(Math.abs(i - z) === n || (Math.abs(i - z) === 1 && Math.floor(i / n) === Math.floor(z / n)))) return; a[z] = a[i]; a[i] = 0; moves++; done = a.slice(0, 8).every((v, k) => v === k + 1); if (done) { best(kit, 'slide', moves, true); msg.textContent = `🎉 Done in ${moves} moves!`; } draw(); grid.focus(); };
  const go = () => { do a = slideStart(); while (a.slice(0, 8).every((v, k) => v === k + 1)); moves = 0; done = false; msg.textContent = 'Put the numbers in order from 1 to 8.'; draw(); grid.focus(); };
  grid.addEventListener('keydown', (e) => { const z = a.indexOf(0), i = { ArrowUp: z + n, ArrowDown: z - n, ArrowLeft: z % n < n - 1 ? z + 1 : -1, ArrowRight: z % n ? z - 1 : -1 }[e.key]; if (i !== undefined) { e.preventDefault(); move(i); } });
  body.append(h('div', { className: 'game' }, h('div', { className: 'top' }, info, h('button', { className: 'b go', textContent: 'Mix again', onclick: go })), msg, grid)); go(); return () => {};
}

// ---------------------------------------------------------------- paint
function paint(body, kit) {
  const { h } = kit, c = h('canvas', { width: 900, height: 560, style: 'background:#fff;cursor:crosshair', 'aria-label': 'Drawing paper' }), g = c.getContext('2d', { willReadFrequently: true }); let col = '#111827', size = 8, tool = 'pen', p = null; const back = [];
  g.fillStyle = '#fff'; g.fillRect(0, 0, 900, 560); g.lineCap = g.lineJoin = 'round';
  const pos = (e) => { const r = c.getBoundingClientRect(); return [(e.clientX - r.left) * 900 / r.width, (e.clientY - r.top) * 560 / r.height]; }, keep = () => { back.push(g.getImageData(0, 0, 900, 560)); if (back.length > 8) back.shift(); };
  const line = (a, b) => { g.strokeStyle = tool === 'rub' ? '#fff' : col; g.lineWidth = tool === 'rub' ? size * 3 : size; g.beginPath(); g.moveTo(...a); g.lineTo(...b); g.stroke(); };
  c.addEventListener('pointerdown', (e) => { keep(); c.setPointerCapture(e.pointerId); p = pos(e); if (/^s:/.test(tool)) { g.font = `${size * 7}px system-ui`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = '#000'; g.fillText(tool.slice(2), ...p); p = null; } else line(p, [p[0] + .1, p[1]]); });
  c.addEventListener('pointermove', (e) => { if (!p) return; for (const x of e.getCoalescedEvents ? e.getCoalescedEvents() : [e]) { const q = pos(x); line(p, q); p = q; } }); for (const t of ['pointerup', 'pointercancel']) c.addEventListener(t, () => { p = null; });
  const colors = h('div', { className: 'row', style: 'justify-content:center' }, ...['#111827', '#ef4444', '#f97316', '#facc15', '#22c55e', '#0ea5e9', '#6366f1', '#ec4899', '#92400e'].map((x) => h('button', { 'aria-label': `Colour ${x}`, style: `width:34px;height:34px;border-radius:50%;border:2px solid #fff;background:${x};cursor:pointer`, onclick: () => { col = x; tool = 'pen'; } })));
  const b = (t, f) => h('button', { className: 'b', textContent: t, onclick: f });
  const save = () => { const a = h('a', { href: c.toDataURL('image/png'), download: 'my-picture.png' }); a.click(); };
  body.append(h('div', { className: 'game', style: 'margin:0 auto;--rest:112px' }, colors, h('div', { className: 'row', style: 'justify-content:center' }, b('Thin', () => { size = 4; }), b('Medium', () => { size = 10; }), b('Thick', () => { size = 22; }), b('Rubber', () => { tool = 'rub'; }), ...['⭐', '🌸', '🦋'].map((x) => b(x, () => { tool = `s:${x}`; })), b('Undo', () => { const i = back.pop(); if (i) g.putImageData(i, 0, 0); }), b('New paper', () => { keep(); g.fillStyle = '#fff'; g.fillRect(0, 0, 900, 560); }), kit.keepPicture ? b('Save', () => c.toBlob((x) => x && kit.keepPicture(x), 'image/png')) : null, kit.inApp ? null : b('Save to my device', save)), c)); return () => {};
}

export const GAMES = { pairs, worm, noughts, maths, word, bricks, slide, paint };
