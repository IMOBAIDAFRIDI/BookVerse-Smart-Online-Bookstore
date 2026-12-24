// The look of every BookVerse library. library.js builds the hall (or the dome) with its 48 chairs,
// bookcases, librarian and Computer Room; a theme gives it materials, light, scenery and its own centrepiece.
// All shapes are made here in code; textures are the CC0 ones in tex/.

const W = 42, D = 34, H = 7.2; // the hall of library.js

export const THEMES = {
  station: { name: 'Orbital Station Library', base: 'hall', space: true },
  dome: { name: 'Glass Dome Library', base: 'dome', space: true },

  oak_ember: { name: 'Oak & Ember Bookshop', base: 'hall', env: 'mountain_cabin', exposure: .95, rows: 'long', window: 'cross',
    floor: ['dark_wood', 10, 8, { color: 0xc79a6b, roughness: .55 }], wall: ['oak_veneer_01', 12, 2, { color: 0x9a6a3e, roughness: .8 }], panel: ['dark_wood', 10, 1, { color: 0x8a5a34 }], wood: ['dark_wood', { color: 0xc48a58 }],
    ceil: { wood: 0x7a5132 }, frame: [0x4a2f1a, .1, .7], metal: [0x2b2320, .8, .45], fabric: 0x2f5d45, strip: 0x3a2413, beam: 0x3f2817, lamp: 0xffb45e, spot: [0xffd2a0, 55], hemi: [0xffe0bd, 0x3a2416, .55], desk: 0x5a371d, guide: 0xffa94d, chandelier: 'wheel' },
  clockwork: { name: 'Clockwork Library', base: 'hall', env: 'steam', exposure: .95, rows: 'cross', window: 'round',
    floor: ['metal_plate', 12, 10, { color: 0x8d7a63, metalness: .35, roughness: .5 }], wall: ['grey_plaster', 9, 2, { color: 0x9c7f5f, roughness: .9 }], panel: ['metal_plate', 10, 1, { color: 0xb08d57, metalness: .6, roughness: .4 }], wood: ['dark_wood', { color: 0xa87a50 }],
    ceil: { color: 0x5b4836 }, frame: [0xb08d57, .9, .32], metal: [0x8a6a3a, .9, .35], fabric: 0x6b2c22, strip: 0xffd58a, beam: 0x6b4a2a, lamp: 0xffb04a, spot: [0xffd9a0, 60], hemi: [0xffdfb0, 0x2e2216, .5], desk: 0x7a5530, guide: 0xffc24a, chandelier: 'gear' },
  frost: { name: 'Frost Archive', base: 'hall', env: 'ice', exposure: .7, rows: 'long', window: 'cross',
    floor: ['large_floor_tiles_02', 7, 5.6, { color: 0xc4e6fa, roughness: .34, envMapIntensity: .9 }], wall: ['grey_plaster', 9, 2, { color: 0xd9efff, roughness: .5, emissive: 0x1d4a66, emissiveIntensity: .25 }], panel: ['marble_tiles', 12, 1, { color: 0xa9d8f2, roughness: .2 }], wood: ['oak_veneer_01', { color: 0xcfe4f0, roughness: .4 }],
    ceil: { color: 0xb9d9ea }, frame: [0x9fcfe8, .1, .55], metal: [0x8fb6cc, .5, .45], fabric: 0x3d6f95, strip: 0xa9d2e6, beam: 0xa8cfe4, lamp: 0xbfe8ff, spot: [0xe6f6ff, 48], hemi: [0xe8f7ff, 0x7fa9c4, .6], desk: 0xbfe3f5, guide: 0x38bdf8, chandelier: 'ice' },
  oasis: { name: 'Oasis Book Bazaar', base: 'hall', env: 'ancient', exposure: 1, rows: 'cross', window: 'arch',
    floor: ['large_floor_tiles_02', 9, 7, { color: 0xe2bd86, roughness: .75, envMapIntensity: .4 }], wall: ['grey_plaster', 9, 2, { color: 0xe0ac70, roughness: .95 }], panel: ['marble_tiles', 14, 1, { color: 0x2d8f98, roughness: .4 }], wood: ['oak_veneer_01', { color: 0xb5753f }],
    ceil: { color: 0xd9a86c }, frame: [0xc98f52, .1, .7], metal: [0x7a4c20, .7, .4], fabric: 0x9b2f2a, strip: 0xa8713a, beam: 0x7a4a22, lamp: 0xff9d3f, spot: [0xffd9a3, 60], hemi: [0xffe3bb, 0x5a3718, .6], desk: 0x8a4f23, guide: 0x22d3ee, chandelier: 'lantern' },
  sakura: { name: 'Sakura Reading House', base: 'hall', env: 'japanese_garden', exposure: .86, rows: 'long', window: 'shoji',
    floor: ['oak_veneer_01', 9, 8, { color: 0xdccb95, roughness: .8, envMapIntensity: .4 }], wall: ['grey_plaster', 9, 2, { color: 0xfbf3e4, roughness: .95 }], panel: ['oak_veneer_01', 12, 1, { color: 0x7a4a30 }], wood: ['oak_veneer_01', { color: 0x9a6340 }],
    ceil: { wood: 0xc79a68 }, frame: [0x5a3324, .05, .7], metal: [0x3a2a24, .4, .5], fabric: 0xa63d5c, strip: 0xfff1d8, beam: 0x5a3324, lamp: 0xffcfa0, spot: [0xfff0e0, 60], hemi: [0xfff1ee, 0x7a6048, .6], desk: 0x6b3f2a, guide: 0xf472b6, chandelier: 'paper' },
  neon: { name: 'Neon Stacks', base: 'hall', env: 'cyberpunk', exposure: 1.02, rows: 'cross', window: 'cross',
    floor: ['large_floor_tiles_02', 9, 7, { color: 0x3a3550, roughness: .16, metalness: .3, envMapIntensity: 1.2 }], wall: ['metal_plate', 12, 2, { color: 0x4a3f6b, metalness: .4, roughness: .55 }], panel: ['metal_plate', 10, 1, { color: 0x2b2448, metalness: .5, roughness: .45 }], wood: ['metal_plate', { color: 0x4b4568, metalness: .3, roughness: .6 }],
    ceil: { color: 0x1d1930 }, frame: [0x2c2646, .8, .35], metal: [0x15121f, .85, .35], fabric: 0x6d28d9, strip: 0xff2fd0, beam: 0x22e0ff, glow: true, lamp: 0xd08bff, spot: [0xc9b6ff, 55], hemi: [0xc9b6ff, 0x1a1430, .6], desk: 0x241d3b, guide: 0x22e0ff, chandelier: 'neon' },
  royal: { name: 'Royal Athenaeum', base: 'hall', env: 'royal', exposure: .9, rows: 'long', window: 'arch',
    floor: ['large_floor_tiles_02', 8, 6.5, { color: 0xffedd0, roughness: .3, envMapIntensity: .8 }], wall: ['grey_plaster', 9, 2, { color: 0x9c3340, roughness: .9 }], panel: ['grey_plaster', 12, 1, { color: 0xe6d5b4, roughness: .5 }], wood: ['dark_wood', { color: 0xb0603f, roughness: .4 }],
    ceil: { color: 0xf3e6cc }, frame: [0xd4af37, .95, .28], metal: [0xb8902c, .95, .3], fabric: 0x8c2f39, strip: 0xfff0cf, beam: 0xd9b45a, lamp: 0xffd38a, spot: [0xffeccb, 75], hemi: [0xffefd6, 0x6b4a36, .6], desk: 0x5b1f26, guide: 0xffd76a, chandelier: 'crystal' },

  orbital: { name: 'Orbital Library', base: 'dome', space: true, exposure: 1.1, desk: 0x3a4a63,
    floor: ['large_floor_tiles_02', 14, 14, { color: 0xcfe0f2, roughness: .3, envMapIntensity: 1 }], wall: ['metal_plate', 24, 1, { color: 0x9aa8c7, metalness: .4, roughness: .45 }], wood: ['grey_plaster', { color: 0xc3cfe0, metalness: .1, roughness: .45 }], metal: [0xc3cede, .95, .22], fabric: 0x1f5f8a, lamp: 0xbfe9ff, ring: 0x5eead4, guide: 0x5eead4, hemi: [0xd0dcff, 0x2a3144, .95] },
  coral_dome: { name: 'Coral Reading Dome', base: 'dome', env: 'undersea', exposure: 1.05, desk: 0xd9c08c,
    floor: ['grey_plaster', 14, 14, { color: 0xf0dcae, roughness: .95 }], wall: ['grey_plaster', 14, 1, { color: 0x5fb3c4, roughness: .8 }], wood: ['oak_veneer_01', { color: 0xd8b583 }], metal: [0x9fd8e4, .7, .25], fabric: 0x1f7f92, lamp: 0xaef3ff, ring: 0xff8fa3, guide: 0xffd166, hemi: [0xb8f1ff, 0x1f5a66, .65] },
  treetop: { name: 'Treetop Books', base: 'dome', env: 'forest', exposure: .92,
    floor: ['oak_veneer_01', 16, 16, { color: 0xb98556, roughness: .7 }], wall: ['dark_wood', 24, 1, { color: 0x9a6b40 }], wood: ['oak_veneer_01', { color: 0xa9713f }], metal: [0x6b4526, .05, .85], fabric: 0x3e6b34, lamp: 0xffe3a0, ring: 0xffe08a, guide: 0xfde047, hemi: [0xefffdc, 0x4a3a20, .65] },
};

/** Things a theme adds to the room. c = tools of library.js. */
export function decorate(id, c) {
  const { THREE, scene, box, collide, animated, Q, LITE } = c, low = Q === 'low';
  const std = (color, roughness = .7, metalness = 0, x = {}) => new THREE.MeshStandardMaterial({ color, roughness, metalness, ...x });
  const glow = (color, x = {}) => new THREE.MeshBasicMaterial({ color, ...x });
  /** A mesh that stands still (merged with others of its material later). */
  const add = (geo, mat, x, y, z, { ry = 0, rx = 0, rz = 0, s = null, cast = false, parent = scene, move = false } = {}) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); m.rotation.set(rx, ry, rz); if (s) m.scale.set(...s); m.castShadow = cast && !low; m.receiveShadow = !low && !mat.isMeshBasicMaterial; if (geo.index && !move && parent === scene) m.userData.fixed = true; parent.add(m); return m; };
  const cyl = (r1, r2, h, n = 16, open = false) => new THREE.CylinderGeometry(r1, r2, h, n, 1, open), ball = (r, a = 16, b = 12) => new THREE.SphereGeometry(r, a, b), tor = (r, t, a = 8, b = 48) => new THREE.TorusGeometry(r, t, a, b);
  const canvas = (w, h, draw) => { const e = document.createElement('canvas'); e.width = w; e.height = h; draw(e.getContext('2d'), w, h); const t = new THREE.CanvasTexture(e); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t; };
  let seed = 7; for (const ch of id) seed = (seed * 31 + ch.charCodeAt(0)) >>> 0; const R = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
  /** Many copies of one shape in one draw call: list of [x, y, z, scale(s), ry, color, rx, rz]. */
  const many = (geo, mat, list, tint = false) => { const m = new THREE.InstancedMesh(geo, mat, list.length), o = new THREE.Object3D(), k = new THREE.Color(); list.forEach((p, i) => { o.position.set(p[0], p[1], p[2]); Array.isArray(p[3]) ? o.scale.set(...p[3]) : o.scale.setScalar(p[3] ?? 1); o.rotation.set(p[6] || 0, p[4] || 0, p[7] || 0); o.updateMatrix(); m.setMatrixAt(i, o.matrix); if (tint) m.setColorAt(i, k.set(p[5])); }); m.computeBoundingSphere(); m.receiveShadow = !low; scene.add(m); return m; };
  const rug = (w, d, x, z, draw) => add(new THREE.PlaneGeometry(w, d), new THREE.MeshStandardMaterial({ map: canvas(256, Math.round(256 * Math.min(4, d / w)), draw), roughness: .95 }), x, .006, z, { rx: -Math.PI / 2 });
  const halo = (color, size, x, y, z, a = .6) => { const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: haloTex(), color, transparent: true, opacity: a, blending: THREE.AdditiveBlending, depthWrite: false })); s.position.set(x, y, z); s.scale.setScalar(size); scene.add(s); return s; };
  let ht = null; const haloTex = () => ht || (ht = canvas(128, 128, (g) => { const r = g.createRadialGradient(64, 64, 2, 64, 64, 64); r.addColorStop(0, '#fff'); r.addColorStop(.3, 'rgba(255,255,255,.35)'); r.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = r; g.fillRect(0, 0, 128, 128); }));
  const plant = (x, z, h = 1.5, leaf = 0x2f7d3a, pot = 0x8a5a3a) => { add(cyl(.26, .19, .42), std(pot, .8), x, .21, z, { cast: true }); const l = []; for (let i = 0; i < 16; i++) { const a = i * 2.4; l.push([x + Math.sin(a) * .16, .42 + h * .34, z + Math.cos(a) * .16, [.13, h * (.62 + R() * .4), .035], a, 0, .35 + R() * .5, 0]); } many(ball(.5, 8, 6), std(leaf, .7), l); collide(x, z, .5, .5); };
  /** A tree: trunk, branches and a crown of soft balls. */
  const tree = (x, z, h, trunk, leaves, crown, balls = 46) => {
    const bark = std(trunk, .95), b = []; add(cyl(h * .035, h * .065, h * .62, 10), bark, x, h * .31, z, { cast: true, rz: .05 });
    for (let i = 0; i < 6; i++) { const a = i * 1.05 + R(), t = .75 + R() * .35; add(cyl(h * .012, h * .024, h * .36, 7), bark, x + Math.sin(a) * h * .1, h * .66, z + Math.cos(a) * h * .1, { rx: Math.cos(a) * t, rz: -Math.sin(a) * t }); }
    for (let i = 0; i < balls; i++) { const a = R() * 6.283, r = Math.sqrt(R()) * crown, y = h * .82 + (R() - .4) * crown * .75; b.push([x + Math.sin(a) * r, y - r * .22, z + Math.cos(a) * r, crown * (.2 + R() * .2), R() * 6, leaves[Math.floor(R() * leaves.length)]]); }
    many(new THREE.IcosahedronGeometry(1, 1), std(0xffffff, .95, 0, { flatShading: true }), b, true);
  };
  /** Fire: leaning tongues of light that move by themselves. */
  const fire = (x, y, z, s = 1) => {
    const m = new THREE.ShaderMaterial({ transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending, uniforms: { t: { value: 0 } }, vertexShader: 'varying vec2 u; void main(){ u = uv; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `varying vec2 u; uniform float t; float h(vec2 p){ return fract(sin(dot(p,vec2(12.98,78.2)))*43758.5); } float n(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
        void main(){ float f = n(vec2(u.x*5., u.y*3.-t*2.4))*.6 + n(vec2(u.x*11., u.y*7.-t*4.))*.4; float d = 1. - abs(u.x-.5)*2.; float a = smoothstep(.12,.75, f + d*.9 - u.y*1.35 - .12)*smoothstep(0.,.12,u.y+.04); vec3 k = mix(vec3(1.,.18,.02), vec3(1.,.85,.35), clamp(a*1.2-u.y*.7,0.,1.)); gl_FragColor = vec4(k*a*1.5, a); }` });
    for (const r of [0, .7, -.7]) { const p = new THREE.Mesh(new THREE.PlaneGeometry(1.7 * s, 1.5 * s), m); p.position.set(x, y + .75 * s, z); p.rotation.y = r; p.renderOrder = 4; scene.add(p); }
    const g = halo(0xff8a2a, 5.5 * s, x, y + .6 * s, z + .5, .55); animated.push((t) => { m.uniforms.t.value = t; g.material.opacity = .45 + .12 * Math.sin(t * 9) + .06 * Math.sin(t * 23); });
  };
  /** Swimming fish: one draw call, moved in the vertex shader. ring: around the centre, else along a pond. */
  const fish = (n, { r0, r1, y0, y1, x = 0, z = 0, size = .3, colors = [0xff7a45, 0xffd166, 0x5bc0eb, 0xf4f1de], speed = .1 }) => {
    const body = ball(.5, 8, 6); body.scale(1, .42, .2); const tail = new THREE.ConeGeometry(.24, .36, 4); tail.rotateZ(-Math.PI / 2); tail.scale(1, 1, .2); tail.translate(-.58, 0, 0);
    const g = c.merge([body, tail]), m = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: .45 }), im = new THREE.InstancedMesh(g, m, n), o = new THREE.Object3D(), k = new THREE.Color(), f = [];
    for (let i = 0; i < n; i++) { f.push({ r: r0 + R() * (r1 - r0), y: y0 + R() * (y1 - y0), a: R() * 6.283, s: size * (.6 + R() * .9), v: speed * (.6 + R() * .8) * (R() < .5 ? 1 : -1) }); im.setColorAt(i, k.set(colors[i % colors.length])); }
    im.frustumCulled = false; scene.add(im); animated.push((t) => { f.forEach((q, i) => { const a = q.a + t * q.v; o.position.set(x + Math.sin(a) * q.r, q.y + Math.sin(t * .7 + i) * .12 * size * 3, z + Math.cos(a) * q.r); o.rotation.set(0, a + (q.v > 0 ? 0 : Math.PI) + Math.sin(t * 5 + i) * .12, 0); o.scale.setScalar(q.s); o.updateMatrix(); im.setMatrixAt(i, o.matrix); }); im.instanceMatrix.needsUpdate = true; });
  };
  const water = (geo, x, y, z, color, rx = -Math.PI / 2) => {
    const m = new THREE.ShaderMaterial({ transparent: true, uniforms: { t: { value: 0 }, c: { value: new THREE.Color(color) } }, vertexShader: 'varying vec3 p; void main(){ p = position; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: 'varying vec3 p; uniform float t; uniform vec3 c; float h(vec2 p){ return fract(sin(dot(p,vec2(12.98,78.2)))*43758.5); } float n(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); } void main(){ float w = abs(n(p.xy*3.+t*.4)-n(p.xy*3.4-t*.3)); gl_FragColor = vec4(c + smoothstep(.10,.0,w)*vec3(.35,.4,.4), .72); }' });
    const o = new THREE.Mesh(geo, m); o.position.set(x, y, z); o.rotation.x = rx; scene.add(o); animated.push((t) => { m.uniforms.t.value = t; }); return o;
  };
  const gear = (r, teeth, depth = .16) => { const s = new THREE.Shape(), n = teeth * 4; for (let i = 0; i <= n; i++) { const a = i / n * 6.283185, k = r * (i % 4 < 2 ? 1 : .86); s[i ? 'lineTo' : 'moveTo'](Math.cos(a) * k, Math.sin(a) * k); } for (let j = 0; j < 5; j++) { const a = j / 5 * 6.283, h = new THREE.Path(); h.absarc(Math.cos(a) * r * .5, Math.sin(a) * r * .5, r * .19, 0, 6.283); s.holes.push(h); } const g = new THREE.ExtrudeGeometry(s, { depth, bevelEnabled: false, curveSegments: 8 }); g.translate(0, 0, -depth / 2); return g; };
  const END = -15.3; // the open place in front of the great window

  const make = {
    oak_ember() {
      const stone = std(0x8d8276, .95), dark = std(0x2a211b, 1), wood = std(0x4a2c16, .6);
      box(1.1, 3, 1.3, stone, -1.75, 1.5, END - .5); box(1.1, 3, 1.3, stone, 1.75, 1.5, END - .5); box(4.6, 1.2, 1.3, stone, 0, 3.55, END - .5); box(3.4, H - 4.1, 1, stone, 0, (H + 4.1) / 2, END - .6); box(2.5, 3, .2, dark, 0, 1.5, END - 1); box(5.1, .22, 1.6, wood, 0, 3.05, END - .4); box(4.8, .16, 2.1, stone, 0, .08, END - .1); collide(0, END - .4, 4.9, 2);
      const l = []; for (let i = 0; i < 90; i++) l.push([(R() - .5) * 4.4, .3 + R() * 3.7, END + .13 + R() * .04, [.24 + R() * .22, .1 + R() * .08, .1], 0, [0x9a8f82, 0x7d7368, 0xa89c8c][i % 3]]); many(new THREE.DodecahedronGeometry(1, 0), std(0xffffff, .95), l.filter((q) => Math.abs(q[0]) > 1.3 || q[1] > 3.2), true);
      for (const [x, r] of [[-.4, .3], [.35, -.35], [0, .05]]) add(cyl(.12, .13, 1.4, 9), std(0x3a2414, 1), x, .32, END - .55, { rz: Math.PI / 2, ry: r }); fire(0, .3, END - .45, 1.35);
      for (const x of [-1.9, 1.9]) { add(cyl(.05, .07, .3), glow(0xffe2a8), x, 3.32, END - .1); halo(0xffb04a, 1.3, x, 3.5, END, .7); }
      rug(4.6, 24, 0, -2, (g, w, h) => { g.fillStyle = '#5b1f1c'; g.fillRect(0, 0, w, h); g.strokeStyle = '#c9983f'; g.lineWidth = 9; g.strokeRect(14, 14, w - 28, h - 28); g.lineWidth = 4; for (let y = 60; y < h - 40; y += 110) { g.beginPath(); g.moveTo(w / 2, y); g.lineTo(w - 50, y + 45); g.lineTo(w / 2, y + 90); g.lineTo(50, y + 45); g.closePath(); g.stroke(); g.fillStyle = '#2f5d45'; g.beginPath(); g.arc(w / 2, y + 45, 17, 0, 7); g.fill(); } });
      for (const x of [-20, 20]) plant(x * .335, 14.6, 1.6); for (let i = -3; i <= 3; i++) box(.34, .5, D, wood, i * 6, H - .3, 0, { cast: false });
    },
    clockwork() {
      const brass = std(0xc79a4b, .32, .9), dark = std(0x2c2119, .6, .4), copper = std(0xb5673c, .35, .9);
      const face = canvas(512, 512, (g) => { g.fillStyle = '#f6e9cc'; g.beginPath(); g.arc(256, 256, 252, 0, 7); g.fill(); g.strokeStyle = '#4a3217'; g.lineWidth = 10; g.stroke(); g.fillStyle = '#3a2614'; g.font = '700 52px Georgia'; g.textAlign = 'center'; g.textBaseline = 'middle'; ['XII', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI'].forEach((t, i) => { const a = i * Math.PI / 6; g.fillText(t, 256 + Math.sin(a) * 196, 256 - Math.cos(a) * 196); }); for (let i = 0; i < 60; i++) { const a = i * Math.PI / 30; g.fillRect(256 + Math.sin(a) * 236 - 2, 256 - Math.cos(a) * 236 - 2, 5, 5); } });
      const z = END - .6, y = 4.25; box(4.2, 1.7, 1.2, dark, 0, .85, z); box(4.6, .16, 1.5, brass, 0, 1.72, z); collide(0, z, 4.7, 1.6);
      for (const x of [-1.9, 1.9]) add(cyl(.16, .2, 4.8, 14), copper, x, 2.6, z, { cast: true });
      add(new THREE.CircleGeometry(2.15, 64), new THREE.MeshStandardMaterial({ map: face, color: 0xb8ab94, roughness: .9, emissive: 0xffe2ad, emissiveMap: face, emissiveIntensity: .06 }), 0, y, z + .32); add(tor(2.25, .15, 12, 72), brass, 0, y, z + .3); add(cyl(2.2, 2.2, .5, 48), dark, 0, y, z, { rx: Math.PI / 2 });
      const hand = (w, l) => { const p = new THREE.Group(); p.position.set(0, y, z + .4); scene.add(p); add(new THREE.BoxGeometry(w, l, .04), dark, 0, l / 2 - .2, 0, { parent: p }); return p; }, hh = hand(.13, 1.25), mm = hand(.08, 1.8), ss = hand(.03, 1.9);
      animated.push(() => { const d = new Date(), s = d.getSeconds() + d.getMilliseconds() / 1000, m = d.getMinutes() + s / 60; ss.rotation.z = -Math.floor(s) * Math.PI / 30; mm.rotation.z = -m * Math.PI / 30; hh.rotation.z = -(d.getHours() % 12 + m / 60) * Math.PI / 6; }); // the real time
      const spin = []; for (const [x, gy, r, t, v] of [[-3.55, 3.2, 1.15, 16, .35], [-3.1, 5.35, .95, 14, -.42], [3.6, 3.3, 1.25, 18, -.32], [3.05, 5.5, .85, 12, .5], [-4.95, 4.7, .7, 10, -.6], [5.05, 4.9, .75, 10, .55]]) { const m = add(gear(r, t), brass, x, gy, z - .1, { move: true }); spin.push([m, v]); }
      // the great wheels under the ceiling
      for (const [x, gz, r, v] of [[0, 9.5, 2.3, .12], [-9, -6, 2, -.14], [9, 1, 2.1, .13]]) { const m = add(gear(r, 22, .22), copper, x, H - .55, gz, { move: true }); m.rotation.order = 'YXZ'; m.rotation.x = Math.PI / 2; spin.push([m, v]); }
      animated.push((t) => { for (const [m, v] of spin) m.rotation.z = t * v; });
      for (const x of [-6.2, 6.2]) { add(cyl(.09, .09, D - 1, 10), copper, x, 6.75, 0, { rx: Math.PI / 2 }); add(cyl(.05, .05, D - 1, 8), brass, x + .22, 6.62, 0, { rx: Math.PI / 2 }); }
    },
    frost() {
      const ice = new THREE.MeshPhysicalMaterial({ color: 0xbfeaff, roughness: .3, transparent: true, opacity: .8, emissive: 0x1f7fb5, emissiveIntensity: .22, envMapIntensity: .9, flatShading: true }), l = [];
      for (let i = 0; i < 26; i++) { const a = R() * 6.28, r = R() * 1.7, h = (2.6 - r) * (.9 + R() * 1.2); l.push([Math.sin(a) * r, h * .42, END - .3 + Math.cos(a) * r * .6, [.2 + R() * .22, h, .2 + R() * .22], R() * 6, 0, Math.cos(a) * r * .18, -Math.sin(a) * r * .2]); }
      many(new THREE.ConeGeometry(1, 1, 6).translate(0, .1, 0), ice, l); add(cyl(2.1, 2.4, .3, 40), std(0x9fc9de, .7), 0, .15, END - .3); halo(0x5cc8f5, 6, 0, 2, END, .22); collide(0, END - .3, 4.4, 3);
      const d = []; for (let i = 0; i < 260; i++) { const b = 1 + (i % 5); d.push([(R() - .5) * (W - 8), H - .3, -D / 2 + b * D / 6 + (R() - .5) * .16, [.05 + R() * .05, -(.25 + R() * .85), .05 + R() * .05], R() * 6]); } many(new THREE.ConeGeometry(1, 1, 5).translate(0, .5, 0), ice, d);
      const s = std(0xffffff, 1, 0, { emissive: 0xbfe0f2, emissiveIntensity: .18 }), sn = []; for (let i = 0; i < 40; i++) { const k = R() < .5 ? -1 : 1; sn.push([k * (6.2 + R() * 13), 0, 8.8 + R() * 7.4, [.35 + R() * .7, .08 + R() * .16, .3 + R() * .5], R() * 6]); } many(ball(1, 12, 8), s, sn.filter((q) => q[0] > 6 || q[2] > 12.6));
      for (const x of [-7, 7]) { add(cyl(.5, .62, H, 6), ice, x * .93, H / 2, 15.6); }
    },
    oasis() {
      const stone = std(0xe6c08c, .85), tile = std(0x1f8f9c, .35), z = END - .2;
      add(cyl(2.3, 2.45, .55, 40, false), stone, 0, .275, z, { cast: true }); add(tor(2.3, .12, 10, 56), tile, 0, .56, z, { rx: Math.PI / 2 }); water(new THREE.CircleGeometry(2.2, 40), 0, .575, z, 0x0e7f94); add(cyl(.22, .34, 1.5, 16), stone, 0, 1.1, z, { cast: true }); add(cyl(1.05, .35, .3, 32), tile, 0, 1.95, z); water(new THREE.CircleGeometry(1, 32), 0, 2.105, z, 0x25a9bd); add(cyl(.09, .14, .7, 12), stone, 0, 2.4, z); collide(0, z, 4.7, 3.2);
      const n = low ? 300 : 900, p = new Float32Array(n * 3), q = new Float32Array(n * 2); for (let i = 0; i < n; i++) { q[i * 2] = R(); q[i * 2 + 1] = R(); } const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(p, 3)); g.setAttribute('k', new THREE.BufferAttribute(q, 2));
      const m = new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: { t: { value: 0 } }, vertexShader: 'attribute vec2 k; uniform float t; varying float a; void main(){ float s = fract(t*.55 + k.y); float an = k.x*6.2832; float up = step(k.y,.55); float r = mix(1.05 + s*.75, s*.85, up); float y = mix(2.1 - s*s*1.5, 2.75 + s*1.5 - s*s*2.1, up); vec3 p = vec3(sin(an)*r, y, cos(an)*r); a = 1.-s*.6; gl_Position = projectionMatrix*modelViewMatrix*vec4(p,1.); gl_PointSize = clamp(26./gl_Position.w, 1.5, 6.); }', fragmentShader: 'varying float a; void main(){ if (length(gl_PointCoord-.5) > .5) discard; gl_FragColor = vec4(.82,.97,1.,a*.75); }' });
      const d = new THREE.Points(g, m); d.position.set(0, 0, z); d.frustumCulled = false; scene.add(d); animated.push((t) => { m.uniforms.t.value = t; });
      const carpet = (a, b, k) => (g2, w, h) => { g2.fillStyle = a; g2.fillRect(0, 0, w, h); for (let i = 0; i < 4; i++) { g2.strokeStyle = [b, k, b, '#f3dfb0'][i]; g2.lineWidth = 7; g2.strokeRect(10 + i * 15, 10 + i * 15, w - 20 - i * 30, h - 20 - i * 30); } for (let y = 90; y < h - 60; y += 74) for (let i = 0; i < 3; i++) { const x = 78 + i * 50; g2.fillStyle = [b, k, '#f3dfb0'][(i + y) % 3]; g2.beginPath(); g2.moveTo(x, y); g2.lineTo(x + 20, y + 26); g2.lineTo(x, y + 52); g2.lineTo(x - 20, y + 26); g2.fill(); } };
      rug(2.8, 7, 0, 5, carpet('#8e2430', '#e2a83d', '#1f6f7a')); rug(2.8, 7, 0, -2.4, carpet('#1f5f6e', '#e2a83d', '#8e2430')); rug(2.8, 5, 0, -9.4, carpet('#7a3b12', '#f0c45c', '#1f6f7a'));
      for (const x of [-3.6, 3.6]) { add(cyl(.09, .15, 3.6, 9), std(0x8a5a30, .95), x, 1.8, END - .5, { rz: x > 0 ? -.08 : .08 }); const l = []; for (let i = 0; i < 9; i++) { const a = i * .698; l.push([x * 1.04 + Math.sin(a) * .7, 3.45, END - .5 + Math.cos(a) * .7, [.2, .05, 1], a, 0, .42]); } many(ball(1, 10, 6), std(0x4c8f3a, .8), l); collide(x, END - .5, .5, .5); }
      const cols = [0xff8a3d, 0x22d3ee, 0xffd166, 0xf472b6, 0x84cc16], ln = []; for (let i = 0; i < 40; i++) { const s = i % 2 ? 1 : -1; ln.push([s * (6 + (i * 3.7) % 10.6), 3.3 + (i * .37) % .8, -13 + (i * 5.3) % 27, 1, i, cols[i % 5]]); } many(new THREE.OctahedronGeometry(.17, 1), glow(0xffffff), ln, true); many(cyl(.008, .008, 1, 5).translate(0, .5, 0), std(0x5a3a1c, .8), ln.map((p2) => [p2[0], p2[1] + .15, p2[2], [1, H - p2[1] - .15, 1]]));
    },
    sakura() {
      const rim = std(0x6d6a66, .95), z = END + .05; add(cyl(2.7, 2.8, .28, 40), rim, 0, .14, z, { s: [1.25, 1, .56] }); water(new THREE.CircleGeometry(2.55, 48), 0, .29, z, 0x1d6b74).scale.set(1.25, .56, 1); collide(0, z, 6.8, 3); fish(9, { r0: .5, r1: 1.15, y0: .31, y1: .31, x: 0, z, size: .34, colors: [0xff5a2c, 0xffffff, 0xffb35c], speed: .28 });
      const st = []; for (let i = 0; i < 34; i++) { const a = i / 34 * 6.283; st.push([Math.sin(a) * 3.4, .2, z + Math.cos(a) * 1.53, [.22 + R() * .16, .16 + R() * .12, .2 + R() * .1], R() * 6, [0x8b8883, 0x6f6c68, 0xa19d96][i % 3]]); } many(new THREE.DodecahedronGeometry(1, 0), std(0xffffff, .95), st, true);
      const pink = [0xffb7d0, 0xff9cc0, 0xffd3e2, 0xf786b0]; tree(-4.7, END, 5.4, 0x4a2f28, pink, 1.9); tree(4.7, END, 5.6, 0x4a2f28, pink, 2); collide(-4.7, END, .7, .7); collide(4.7, END, .7, .7); tree(9.5, 13.4, 5, 0x4a2f28, pink, 1.8); collide(9.5, 13.4, .7, .7); add(cyl(.95, 1.05, .4, 24), rim, 9.5, .2, 13.4);
      // stone lantern
      for (const x of [-2.2, 2.2]) { const s = std(0x8f8b85, .95); box(.5, .16, .5, s, x, .08, z + 2.05); box(.16, .7, .16, s, x, .5, z + 2.05); box(.42, .34, .42, glow(0xffd79a), x, 1, z + 2.05); add(new THREE.ConeGeometry(.48, .3, 4), s, x, 1.32, z + 2.05, { ry: Math.PI / 4 }); collide(x, z + 2.05, .5, .5); }
      const p = []; for (let i = 0; i < 420; i++) p.push([(R() - .5) * 15, .008, END + 2.5 - R() * 5, [.05, .001, .035], R() * 6, pink[i % 4]]); many(ball(1, 6, 4), std(0xffffff, .9), p.filter((q) => Math.hypot(q[0] / 1.25, (q[2] - z) / .56) > 2.9), true);
    },
    neon() {
      const z = END - .3, cy = glow(0x22e0ff), pk = glow(0xff2fd0); add(cyl(1.5, 1.8, .5, 40), std(0x1a1630, .3, .8), 0, .25, z, { cast: true }); add(tor(1.55, .04), cy, 0, .52, z, { rx: Math.PI / 2 }); add(tor(1.85, .04), pk, 0, .06, z, { rx: Math.PI / 2 }); collide(0, z, 3.7, 3);
      const g = new THREE.Group(); g.position.set(0, 3, z); scene.add(g); const line = (geo, c2) => g.add(new THREE.LineSegments(new THREE.EdgesGeometry(geo), new THREE.LineBasicMaterial({ color: c2, transparent: true, opacity: .9 })));
      for (const s of [-1, 1]) for (let i = 0; i < 4; i++) { const b = new THREE.BoxGeometry(1.5, .03, 2); b.translate(.75, 0, 0); b.rotateZ(.22 + i * .13); if (s < 0) b.rotateY(Math.PI); line(b, i % 2 ? 0xff5fdc : 0x4fe9ff); } g.rotation.x = .5; animated.push((t) => { g.rotation.y = t * .5; g.position.y = 3 + Math.sin(t * 1.3) * .15; });
      const cone = new THREE.Mesh(new THREE.CylinderGeometry(1.7, .9, 2.4, 40, 1, true), new THREE.MeshBasicMaterial({ color: 0x22e0ff, transparent: true, opacity: .1, side: THREE.DoubleSide, depthWrite: false, blending: THREE.AdditiveBlending })); cone.position.set(0, 1.8, z); scene.add(cone);
      const sign = (t, c2, x, y, sz, ry, w = 2.6, h = .8) => { const m = new THREE.MeshBasicMaterial({ transparent: true, map: canvas(512, 160, (q) => { q.font = '800 96px system-ui, sans-serif'; q.textAlign = 'center'; q.textBaseline = 'middle'; q.shadowColor = c2; q.shadowBlur = 28; q.fillStyle = c2; q.fillText(t, 256, 84, 490); q.fillText(t, 256, 84, 490); q.shadowBlur = 0; q.fillStyle = '#fff'; q.globalAlpha = .75; q.font = '800 94px system-ui, sans-serif'; q.fillText(t, 256, 84, 486); }), depthWrite: false }); const o = new THREE.Mesh(new THREE.PlaneGeometry(w, h), m); o.position.set(x, y, sz); o.rotation.y = ry; scene.add(o); if (R() < .4) animated.push((k) => { m.opacity = Math.sin(k * 31) > .97 || Math.sin(k * 1.7 + x) > .985 ? .35 : 1; }); };
      const E = W / 2 - 3.62; sign('READ', '#ff2fd0', -E, 2.55, 3.5, Math.PI / 2); sign('NIGHT STORIES', '#22e0ff', -E, 2.55, -5, Math.PI / 2, 3.4); sign('BOOKS 24H', '#ffe14d', E, 2.55, 3.5, -Math.PI / 2, 3); sign('کتابیں', '#ff2fd0', E, 2.55, -5, -Math.PI / 2); sign('OPEN', '#4dff9a', 3.4, 2.35, 11.2, 0, 1.7, .55);
      for (const s of [-1, 1]) { box(.05, .05, D - 1, s > 0 ? cy : pk, s * (E + .02), 3.12, 0, { cast: false, receive: false }); box(.04, .04, D - 1, s > 0 ? pk : cy, s * 6.35, .03, 0, { cast: false, receive: false }); }
    },
    royal() {
      const gold = std(0xd9b24a, .28, .95), marble = std(0xb9ad99, .55), z = END - .3;
      for (const [r, y] of [[2.2, .12], [1.8, .36], [1.4, .6]]) add(cyl(r, r + .06, .24, 40), marble, 0, y, z, { cast: true }); add(cyl(.55, .7, 1.1, 24), marble, 0, 1.27, z, { cast: true }); add(tor(.6, .06), gold, 0, 1.8, z, { rx: Math.PI / 2 }); collide(0, z, 4.5, 3);
      for (const s of [-1, 1]) for (let i = 0; i < 6; i++) { const b = new THREE.BoxGeometry(1.35, .035, 1.7); b.translate(.68, 0, 0); const m = add(b, gold, 0, 2.05 + i * .02, z, { rz: s * (.2 + i * .11), ry: s < 0 ? Math.PI : 0, move: true }); m.rotation.order = 'YXZ'; m.rotation.x = 0; } halo(0xffc46b, 4, 0, 2.6, z, .16);
      for (const s of [-1, 1]) for (const cz of [-14.4, -6.4, 1.6, 7.7, 15.4]) { const x = s * (W / 2 - 3.5); add(cyl(.24, .28, 2.7, 20), marble, x, 1.5, cz, { cast: true }); add(cyl(.4, .26, .25, 20), gold, x, 2.95, cz); add(cyl(.34, .4, .18, 20), gold, x, .09, cz); }
      rug(2.9, 27, 0, 0, (g, w, h) => { g.fillStyle = '#8c1f2d'; g.fillRect(0, 0, w, h); g.fillStyle = '#d4af37'; for (const x of [12, w - 24]) g.fillRect(x, 0, 12, h); g.fillRect(30, 0, 4, h); g.fillRect(w - 34, 0, 4, h); for (let y = 40; y < h; y += 90) { g.beginPath(); g.moveTo(w / 2, y - 20); g.quadraticCurveTo(w / 2 + 8, y - 8, w / 2 + 20, y); g.quadraticCurveTo(w / 2 + 8, y + 8, w / 2, y + 20); g.quadraticCurveTo(w / 2 - 8, y + 8, w / 2 - 20, y); g.quadraticCurveTo(w / 2 - 8, y - 8, w / 2, y - 20); g.fill(); } });
      const flag = new THREE.MeshStandardMaterial({ side: THREE.DoubleSide, roughness: .9, map: canvas(128, 320, (g) => { g.fillStyle = '#6d1723'; g.fillRect(0, 0, 128, 320); g.strokeStyle = '#d4af37'; g.lineWidth = 6; g.strokeRect(8, 8, 112, 304); g.fillStyle = '#d4af37'; g.font = '700 74px Georgia'; g.textAlign = 'center'; g.fillText('B', 64, 175); }) }); for (const x of [-15, -9, 9, 15]) add(new THREE.PlaneGeometry(1.1, 2.7), flag, x, 5.2, D / 2 - .3, { ry: Math.PI });
    },
    orbital() { // the globe replaces the hologram
      const g = c.planet(1.25, new THREE.Vector3(0, 3.2, 0), 0x1a5fa8, 0x3f8f3f); g.rotation.z = .4; animated.push((t) => { g.rotation.y = t * .12; g.userData.mat.uniforms.uTime.value = t; }); const teal = glow(0x5eead4); for (const [r, x, y] of [[1.7, 1.2, .2], [1.95, 1.75, -.35]]) { const m = add(tor(r, .015, 6, 90), teal, 0, 3.2, 0, { rx: x, ry: y, move: true }); animated.push((t) => { m.rotation.z = t * .25; }); }
      const sat = add(ball(.06), glow(0xffffff), 0, 0, 0, { move: true }); animated.push((t) => { sat.position.set(Math.sin(t * .6) * 1.8, 3.2 + Math.sin(t * .6) * .7, Math.cos(t * .6) * 1.8); }); add(tor(1.32, .04), teal, 0, .88, 0, { rx: Math.PI / 2 });
    },
    coral_dome() {
      const glass = new THREE.MeshPhysicalMaterial({ color: 0x9fefff, transparent: true, opacity: .16, roughness: .02, depthWrite: false, envMapIntensity: 1.8 }); const tank = new THREE.Mesh(cyl(1.25, 1.25, 3.6, 40), glass); tank.position.y = 2.7; scene.add(tank); add(cyl(1.32, 1.32, .16, 40), std(0xe8f7fa, .3, .5), 0, 4.55, 0); add(cyl(1.32, 1.32, .12, 40), std(0xf0dcae, 1), 0, .95, 0);
      const cols = [0xff6f91, 0xff9671, 0xffc75f, 0xc77dff, 0xf15bb5, 0x2ec4b6];
      const coral = (x, z, s, y = 0) => { const l = [], k = cols[Math.floor(R() * cols.length)]; const grow = (px, py, pz, a, t, len, w, n) => { const q = [px + Math.sin(a) * Math.sin(t) * len, py + Math.cos(t) * len, pz + Math.cos(a) * Math.sin(t) * len]; l.push([(px + q[0]) / 2, (py + q[1]) / 2, (pz + q[2]) / 2, [w, len * 1.1, w], a, k, t, 0]); if (n) for (let i = 0; i < 3; i++) grow(...q, a + (i - 1) * 1.9 + R(), t * .6 + .35 + R() * .3, len * .74, w * .72, n - 1); }; grow(x, y, z, R() * 6, .1, .5 * s, .09 * s, LITE ? 2 : 3); return l; };
      const all = []; for (let i = 0; i < 5; i++) all.push(...coral(Math.sin(i * 1.26) * .7, Math.cos(i * 1.26) * .7, .8, .98)); for (let i = 0; i < 26; i++) { const a = (i + .5) / 26 * 6.283; if (Math.abs(a - Math.PI / 2) < .45) continue; all.push(...coral(Math.sin(a) * (24.5 + R() * 5), Math.cos(a) * (24.5 + R() * 5), 2.6 + R() * 2.2, -.4)); }
      const geo = cyl(.75, 1, 1, 6); const m = many(geo, std(0xffffff, .75, 0, { emissive: 0x331420, emissiveIntensity: .4 }), all.map((q) => { const o = q.slice(); return o; }), true); m.frustumCulled = false;
      fish(14, { r0: .35, r1: 1, y0: 1.7, y1: 4.1, size: .2, speed: .5 }); fish(LITE ? 60 : 150, { r0: 24, r1: 34, y0: 3, y1: 19, size: 1, speed: .06 }); fish(7, { r0: 30, r1: 40, y0: 9, y1: 20, size: 4.4, colors: [0x4a6f8a, 0x5b7f96], speed: .03 });
      add(new THREE.CircleGeometry(60, 48), std(0xc9b98a, 1), 0, -.45, 0, { rx: -Math.PI / 2 }); halo(0x9ff3ff, 6, 0, 3, 0, .3);
    },
    treetop() {
      const bark = new THREE.MeshStandardMaterial({ color: 0x6b4526, roughness: 1, flatShading: true }), g = cyl(.75, 1.35, 9, 14); { const p = g.attributes.position; for (let i = 0; i < p.count; i++) { const k = 1 + .14 * Math.sin(i * 7.7) * Math.cos(i * 3.1); p.setX(i, p.getX(i) * k); p.setZ(i, p.getZ(i) * k); } g.computeVertexNormals(); } add(g, bark, 0, 4.5, 0, { cast: true, move: true });
      for (let i = 0; i < 9; i++) { const a = i * .698, m = add(cyl(.1, .3, 7, 7).translate(0, 3.5, 0), bark, 0, 6.2 + (i % 3) * .7, 0, { move: true }); m.rotation.order = 'YXZ'; m.rotation.y = a; m.rotation.x = 1.0 + (i % 2) * .18; } for (let i = 0; i < 7; i++) { const a = i * .9, m = add(cyl(.05, .28, 1.7, 7).translate(0, .85, 0), bark, 0, .15, 0, { move: true }); m.rotation.order = 'YXZ'; m.rotation.y = a; m.rotation.x = 1.42; m.position.set(Math.sin(a) * .8, .22, Math.cos(a) * .8); }
      const l = [], greens = [0x3f8f35, 0x5aa83f, 0x2f7a33, 0x86c24a, 0x4d9a3c]; for (let i = 0; i < (LITE ? 150 : 330); i++) { const a = R() * 6.283, r = 1.5 + Math.sqrt(R()) * 10; l.push([Math.sin(a) * r, 11.2 - r * .22 + (R() - .5) * 2.6, Math.cos(a) * r, .55 + R() * .85, R() * 6, greens[i % 5]]); } many(new THREE.IcosahedronGeometry(1, 1), std(0xffffff, .95, 0, { flatShading: true }), l, true);
      const n = 46, lamps = []; for (let i = 0; i < n; i++) { const a = i / n * 6.283 * 3, r = 3 + (i % 4) * 2.2; lamps.push([Math.sin(a) * r, 5 + (i % 5) * .45, Math.cos(a) * r, .09]); } many(ball(1, 10, 8), glow(0xffe2a0), lamps); many(cyl(.006, .006, 1, 4).translate(0, .5, 0), std(0x4a3a20, 1), lamps.map((q) => [q[0], q[1], q[2], [1, 9.4 - q[1], 1]]));
      const o = []; for (let i = 0; i < 34; i++) { const a = (i + .5) / 34 * 6.283; if (Math.abs(a - Math.PI / 2) < .4) continue; const r = 28 + R() * 9; o.push([Math.sin(a) * r, 0, Math.cos(a) * r, 1, a]); } many(cyl(.5, .8, 26, 8), std(0x4a3320, 1), o.map((q) => [q[0], 4, q[2], 1])); const f = []; for (const q of o) for (let i = 0; i < 7; i++) f.push([q[0] + (R() - .5) * 7, 9 + R() * 12, q[2] + (R() - .5) * 7, 1.6 + R() * 1.8, R() * 6, greens[Math.floor(R() * 5)]]); many(new THREE.IcosahedronGeometry(1, 1), std(0xffffff, .95, 0, { flatShading: true }), f, true);
      for (const a of [.6, 2.4, 3.9, 5.5]) plant(Math.sin(a) * 18.4, Math.cos(a) * 18.4, 1.7);
    },
  };
  if (make[id]) make[id]();
}

/** Lamps over the walk of the hall, in the theme's own shape. */
export function lamps(kind, c, z) {
  const { THREE, scene, box, animated } = c, y = 5.1, put = (geo, mat, x, py, pz, rx = 0) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, py, pz); m.rotation.x = rx; if (geo.index) m.userData.fixed = true; scene.add(m); return m; };
  const lit = (k) => new THREE.MeshBasicMaterial({ color: k }), std = (k, r, m) => new THREE.MeshStandardMaterial({ color: k, roughness: r, metalness: m }), hang = (mat, r = 1.3) => { for (const a of [0, 2.094, 4.189]) box(.02, H - y, .02, mat, Math.sin(a) * r, (H + y) / 2, z + Math.cos(a) * r, { cast: false }); };
  const M = lamps.M[kind] ||= {
    wheel: () => ({ a: std(0x2b2018, .6, .5), b: lit(0xffd9a0) }), gear: () => ({ a: std(0xb8893f, .3, .9), b: lit(0xffd48a) }), ice: () => ({ a: std(0xd5f1ff, .1, .2), b: lit(0xe6f9ff) }), lantern: () => ({ a: std(0x8a5a22, .35, .8), b: lit(0xffb45e) }), paper: () => ({ a: std(0x4a2a1c, .8, 0), b: lit(0xffedd0) }), neon: () => ({ a: lit(0xff2fd0), b: lit(0x22e0ff) }), crystal: () => ({ a: std(0xd9b24a, .25, .95), b: lit(0xfff3d8) }),
  }[kind]();
  if (kind === 'paper') { for (const x of [-.75, .75]) { put(new THREE.SphereGeometry(.5, 20, 14), M.b, x, 4.9 + x * .3, z); box(.02, H - 5.3, .02, M.a, x, (H + 5.3) / 2, z, { cast: false }); } return; }
  if (kind === 'neon') { put(new THREE.TorusGeometry(1.5, .04, 8, 6), M.a, 0, y, z, Math.PI / 2); put(new THREE.TorusGeometry(1.1, .04, 8, 6), M.b, 0, y - .25, z, Math.PI / 2); return; }
  if (kind === 'lantern') { put(new THREE.CylinderGeometry(.42, .55, .9, 8, 1, true), M.b, 0, 4.7, z); put(new THREE.ConeGeometry(.62, .45, 8), M.a, 0, 5.37, z); put(new THREE.CylinderGeometry(.58, .4, .14, 8), M.a, 0, 4.2, z); box(.03, H - 5.6, .03, M.a, 0, (H + 5.6) / 2, z, { cast: false }); return; }
  put(new THREE.TorusGeometry(1.3, .06, 8, kind === 'ice' ? 6 : 44), M.a, 0, y, z, Math.PI / 2); hang(M.a); const n = kind === 'crystal' ? 16 : 10; for (let i = 0; i < n; i++) { const a = i / n * 6.283; put(new THREE.SphereGeometry(kind === 'crystal' ? .07 : .085, 10, 8), M.b, Math.sin(a) * 1.3, y + .13, z + Math.cos(a) * 1.3); }
  if (kind === 'crystal') { put(new THREE.TorusGeometry(.75, .05, 8, 36), M.a, 0, y + .5, z, Math.PI / 2); for (let i = 0; i < 10; i++) { const a = i / 10 * 6.283; put(new THREE.SphereGeometry(.06, 10, 8), M.b, Math.sin(a) * .75, y + .62, z + Math.cos(a) * .75); } }
  if (kind === 'wheel' || kind === 'gear') for (const r of [0, Math.PI / 2]) { const b = box(2.6, .06, .08, M.a, 0, y, z, { cast: false }); b.rotation.y = r; } void animated;
}
lamps.M = {};

/** The great window's frame. Returns true when it drew one (else library.js draws its plain grid). */
export function windowFrame(kind, c, mat, wall) {
  const { THREE, scene, box } = c;
  if (kind === 'cross') { for (let i = 0; i <= 10; i++) box(i % 5 ? .16 : .4, H, .36, mat, -W / 2 + i * W / 10, H / 2, -D / 2); for (const y of [2.4, 4.8]) box(W, .1, .16, mat, 0, y, -D / 2, { cast: false }); return true; }
  if (kind === 'shoji') {
    const paper = new THREE.MeshBasicMaterial({ color: 0xf2e6d0 }), wide = W / 14; for (let i = 0; i <= 14; i++) if (i < 4 || i > 10 || i === 4 || i === 10) box(.1, H, .14, mat, -W / 2 + i * wide, H / 2, -D / 2); box(W, .14, .2, mat, 0, 5.3, -D / 2);
    for (let i = 0; i < 14; i++) { const x = -W / 2 + (i + .5) * wide; box(wide - .1, 1.6, .04, paper, x, 6.2, -D / 2, { cast: false, receive: false }); if (i < 2 || i > 11) box(wide - .1, 5, .04, paper, x, 2.8, -D / 2, { cast: false, receive: false }); if (i < 2 || i > 11) for (let k = 1; k < 7; k++) box(wide, .04, .1, mat, x, k * .75, -D / 2 + .02, { cast: false }); for (const q of [-.33, .33]) box(.035, i < 2 || i > 11 ? H : 1.7, .1, mat, x + q * wide, i < 2 || i > 11 ? H / 2 : 6.2, -D / 2 + .02, { cast: false }); } return true;
  }
  if (kind === 'arch' || kind === 'round') {
    const s = new THREE.Shape(); s.moveTo(-W / 2, 0); s.lineTo(W / 2, 0); s.lineTo(W / 2, H); s.lineTo(-W / 2, H); s.closePath(); const n = 7, bay = W / n;
    for (let i = 0; i < n; i++) { const x = -W / 2 + (i + .5) * bay, h = new THREE.Path(), r = bay * .41; if (kind === 'arch') { h.moveTo(x - r, .5); h.lineTo(x + r, .5); h.lineTo(x + r, 4.2); h.absarc(x, 4.2, r, 0, Math.PI, false); h.lineTo(x - r, .5); } else h.absarc(x, 3.6, r * 1.12, 0, Math.PI * 2, false); s.holes.push(h);
      for (const k of kind === 'arch' ? [0] : [0, .785, 1.571, 2.356]) { const b = box(.07, kind === 'arch' ? 6 : r * 2.2, .1, mat, x, 3.6, -D / 2, { cast: false }); b.rotation.z = k; } if (kind === 'arch') { box(r * 2, .07, .1, mat, x, 4.2, -D / 2, { cast: false }); box(r * 2, .07, .1, mat, x, 2.3, -D / 2, { cast: false }); }
      const t = new THREE.Mesh(new THREE.TorusGeometry(kind === 'arch' ? r : r * 1.12, .09, 8, 40, kind === 'arch' ? Math.PI : Math.PI * 2), mat); t.position.set(x, kind === 'arch' ? 4.2 : 3.6, -D / 2 + .22); t.userData.fixed = true; scene.add(t); }
    const g = new THREE.ExtrudeGeometry(s, { depth: .4, bevelEnabled: false, curveSegments: 20 }), uv = g.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) / W + .5, uv.getY(i) / H); const m = new THREE.Mesh(g, wall); m.position.z = -D / 2 - .2; m.castShadow = c.Q !== 'low'; scene.add(m); return true;
  }
  return false;
}
