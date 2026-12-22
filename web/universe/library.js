// BookVerse Universe Library – real-time three.js interiors (space station hall and glass dome),
// plus 360° panorama capture/viewer from the same scenes.
// URL: ?scene=station|dome  &mode=walk|pano|capture  &q=low|med|high  &view=0..2 (capture/pano)
// Messages to the app: {type:'ready'|'shelf'|'sit'|'stand'|'quality', ...} via window.BV (Android
// JavaScript channel) or parent.postMessage (web iframe). The app may send {bvBooks:[[titles]..]}.
// Nothing about the reader is collected here; no network calls beyond this site's own files.
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';

// fully rigged, animated robot (CC0, Quaternius) – falls back to the built-in robot if it can't load
const robotAsset = MODE_EARLY() === 'capture' ? null : await new GLTFLoader().loadAsync('models/robot.glb').catch(() => null);
function MODE_EARLY() { return new URLSearchParams(location.search).get('mode'); }

const P = new URLSearchParams(location.search);
const SCENE = P.get('scene') === 'dome' ? 'dome' : 'station';
const MODE = ['pano', 'capture'].includes(P.get('mode')) ? P.get('mode') : 'walk';
const VIEW = Math.max(0, Math.min(2, parseInt(P.get('view') || '0', 10) || 0));
const store = (() => { try { return window.localStorage; } catch (_) { return null; } })();
let Q = P.get('q') || (store && store.getItem('bv_lib_q')) || (matchMedia('(pointer: coarse)').matches ? 'med' : 'high');
if (MODE === 'capture') Q = 'high';
if (!['low', 'med', 'high'].includes(Q)) Q = 'med';

const post = (msg) => {
  try {
    if (window.BV && window.BV.postMessage) window.BV.postMessage(JSON.stringify(msg));
    else if (window.parent !== window) window.parent.postMessage({ bv: 1, ...msg }, '*');
  } catch (_) { /* no host */ }
};

// ---------------------------------------------------------------- renderer
const renderer = new THREE.WebGLRenderer({ antialias: Q !== 'low', powerPreference: 'high-performance', preserveDrawingBuffer: MODE === 'capture' });
renderer.setPixelRatio(Math.min(devicePixelRatio, Q === 'high' ? 1.6 : Q === 'med' ? 1.15 : 0.8));
renderer.setSize(innerWidth, innerHeight);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = SCENE === 'dome' ? 1.0 : 0.82;
renderer.shadowMap.enabled = Q !== 'low';
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);
renderer.domElement.setAttribute('aria-label', SCENE === 'dome' ? 'Glass dome library under the stars' : 'Space station library with a galaxy window');
renderer.domElement.tabIndex = 0;

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(68, innerWidth / innerHeight, 0.05, 900);
const pmrem = new THREE.PMREMGenerator(renderer);
scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = SCENE === 'dome' ? 0.35 : 0.55;

// ---------------------------------------------------------------- loading
const manager = new THREE.LoadingManager();
const bar = document.getElementById('loadBar');
manager.onProgress = (_u, l, t) => { bar.style.width = `${Math.round((l / t) * 100)}%`; };
let loaded = false;
manager.onLoad = () => {
  loaded = true;
  const el = document.getElementById('load');
  el.style.opacity = '0';
  setTimeout(() => el.remove(), 700);
  post({ type: 'ready', scene: SCENE, mode: MODE, quality: Q });
};
const loader = new THREE.TextureLoader(manager);
const maxAniso = renderer.capabilities.getMaxAnisotropy();
function pbr(name, rx, ry, extra = {}) {
  const set = (t, srgb) => { t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rx, ry); t.anisotropy = Math.min(8, maxAniso); if (srgb) t.colorSpace = THREE.SRGBColorSpace; return t; };
  const m = new THREE.MeshStandardMaterial({ map: set(loader.load(`tex/${name}_diff.jpg`), true), ...extra });
  if (Q !== 'low') m.normalMap = set(loader.load(`tex/${name}_nor.jpg`), false);
  if (Q === 'high') m.roughnessMap = set(loader.load(`tex/${name}_rough.jpg`), false);
  return m;
}

// ---------------------------------------------------------------- shared: galaxy sky + planet
const skyMat = new THREE.ShaderMaterial({
  side: THREE.BackSide, depthWrite: false,
  uniforms: { uTime: { value: 0 }, uDome: { value: SCENE === 'dome' ? 1 : 0 } },
  vertexShader: 'varying vec3 vDir; void main(){ vDir = normalize(position); gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
  fragmentShader: `
    varying vec3 vDir; uniform float uTime; uniform float uDome;
    float h(vec3 p){ p = fract(p*0.3183099+.1); p *= 17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
    float n(vec3 x){ vec3 i=floor(x); vec3 f=fract(x); f=f*f*(3.0-2.0*f);
      return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
                 mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
    float fbm(vec3 p){ float a=.5, s=0.; for(int i=0;i<5;i++){ s+=a*n(p); p*=2.03; a*=.5; } return s; }
    vec3 stars(vec3 d, float scale, float thr){ vec3 c = floor(d*scale); float r = h(c); if (r < thr) return vec3(0.);
      vec3 cen = (c + .5 + .35*(vec3(h(c+1.3),h(c+2.7),h(c+5.1))-.5))/scale; float dist = length(d - normalize(cen))*scale;
      float tw = .7 + .3*sin(uTime*2.0 + r*40.0); float b = smoothstep(.6, .0, dist) * tw;
      vec3 tint = mix(vec3(.75,.85,1.), vec3(1.,.85,.7), h(c+9.0)); return tint * b * (r-thr)/(1.-thr) * 3.0; }
    void main(){
      vec3 d = normalize(vDir);
      // slow sky rotation
      float a = uTime*0.004; d = vec3(d.x*cos(a)-d.z*sin(a), d.y, d.x*sin(a)+d.z*cos(a));
      // milky way band
      vec3 axis = normalize(vec3(.3, .9, .25)); float band = exp(-pow(dot(d, axis)*3.2, 2.0));
      float neb = fbm(d*3.0 + vec3(0., uTime*.003, 0.)); float neb2 = fbm(d*7.0 + 11.0);
      vec3 col = vec3(.004,.006,.018);
      col += band * (vec3(.20,.16,.30)*neb + vec3(.10,.14,.26)*neb2) * 1.4;
      col += smoothstep(.55,.95, neb) * vec3(.35,.10,.40) * .55;
      col += smoothstep(.6,1., neb2) * vec3(.05,.25,.45) * .45;
      col += band * vec3(1.,.9,.8) * pow(neb2, 4.0) * .9;
      col += stars(d, 220.0, .965) + stars(d, 90.0, .985) * 1.5 + band*stars(d, 420.0, .93)*.7;
      gl_FragColor = vec4(col, 1.0);
    }`,
});
const sky = new THREE.Mesh(new THREE.SphereGeometry(700, 48, 32), skyMat);
sky.renderOrder = -10;
scene.add(sky);

function makePlanet(radius, pos, colA, colB) {
  const g = new THREE.Group();
  const mat = new THREE.ShaderMaterial({
    uniforms: { uTime: { value: 0 }, uA: { value: new THREE.Color(colA) }, uB: { value: new THREE.Color(colB) }, uSun: { value: new THREE.Vector3(-1, .4, .6).normalize() } },
    vertexShader: 'varying vec3 vN; varying vec3 vP; void main(){ vN = normalize(normalMatrix*normal); vP = position; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.); }',
    fragmentShader: `varying vec3 vN; varying vec3 vP; uniform float uTime; uniform vec3 uA; uniform vec3 uB; uniform vec3 uSun;
      float h(vec3 p){ p = fract(p*.3183+.1); p*=17.; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
      float n(vec3 x){ vec3 i=floor(x), f=fract(x); f=f*f*(3.-2.*f); return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
      float fbm(vec3 p){ float a=.5,s=0.; for(int i=0;i<6;i++){ s+=a*n(p); p*=2.1; a*=.5; } return s; }
      void main(){ vec3 p = normalize(vP); float ang = uTime*.01; p = vec3(p.x*cos(ang)-p.z*sin(ang), p.y, p.x*sin(ang)+p.z*cos(ang));
        float land = smoothstep(.48,.52, fbm(p*2.6)); float cloud = smoothstep(.55,.75, fbm(p*5.0 + vec3(uTime*.02,0,0)));
        vec3 base = mix(uA, uB, land); base = mix(base, vec3(1.), cloud*.8);
        float l = max(dot(normalize(vN), uSun), 0.); vec3 c = base*(.03 + 1.1*l);
        float rim = pow(1.-max(dot(normalize(vN), vec3(0,0,1)),0.), 3.); c += vec3(.3,.6,1.)*rim*.9*(.2+l);
        gl_FragColor = vec4(c,1.); }`,
  });
  const body = new THREE.Mesh(new THREE.SphereGeometry(radius, 96, 64), mat);
  const atm = new THREE.Mesh(new THREE.SphereGeometry(radius * 1.04, 64, 48), new THREE.ShaderMaterial({
    transparent: true, blending: THREE.AdditiveBlending, side: THREE.BackSide, depthWrite: false,
    vertexShader: 'varying vec3 vN; void main(){ vN = normalize(normalMatrix*normal); gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.); }',
    fragmentShader: 'varying vec3 vN; void main(){ float i = pow(.75 - dot(vN, vec3(0,0,1.)), 3.); gl_FragColor = vec4(.3,.6,1.,1.)*i*1.6; }',
  }));
  g.add(body, atm);
  g.position.copy(pos);
  g.userData.mat = mat;
  scene.add(g);
  return g;
}

// ---------------------------------------------------------------- shared props
const colliders = []; // {minX,maxX,minZ,maxZ}
const clickables = []; // meshes with userData.kind
let shelfCount = 0;
const shelfSpots = []; // where the librarian stands to take a book from shelf i
const shelfBooks = []; // shelfIndex -> titles (optional, from the app)
const BOOK_TONES = [0x7b1f2b, 0x5c1a22, 0x1f3a5f, 0x243b2a, 0x8a6a3b, 0xd9cba3, 0x3c2a21, 0x6d2e46, 0x2e4057, 0xb08d57, 0x4a5d23, 0xede3c8, 0x13315c, 0x6b4226];

function box(w, h, d, mat, x, y, z, { cast = true, receive = true, parent = scene, rotY = 0 } = {}) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
  m.position.set(x, y, z);
  m.rotation.y = rotY;
  m.castShadow = cast && Q !== 'low';
  m.receiveShadow = receive && Q !== 'low';
  parent.add(m);
  return m;
}
function collide(cx, cz, w, d, rotY = 0) {
  // axis-aligned approx of a rotated rectangle
  const c = Math.abs(Math.cos(rotY)), s = Math.abs(Math.sin(rotY));
  const hw = (w * c + d * s) / 2, hd = (w * s + d * c) / 2;
  colliders.push({ minX: cx - hw, maxX: cx + hw, minZ: cz - hd, maxZ: cz + hd });
}

const allBooks = []; // {m: Matrix4, c: Color}
const allBands = [];
/** A bookcase of [len] metres. Books on both faces when [double]. Returns its group. */
function bookcase(len, height, depth, wood, x, z, rotY, double = false) {
  const g = new THREE.Group();
  g.position.set(x, 0, z);
  g.rotation.y = rotY;
  scene.add(g);
  const t = 0.04;
  box(t, height, depth, wood, -len / 2 + t / 2, height / 2, 0, { parent: g });
  box(t, height, depth, wood, len / 2 - t / 2, height / 2, 0, { parent: g });
  box(len, t, depth, wood, 0, height - t / 2, 0, { parent: g });
  box(len, 0.1, depth, wood, 0, 0.05, 0, { parent: g });
  if (!double) box(len, height, 0.02, wood, 0, height / 2, -depth / 2 + 0.01, { parent: g });
  else box(len, height, 0.02, wood, 0, height / 2, 0, { parent: g });
  // vertical dividers every ~1 m
  const bays = Math.max(1, Math.round(len));
  for (let i = 1; i < bays; i++) box(t * .8, height - .1, depth, wood, -len / 2 + (len / bays) * i, height / 2, 0, { parent: g });
  const rows = Math.max(4, Math.round((height - .2) / .36));
  const rowH = (height - .16) / rows;
  for (let r = 1; r < rows; r++) box(len - t * 2, 0.025, depth, wood, 0, 0.1 + r * rowH, 0, { parent: g });
  const index = shelfCount++;
  const faces = double ? [1, -1] : [1];
  const density = Q === 'low' ? 0.55 : 1;
  for (const f of faces) {
    for (let r = 0; r < rows; r++) {
      const y0 = 0.1 + r * rowH + 0.013;
      let px = -len / 2 + t + 0.01;
      let seed = index * 977 + r * 131 + (f > 0 ? 7 : 3);
      const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
      while (px < len / 2 - t - 0.03) {
        const bw = 0.022 + rnd() * 0.035;
        if (rnd() > density) { px += bw; continue; }
        if (rnd() < 0.035) { px += 0.06 + rnd() * 0.12; continue; } // a gap now and then
        const bh = rowH * (0.62 + rnd() * 0.3);
        const bd = depth * (f === 0 ? .9 : .42) * (0.75 + rnd() * 0.22);
        const lean = rnd() < 0.03 ? (rnd() - .5) * .35 : 0;
        const zc = f * (depth / 2 - bd / 2 - 0.005) * (double ? 1 : 1) - (double ? 0 : 0);
        const local = new THREE.Matrix4().compose(
          new THREE.Vector3(px + bw / 2, y0 + bh / 2, double ? f * (depth / 4 + .005) : depth / 2 - bd / 2 - .01),
          new THREE.Quaternion().setFromEuler(new THREE.Euler(0, 0, lean)),
          new THREE.Vector3(bw, bh, double ? depth / 2 - .03 : bd));
        void zc;
        g.updateMatrixWorld(true);
        const world = new THREE.Matrix4().multiplyMatrices(g.matrixWorld, local);
        const col = new THREE.Color(BOOK_TONES[Math.floor(rnd() * BOOK_TONES.length)]).offsetHSL(0, (rnd() - .5) * .08, (rnd() - .5) * .08);
        allBooks.push({ m: world, c: col });
        if (Q !== 'low' && rnd() < 0.45) {
          const band = new THREE.Matrix4().compose(
            new THREE.Vector3(px + bw / 2, y0 + bh * (.68 + rnd() * .12), double ? f * (depth / 2 - .012) : depth / 2 - .008),
            new THREE.Quaternion(), new THREE.Vector3(bw * .92, .012, .004));
          allBands.push(new THREE.Matrix4().multiplyMatrices(g.matrixWorld, band));
        }
        px += bw + 0.0025;
      }
    }
  }
  // clickable volume
  const hit = new THREE.Mesh(new THREE.BoxGeometry(len, height, depth + .1), new THREE.MeshBasicMaterial({ visible: false }));
  hit.position.set(0, height / 2, 0);
  hit.userData = { kind: 'shelf', index, label: 'Browse this shelf' };
  g.updateMatrixWorld(true);
  const front = new THREE.Vector3(0, 0, depth / 2 + .7).applyMatrix4(g.matrixWorld);
  shelfSpots[index] = { x: front.x, z: front.z };
  g.add(hit);
  clickables.push(hit);
  collide(x, z, len, depth + .2, rotY);
  return g;
}
function finishBooks() {
  const geo = new THREE.BoxGeometry(1, 1, 1);
  const mat = new THREE.MeshStandardMaterial({ roughness: .78, metalness: 0, envMapIntensity: .6 });
  const inst = new THREE.InstancedMesh(geo, mat, allBooks.length);
  allBooks.forEach((b, i) => { inst.setMatrixAt(i, b.m); inst.setColorAt(i, b.c); });
  inst.castShadow = false;
  inst.receiveShadow = Q !== 'low';
  scene.add(inst);
  if (allBands.length) {
    const bands = new THREE.InstancedMesh(geo, new THREE.MeshStandardMaterial({ color: 0xd9b45a, metalness: 1, roughness: .32 }), allBands.length);
    allBands.forEach((m, i) => bands.setMatrixAt(i, m));
    scene.add(bands);
  }
}

const chairs = []; // {seat: Vector3, faceYaw}
function readingTable(x, z, rotY, wood, fabric, metal, withLamp = true) {
  const g = new THREE.Group();
  g.position.set(x, 0, z);
  g.rotation.y = rotY;
  scene.add(g);
  box(1.8, .05, .9, wood, 0, .76, 0, { parent: g });
  for (const [lx, lz] of [[-.82, -.38], [.82, -.38], [-.82, .38], [.82, .38]]) box(.05, .74, .05, metal, lx, .37, lz, { parent: g });
  if (withLamp) {
    const brass = new THREE.MeshStandardMaterial({ color: 0xb08d57, metalness: 1, roughness: .3 });
    const shade = new THREE.MeshStandardMaterial({ color: 0x0f5132, metalness: .2, roughness: .35, emissive: 0x0b3d24, emissiveIntensity: .25 });
    const base = new THREE.Mesh(new THREE.CylinderGeometry(.07, .09, .03, 24), brass); base.position.set(0, .8, 0); g.add(base);
    const pole = new THREE.Mesh(new THREE.CylinderGeometry(.012, .012, .32, 12), brass); pole.position.set(0, .96, 0); g.add(pole);
    const sh = new THREE.Mesh(new THREE.CylinderGeometry(.06, .16, .1, 24, 1, true, 0, Math.PI * 2), shade); sh.position.set(0, 1.12, 0); g.add(sh);
    const bulb = new THREE.Mesh(new THREE.SphereGeometry(.03, 12, 8), new THREE.MeshBasicMaterial({ color: 0xc9a36b })); bulb.position.set(0, 1.08, 0); g.add(bulb);
    if (Q !== 'low') {
      const l = new THREE.PointLight(0xffd9a0, Q === 'high' ? 2.2 : 1.6, 4.5, 2);
      l.position.set(0, 1.05, 0);
      g.add(l);
    }
  }
  // open book on the table
  const pages = new THREE.MeshStandardMaterial({ color: 0xf5efe0, roughness: .9 });
  box(.22, .015, .3, pages, -.12, .79, .1, { parent: g, rotY: .12 });
  box(.22, .015, .3, pages, .11, .79, .1, { parent: g, rotY: -.12 });
  collide(x, z, 1.9, 1.0, rotY);
  for (const side of [1, -1]) {
    const cg = new THREE.Group();
    cg.position.set(0, 0, side * .78);
    g.add(cg);
    box(.46, .06, .44, fabric, 0, .47, 0, { parent: cg });
    box(.46, .5, .06, fabric, 0, .75, side * .21, { parent: cg });
    for (const [lx, lz] of [[-.2, -.18], [.2, -.18], [-.2, .18], [.2, .18]]) box(.03, .44, .03, metal, lx, .22, lz, { parent: cg });
    const hit = new THREE.Mesh(new THREE.BoxGeometry(.6, 1.1, .6), new THREE.MeshBasicMaterial({ visible: false }));
    hit.position.set(0, .55, 0);
    cg.add(hit);
    g.updateMatrixWorld(true);
    const seat = new THREE.Vector3(); cg.getWorldPosition(seat);
    const face = new THREE.Vector3(); g.getWorldPosition(face);
    const yaw = Math.atan2(-(face.x - seat.x), -(face.z - seat.z));
    hit.userData = { kind: 'chair', index: chairs.length, label: 'Sit and read' };
    chairs.push({ seat, yaw, table: face.clone() });
    clickables.push(hit);
  }
}

function robotLibrarian(x, z, rotY, accent, opts = {}) {
  const isLib = opts.reader !== true;
  const g = new THREE.Group();
  g.position.set(x, 0, z); g.rotation.y = rotY; scene.add(g);
  const shell = new THREE.MeshStandardMaterial({ color: opts.shell ?? 0xe8edf2, metalness: .6, roughness: .25 });
  const body = new THREE.Mesh(new THREE.CapsuleGeometry(.22, .5, 8, 24), shell); body.position.y = 1.0; body.castShadow = Q !== 'low'; g.add(body);
  const head = new THREE.Mesh(new THREE.SphereGeometry(.18, 32, 24), shell); head.position.y = 1.62; g.add(head);
  const visor = new THREE.Mesh(new THREE.SphereGeometry(.165, 32, 16, -1, 2, 1.1, .7), new THREE.MeshStandardMaterial({ color: 0x0a0f1e, roughness: .1, metalness: .3 }));
  visor.position.y = 1.62; visor.rotation.y = Math.PI / 2 + .05; g.add(visor);
  for (const s of [-1, 1]) {
    const eye = new THREE.Mesh(new THREE.SphereGeometry(.025, 12, 8), new THREE.MeshBasicMaterial({ color: accent }));
    eye.position.set(s * .06, 1.64, .16); g.add(eye);
  }
  const joint = new THREE.MeshStandardMaterial({ color: 0x3a4250, metalness: .8, roughness: .3 });
  const arms = [];
  for (const s of [-1, 1]) {
    const pivot = new THREE.Group(); pivot.position.set(s * .29, 1.3, 0); g.add(pivot);
    const upper = new THREE.Mesh(new THREE.CapsuleGeometry(.055, .32, 6, 12), shell); upper.position.y = -.2; pivot.add(upper);
    const hand = new THREE.Mesh(new THREE.SphereGeometry(.06, 16, 12), joint); hand.position.y = -.42; pivot.add(hand);
    arms.push(pivot);
  }
  const chest = new THREE.Mesh(new THREE.CircleGeometry(.07, 24), new THREE.MeshBasicMaterial({ color: accent }));
  chest.position.set(0, 1.12, .225); g.add(chest);
  const neck = new THREE.Mesh(new THREE.CylinderGeometry(.06, .07, .1, 16), joint); neck.position.y = 1.43; g.add(neck);
  const ring = new THREE.Mesh(new THREE.TorusGeometry(.24, .02, 8, 48), new THREE.MeshBasicMaterial({ color: accent }));
  ring.rotation.x = Math.PI / 2; ring.position.y = .32; g.add(ring);
  const glow = new THREE.Mesh(new THREE.CircleGeometry(.5, 32), new THREE.MeshBasicMaterial({ color: accent, transparent: true, opacity: .18, depthWrite: false }));
  glow.rotation.x = -Math.PI / 2; glow.position.y = .01; g.add(glow);
  g.userData.arms = arms; g.userData.chest = chest;
  animated.push((t) => {
    const walking = isLib ? job.path.length > 0 : !!g.userData.walking;
    if (g.userData.rig) {
      const r = g.userData.rig;
      const busy = r.current === 'ThumbsUp' || r.current === 'Wave' || r.current === 'Yes';
      if (g.userData.seated) play(g, 'Sitting');
      else if (walking) play(g, 'Walking');
      else if (!busy) play(g, 'Idle');
      return;
    }
    arms.forEach((a, i) => { a.rotation.x = walking ? Math.sin(t * 8 + i * Math.PI) * .5 : (g.userData.book.visible ? -1.1 : Math.sin(t * 1.5 + i) * .06); });
    chest.material.color.setHSL(.47, .8, .45 + .15 * Math.sin(t * 3));
    ring.position.y = .32 + Math.sin(t * 2) * .03;
  });
  const hit = new THREE.Mesh(new THREE.BoxGeometry(.8, 1.9, .8), new THREE.MeshBasicMaterial({ visible: false }));
  hit.position.y = .95; hit.userData = { kind: 'librarian', label: 'Ask the librarian' };
  if (isLib) { g.add(hit); clickables.push(hit); }
  g.userData.head = head;
  const book = new THREE.Mesh(new THREE.BoxGeometry(.16, .24, .05), new THREE.MeshStandardMaterial({ color: 0x7b1f2b, roughness: .7 }));
  book.position.set(0, 1.12, .34); book.visible = false; g.add(book);
  g.userData.book = book;
  if (robotAsset) attachRig(g, opts.shell ?? 0xe8edf2, isLib ? 1.62 : 1.5);
  if (isLib) librarian = g;
  return g;
}
const mixers = [];
function attachRig(g, shellColor, height) {
  // hide the simple built-in body, keep the click volume and the carried book
  g.children.forEach((c) => { if (c !== g.userData.book && !(c.userData && c.userData.kind)) c.visible = false; });
  const model = SkeletonUtils.clone(robotAsset.scene);
  model.updateMatrixWorld(true);
  const bb = new THREE.Box3().setFromObject(model, true); const h = bb.max.y - bb.min.y || 1;
  model.scale.setScalar(height / h);
  window.__rigH = h;
  model.traverse((o) => {
    if (!o.isMesh) return;
    o.castShadow = Q !== 'low'; o.receiveShadow = false; o.frustumCulled = false;
    const name = (o.material && o.material.name) || '';
    const m = new THREE.MeshStandardMaterial({ envMapIntensity: 1.3 });
    if (name === 'Main') { m.color.set(shellColor); m.metalness = .72; m.roughness = .24; }
    else if (name === 'Grey') { m.color.set(0x9aa3ad); m.metalness = .92; m.roughness = .28; }
    else { m.color.set(0x0c0e13); m.metalness = .35; m.roughness = .14; }
    if (o.morphTargetInfluences) m.morphTargets = true;
    o.material = m;
  });
  g.add(model);
  const mixer = new THREE.AnimationMixer(model);
  const actions = {};
  for (const clip of robotAsset.animations) actions[clip.name] = mixer.clipAction(clip);
  for (const k of ['Sitting', 'ThumbsUp', 'Wave', 'Yes']) if (actions[k]) { actions[k].clampWhenFinished = true; actions[k].loop = k === 'Sitting' ? THREE.LoopRepeat : THREE.LoopOnce; }
  g.userData.rig = { mixer, actions, current: null };
  mixers.push(mixer);
  play(g, 'Idle');
  g.userData.book.position.set(0, 1.0, .32);
}
function play(g, name, fade = .3) {
  const r = g.userData.rig; if (!r || !r.actions[name] || r.current === name) return;
  const next = r.actions[name]; next.reset().fadeIn(fade).play();
  if (r.current && r.actions[r.current]) r.actions[r.current].fadeOut(fade);
  r.current = name;
}
/** One-shot gesture, then back to idle. */
function gesture(g, name) {
  const r = g.userData.rig; if (!r || !r.actions[name]) return;
  play(g, name, .2);
  const done = (e) => { if (e.action === r.actions[name]) { r.mixer.removeEventListener('finished', done); r.current = null; play(g, 'Idle'); } };
  r.mixer.addEventListener('finished', done);
}
let lastMixT = 0;
let librarian = null;
// ---------------------------------------------------------------- the librarian walks, fetches and delivers
const job = { path: [], after: null, speed: 1.5 };
function robotRoute(tx, tz) {
  const p = librarian.position;
  if (SCENE === 'dome') {
    const r = 7.4, a0 = Math.atan2(p.x, p.z), a1 = Math.atan2(tx, tz);
    let da = a1 - a0; while (da > Math.PI) da -= 2 * Math.PI; while (da < -Math.PI) da += 2 * Math.PI;
    const pts = [];
    for (let i = 0; i <= 12; i++) { const a = a0 + da * i / 12; pts.push({ x: Math.sin(a) * r, z: Math.cos(a) * r }); }
    return [...pts, { x: tx, z: tz }];
  }
  // station: cross the hall in the clear gap between the two rows of aisle cases (z = -0.8),
  // use free columns to go up and down, keep clear of the centre tables (|x| < 1.4)
  const clearX = (x) => (Math.abs(x) < 1.4 ? (x < 0 ? -1.4 : 1.4) : x);
  const ax = clearX(p.x), bx = clearX(tx);
  return [{ x: ax, z: p.z }, { x: ax, z: -0.8 }, { x: bx, z: -0.8 }, { x: bx, z: tz }, { x: tx, z: tz }];
}
function robotGo(points, after) { job.path = points.slice(); job.after = after; }
/** The book the librarian leaves on the reader's table. */
let tableBook = null;
function placeTableBook(c, colorHex) {
  if (!tableBook) {
    const g = new THREE.Group();
    const cover = new THREE.MeshStandardMaterial({ color: 0x7b1f2b, roughness: .55 });
    const pages = new THREE.MeshStandardMaterial({ color: 0xf5efe0, roughness: .9 });
    const b = new THREE.Mesh(new THREE.BoxGeometry(.2, .045, .27), cover); g.add(b);
    const pg = new THREE.Mesh(new THREE.BoxGeometry(.185, .035, .255), pages); pg.position.x = .01; g.add(pg);
    g.userData.cover = cover;
    scene.add(g); tableBook = g;
  }
  if (colorHex) tableBook.userData.cover.color.set(colorHex);
  const dx = c.seat.x - c.table.x, dz = c.seat.z - c.table.z, d = Math.hypot(dx, dz) || 1;
  // on the table, right in front of the reader's chair
  tableBook.position.set(c.table.x + dx / d * .3, .8, c.table.z + dz / d * .3);
  tableBook.rotation.y = Math.atan2(dx, dz) + .25;
  tableBook.visible = true;
}
/** Nearest chair to the reader (for seating them before the book arrives). */
function nearestChair() {
  let best = -1, bd = 1e9;
  chairs.forEach((c, i) => { const d = Math.hypot(c.seat.x - player.x, c.seat.z - player.z); if (d < bd) { bd = d; best = i; } });
  return best;
}
/** The reader asked for a book from shelf i: seat the reader, walk to the shelf, take the book
 *  and lay it on the reader's table. */
function fetchBook(i, colorHex) {
  if (!librarian) return;
  if (tableBook) tableBook.visible = false;
  // seat the reader at the nearest table first (quietly – they have already chosen a book)
  if (player.seated === null && chairs.length) {
    const ci = nearestChair(), c = chairs[ci];
    walkTo(c.seat.x, c.seat.z, () => sit(ci, true));
    player.target = { x: c.seat.x, z: c.seat.z, force: true, ghost: true }; // glide straight to the chair, never get stuck
  }
  const spot = shelfSpots[i % Math.max(1, shelfSpots.length)] || { x: 0, z: 0 };
  if (colorHex) librarian.userData.book.material.color.set(colorHex);
  showLine('Please have a seat – the librarian is fetching your book…');
  robotGo(robotRoute(spot.x, spot.z), () => {
    librarian.userData.book.visible = true;
    gesture(librarian, 'Yes');
    setTimeout(() => {
      const c = player.seated !== null ? chairs[player.seated] : null;
      let fx, fz;
      if (c) {
        // stand at the end of the reader's table, beside them
        const dx = c.table.x - c.seat.x, dz = c.table.z - c.seat.z, d = Math.hypot(dx, dz) || 1;
        const px = dz / d, pz = -dx / d;
        fx = c.seat.x + dx / d * .45 + px * .85; fz = c.seat.z + dz / d * .45 + pz * .85;
      } else {
        fx = player.x - Math.sin(player.yaw) * 1.1; fz = player.z - Math.cos(player.yaw) * 1.1;
      }
      robotGo(robotRoute(fx, fz), () => {
        const c2 = player.seated !== null ? chairs[player.seated] : null;
        if (c2) {
          librarian.rotation.y = Math.atan2(c2.table.x - librarian.position.x, c2.table.z - librarian.position.z);
          librarian.userData.book.visible = false;
          placeTableBook(c2, colorHex);
          showLine('Here is your book on your table – happy reading!');
        } else {
          showLine('Here is your book!');
        }
        gesture(librarian, 'ThumbsUp');
        setTimeout(() => {
          librarian.userData.book.visible = false;
          post({ type: 'fetched', index: i });
          robotGo(robotRoute(home.x, home.z), () => { librarian.rotation.y = home.yaw; });
        }, 1800);
      });
    }, 700);
  });
}
/** Walk the reader's books to the counter and pack them (the app shows the parcel). */
function packAtDesk() {
  if (!librarian) return;
  showLine('Bring them here – I will pack them for you.');
  robotGo(robotRoute(home.x, home.z), () => { librarian.rotation.y = home.yaw; gesture(librarian, 'Yes'); post({ type: 'atDesk' }); });
}
const home = { x: 0, z: 0, yaw: 0 };
function showLine(text) { const h = document.getElementById('hint'); h.textContent = text; clearTimeout(showLine.t); showLine.t = setTimeout(() => (h.textContent = 'Drag to look · tap the floor to walk · tap a shelf to browse · tap a chair to sit'), 4000); }
let lastRobotT = 0;
function robotTick(t) {
  const dt = Math.min(.1, Math.max(0, t - lastRobotT)); lastRobotT = t;
  if (!librarian || !job.path.length) return;
  const p = librarian.position, q = job.path[0];
  const dx = q.x - p.x, dz = q.z - p.z, d = Math.hypot(dx, dz);
  if (d < .08) { job.path.shift(); if (!job.path.length && job.after) { const a = job.after; job.after = null; a(); } return; }
  p.x += dx / d * Math.min(d, job.speed * dt); p.z += dz / d * Math.min(d, job.speed * dt);
  librarian.rotation.y = Math.atan2(dx, dz);
  librarian.position.y = Math.abs(Math.sin(t * 9)) * .03;
}

let animated = []; // functions(t)
let start = { x: 0, z: 0, yaw: 0 };
let bounds = (x, z) => true;
let views = []; // panorama viewpoints [{x,z,yaw}]

// ================================================================= SCENE: space station hall
function buildStation() {
  const W = 26, D = 20, H = 5.2; // x: -13..13, z: -10..10
  const floor = pbr('large_floor_tiles_02', 5, 4, { roughness: .28, metalness: 0, envMapIntensity: .9, color: 0xf4f4f2 });
  const wall = pbr('grey_plaster', 6, 1.5, { color: 0xffffff, metalness: 0, roughness: .9, emissive: 0x2a2e33, emissiveIntensity: .35 });
  const panel = pbr('metal_plate', 6, 1, { color: 0xdfe5ec, metalness: .1, roughness: .5 });
  const oak = pbr('oak_veneer_01', 1, 1, { color: 0xffffff, roughness: .55 });
  const metal = new THREE.MeshStandardMaterial({ color: 0x2a2f38, metalness: .9, roughness: .35 });
  const fabric = new THREE.MeshStandardMaterial({ color: 0x1f4e5f, roughness: .9 });
  const ceilMat = new THREE.MeshStandardMaterial({ color: 0xe9edf2, roughness: .6, metalness: .1 });

  const f = new THREE.Mesh(new THREE.PlaneGeometry(W, D), floor);
  f.rotation.x = -Math.PI / 2; f.receiveShadow = Q !== 'low'; scene.add(f);
  f.userData = { kind: 'floor' }; clickables.push(f);
  const c = new THREE.Mesh(new THREE.PlaneGeometry(W, D), ceilMat); c.rotation.x = Math.PI / 2; c.position.y = H; scene.add(c);
  // side + back walls
  box(.3, H, D, wall, -W / 2, H / 2, 0); box(.3, H, D, wall, W / 2, H / 2, 0);
  box(W, H, .3, wall, 0, H / 2, D / 2);
  // metal wainscot panels along the walls
  box(.34, 1.0, D, panel, -W / 2, .5, 0); box(.34, 1.0, D, panel, W / 2, .5, 0); box(W, 1.0, .34, panel, 0, .5, D / 2);
  // panoramic window wall (front, z = -D/2): frame + mullions, open to space
  const frame = new THREE.MeshStandardMaterial({ color: 0x9aa4b2, metalness: .9, roughness: .25 });
  box(W, .6, .4, frame, 0, .3, -D / 2); box(W, .5, .4, frame, 0, H - .25, -D / 2);
  for (let i = 0; i <= 8; i++) box(.14, H, .3, frame, -W / 2 + i * (W / 8), H / 2, -D / 2);
  box(W, .06, .1, frame, 0, H * .62, -D / 2);
  const glass = new THREE.Mesh(new THREE.PlaneGeometry(W, H), new THREE.MeshPhysicalMaterial({ color: 0x9fd8ff, transparent: true, opacity: .08, roughness: 0, metalness: 0, envMapIntensity: 1.5 }));
  glass.position.set(0, H / 2, -D / 2 + .05); scene.add(glass);
  colliders.push({ minX: -W, maxX: W, minZ: -D / 2 - 5, maxZ: -D / 2 + .4 });
  bounds = (x, z) => x > -W / 2 + .5 && x < W / 2 - .5 && z > -D / 2 + .6 && z < D / 2 - .5;

  // ceiling light strips + lights
  const strip = new THREE.MeshBasicMaterial({ color: 0xbfcad6 });
  for (const x of [-7.5, 0, 7.5]) box(.25, .04, D - 2, strip, x, H - .03, 0, { cast: false, receive: false });
  scene.add(new THREE.HemisphereLight(0xdbe8ff, 0x3a3f4a, .55));
  const key = new THREE.DirectionalLight(0xbcd2ff, 1.2); // starlight through the window
  key.position.set(-6, 9, -16); key.target.position.set(0, 0, 2);
  key.castShadow = Q !== 'low'; key.shadow.mapSize.set(Q === 'high' ? 2048 : 1024, Q === 'high' ? 2048 : 1024);
  Object.assign(key.shadow.camera, { left: -15, right: 15, top: 12, bottom: -12, near: 1, far: 50 }); key.shadow.bias = -0.0004; key.shadow.normalBias = .02;
  scene.add(key, key.target);
  if (Q !== 'low') for (const x of [-7.5, 7.5]) { const s = new THREE.SpotLight(0xf3f7ff, 40, 16, .9, .6, 1.6); s.position.set(x, H - .2, 2); s.target.position.set(x, 0, 2); s.castShadow = Q === 'high'; s.shadow.mapSize.set(1024, 1024); scene.add(s, s.target); }
  if (Q === 'low') scene.add(new THREE.AmbientLight(0xffffff, .5));

  // bookcases: wall runs on both sides, and freestanding double-sided aisles
  for (const z of [-6.5, -3.5, -.5, 2.5, 5.5]) {
    bookcase(2.8, 2.6, .38, oak, -W / 2 + .45, z + 1.4, Math.PI / 2);
    bookcase(2.8, 2.6, .38, oak, W / 2 - .45, z + 1.4, -Math.PI / 2);
  }
  for (const x of [-9, -5.6, 5.6, 9]) for (const z of [-4.2, 2.6]) bookcase(4.6, 2.2, .7, oak, x, z, Math.PI / 2, true);
  // reading area: centre aisle tables
  for (const z of [-5.2, -1.6, 2, 5.6]) readingTable(0, z, 0, oak, fabric, metal);
  // librarian desk near the entrance
  const desk = box(2.2, 1.05, .8, new THREE.MeshStandardMaterial({ color: 0xdfe5ec, metalness: .4, roughness: .3 }), 3.4, .525, 6.3);
  void desk; collide(3.4, 6.3, 2.3, .9);
  const holo = new THREE.Mesh(new THREE.PlaneGeometry(1.1, .65), new THREE.MeshBasicMaterial({ color: 0x5eead4, transparent: true, opacity: .55, side: THREE.DoubleSide, blending: THREE.AdditiveBlending }));
  holo.position.set(3.4, 1.55, 6.4); scene.add(holo);
  animated.push((t) => { holo.material.opacity = .45 + .15 * Math.sin(t * 3); });
  const bot = robotLibrarian(3.2, 5.5, 0, 0x5eead4);
  Object.assign(home, { x: 3.2, z: 5.5, yaw: 0 });
  animated.push((t) => { if (!job.path.length) bot.userData.head.rotation.y = Math.sin(t * .6) * .5; });

  // outside: big planet + moon
  const planet = makePlanet(34, new THREE.Vector3(18, -6, -120), 0x1a4d8f, 0x3f7d3a);
  const moon = makePlanet(6, new THREE.Vector3(-40, 22, -160), 0x777777, 0x999999);
  animated.push((t) => { planet.userData.mat.uniforms.uTime.value = t; moon.userData.mat.uniforms.uTime.value = t * .5; });
  start = { x: .6, z: 8.6, yaw: -.32 };
  views = [{ x: 0, z: 8.2, yaw: 0 }, { x: -3, z: -2.5, yaw: .6 }, { x: 3, z: -7.5, yaw: -.3 }];
}

// ================================================================= SCENE: glass dome observatory
function buildDome() {
  const R = 15;
  const floor = pbr('large_floor_tiles_02', 10, 10, { roughness: .35, color: 0xd8dde3, envMapIntensity: .9 });
  const plaster = pbr('grey_plaster', 8, 1, { color: 0xbfc6cf, roughness: .8 });
  const dark = pbr('dark_wood', 1, 1, { color: 0xffffff, roughness: .5 });
  const metal = new THREE.MeshStandardMaterial({ color: 0x8a95a5, metalness: .95, roughness: .25 });
  const fabric = new THREE.MeshStandardMaterial({ color: 0x5a1f2b, roughness: .85 });

  const f = new THREE.Mesh(new THREE.CircleGeometry(R, 96), floor);
  f.rotation.x = -Math.PI / 2; f.receiveShadow = Q !== 'low'; scene.add(f);
  f.userData = { kind: 'floor' }; clickables.push(f);
  // inlaid glowing ring
  const ring = new THREE.Mesh(new THREE.RingGeometry(7.6, 7.75, 128), new THREE.MeshBasicMaterial({ color: 0x67e8f9 }));
  ring.rotation.x = -Math.PI / 2; ring.position.y = .005; scene.add(ring);
  // low wall
  const wallRing = new THREE.Mesh(new THREE.CylinderGeometry(R, R, 1.3, 128, 1, true), plaster);
  wallRing.material.side = THREE.DoubleSide; wallRing.position.y = .65; wallRing.receiveShadow = true; scene.add(wallRing);
  // glass dome + ribs
  const dome = new THREE.Mesh(new THREE.SphereGeometry(R, 96, 48, 0, Math.PI * 2, 0, Math.PI / 2), new THREE.MeshPhysicalMaterial({ color: 0xbfe6ff, transparent: true, opacity: .07, roughness: 0, metalness: 0, side: THREE.DoubleSide, envMapIntensity: 2 }));
  dome.position.y = 1.3; scene.add(dome);
  for (let i = 0; i < 16; i++) {
    const rib = new THREE.Mesh(new THREE.TorusGeometry(R, .06, 8, 96, Math.PI), metal);
    rib.position.y = 1.3; rib.rotation.y = (i / 16) * Math.PI; scene.add(rib);
  }
  for (const k of [.35, .65, .88]) {
    const lat = new THREE.Mesh(new THREE.TorusGeometry(R * Math.cos(Math.asin(k)), .05, 8, 128), metal);
    lat.position.y = 1.3 + R * k; lat.rotation.x = Math.PI / 2; scene.add(lat);
  }
  bounds = (x, z) => Math.hypot(x, z) < R - 2.4;

  scene.add(new THREE.HemisphereLight(0x9fb7ff, 0x1a1d26, .45));
  const moonLight = new THREE.DirectionalLight(0xc9dcff, 1.4);
  moonLight.position.set(10, 22, -8); moonLight.castShadow = Q !== 'low';
  moonLight.shadow.mapSize.set(Q === 'high' ? 2048 : 1024, Q === 'high' ? 2048 : 1024);
  Object.assign(moonLight.shadow.camera, { left: -16, right: 16, top: 16, bottom: -16, near: 1, far: 60 }); moonLight.shadow.bias = -0.0004; moonLight.shadow.normalBias = .02;
  scene.add(moonLight);
  if (Q === 'low') scene.add(new THREE.AmbientLight(0xffffff, .45));

  // ring of curved bookcases (short straight units around the circle), with 4 entrances
  const units = 28, rr = R - 1.15;
  for (let i = 0; i < units; i++) {
    const a = (i / units) * Math.PI * 2;
    if (i % 7 === 0) continue; // walkways
    const x = Math.sin(a) * rr, z = Math.cos(a) * rr;
    bookcase(2 * Math.PI * rr / units - .08, 3.0, .45, dark, x, z, a + Math.PI);
  }
  // inner ring of low double-sided cases
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2 + Math.PI / 8;
    bookcase(2.6, 1.5, .6, dark, Math.sin(a) * 9.4, Math.cos(a) * 9.4, a + Math.PI / 2, true);
  }
  // reading tables around the centre
  for (let i = 0; i < 4; i++) {
    const a = (i / 4) * Math.PI * 2;
    readingTable(Math.sin(a) * 5.4, Math.cos(a) * 5.4, a + Math.PI / 2, dark, fabric, metal);
  }
  // centre: holographic spiral galaxy above a pedestal
  const ped = new THREE.Mesh(new THREE.CylinderGeometry(1.1, 1.3, .9, 64), new THREE.MeshStandardMaterial({ color: 0x1b2230, metalness: .8, roughness: .25 }));
  ped.position.y = .45; ped.castShadow = Q !== 'low'; scene.add(ped); collide(0, 0, 2.4, 2.4);
  const n = Q === 'low' ? 6000 : 20000;
  const pos = new Float32Array(n * 3), col = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) {
    const arm = i % 3, r = Math.pow(Math.random(), .6) * 1.6, ang = r * 3.2 + arm * (Math.PI * 2 / 3) + (Math.random() - .5) * .5;
    pos[i * 3] = Math.cos(ang) * r; pos[i * 3 + 1] = (Math.random() - .5) * .08 * (1.7 - r); pos[i * 3 + 2] = Math.sin(ang) * r;
    const c = new THREE.Color().setHSL(.6 - r * .12 + Math.random() * .05, .8, .55 + (1.6 - r) * .25);
    col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b;
  }
  const gg = new THREE.BufferGeometry(); gg.setAttribute('position', new THREE.BufferAttribute(pos, 3)); gg.setAttribute('color', new THREE.BufferAttribute(col, 3));
  const galaxy = new THREE.Points(gg, new THREE.PointsMaterial({ size: .016, vertexColors: true, transparent: true, opacity: .42, blending: THREE.AdditiveBlending, depthWrite: false }));
  galaxy.position.y = 1.9; galaxy.rotation.x = .35; scene.add(galaxy);
  const core = new THREE.Mesh(new THREE.SphereGeometry(.06, 24, 16), new THREE.MeshBasicMaterial({ color: 0xffe2b0 })); core.position.y = 1.9; scene.add(core);
  animated.push((t) => { galaxy.rotation.y = t * .15; });
  const bot = robotLibrarian(0, 2.2, 0, 0x67e8f9);
  Object.assign(home, { x: 0, z: 2.2, yaw: 0 });
  animated.push((t) => { if (!job.path.length) bot.userData.head.rotation.y = Math.sin(t * .5) * .6; });
  const ringed = makePlanet(14, new THREE.Vector3(-90, 55, -130), 0x9c7a4a, 0xbfa77c);
  const rings = new THREE.Mesh(new THREE.RingGeometry(18, 28, 128), new THREE.MeshBasicMaterial({ color: 0x9c8e74, transparent: true, opacity: .35, side: THREE.DoubleSide }));
  rings.position.copy(ringed.position); rings.rotation.set(1.2, .3, 0); scene.add(rings);
  animated.push((t) => { ringed.userData.mat.uniforms.uTime.value = t; });
  start = { x: 0, z: 11, yaw: 0 };
  views = [{ x: 0, z: 11, yaw: 0 }, { x: 6.5, z: 3, yaw: 1.1 }, { x: -4, z: -7, yaw: -2.6 }];
}

(SCENE === 'dome' ? buildDome : buildStation)();
finishBooks();
animated.push(robotTick);
// floating dust in the light
if (Q !== 'low') {
  const m = 900, p = new Float32Array(m * 3);
  for (let i = 0; i < m; i++) { p[i * 3] = (Math.random() - .5) * 24; p[i * 3 + 1] = Math.random() * 4.5; p[i * 3 + 2] = (Math.random() - .5) * 20; }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(p, 3));
  const dust = new THREE.Points(g, new THREE.PointsMaterial({ size: .012, color: 0xfff6e0, transparent: true, opacity: .35, depthWrite: false }));
  scene.add(dust);
  animated.push((t) => { dust.position.y = Math.sin(t * .2) * .1; dust.rotation.y = t * .01; });
}

// ---------------------------------------------------------------- post-processing
let composer = null;
function setupComposer() {
  composer = null;
  if (Q === 'low') return;
  composer = new EffectComposer(renderer);
  composer.addPass(new RenderPass(scene, camera));
  composer.addPass(new UnrealBloomPass(new THREE.Vector2(innerWidth, innerHeight), SCENE === 'dome' ? .42 : .28, .5, .9));
  composer.addPass(new OutputPass());
}
setupComposer();

// ---------------------------------------------------------------- player / camera
const player = { x: start.x, z: start.z, yaw: start.yaw, pitch: -0.04, eye: 1.62, seated: null, target: null, after: null };
const keys = new Set();
// ---- the reader's own robot (third-person) and other readers in this library
const PALETTE = [0x6c4cf5, 0xe53935, 0x43a047, 0xfb8c00, 0x00acc1, 0x8d6e63, 0xf5f5f5, 0xd81b60];
const myColor = PALETTE[Math.max(0, Math.min(7, parseInt(P.get('color') || '0', 10) || 0))];
const me = MODE === 'walk' ? robotLibrarian(player.x, player.z, player.yaw + Math.PI, 0x5eead4, { reader: true, shell: myColor }) : null;
if (me) me.scale.setScalar(.92);
function nameTag(text) {
  const c = document.createElement('canvas'); c.width = 256; c.height = 64; const g = c.getContext('2d');
  g.fillStyle = 'rgba(11,16,34,.75)'; g.beginPath(); g.roundRect(8, 10, 240, 44, 22); g.fill();
  g.fillStyle = '#e2e8f0'; g.font = '600 26px system-ui'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text.slice(0, 14), 128, 33);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: t, depthTest: true, transparent: true })); sp.scale.set(.9, .225, 1); sp.position.y = 2.05; return sp;
}
const peers = new Map(); // id -> {g, tx, tz}
function setPeers(list) {
  const seen = new Set();
  for (const p of list || []) {
    if (!p || !p.id) continue;
    seen.add(p.id);
    let e = peers.get(p.id);
    if (!e) { const g = robotLibrarian(p.x, p.z, 0, 0x5eead4, { reader: true, shell: PALETTE[(p.color | 0) % 8] }); g.scale.setScalar(.92); g.add(nameTag(p.name || 'Reader')); e = { g, tx: p.x, tz: p.z }; peers.set(p.id, e); }
    e.tx = p.x; e.tz = p.z;
  }
  for (const [id, e] of peers) if (!seen.has(id)) { scene.remove(e.g); peers.delete(id); }
}
let lastPos = { x: 1e9, z: 1e9, t: 0 };
animated.push((t) => {
  for (const e of peers.values()) {
    const p = e.g.position, dx = e.tx - p.x, dz = e.tz - p.z, d = Math.hypot(dx, dz);
    e.g.userData.walking = d > .05;
    if (d > .05) { p.x += dx * .06; p.z += dz * .06; e.g.rotation.y = Math.atan2(dx, dz); }
  }
  if (MODE === 'walk' && t - lastPos.t > 1.5 && Math.hypot(player.x - lastPos.x, player.z - lastPos.z) > .3) { lastPos = { x: player.x, z: player.z, t }; post({ type: 'pos', x: +player.x.toFixed(1), z: +player.z.toFixed(1) }); }
});
function free(x, z) {
  if (!bounds(x, z)) return false;
  for (const c of colliders) if (x > c.minX - .28 && x < c.maxX + .28 && z > c.minZ - .28 && z < c.maxZ + .28) return false;
  return true;
}
function walkTo(x, z, after) {
  // stop just outside the obstacle if the point itself is blocked
  let tx = x, tz = z;
  for (let i = 0; i < 40 && !free(tx, tz); i++) { tx += (player.x - tx) * .08; tz += (player.z - tz) * .08; }
  player.target = { x: tx, z: tz }; player.after = after || null;
}
function sit(i, quiet) {
  const c = chairs[i];
  player.seated = i; player.target = null;
  player.x = c.seat.x; player.z = c.seat.z; player.yaw = c.yaw; player.pitch = -.32;
  document.getElementById('stand').style.display = 'block';
  if (!quiet) post({ type: 'sit', chair: i });
}
function stand() {
  if (player.seated === null) return;
  const c = chairs[player.seated];
  player.seated = null; player.pitch = -.04;
  if (tableBook) tableBook.visible = false;
  player.x = c.seat.x + Math.sin(c.yaw) * .7; player.z = c.seat.z + Math.cos(c.yaw) * .7;
  document.getElementById('stand').style.display = 'none';
  post({ type: 'stand' });
}
document.getElementById('stand').onclick = stand;
addEventListener('keydown', (e) => { keys.add(e.code); if (player.seated !== null && /Arrow|Key[WASD]/.test(e.code)) stand(); });
addEventListener('keyup', (e) => keys.delete(e.code));

// pointer: drag to look, tap to act
const ray = new THREE.Raycaster();
let down = null;
const el = renderer.domElement;
el.addEventListener('pointerdown', (e) => { down = { x: e.clientX, y: e.clientY, yaw: player.yaw, pitch: player.pitch, moved: false }; el.setPointerCapture(e.pointerId); });
el.addEventListener('pointermove', (e) => {
  if (down) {
    const dx = e.clientX - down.x, dy = e.clientY - down.y;
    if (Math.abs(dx) + Math.abs(dy) > 6) down.moved = true;
    if (down.moved) { player.yaw = down.yaw + dx * .005; player.pitch = Math.max(-1.1, Math.min(1.1, down.pitch + dy * .004)); }
  } else hover(e);
});
el.addEventListener('pointerup', (e) => { if (down && !down.moved) tap(e); down = null; });
function pick(e) {
  ray.setFromCamera(new THREE.Vector2((e.clientX / innerWidth) * 2 - 1, -(e.clientY / innerHeight) * 2 + 1), camera);
  const hits = ray.intersectObjects(clickables, false);
  return hits.find((h) => h.object.userData.kind) || null;
}
const tip = document.getElementById('tip');
// hide the label when the pointer leaves the 3D view (a dialog opens over it, or the reader sits)
const hideTip = () => { tip.style.display = 'none'; };
addEventListener('pointerleave', hideTip); addEventListener('blur', hideTip); addEventListener('pointerdown', hideTip);
function hover(e) {
  if (MODE !== 'walk') return;
  const h = pick(e);
  const k = h && h.object.userData.kind !== 'floor' ? h.object.userData : null;
  el.style.cursor = h ? 'pointer' : 'grab';
  if (k) { tip.style.display = 'block'; tip.style.left = `${e.clientX + 14}px`; tip.style.top = `${e.clientY + 10}px`; tip.textContent = k.label; } else tip.style.display = 'none';
}
let lastTapT = 0;
function tap(e) {
  if (MODE === 'pano') return panoTap(e);
  const now = performance.now(); if (now - lastTapT < 600) return; lastTapT = now;
  const h = pick(e);
  if (!h) return;
  const d = h.object.userData;
  if (d.kind === 'floor') { if (player.seated !== null) stand(); walkTo(h.point.x, h.point.z); return; }
  if (player.seated !== null) stand();
  const close = Math.hypot(h.point.x - player.x, h.point.z - player.z) < 2.2;
  if (d.kind === 'shelf') {
    // open the shelf straight away; the reader's robot turns and steps towards it meanwhile
    post({ type: 'shelf', index: d.index, titles: shelfBooks[d.index] || null });
    if (!close) { const s = shelfSpots[d.index]; if (s) walkTo(s.x, s.z); }
  }
  if (d.kind === 'chair') { const c = chairs[d.index]; walkTo(c.seat.x, c.seat.z, () => sit(d.index)); player.target = { x: c.seat.x, z: c.seat.z, force: true }; }
  if (d.kind === 'librarian') { gesture(librarian, 'Wave'); const go = () => post({ type: 'librarian' }); close ? go() : walkTo(h.point.x, h.point.z, go); }
}

// ---------------------------------------------------------------- quality switch + auto
const hudBtns = [...document.querySelectorAll('#hud button')];
const markQ = () => hudBtns.forEach((b) => b.classList.toggle('on', b.dataset.q === Q));
markQ();
hudBtns.forEach((b) => (b.onclick = () => { try { store && store.setItem('bv_lib_q', b.dataset.q); } catch (_) {} post({ type: 'quality', quality: b.dataset.q }); const u = new URL(location.href); u.searchParams.set('q', b.dataset.q); location.replace(u); }));
if (MODE !== 'walk' || P.get('admin') !== '1') { document.getElementById('hud').style.display = 'none'; }
let frames = 0, acc = 0, downgraded = !!P.get('q');

addEventListener('resize', () => {
  camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight); if (composer) composer.setSize(innerWidth, innerHeight);
});

// ---------------------------------------------------------------- 360° panorama capture & viewer
let panoSphere = null, hotspots = [];
async function capturePanorama() {
  const v = views[VIEW];
  const cubeRT = new THREE.WebGLCubeRenderTarget(2048, { type: THREE.HalfFloatType });
  const cube = new THREE.CubeCamera(.05, 900, cubeRT);
  cube.position.set(v.x, 1.6, v.z);
  scene.add(cube);
  for (let i = 0; i < 3; i++) { animated.forEach((f) => f(12)); cube.update(renderer, scene); }
  const W = 4096, H = 2048;
  const quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    uniforms: { uCube: { value: cubeRT.texture }, uYaw: { value: v.yaw }, uFlip: { value: parseFloat(P.get('flip') || '1') } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0., 1.); }',
    fragmentShader: `varying vec2 vUv; uniform samplerCube uCube; uniform float uYaw; uniform float uFlip;
      void main(){ float lon = (vUv.x - .5) * 6.2831853 - uYaw; float lat = (vUv.y - .5) * 3.1415926;
        vec3 d = vec3(sin(lon)*cos(lat), sin(lat), -cos(lon)*cos(lat)); d.x *= uFlip;
        gl_FragColor = textureCube(uCube, d);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }`,
  }));
  const s2 = new THREE.Scene(); s2.add(quad);
  const cam2 = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
  renderer.setPixelRatio(1); renderer.setSize(W, H, false);
  renderer.setRenderTarget(null); renderer.render(s2, cam2);
  window.__pano = renderer.domElement.toDataURL('image/jpeg', .9);
}

function startPanoViewer() {
  // hide the 3D world, show a photo sphere of the chosen viewpoint
  scene.children.slice().forEach((o) => { if (o !== sky) o.visible = false; });
  sky.visible = false;
  const tex = new THREE.TextureLoader(manager).load(`pano/${SCENE}_${VIEW}.jpg`);
  tex.colorSpace = THREE.SRGBColorSpace;
  const sg = new THREE.SphereGeometry(50, 96, 64); sg.scale(-1, 1, 1);
  panoSphere = new THREE.Mesh(sg, new THREE.MeshBasicMaterial({ map: tex, toneMapped: false }));
  panoSphere.rotation.y = parseFloat(P.get('rot') || String(-Math.PI / 2));
  scene.add(panoSphere);
  renderer.toneMapping = THREE.NoToneMapping;
  composer = null;
  // jump hotspots to the other viewpoints
  views.forEach((v, i) => {
    if (i === VIEW) return;
    const me = views[VIEW];
    const ang = Math.atan2(v.x - me.x, -(v.z - me.z));
    const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: arrowTex(), depthTest: false, transparent: true }));
    s.position.set(Math.sin(ang) * 8, -1.4, -Math.cos(ang) * 8); s.scale.set(1.2, 1.2, 1);
    s.userData = { jump: i }; scene.add(s); hotspots.push(s);
  });
  player.x = 0; player.z = 0; player.eye = 0;
  document.getElementById('hint').textContent = 'Drag to look around · tap an arrow to move · tap a shelf to browse';
}
function arrowTex() {
  const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d');
  g.fillStyle = 'rgba(11,16,34,.75)'; g.beginPath(); g.arc(64, 64, 58, 0, 7); g.fill();
  g.strokeStyle = '#5eead4'; g.lineWidth = 6; g.stroke();
  g.fillStyle = '#5eead4'; g.beginPath(); g.moveTo(64, 26); g.lineTo(96, 70); g.lineTo(74, 70); g.lineTo(74, 100); g.lineTo(54, 100); g.lineTo(54, 70); g.lineTo(32, 70); g.closePath(); g.fill();
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
function panoTap(e) {
  ray.setFromCamera(new THREE.Vector2((e.clientX / innerWidth) * 2 - 1, -(e.clientY / innerHeight) * 2 + 1), camera);
  const h = ray.intersectObjects(hotspots, false)[0];
  if (h) { const u = new URL(location.href); u.searchParams.set('view', h.object.userData.jump); location.replace(u); return; }
  // anywhere below the horizon on the sides = shelves in these rooms
  if (ray.ray.direction.y > -.45 && ray.ray.direction.y < .25) post({ type: 'shelf', index: Math.floor(((Math.atan2(ray.ray.direction.x, -ray.ray.direction.z) + Math.PI) / (Math.PI * 2)) * 8) });
}

// ---------------------------------------------------------------- app → page messages
function setBooks(list) { if (Array.isArray(list)) list.forEach((t, i) => { shelfBooks[i] = t; }); }
function handleApp(d) {
  d = d || {};
  if (d.bvBooks) setBooks(d.bvBooks);
  if (d.bvStand) stand();
  if (d.bvFetch !== undefined) fetchBook(d.bvFetch, d.color);
  if (d.bvPack) packAtDesk();
  if (d.bvPeers) setPeers(d.bvPeers);
}
addEventListener('message', (e) => { if (e.origin === location.origin) handleApp(e.data); });
window.bvApply = handleApp;
window.bvFetch = (i, color) => fetchBook(i, color);
window.bvPack = () => packAtDesk();
window.bvSetPeers = (json) => { try { setPeers(JSON.parse(json)); } catch (_) {} };
window.bvRobotAt = () => librarian ? [+librarian.position.x.toFixed(2), +librarian.position.z.toFixed(2), librarian.userData.book.visible] : null;
window.bvSetBooks = (json) => { try { setBooks(JSON.parse(json)); } catch (_) {} };
window.bvStand = stand;
window.bvShelfCount = () => shelfCount;

// ---------------------------------------------------------------- loop
const clock = new THREE.Clock();
if (MODE === 'pano') startPanoViewer();
function frame() {
  const dt = Math.min(clock.getDelta(), .05), t = clock.elapsedTime;
  skyMat.uniforms.uTime.value = t;
  animated.forEach((f) => f(t));
  for (const m of mixers) m.update(dt);
  if (MODE === 'walk' && player.seated === null) {
    let fx = 0, fz = 0;
    const fw = (keys.has('KeyW') || keys.has('ArrowUp') ? 1 : 0) - (keys.has('KeyS') || keys.has('ArrowDown') ? 1 : 0);
    const st = (keys.has('KeyD') ? 1 : 0) - (keys.has('KeyA') ? 1 : 0);
    player.yaw -= ((keys.has('ArrowRight') ? 1 : 0) - (keys.has('ArrowLeft') ? 1 : 0)) * 1.9 * dt;
    if (fw || st) { player.target = null; fx = -Math.sin(player.yaw) * fw + Math.cos(player.yaw) * st; fz = -Math.cos(player.yaw) * fw - Math.sin(player.yaw) * st; }
    else if (player.target) {
      const dx = player.target.x - player.x, dz = player.target.z - player.z, d = Math.hypot(dx, dz);
      if (d < .12) { if (player.target.force) { player.x = player.target.x; player.z = player.target.z; } player.target = null; const a = player.after; player.after = null; if (a) a(); }
      else {
        fx = dx / d; fz = dz / d;
        const want = Math.atan2(-dx, -dz); let diff = ((want - player.yaw + Math.PI) % (Math.PI * 2) + Math.PI * 2) % (Math.PI * 2) - Math.PI;
        player.yaw += Math.max(-3 * dt, Math.min(3 * dt, diff));
      }
    }
    if (fx || fz) {
      const sp = (keys.has('ShiftLeft') ? 3.4 : 1.9) * dt, l = Math.hypot(fx, fz);
      const nx = player.x + fx / l * sp, nz = player.z + fz / l * sp;
      const force = player.target && player.target.force && (player.target.ghost || Math.hypot(player.target.x - player.x, player.target.z - player.z) < 1.2);
      if (force || free(nx, player.z)) player.x = nx;
      if (force || free(player.x, nz)) player.z = nz;
      player.bob = (player.bob || 0) + sp * 5.5;
    }
  }
  if (me) {
    const moving = !!(player.target || keys.size);
    me.userData.walking = moving && player.seated === null;
    me.userData.seated = player.seated !== null;
    me.position.set(player.x, 0, player.z);
    me.rotation.y = player.yaw + Math.PI;
    // camera behind and above the reader's robot, never inside a wall
    const back = player.seated !== null ? 2.2 : 4.0, up = player.seated !== null ? 2.0 : 2.7;
    let cx = player.x + Math.sin(player.yaw) * back, cz = player.z + Math.cos(player.yaw) * back;
    for (let i = 0; i < 12 && !bounds(cx, cz); i++) { cx += (player.x - cx) * .2; cz += (player.z - cz) * .2; }
    camera.position.set(cx, up, cz);
    camera.rotation.set(0, 0, 0); camera.rotation.order = 'YXZ'; camera.rotation.y = player.yaw; camera.rotation.x = player.pitch - .22;
  } else {
    const eye = MODE === 'pano' ? 0 : player.seated !== null ? 1.18 : 1.62 + Math.sin(player.bob || 0) * .018;
    camera.position.set(player.x, eye, player.z);
    camera.rotation.set(0, 0, 0); camera.rotation.order = 'YXZ'; camera.rotation.y = player.yaw; camera.rotation.x = player.pitch;
  }
  if (composer) composer.render(); else renderer.render(scene, camera);
  // auto quality (first visit only): drop a level when the frame rate stays low
  if (loaded && !downgraded && MODE === 'walk') {
    frames++; acc += dt;
    if (acc > 4) {
      const fps = frames / acc; frames = 0; acc = 0;
      if (fps < 26 && Q !== 'low') {
        // lighten the picture in place – never reload (that would lose the reader's spot)
        downgraded = true;
        Q = Q === 'high' ? 'med' : 'low';
        try { store && store.setItem('bv_lib_q', Q); } catch (_) {}
        renderer.setPixelRatio(Math.min(devicePixelRatio, Q === 'med' ? 1.0 : 0.75));
        renderer.setSize(innerWidth, innerHeight);
        if (Q === 'low') { composer = null; scene.traverse((o) => { if (o.isLight && o.castShadow) o.castShadow = false; }); }
        markQ();
      }
    }
  }
  requestAnimationFrame(frame);
}
if (MODE === 'capture') {
  manager.onLoad = async () => { loaded = true; document.getElementById('load').remove(); await capturePanorama(); window.__panoDone = true; };
  // the capture page may have no textures left to load
  setTimeout(() => { if (!loaded) manager.onLoad(); }, 20000);
} else requestAnimationFrame(frame);
