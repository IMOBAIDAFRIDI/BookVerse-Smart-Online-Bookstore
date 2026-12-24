// The look of every BookVerse library: light, colours, materials and the environment it starts in.
// The station and the dome are built in library.js, the ten bookstore libraries in halls.js.
// All shapes are made here in code; textures are the CC0 ones in tex/.

export const THEMES = {
  station: { name: 'Orbital Station Library', space: true },
  dome: { name: 'Glass Dome Library', space: true },

  oak_ember: { name: 'Oak & Ember Bookshop', own: true, env: 'mountain_cabin', exposure: .95,
    floor: ['dark_wood', 10, 8, { color: 0xc79a6b, roughness: .55 }], wall: ['oak_veneer_01', 12, 2, { color: 0x9a6a3e, roughness: .8 }], wood: ['dark_wood', { color: 0xc48a58 }],
    metal: [0x2b2320, .8, .45], fabric: 0x2f5d45, lamp: 0xffb45e, spot: [0xffd2a0, 55], hemi: [0xffe0bd, 0x3a2416, .55], desk: 0x5a371d },
  clockwork: { name: 'Clockwork Library', own: true, env: 'steam', exposure: .95,
    floor: ['metal_plate', 12, 10, { color: 0x8d7a63, metalness: .35, roughness: .5 }], wall: ['grey_plaster', 9, 2, { color: 0x9c7f5f, roughness: .9 }], wood: ['dark_wood', { color: 0xa87a50 }],
    metal: [0x8a6a3a, .9, .35], fabric: 0x6b2c22, lamp: 0xffb04a, spot: [0xffd9a0, 60], hemi: [0xffdfb0, 0x2e2216, .5], desk: 0x7a5530 },
  frost: { name: 'Frost Archive', own: true, env: 'ice', exposure: .7,
    floor: ['large_floor_tiles_02', 7, 5.6, { color: 0xc4e6fa, roughness: .34, envMapIntensity: .9 }], wall: ['grey_plaster', 9, 2, { color: 0xd9efff, roughness: .5, emissive: 0x1d4a66, emissiveIntensity: .25 }], wood: ['oak_veneer_01', { color: 0xcfe4f0, roughness: .4 }],
    metal: [0x8fb6cc, .5, .45], fabric: 0x3d6f95, lamp: 0xbfe8ff, spot: [0xe6f6ff, 48], hemi: [0xe8f7ff, 0x7fa9c4, .6], desk: 0xbfe3f5 },
  oasis: { name: 'Oasis Book Bazaar', own: true, env: 'desert', exposure: 1,
    floor: ['large_floor_tiles_02', 9, 7, { color: 0xe2bd86, roughness: .75, envMapIntensity: .4 }], wall: ['grey_plaster', 9, 2, { color: 0xe0ac70, roughness: .95 }], wood: ['oak_veneer_01', { color: 0xb5753f }],
    metal: [0x7a4c20, .7, .4], fabric: 0x9b2f2a, lamp: 0xff9d3f, spot: [0xffd9a3, 60], hemi: [0xffe3bb, 0x5a3718, .6], desk: 0x8a4f23 },
  sakura: { name: 'Sakura Reading House', own: true, env: 'japanese_garden', exposure: .86,
    floor: ['oak_veneer_01', 9, 8, { color: 0xdccb95, roughness: .8, envMapIntensity: .4 }], wall: ['grey_plaster', 9, 2, { color: 0xfbf3e4, roughness: .95 }], wood: ['oak_veneer_01', { color: 0x9a6340 }],
    metal: [0x3a2a24, .4, .5], fabric: 0xa63d5c, lamp: 0xffcfa0, spot: [0xfff0e0, 60], hemi: [0xfff1ee, 0x7a6048, .6], desk: 0x6b3f2a },
  neon: { name: 'Neon Stacks', own: true, env: 'cyberpunk', exposure: 1.02,
    floor: ['large_floor_tiles_02', 9, 7, { color: 0x3a3550, roughness: .16, metalness: .3, envMapIntensity: 1.2 }], wall: ['metal_plate', 12, 2, { color: 0x4a3f6b, metalness: .4, roughness: .55 }], wood: ['metal_plate', { color: 0x4b4568, metalness: .3, roughness: .6 }],
    metal: [0x15121f, .85, .35], fabric: 0x6d28d9, lamp: 0xd08bff, spot: [0xc9b6ff, 55], hemi: [0xc9b6ff, 0x1a1430, .6], desk: 0x241d3b },
  royal: { name: 'Royal Athenaeum', own: true, env: 'royal', exposure: .9,
    floor: ['large_floor_tiles_02', 8, 6.5, { color: 0xffedd0, roughness: .3, envMapIntensity: .8 }], wall: ['grey_plaster', 9, 2, { color: 0x9c3340, roughness: .9 }], wood: ['dark_wood', { color: 0xb0603f, roughness: .4 }],
    metal: [0xb8902c, .95, .3], fabric: 0x8c2f39, lamp: 0xffd38a, spot: [0xffeccb, 75], hemi: [0xffefd6, 0x6b4a36, .6], desk: 0x5b1f26 },

  orbital: { name: 'Orbital Library', own: true, space: true, exposure: .95, desk: 0x3a4a63,
    floor: ['large_floor_tiles_02', 14, 14, { color: 0xcfe0f2, roughness: .3, envMapIntensity: 1 }], wall: ['metal_plate', 24, 1, { color: 0x9aa8c7, metalness: .4, roughness: .45 }], wood: ['grey_plaster', { color: 0xc3cfe0, metalness: .1, roughness: .45 }], metal: [0xc3cede, .95, .22], fabric: 0x1f5f8a, spot: [0xeaf4ff, 30], lamp: 0xbfe9ff, hemi: [0xd0dcff, 0x2a3144, .95] },
  coral_dome: { name: 'Coral Reading Dome', own: true, env: 'undersea', exposure: .92, desk: 0xd9c08c,
    floor: ['grey_plaster', 14, 14, { color: 0xf0dcae, roughness: .95 }], wall: ['grey_plaster', 14, 1, { color: 0x5fb3c4, roughness: .8 }], wood: ['grey_plaster', { color: 0xa8e0dc, roughness: .5 }], metal: [0x9fd8e4, .7, .25], fabric: 0x1f7f92, spot: [0xd8f8ff, 26], lamp: 0xaef3ff, hemi: [0xb8f1ff, 0x1f5a66, .65] },
  treetop: { name: 'Treetop Books', own: true, env: 'forest', exposure: .92, desk: 0x8a5a30,
    floor: ['oak_veneer_01', 16, 16, { color: 0xb98556, roughness: .7 }], wall: ['dark_wood', 24, 1, { color: 0x9a6b40 }], wood: ['oak_veneer_01', { color: 0xa9713f }], metal: [0x6b4526, .05, .85], fabric: 0x3e6b34, spot: [0xfff0c8, 45], lamp: 0xffe3a0, hemi: [0xefffdc, 0x4a3a20, .65] },
};

/** Shapes the buildings in halls.js share: trees, fire, water, fish, wheels… c = tools of library.js. */
export function tools(id, c) {
  const { THREE, scene, collide, animated, Q } = c, low = Q === 'low';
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
  return { std, glow, add, cyl, ball, tor, canvas, many, rug, halo, plant, tree, fire, fish, water, gear, R };
}
