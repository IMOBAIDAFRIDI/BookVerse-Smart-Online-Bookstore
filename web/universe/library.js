// BookVerse Universe Library – real-time three.js interiors (space station hall and glass dome),
// plus 360° panorama capture/viewer from the same scenes.
// URL: ?scene=station|dome|<bookstore id, see themes.js>  &mode=walk|pano|capture  &q=low|med|high  &view=0..3 (capture/pano; 3 = Computer Room)
// Messages to the app: {type:'ready'|'shelf'|'sit'|'stand'|'quality', ...} via window.BV (Android
// JavaScript channel) or parent.postMessage (web iframe). The app may send {bvBooks:[[titles]..]}.
// Nothing about the reader is collected here; no network calls beyond this site's own files, except
// the searches a reader makes on a library computer (pc.js: Wikipedia, Wiktionary).
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { createPc } from './pc.js?v=202612242254';
import { THEMES, tools } from './themes.js?v=202612242254';
import { buildHall } from './halls.js?v=202612242254';
import { LAYOUTS, PC_CHAIRS, PC_LOOK, dressRoom } from './pcrooms.js?v=202612242254';
import { addPerson } from './people.js?v=202612242254';

// fully rigged, animated robot (CC0, Quaternius) – falls back to the built-in robot if it can't load
// used when the admin chose robots, or if the people cannot be loaded
const loadRobot = () => new GLTFLoader().loadAsync('models/robot.glb').catch(() => null);
const HUMANS = new URLSearchParams(location.search).get('people') !== 'robot' && MODE_EARLY() !== 'pano';
let robotAsset = MODE_EARLY() === 'capture' || HUMANS ? null : await loadRobot();
function MODE_EARLY() { return new URLSearchParams(location.search).get('mode'); }

const P = new URLSearchParams(location.search);
const PEOPLE = ['man_a', 'woman', 'kurta', 'hijab', 'man_b'];
const myPerson = PEOPLE.includes(P.get('me')) ? P.get('me') : 'man_a';
const SCENE = Object.hasOwn(THEMES, P.get('scene')) ? P.get('scene') : 'station';
const T = THEMES[SCENE], DOME = SCENE === 'dome', OWN = !!T.own; // the look of this library
const MODE = ['pano', 'capture'].includes(P.get('mode')) ? P.get('mode') : 'walk';
const VIEW = Math.max(0, Math.min(3, parseInt(P.get('view') || '0', 10) || 0));
const store = (() => { try { return window.localStorage; } catch (_) { return null; } })();
let Q = P.get('q') || (store && store.getItem('bv_lib_q3')) || 'med';
if (MODE === 'capture') Q = 'high';
if (!['low', 'med', 'high'].includes(Q)) Q = 'med';

let byKey = false; // the last thing the reader used was the keyboard
const post = (msg) => {
  if (byKey) msg = { ...msg, key: true };
  try {
    if (window.BV && window.BV.postMessage) window.BV.postMessage(JSON.stringify(msg));
    else if (window.parent !== window) window.parent.postMessage({ bv: 1, ...msg }, '*');
  } catch (_) { /* no host */ }
};

// ---------------------------------------------------------------- renderer
const renderer = new THREE.WebGLRenderer({ antialias: Q !== 'low', powerPreference: 'high-performance', preserveDrawingBuffer: MODE === 'capture' });
renderer.setPixelRatio(Math.min(devicePixelRatio, Q === 'high' ? 1.6 : Q === 'med' ? 1.15 : 1));
renderer.setSize(innerWidth, innerHeight);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = T.exposure ?? (DOME ? 1.0 : 0.82);
renderer.shadowMap.enabled = Q !== 'low';
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);
renderer.domElement.setAttribute('aria-label', T.name);
renderer.domElement.tabIndex = 0;

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(68, innerWidth / innerHeight, 0.05, 900);
const pmrem = new THREE.PMREMGenerator(renderer);
scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = DOME ? 0.35 : 0.55;

// ---------------------------------------------------------------- loading
const manager = new THREE.LoadingManager();
let loaded = false, roomReady = null; const room = new Promise((r) => { roomReady = r; });
manager.onLoad = () => {
  loaded = true; roomReady();
  const el = document.getElementById('load');
  el.style.opacity = '0';
  setTimeout(() => el.remove(), 700);
  post({ type: 'ready', scene: SCENE, mode: MODE, quality: Q });
  (HUMANS ? librarianIn : Promise.resolve()).then(() => setTimeout(() => { if (librarian && !job.path.length && player.seated === null) { gesture(librarian, 'Wave'); say('Welcome! Take any seat and I will come to you.', 7000); } }, 1200));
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
  uniforms: { uTime: { value: 0 }, uDome: { value: DOME ? 1 : 0 }, uTop: { value: new THREE.Color(0) }, uBot: { value: new THREE.Color(0) }, uMix: { value: 0 }, uScape: { value: 0 }, uRise: { value: 0 } },
  vertexShader: 'varying vec3 vDir; void main(){ vDir = normalize(position); gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
  fragmentShader: `
    varying vec3 vDir; uniform float uTime; uniform float uDome; uniform vec3 uTop; uniform vec3 uBot; uniform float uMix; uniform float uScape; uniform float uRise;
    float h(vec3 p){ p = fract(p*0.3183099+.1); p *= 17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
    float n(vec3 x){ vec3 i=floor(x); vec3 f=fract(x); f=f*f*(3.0-2.0*f);
      return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
                 mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
    float fbm(vec3 p){ float a=.5, s=0.; for(int i=0;i<5;i++){ s+=a*n(p); p*=2.03; a*=.5; } return s; }
    vec3 stars(vec3 d, float scale, float thr){ vec3 c = floor(d*scale); float r = h(c); if (r < thr) return vec3(0.);
      vec3 cen = (c + .5 + .35*(vec3(h(c+1.3),h(c+2.7),h(c+5.1))-.5))/scale; float dist = length(d - normalize(cen))*scale;
      float tw = .7 + .3*sin(uTime*2.0 + r*40.0); float b = smoothstep(.6, .0, dist) * tw;
      vec3 tint = mix(vec3(.75,.85,1.), vec3(1.,.85,.7), h(c+9.0)); return tint * b * (r-thr)/(1.-thr) * 3.0; }
    // ---- scenery on the horizon (az = unit circle, so it never shows a seam)
    float ridge(vec2 c, float f, float o){ return fbm(vec3(c*f, o)); }
    float trees(float az, float n, float o){ float x = az/6.2831853*n; float i = floor(x), q = fract(x); float a = h(vec3(mod(i,n),o,3.)); float b = h(vec3(mod(i+1.,n),o,3.));
      return max((1.-abs(q-.5)*2.)*(.45+.55*a), max((.5-q)*(.4+.6*a), (q-.5)*(.4+.6*b))); }
    vec3 scape(vec3 v, vec3 e){
      float az = atan(v.x, -v.z) + 3.14159265, y = v.y; vec2 c = vec2(cos(az), sin(az)); float up = uRise;
      if (uScape < 1.5) { // sea, sun and a far coast
        vec3 sun = normalize(vec3(.35,.17,-1.)); float sd = max(dot(v,sun),0.);
        e += vec3(1.,.62,.25)*(pow(sd,900.)*3. + pow(sd,40.)*.45)*up;
        float isl = ridge(c,3.,2.)*.13 - .035; if (y < isl*up && y > -.004) e = mix(vec3(.10,.22,.30), e, .35);
        if (y < 0.) { float dist = 1./max(-y,.004); float w = n(vec3(v.xz*dist*2.2, uTime*.7))*.6 + n(vec3(v.xz*dist*6., uTime*1.3))*.4;
          vec3 sea = mix(vec3(.02,.22,.34), vec3(.10,.55,.62), clamp(-y*3.,0.,1.)); sea += smoothstep(.62,.9,w)*vec3(.5,.55,.5); sea += vec3(1.,.6,.3)*pow(max(dot(normalize(v.xz),normalize(sun.xz)),0.),60.)*w*.9; e = mix(e, sea, up); }
      } else if (uScape < 2.5) { // forest: three misty tree lines
        for (int i=0;i<3;i++){ float k=float(i); float t = (ridge(c, 2.+k, k*7.)*.10 + trees(az, 150.-k*42., k)*(.07+.055*k) + .09-.045*k)*up; if (y < t) e = mix(vec3(.45,.62,.50), vec3(.025,.10,.045), (k+.6)/2.6)*(.85+.3*n(v*90.)); }
      } else if (uScape < 3.5) { // snowy mountains under the moon
        vec3 mo = normalize(vec3(-.5,.42,-1.)); e += vec3(.8,.88,1.)*(smoothstep(.9993,.9996,dot(v,mo)) + pow(max(dot(v,mo),0.),120.)*.22)*up;
        for (int i=0;i<3;i++){ float k=float(i); float r = abs(ridge(c, 3.2+k*1.7, k*5.)-.5)*2.; float t = ((1.-r)*(.34-.09*k) - .07)*up; if (y < t) { float sn = smoothstep(.0,.05, y - t + .10 + .05*n(v*60.)); e = mix(vec3(.10,.14,.24)*(1.-k*.22), vec3(.62,.72,.90)*(1.-k*.15), sn); } }
        float tr = (trees(az, 110., 9.)*.09 + .02)*up; if (y < tr) e = vec3(.012,.022,.035);
      } else if (uScape < 4.5) { // city skyline: neon (cyberpunk) or warm wet windows (café, room)
        float neon = uScape < 4.1 ? 1. : 0.;
        for (int i=0;i<3;i++){ float k=float(i), N = 120.-k*36.; float x = az/6.2831853*N; float id = mod(floor(x),N), q = fract(x); float a = h(vec3(id,k*3.,1.));
          float t = (.05 + a*a*(.34-.07*k) )*up; if (y < t && q > .04) { vec3 b = mix(vec3(.07,.05,.13), vec3(.012,.012,.028), k/2.); if (neon < .5) b = mix(vec3(.13,.15,.19), vec3(.03,.035,.05), k/2.);
            vec2 g = vec2(q*5., y*(150.-k*30.)); vec2 gi = floor(g), gf = fract(g); float on = step(.62, h(vec3(gi, id+k*31.))) * step(.22,gf.x)*step(gf.x,.8)*step(.3,gf.y)*step(gf.y,.8);
            float hu = h(vec3(id,k,8.)); vec3 lit = neon > .5 ? mix(vec3(1.,.15,.8), vec3(.1,.85,1.), step(.5,hu)) : mix(vec3(1.,.62,.28), vec3(1.,.82,.55), hu);
            b += lit*on*(.35+.25*k); if (neon > .5 && t - y < .006) b += lit*1.3; e = b; } }
      } else if (uScape < 5.5) { // japanese garden: one great snow-capped peak, hills and blossom trees
        float da = abs(atan(v.x,-v.z)); float pk = (.34*exp(-da*2.6) - .02)*up; if (y < pk) e = mix(vec3(.42,.47,.66), vec3(.97,.95,1.), smoothstep(.0,.04, y - .20*up + .03*n(vec3(az*40.,1.,1.))));
        for (int i=0;i<2;i++){ float k=float(i); float t = (ridge(c,2.5+k*2.,k*4.)*.13 - .01 + (k>.5 ? n(vec3(c*26.,3.))*.075 : 0.))*up; if (y < t) e = k < .5 ? vec3(.50,.60,.62) : mix(vec3(.78,.30,.44), vec3(1.,.66,.78), n(v*70.)); }
      } else if (uScape < 6.5) { // royal: sunset, rolling hills and a palace
        vec3 sun = normalize(vec3(-.25,.10,-1.)); float sd = max(dot(v,sun),0.); e += vec3(1.,.55,.2)*(pow(sd,1200.)*3.+pow(sd,25.)*.35)*up;
        float t0 = (ridge(c,2.2,1.)*.12)*up; if (y < t0) e = vec3(.42,.26,.34);
        float x = mod(az, 1.5707963) - .785; float ax = abs(x); float ta = .10*step(ax,.36) + .05*step(ax,.10); for (int j=0;j<3;j++){ float cx = float(j)*.17; float r = .035 + (j==0?.03:0.); float ddx = abs(ax-cx); if (ddx < r) ta = max(ta, .13 + (j==0?.06:0.) + sqrt(max(r*r-ddx*ddx,0.))*1.1); if (ddx < .003) ta = max(ta, .20+(j==0?.10:0.)); }
        if (y < ta*up) { e = vec3(.17,.09,.14); vec2 g = fract(vec2(ax*46., y*60.)); if (y < .095*up && g.x>.32 && g.x<.68 && g.y>.25 && g.y<.8) e += vec3(1.,.66,.25)*.75; }
        float t1 = (ridge(c,4.,6.)*.09 - .005)*up; if (y < t1) e = vec3(.09,.06,.08);
      } else if (uScape > 7.5) { // under the sea: light from above, moving rays, a dark sandy floor and far rocks
        float up2 = clamp(v.y*1.1 + .25, 0., 1.); e = mix(vec3(.008,.10,.17), vec3(.05,.42,.52), up2*up2); float r2 = n(vec3(v.xz/max(v.y+.35,.12)*2.6, uTime*.25)); float r3 = n(vec3(v.xz/max(v.y+.35,.12)*5.2, uTime*.4)); e += vec3(.30,.62,.62)*smoothstep(.55,.9,r2*.6+r3*.4)*smoothstep(-.05,.75,v.y); e += vec3(.5,.8,.8)*pow(max(v.y,0.),6.)*.6;
        for (int i=0;i<2;i++){ float k=float(i); float t = (ridge(c, 3.+k*2., k*6.+2.)*.26 - .06 - k*.03)*up; if (y < t) e = mix(vec3(.02,.20,.28), vec3(.012,.10,.15), k); }
      } else { // ancient: dunes, pyramids and torchlight under the stars
        float x = mod(az, 2.0943951) - 1.05; float py = max(.25 - abs(x)*.62, .15 - abs(x-.42)*.62); if (y < py*up) e = x + (y-.1)*.4 > 0. ? vec3(.10,.055,.03) : vec3(.26,.15,.075);
        float t1 = (ridge(c,3.,2.)*.11 - .01)*up; if (y < t1) e = mix(vec3(.10,.055,.03), vec3(.20,.11,.05), n(v*30.));
      }
      return e; }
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
      if (uMix > 0.) { // environment sky: gradient with soft drifting clouds
        vec3 v = normalize(vDir); float k = smoothstep(-.08, .65, v.y);
        vec3 e = mix(uBot, uTop, k); float cl = smoothstep(.5, .8, fbm(v*vec3(3.,6.,3.) + vec3(uTime*.01,0.,0.)));
        e = mix(e, e*1.25 + .04, cl*.5); col = mix(col, e, uMix); if (uRise > 0.) col = scape(v, col); }
      gl_FragColor = vec4(col, 1.0);
    }`,
});
const sky = new THREE.Mesh(new THREE.SphereGeometry(700, 48, 32), skyMat);
sky.renderOrder = 10; // drawn after the room, so hidden sky costs nothing
scene.add(sky);

const skyBodies = []; // planets & rings: hidden under a daytime / cloudy sky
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
  scene.add(g); skyBodies.push(g);
  return g;
}

// ---------------------------------------------------------------- shared props
const colliders = []; // {x, z, c, s, hw, hd}: rectangles on the floor, turned with their furniture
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
  m.userData.fixed = true; // may be merged with other furniture of the same material
  parent.add(m);
  return m;
}
function collide(cx, cz, w, d, rotY = 0) {
  colliders.push({ x: cx, z: cz, c: Math.cos(rotY), s: Math.sin(rotY), hw: w / 2, hd: d / 2 });
}

const allBooks = new Map(), allBands = new Map(); // part of the room -> matrices, so parts out of view are not drawn
const partOf = (map, x, z) => { const k = `${Math.floor(x / 11)},${Math.floor(z / 11)}`; return map.get(k) || map.set(k, []).get(k); };
// phones and the light setting get wider books: full shelves with fewer of them
const LITE = Q === 'low' || matchMedia('(pointer: coarse)').matches;
let caseNo = 0;
/** A bookcase of [len] metres. Books on both faces when [double]. Returns its group. */
function bookcase(len, height, depth, wood, x, z, rotY, double = false, y = 0) {
  const g = new THREE.Group();
  g.position.set(x, y, z); // y > 0: up on the gallery, only to look at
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
  const index = y ? -1 : shelfCount++, no = caseNo++, wide = LITE || y ? 1.55 : 1;
  g.updateMatrixWorld(true);
  const books = partOf(allBooks, x, z), bands = partOf(allBands, x, z);
  const faces = double ? [1, -1] : [1];
  for (const f of faces) {
    for (let r = 0; r < rows; r++) {
      const y0 = 0.1 + r * rowH + 0.013;
      let px = -len / 2 + t + 0.01;
      let seed = no * 977 + r * 131 + (f > 0 ? 7 : 3);
      const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
      while (px < len / 2 - t - 0.03) {
        const bw = (0.022 + rnd() * 0.035) * wide;
        if (rnd() < 0.035) { px += 0.06 + rnd() * 0.12; continue; } // a gap now and then
        const bh = rowH * (0.62 + rnd() * 0.3);
        const bd = depth * (f === 0 ? .9 : .42) * (0.75 + rnd() * 0.22);
        const lean = rnd() < 0.03 ? (rnd() - .5) * .35 : 0;
        const local = new THREE.Matrix4().compose(
          new THREE.Vector3(px + bw / 2, y0 + bh / 2, double ? f * (depth / 4 + .005) : depth / 2 - bd / 2 - .01),
          new THREE.Quaternion().setFromEuler(new THREE.Euler(0, f < 0 ? Math.PI : 0, lean)), // the spine always looks out
          new THREE.Vector3(bw, bh, double ? depth / 2 - .03 : bd));
        const world = local.premultiply(g.matrixWorld);
        const col = new THREE.Color(BOOK_TONES[Math.floor(rnd() * BOOK_TONES.length)]).offsetHSL(0, (rnd() - .5) * .08, (rnd() - .5) * .08);
        books.push({ m: world, c: col });
        if (!LITE && !y && rnd() < 0.45) {
          const band = new THREE.Matrix4().compose(
            new THREE.Vector3(px + bw / 2, y0 + bh * (.68 + rnd() * .12), double ? f * (depth / 2 - .009) : depth / 2 - .006),
            new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), f < 0 ? Math.PI : 0), new THREE.Vector3(bw * .92, .012, .004));
          bands.push(band.premultiply(g.matrixWorld));
        }
        px += bw + 0.0025;
      }
    }
  }
  if (y) return g;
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
const bookMeshes = [];
function finishBooks() {
  // a book is seen from the front, the top and the sides: no triangles for its back and bottom
  const geo = new THREE.BoxGeometry(1, 1, 1); { const ix = Array.from(geo.index.array); geo.setIndex([...ix.slice(0, 18), ...ix.slice(24, 30)]); geo.clearGroups(); }
  const mat = new THREE.MeshStandardMaterial({ roughness: .78, metalness: 0, envMapIntensity: .6 });
  const gold = new THREE.MeshStandardMaterial({ color: 0xd9b45a, metalness: 1, roughness: .32 });
  for (const list of allBooks.values()) {
    if (!list.length) continue;
    const inst = new THREE.InstancedMesh(geo, mat, list.length);
    list.forEach((b, i) => { inst.setMatrixAt(i, b.m); inst.setColorAt(i, b.c); });
    inst.receiveShadow = Q !== 'low'; inst.computeBoundingSphere(); scene.add(inst); bookMeshes.push(inst);
  }
  for (const list of allBands.values()) {
    if (!list.length) continue;
    const inst = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1), gold, list.length);
    list.forEach((m, i) => inst.setMatrixAt(i, m)); inst.computeBoundingSphere(); scene.add(inst);
  }
  allBooks.clear(); allBands.clear();
}

const chairs = []; // {seat: Vector3, faceYaw}
const TABLE = 2.7; // metres, two chairs on each side
const lampMat = {
  brass: new THREE.MeshStandardMaterial({ color: 0xb08d57, metalness: 1, roughness: .3 }),
  shade: new THREE.MeshStandardMaterial({ color: 0x0f5132, metalness: .2, roughness: .35, emissive: 0x0b3d24, emissiveIntensity: .25 }),
  bulb: new THREE.MeshBasicMaterial({ color: 0xc9a36b }),
  pool: new THREE.MeshBasicMaterial({ map: poolTex(), color: 0xffc77a, transparent: true, opacity: .5, blending: THREE.AdditiveBlending, depthWrite: false }),
};
const pagesMat = new THREE.MeshStandardMaterial({ color: 0xb9b09c, roughness: .95 });
/** The warm circle under a lamp: a picture, because a real light per table would slow every surface down. */
function poolTex() {
  const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'), r = g.createRadialGradient(64, 64, 4, 64, 64, 64);
  r.addColorStop(0, 'rgba(255,255,255,.85)'); r.addColorStop(.45, 'rgba(255,255,255,.3)'); r.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = r; g.fillRect(0, 0, 128, 128);
  return new THREE.CanvasTexture(c);
}
/** Makes a chair usable: seat and the reader's place at the table are world positions. */
function seatAt(cg, seat, face) {
  const hit = new THREE.Mesh(new THREE.BoxGeometry(.6, 1.1, .6), new THREE.MeshBasicMaterial({ visible: false }));
  hit.position.set(0, .55, 0); cg.add(hit);
  hit.userData = { kind: 'chair', index: chairs.length, label: 'Sit and read' }; clickables.push(hit);
  chairs.push({ seat, yaw: Math.atan2(-(face.x - seat.x), -(face.z - seat.z)), table: face, hit });
}
function readingTable(x, z, rotY, wood, fabric, metal) {
  const g = new THREE.Group();
  g.position.set(x, 0, z);
  g.rotation.y = rotY;
  scene.add(g);
  const L = TABLE, fixed = (geo, mat, y) => { const m = new THREE.Mesh(geo, mat); m.position.y = y; m.userData.fixed = true; g.add(m); return m; };
  box(L, .05, .9, wood, 0, .76, 0, { parent: g });
  for (const [lx, lz] of [[-1, -.38], [1, -.38], [-1, .38], [1, .38]]) box(.05, .74, .05, metal, lx * (L / 2 - .08), .37, lz, { parent: g });
  fixed(new THREE.CylinderGeometry(.07, .09, .03, 20), lampMat.brass, .8);
  fixed(new THREE.CylinderGeometry(.012, .012, .32, 10), lampMat.brass, .96);
  fixed(new THREE.CylinderGeometry(.06, .16, .1, 20, 1, true), lampMat.shade, 1.12);
  fixed(new THREE.SphereGeometry(.03, 12, 8), lampMat.bulb, 1.08);
  fixed(new THREE.PlaneGeometry(L * .8, .88), lampMat.pool, .788).rotation.x = -Math.PI / 2;
  // an open book left on the table
  box(.2, .015, .28, pagesMat, -.12 + .55, .79, 0, { parent: g, rotY: .12 });
  box(.2, .015, .28, pagesMat, .1 + .55, .79, 0, { parent: g, rotY: -.12 });
  collide(x, z, L + .1, 1.0, rotY);
  for (const side of [1, -1]) for (const along of [-.66, .66]) {
    const cg = new THREE.Group();
    cg.position.set(along, 0, side * .78);
    g.add(cg);
    box(.46, .06, .44, fabric, 0, .47, 0, { parent: cg });
    box(.46, .5, .06, fabric, 0, .75, side * .21, { parent: cg });
    for (const [lx, lz] of [[-.2, -.18], [.2, -.18], [-.2, .18], [.2, .18]]) box(.03, .44, .03, metal, lx, .22, lz, { parent: cg });
    g.updateMatrixWorld(true);
    seatAt(cg, cg.getWorldPosition(new THREE.Vector3()), g.localToWorld(new THREE.Vector3(along, 0, 0))); // the reader's own place at the table
  }
}

// ---------------------------------------------------------------- the Computer Room
// A room of its own behind the library's wall: the way in is a glass door that opens by itself.
const pcs = []; // chair indexes at the computers
let pcDoor = null; // {x, z, open, ...}
const DOORW = 2.4, DOORH = 2.55;
/** Local frame: the door is in the middle of the +x wall. pass = length of the way through the wall. */
function pcRoom({ cx, cz, rotY, pass, skin = null }) {
  const w = 12, d = 10, H = 3.5, g = new THREE.Group(); g.position.set(cx, 0, cz); g.rotation.y = rotY; scene.add(g); g.updateMatrixWorld(true);
  const std = (color, roughness, metalness = 0, extra = {}) => new THREE.MeshStandardMaterial({ color, roughness, metalness, ...extra }), K = PC_LOOK[SCENE] || {};
  const M = {
    wall: std(K.wall ?? 0x232c40, .85, .1, { emissive: K.wall ?? 0x10182a, emissiveIntensity: K.wall ? .12 : .8 }), floor: std(K.floor ?? 0x1a2030, .35, .2, { envMapIntensity: .8 }), ceil: std(K.ceil ?? 0x2b3448, .9), frame: std(K.frame ?? 0x9aa4b2, .35, K.frame ? .4 : .85), desk: std(K.desk ?? 0x12161f, .45, .1, SCENE === 'frost' ? { transparent: true, opacity: .85, emissive: 0x1f7fb5, emissiveIntensity: .15 } : {}), dark: std(0x0b0d13, .4, .5),
    seat: std(K.seat ?? 0x171a24, .75), accent: std(K.accent ?? 0xb91c1c, .6), shell: std(K.shell ?? 0x2b3448, .55, .2), podShell: std(0xf2f6fb, .35, .1, { side: THREE.DoubleSide }), steel: std(0x3a4250, .35, .8), led: new THREE.MeshBasicMaterial({ color: K.led ?? 0x38e8ff }), rgb: new THREE.MeshBasicMaterial({ color: 0xff2fd0 }), panel: new THREE.MeshBasicMaterial({ color: K.panel ?? 0xcfe6ff }),
    screen: new THREE.MeshBasicMaterial({ map: screenTex(), side: THREE.BackSide }), flat: new THREE.MeshBasicMaterial({ map: screenTex(true) }), keys: new THREE.MeshStandardMaterial({ map: keyTex(), roughness: .6 }),
    glass: new THREE.MeshPhysicalMaterial({ color: 0x9fe8ff, transparent: true, opacity: .2, roughness: .05, metalness: 0, depthWrite: false, side: THREE.DoubleSide, envMapIntensity: 1.4 }),
  };
  const B = (bw, bh, bd, m, x, y, z, o = {}) => box(bw, bh, bd, m, x, y, z, { parent: g, cast: false, ...o });
  // floor, ceiling and walls
  const f = new THREE.Mesh(new THREE.PlaneGeometry(w + pass + .4, d), M.floor); f.rotation.x = -Math.PI / 2; f.position.set((pass + .4) / 2, .004, 0); f.receiveShadow = Q !== 'low'; f.userData = { kind: 'floor' }; g.add(f); clickables.push(f);
  B(w, .12, d, M.ceil, 0, H + .06, 0); B(w, H, .12, M.wall, 0, H / 2, -d / 2); B(w, H, .12, M.wall, 0, H / 2, d / 2); B(.12, H, d, M.wall, -w / 2, H / 2, 0);
  const side = (d - DOORW) / 2; for (const k of [-1, 1]) B(.12, H, side, M.wall, w / 2 - .06, H / 2, k * (DOORW / 2 + side / 2)); B(.12, H - DOORH, DOORW, M.wall, w / 2 - .06, (H + DOORH) / 2, 0);
  if (skin) { B(w + .3, H + .3, .1, skin, 0, H / 2, -d / 2 - .12); B(w + .3, H + .3, .1, skin, 0, H / 2, d / 2 + .12); B(.1, H + .3, d + .3, skin, -w / 2 - .12, H / 2, 0); B(w + .9, .2, d + .9, skin, 0, H + .25, 0); }
  // light lines and ceiling panels
  for (const k of [-1, 1]) { B(w - .3, .04, .03, M.led, 0, H - .25, k * (d / 2 - .08)); B(w - .3, .03, .03, M.led, 0, .08, k * (d / 2 - .08)); for (const x of [-4, 0, 4]) B(2.4, .02, .5, M.panel, x, H - .01, k * 2.6); }
  B(.03, .04, d - .3, M.led, -w / 2 + .08, H - .25, 0);
  // the way through the wall
  for (const k of [-1, 1]) B(pass + .3, DOORH, .1, M.frame, w / 2 + (pass + .3) / 2 - .1, DOORH / 2, k * (DOORW / 2 + .05)); B(pass + .3, .12, DOORW + .2, M.frame, w / 2 + (pass + .3) / 2 - .1, DOORH + .06, 0);
  // the big screen on the far wall
  const wallScreen = new THREE.Mesh(new THREE.PlaneGeometry(4.6, 2.1), new THREE.MeshBasicMaterial({ map: signTex('COMPUTER ROOM', 'Sit down at any free computer', 1024, 468, 84, K.sign) })); wallScreen.position.set(-w / 2 + .08, 1.95, 0); wallScreen.rotation.y = Math.PI / 2; g.add(wallScreen);
  B(.05, 2.24, 4.74, M.dark, -w / 2 + .05, 1.95, 0);
  if (Q !== 'low') { const l = new THREE.PointLight(0xa9dcff, 9, 15, 1.5); l.position.set(0, 3, 0); g.add(l); }

  // ---- one computer: desk, curved screen, glowing tower, keyboard, mouse and a chair
  const world = new THREE.Vector3();
  const station = (x, z, ry) => {
    const p = new THREE.Group(); p.position.set(x, 0, z); p.rotation.y = ry; g.add(p);
    const b = (bw, bh, bd, m, bx, by, bz, o = {}) => box(bw, bh, bd, m, bx, by, bz, { parent: p, cast: false, ...o });
    const add = (geo, m, bx, by, bz) => { const o = new THREE.Mesh(geo, m); o.position.set(bx, by, bz); o.userData.fixed = true; p.add(o); return o; };
    b(1.9, .05, .8, M.desk, 0, .75, 0, { cast: true }); b(1.9, .018, .018, M.rgb, 0, .72, .395); for (const k of [-1, 1]) b(.06, .73, .7, M.dark, k * .9, .365, 0);
    const arc = (r, m) => add(new THREE.CylinderGeometry(r, r, .46, 20, 1, true, Math.PI - .36, .72), m, -.16, 1.2, 1.18); // curved, centred on the reader
    if (K.screen === 'box') { b(1.02, .64, .3, M.shell, -.16, 1.18, -.26); b(.9, .52, .02, M.dark, -.16, 1.2, -.105); add(new THREE.PlaneGeometry(.86, .47), M.flat, -.16, 1.2, -.092); b(.6, .1, .26, M.shell, -.16, .82, -.24); }
    else if (K.screen === 'holo') { add(new THREE.PlaneGeometry(1.02, .5), M.flat, -.16, 1.24, -.14); add(new THREE.PlaneGeometry(1.02, .5), M.dark, -.16, 1.24, -.146).rotation.y = Math.PI; b(1.06, .02, .02, M.led, -.16, .98, -.14); b(1.06, .02, .02, M.led, -.16, 1.5, -.14); b(.5, .03, .16, M.steel, -.16, .79, -.14); }
    else { arc(1.4, M.screen); arc(1.415, M.dark); b(.05, .22, .05, M.steel, -.16, .9, -.25); b(.3, .02, .2, M.steel, -.16, .785, -.2); b(1, .012, .02, M.rgb, -.16, .962, -.2); }
    b(.5, .012, .19, M.rgb, -.2, .781, .17); b(.48, .024, .17, M.dark, -.2, .792, .17); const kt = add(new THREE.PlaneGeometry(.46, .15), M.keys, -.2, .806, .17); kt.rotation.x = -Math.PI / 2;
    b(.3, .006, .26, M.dark, .27, .779, .17); const ms = add(new THREE.SphereGeometry(.035, 12, 8), M.steel, .27, .79, .17); ms.scale.set(.8, .6, 1.4);
    b(.24, .5, .5, M.dark, .73, 1.03, -.1); b(.2, .46, .004, M.steel, .73, 1.03, .152); for (const k of [-1, 0, 1]) add(new THREE.TorusGeometry(.058, .011, 6, 20), M.rgb, .73, 1.03 + k * .145, .16);
    PC_CHAIRS[K.chair || 'gamer']({ b, a: add, THREE, M });
    const hit = new THREE.Mesh(new THREE.BoxGeometry(1.8, 1.5, 1.5), new THREE.MeshBasicMaterial({ visible: false })); hit.position.set(0, .8, .35); p.add(hit); p.updateMatrixWorld(true);
    const seat = p.localToWorld(new THREE.Vector3(0, 0, .72)), face = p.localToWorld(new THREE.Vector3(0, 0, 0)); face.y = 0;
    hit.userData = { kind: 'chair', index: chairs.length, label: 'Use this computer' }; clickables.push(hit); pcs.push(chairs.length);
    chairs.push({ seat, yaw: Math.atan2(-(face.x - seat.x), -(face.z - seat.z)), table: face, hit, pc: true });
    p.getWorldPosition(world); collide(world.x, world.z, 1.95, .8, rotY + ry);
  };
  const kind = K.layout || 'walls'; for (const [x, z, ry] of LAYOUTS[kind]()) station(x, z, ry);
  if (kind === 'walls') B(8.7, .5, .03, M.glass, -1, 1.02, 0);
  if (kind === 'ring') { const q = g.localToWorld(new THREE.Vector3(0, 0, 0)); collide(q.x, q.z, 3.6, 3.6, rotY); }
  if (kind === 'cabins') for (const s of [1, -1]) for (let i = 1; i < 5; i++) { const q = g.localToWorld(new THREE.Vector3((i - 2.5) * 2.2 - .4, 0, s * 4.4)); B(.06, 1.55, 1.1, M.desk, (i - 2.5) * 2.2 - .4, .78, s * 4.4); collide(q.x, q.z, .06, 1, rotY); }
  dressRoom(SCENE, { THREE, g, B, M, w, d, H, animated, pbr, Q, t: tools(SCENE, { THREE, scene, collide, animated, Q }), A: (geo, m, x, y, z) => { const o = new THREE.Mesh(geo, m); o.position.set(x, y, z); if (geo.index) o.userData.fixed = true; g.add(o); return o; } });

  // ---- the smart door
  const door = new THREE.Group(); door.position.set(w / 2 + .12, 0, 0); g.add(door);
  const wings = [-1, 1].map((k) => {
    const wing = new THREE.Group(); door.add(wing);
    const pane = new THREE.Mesh(new THREE.PlaneGeometry(DOORW / 2, DOORH - .06), M.glass); pane.rotation.y = Math.PI / 2; pane.position.set(0, DOORH / 2, k * DOORW / 4); wing.add(pane);
    const bar = (bh, bd, y, z, m = M.frame) => { const o = new THREE.Mesh(new THREE.BoxGeometry(.05, bh, bd), m); o.position.set(0, y, z); wing.add(o); };
    bar(DOORH - .04, .05, DOORH / 2, k * .03); bar(DOORH - .04, .05, DOORH / 2, k * (DOORW / 2 - .03)); bar(.09, DOORW / 2, .05, k * DOORW / 4); bar(.06, DOORW / 2, DOORH - .05, k * DOORW / 4); bar(.5, .025, 1.1, k * .1, M.steel);
    return { wing, k };
  });
  const lamp = new THREE.MeshBasicMaterial({ color: 0xff5a5a }), sensor = new THREE.Mesh(new THREE.BoxGeometry(.06, .05, .5), lamp); sensor.position.set(w / 2 + pass + .24, DOORH + .06, 0); g.add(sensor);
  const sign = new THREE.Mesh(new THREE.PlaneGeometry(2.3, .38), new THREE.MeshBasicMaterial({ map: signTex('COMPUTER ROOM', '', 1024, 170, 104, K.sign) })); sign.position.set(w / 2 + pass + .27, DOORH + .33, 0); sign.rotation.y = Math.PI / 2; g.add(sign);
  const at = g.localToWorld(new THREE.Vector3(w / 2 + .12, 0, 0));
  pcDoor = { x: at.x, z: at.z, c: { x: cx, z: cz }, open: 0, said: false, inside: false };
  const c = Math.cos(rotY), sn = Math.sin(rotY), local = (x, z) => [(x - cx) * c - (z - cz) * sn, (x - cx) * sn + (z - cz) * c];
  const hall = bounds;
  pcDoor.has = (x, z) => { const [lx, lz] = local(x, z); return Math.abs(lx) < w / 2 && Math.abs(lz) < d / 2; };
  bounds = (x, z) => { if (hall(x, z)) return true; const [lx, lz] = local(x, z); return (Math.abs(lx) < w / 2 - .4 && Math.abs(lz) < d / 2 - .4) || (lx > w / 2 - .5 && lx < w / 2 + pass + 1.5 && Math.abs(lz) < DOORW / 2 - .28); };
  let last = 0; const hue = new THREE.Color();
  animated.push((t) => {
    const dt = Math.min(.1, Math.max(0, t - last)); last = t;
    M.rgb.color.copy(hue.setHSL((t * .07) % 1, 1, .58));
    const close = (q, r) => !!q && Math.hypot(q.x - pcDoor.x, q.z - pcDoor.z) < r;
    const want = MODE !== 'walk' || close(player, 3.2) || close(librarian && librarian.position, 2.4) || [...peers.values()].some((e) => close(e.g.position, 2.4)) ? 1 : 0;
    pcDoor.open += Math.max(-dt * 1.3, Math.min(dt * 2.2, want - pcDoor.open));
    const k = pcDoor.open * pcDoor.open * (3 - 2 * pcDoor.open); for (const o of wings) o.wing.position.z = o.k * k * (DOORW / 2 - .06);
    lamp.color.set(want ? 0x4ade80 : 0xff5a5a);
    if (MODE !== 'walk') return;
    const inside = pcDoor.has(player.x, player.z);
    if (inside && !pcDoor.inside) showLine('Computer Room – sit down at any free computer');
    pcDoor.inside = inside;
    // behind the closed door the hall is out of sight: do not draw its books
    const seen = !inside || pcDoor.open > .01; if (bookMeshes.length && bookMeshes[0].visible !== seen) bookMeshes.forEach((m) => { m.visible = seen; });
  });
  // computers other visitors are using are marked with the visitors below
}
function signTex(title, sub, W, H, size, [k0, k1, k2, edge] = ['#0b1f4a', '#0b5a78', '#3b1d8f', '#38e8ff']) {
  const c = document.createElement('canvas'); c.width = W; c.height = H; const g = c.getContext('2d'), b = g.createLinearGradient(0, 0, W, H); b.addColorStop(0, k0); b.addColorStop(.6, k1); b.addColorStop(1, k2); g.fillStyle = b; g.fillRect(0, 0, W, H);
  g.strokeStyle = edge; g.lineWidth = 8; g.strokeRect(8, 8, W - 16, H - 16); g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = '#eafcff'; g.font = `800 ${size}px system-ui, sans-serif`; g.fillText(title, W / 2, sub ? H * .42 : H / 2, W - 60);
  if (sub) { g.font = `500 ${Math.round(size * .5)}px system-ui, sans-serif`; g.fillStyle = edge; g.fillText(sub, W / 2, H * .66, W - 80); }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = Math.min(8, maxAniso); return t;
}
/** What the idle computers show; flat: for a straight screen, else for the inside of a curve. */
function screenTex(flat) {
  const c = document.createElement('canvas'); c.width = 1024; c.height = 464; const g = c.getContext('2d'), b = g.createLinearGradient(0, 0, 1024, 464); b.addColorStop(0, '#5b2bd1'); b.addColorStop(.5, '#1b2a6b'); b.addColorStop(1, '#0d8aa3'); g.fillStyle = b; g.fillRect(0, 0, 1024, 464);
  g.font = '44px system-ui'; g.textAlign = 'center'; g.textBaseline = 'middle'; ['#7c3aed', '#0e7490', '#be185d', '#b45309', '#15803d', '#1d4ed8', '#475569', '#9f1239'].forEach((k, i) => { const x = 60 + (i % 4) * 96, y = 62 + Math.floor(i / 4) * 104; g.fillStyle = k; g.beginPath(); g.roundRect(x - 33, y - 33, 66, 66, 16); g.fill(); g.fillStyle = '#fff'; g.beginPath(); g.arc(x, y, 13, 0, 7); g.fill(); });
  g.fillStyle = '#ffffffee'; g.font = '800 66px system-ui, sans-serif'; g.fillText('BookVerse PC', 720, 200); g.font = '400 32px system-ui, sans-serif'; g.fillStyle = '#d6f5ff'; g.fillText('Sit down to start', 720, 262); g.fillStyle = '#0b1022dd'; g.fillRect(0, 424, 1024, 40);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.wrapS = THREE.RepeatWrapping; if (!flat) { t.repeat.x = -1; t.offset.x = 1; } t.anisotropy = Math.min(8, maxAniso); return t; // seen from inside the curve
}
function keyTex() {
  const c = document.createElement('canvas'); c.width = 256; c.height = 84; const g = c.getContext('2d'); g.fillStyle = '#0a0c12'; g.fillRect(0, 0, 256, 84); g.fillStyle = '#2c3344';
  for (let r = 0; r < 5; r++) for (let i = 0; i < 16; i++) if (!(r === 4 && i > 3 && i < 10)) g.fillRect(5 + i * 15.5, 5 + r * 15.5, 12.5, 12.5); g.fillRect(67, 67, 90, 12.5);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}

/** The librarian, the reader, other visitors: a real person, or a robot when the admin chose robots. */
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
  if (HUMANS) attachPerson(g, isLib ? 'librarian' : opts.person || 'man_a', isLib ? ['idle', 'walk', 'wave'] : opts.clips || ['idle', 'walk', 'sit'], opts);
  else if (robotAsset) attachRig(g, opts.shell ?? 0xe8edf2, isLib ? 1.62 : 1.5);
  if (isLib) librarian = g;
  return g;
}
const people = []; // groups with a loaded person
let librarianReady = null; const librarianIn = new Promise((r) => { librarianReady = r; });
function attachPerson(g, name, clips, opts) {
  g.children.forEach((c) => { if (!(c.userData && c.userData.kind)) c.visible = false; }); // no robot body
  g.userData.want = name;
  room.then(() => addPerson(g, name, clips, { low: Q === 'low' })).then((r) => {
    if (g.userData.want !== name) { r.model.removeFromParent(); return; } // changed meanwhile
    g.userData.model = r.model;
    g.userData.person = r.p;
    g.userData.rig = { mixer: r.mixer, actions: r.actions, current: null };
    // the carried book lies in the right hand
    const hand = r.bones.Bip01_R_Hand, b = new THREE.Mesh(new THREE.BoxGeometry(24, 4, 17), new THREE.MeshStandardMaterial({ color: g.userData.book.material.color, roughness: .6 }));
    b.position.set(11, 4.5, 0); b.visible = g.userData.book.visible; b.castShadow = Q !== 'low'; hand.add(b); g.userData.book = b;
    people.push(g);
    play(g, g.userData.seated ? 'Sitting' : 'Idle', 0);
    if (opts.offset) r.mixer.setTime(opts.offset);
    if (g === librarian) librarianReady();
  }).catch(async () => { // people could not be loaded: show the robot instead of nobody
    robotAsset ||= await loadRobot(); if (robotAsset) attachRig(g, opts.shell ?? 0xe8edf2, 1.55); if (g === librarian) librarianReady();
  });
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
  if (g.userData.person && name !== 'Wave') { g.userData.person.nod = 1.25; return; } // people nod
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
  return [...(findWay(p.x, p.z, tx, tz) || []).slice(0, -1), { x: tx, z: tz }];
}
function robotGo(points, after, speed = 2.1) { job.path = points.slice(); job.after = after; 
  // a long way is walked briskly, so nobody waits long in the big hall
  let way = 0, q = librarian.position; for (const n of points) { way += Math.hypot(n.x - q.x, n.z - q.z); q = n; }
  job.speed = Math.min(speed, 2) + Math.min(1, Math.max(0, way - 6) * .08); pace(librarian, job.speed); }
/** Steps follow the speed, so feet do not slide. */
function pace(g, speed) { const a = HUMANS && g.userData.rig && g.userData.rig.actions.Walking; if (a) a.timeScale = .75 * speed; }
let fetching = false;
let attending = null; // chair index the librarian is looking after
function goHome() { attending = null; librarian.userData.book.visible = false; robotGo(robotRoute(home.x, home.z), () => { librarian.rotation.y = home.yaw; librarian.userData.book.visible = false; }); }
const faceTo = (x, z) => { librarian.rotation.y = Math.atan2(x - librarian.position.x, z - librarian.position.z); };
/** Where the librarian stands at the reader's table: beside it, in view, never in a bookcase. */
function besideReader(c) {
  const dx = -Math.sin(c.yaw), dz = -Math.cos(c.yaw), lx = -Math.cos(c.yaw), lz = Math.sin(c.yaw);
  const at = (k) => ({ x: c.table.x - dx * .15 + lx * 1.35 * k, z: c.table.z - dz * .15 + lz * 1.35 * k, side: k > 0 ? 'left' : 'right' });
  // never on somebody's chair: at round tables the free places are between the chairs
  const good = (p) => free(p.x, p.z) && !chairs.some((o) => o !== c && !o.pc && Math.hypot(o.seat.x - p.x, o.seat.z - p.z) < .62);
  const l = at(1), r = at(-1); if (good(l)) return l; if (good(r)) return r;
  for (const d of [1, 1.25, 1.5, 1.8, 2.2, 2.6]) for (const a of [1.5, -1.5, 1.2, -1.2, 1.9, -1.9, .8, -.8, 2.5, -2.5, 3.14]) {
    const w = c.yaw + a, p = { x: c.seat.x - Math.sin(w) * d, z: c.seat.z - Math.cos(w) * d, side: a > 0 ? 'left' : 'right' }; if (good(p)) return p;
  }
  return free(l.x, l.z) || !free(r.x, r.z) ? l : r;
}
/** The reader sat down: the librarian walks over, greets them, and the app starts the 5 steps. */
let calls = 0, waiting = null; // how often the librarian was called; a call that came while a book was being fetched
function attendReader(i, extra) {
  calls++;
  if (!librarian) { post({ type: 'sit', chair: i, side: 'left' }); return; }
  const c = chairs[i], to = besideReader(c), onWay = attending === i;
  attending = i;
  if (!onWay || job.path.length) say(extra ? 'I am coming back to your table.' : 'Please make yourself comfortable – I am coming!', 5000);
  const greet = () => {
    if (player.seated !== i) { if (attending === i) goHome(); return; }
    faceTo(player.x, player.z);
    if (!extra) { gesture(librarian, 'Wave'); say('Hello! Welcome to the library.', 5000); } else gesture(librarian, 'Yes');
    setTimeout(() => { if (player.seated === i && !fetching) post({ type: 'sit', chair: i, side: to.side, ...(extra || {}) }); }, extra ? 500 : 1100);
  };
  if (onWay && job.path.length) job.after = greet; // already walking here
  else if (onWay && Math.hypot(librarian.position.x - to.x, librarian.position.z - to.z) < .4) greet();
  else robotGo(robotRoute(to.x, to.z), greet, 2.6);
}
/** The reader picked chair i: set off at once, so nobody has to wait at the table. */
function headToChair(i) {
  if (!librarian || fetching) return;
  attending = i; const to = besideReader(chairs[i]);
  robotGo(robotRoute(to.x, to.z), () => faceTo(chairs[i].seat.x, chairs[i].seat.z), 2.6);
}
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
  chairs.forEach((c, i) => { if (c.taken || c.pc) return; const d = Math.hypot(c.seat.x - player.x, c.seat.z - player.z); if (d < bd) { bd = d; best = i; } });
  return best;
}
/** The reader asked for a book from shelf i: seat the reader, walk to the shelf, take the book
 *  and lay it on the reader's table. */
function fetchBook(i, colorHex, of) {
  if (!librarian) return;
  // the same subject stands in several bookcases of the hall: take the one nearest to the reader
  if (of > 0) { const c = player.seated !== null ? chairs[player.seated].seat : player; let bd = 1e9, b = i; shelfSpots.forEach((q, k) => { if (k % of !== i % of) return; const d = Math.hypot(q.x - c.x, q.z - c.z); if (d < bd) { bd = d; b = k; } }); i = b; }
  if (tableBook) tableBook.visible = false;
  // seat the reader at the nearest table first (quietly – they have already chosen a book)
  if (player.seated === null && chairs.length) {
    walkToChair(nearestChair(), true);
  }
  const spot = shelfSpots[i % Math.max(1, shelfSpots.length)] || { x: 0, z: 0 };
  if (colorHex) librarian.userData.book.material.color.set(colorHex);
  fetching = true;
  say('Certainly! I will bring it to your table.', 3500);
  showLine('The librarian is fetching your book…');
  robotGo(robotRoute(spot.x, spot.z), () => {
    librarian.userData.book.visible = true;
    gesture(librarian, 'Yes');
    setTimeout(() => {
      const c = player.seated !== null ? chairs[player.seated] : null;
      const to = c ? besideReader(c) : { x: player.x - Math.sin(player.yaw) * 1.1, z: player.z - Math.cos(player.yaw) * 1.1 };
      robotGo(robotRoute(to.x, to.z), () => {
        const c2 = player.seated !== null ? chairs[player.seated] : null;
        faceTo(player.x, player.z);
        librarian.userData.book.visible = false;
        if (c2) placeTableBook(c2, colorHex);
        say(c2 ? 'Here is your book. Happy reading!' : 'Here is your book!', 5000);
        gesture(librarian, 'ThumbsUp');
        setTimeout(() => {
          fetching = false; post({ type: 'fetched', index: i });
          const n = calls; setTimeout(() => { if (!fetching && calls === n) goHome(); }, 2500); // unless the reader called meanwhile
          if (waiting) { const w = waiting; waiting = null; if (player.seated !== null) attendReader(player.seated, w); }
        }, 1700);
      }, 2.6);
    }, 600);
  }, 2.6);
}
/** Walk the reader's books to the counter and pack them (the app shows the parcel). */
function packAtDesk() {
  if (!librarian) return;
  showLine('Bring them here – I will pack them for you.');
  robotGo(robotRoute(home.x, home.z), () => { librarian.rotation.y = home.yaw; gesture(librarian, 'Yes'); post({ type: 'atDesk' }); });
}
const home = { x: 0, z: 0, yaw: 0 };
const HINT = matchMedia('(pointer: coarse)').matches || P.get('touch') === '1' ? 'Joystick to walk · drag to look · button to sit or open' : 'Arrow keys to walk · Enter to sit or open · P for the computers · M for the menu';
if (MODE === 'walk') document.getElementById('hint').textContent = HINT;
function showLine(text) { const h = document.getElementById('hint'); h.textContent = text; clearTimeout(showLine.t); showLine.t = setTimeout(() => (h.textContent = HINT), 4000); }
// ---- speech bubble above the librarian
const bubble = document.getElementById('say');
let sayT = 0;
function say(text, ms = 4000) { if (!bubble || !librarian || MODE !== 'walk') return; bubble.textContent = String(text).slice(0, 160); bubble.dataset.on = '1'; clearTimeout(sayT); sayT = setTimeout(() => { bubble.dataset.on = ''; }, ms); }
const sayPos = new THREE.Vector3();
function placeBubble() {
  if (!bubble) return;
  sayPos.set(librarian.position.x, HUMANS ? 2.12 : 2.0, librarian.position.z).project(camera);
  const on = bubble.dataset.on === '1' && sayPos.z < 1 && Math.abs(sayPos.x) < 1.05;
  bubble.style.opacity = on ? '1' : '0';
  if (on) { const y = Math.max(56, bubble.offsetHeight + 10, (-sayPos.y * .5 + .5) * innerHeight), w = bubble.offsetWidth / 2 + 10; bubble.style.left = `${Math.max(w + (y < 110 ? 104 : 0), Math.min(innerWidth - w, (sayPos.x * .5 + .5) * innerWidth))}px`; bubble.style.top = `${y}px`; } // clear of the buttons at the top left
}
let lastRobotT = 0;
function robotTick(t) {
  const dt = Math.min(.1, Math.max(0, t - lastRobotT)); lastRobotT = t;
  if (!librarian) return;
  placeBubble();
  if (!job.path.length) return;
  const p = librarian.position, q = job.path[0];
  const dx = q.x - p.x, dz = q.z - p.z, d = Math.hypot(dx, dz);
  if (d < .08) { job.path.shift(); if (!job.path.length && job.after) { const a = job.after; job.after = null; a(); } return; }
  p.x += dx / d * Math.min(d, job.speed * dt); p.z += dz / d * Math.min(d, job.speed * dt);
  librarian.rotation.y = Math.atan2(dx, dz);
  if (!HUMANS) librarian.position.y = Math.abs(Math.sin(t * 9)) * .03;
}

let animated = []; // functions(t)
let start = { x: 0, z: 0, yaw: 0 };
let bounds = (x, z) => true;
const PANO_VIEWS = {
  station: [{ x: .2, z: 13.4, yaw: 0 }, { x: 0, z: -2.5, yaw: 0 }, { x: 6.4, z: 9.4, yaw: .9 }, { x: -22.9, z: 10.5, yaw: Math.PI / 2 }],
  dome: [{ x: 0, z: 14.5, yaw: 0 }, { x: 0, z: -7.6, yaw: Math.PI }, { x: 7.6, z: 0, yaw: Math.PI / 2 }, { x: 24.3, z: 0, yaw: -Math.PI / 2 }],
};
let views = []; // panorama viewpoints [{x,z,yaw}]

// ================================================================= SCENE: space station hall
function buildStation() {
  const W = 42, D = 34, H = 7.2; // x: -21..21, z: -17..17
  const floor = pbr('large_floor_tiles_02', 8, 6.5, { roughness: .28, metalness: 0, envMapIntensity: .9, color: 0xf4f4f2 });
  const wall = pbr('grey_plaster', 9, 2, { color: 0xffffff, metalness: 0, roughness: .9, emissive: 0x2a2e33, emissiveIntensity: .35 });
  const panel = pbr('metal_plate', 10, 1, { color: 0xdfe5ec, metalness: .1, roughness: .5 });
  const oak = pbr('oak_veneer_01', 1, 1, { color: 0xffffff, roughness: .55 });
  const metal = new THREE.MeshStandardMaterial({ color: 0x2a2f38, metalness: .9, roughness: .35 });
  const fabric = new THREE.MeshStandardMaterial({ color: 0x1f4e5f, roughness: .9 });
  const ceilMat = new THREE.MeshStandardMaterial({ color: 0xe9edf2, roughness: .6, metalness: .1 });

  const f = new THREE.Mesh(new THREE.PlaneGeometry(W, D), floor);
  f.rotation.x = -Math.PI / 2; f.receiveShadow = Q !== 'low'; scene.add(f);
  f.userData = { kind: 'floor' }; clickables.push(f);
  const c = new THREE.Mesh(new THREE.PlaneGeometry(W, D), ceilMat); c.rotation.x = Math.PI / 2; c.position.y = H; scene.add(c);
  // side + back walls
  box(.3, H, D, wall, W / 2, H / 2, 0);
  const DZ = 10.5, z0 = DZ - DOORW / 2, z1 = DZ + DOORW / 2; // the Computer Room's door in the left wall
  box(.3, H, z0 + D / 2, wall, -W / 2, H / 2, (z0 - D / 2) / 2); box(.3, H, D / 2 - z1, wall, -W / 2, H / 2, (z1 + D / 2) / 2); box(.3, H - DOORH, DOORW, wall, -W / 2, (H + DOORH) / 2, DZ);
  box(W, H, .3, wall, 0, H / 2, D / 2);
  // metal wainscot panels along the walls
  box(.34, 1.0, z0 + D / 2, panel, -W / 2, .5, (z0 - D / 2) / 2); box(.34, 1.0, D / 2 - z1, panel, -W / 2, .5, (z1 + D / 2) / 2); box(.34, 1.0, D, panel, W / 2, .5, 0); box(W, 1.0, .34, panel, 0, .5, D / 2);
  // panoramic window wall (front, z = -D/2): frame + mullions, open to space
  const frame = new THREE.MeshStandardMaterial({ color: 0x9aa4b2, metalness: .9, roughness: .25 });
  box(W, .6, .4, frame, 0, .3, -D / 2); box(W, .5, .4, frame, 0, H - .25, -D / 2);
  for (let i = 0; i <= 12; i++) box(.14, H, .3, frame, -W / 2 + i * (W / 12), H / 2, -D / 2);
  box(W, .06, .1, frame, 0, H * .62, -D / 2);
  const glass = new THREE.Mesh(new THREE.PlaneGeometry(W, H), new THREE.MeshPhysicalMaterial({ color: 0x9fd8ff, transparent: true, depthWrite: false, opacity: .08, roughness: 0, metalness: 0, envMapIntensity: 1.5 }));
  glass.position.set(0, H / 2, -D / 2 + .05); scene.add(glass);
  bounds = (x, z) => x > -W / 2 + .5 && x < W / 2 - .5 && z > -D / 2 + .6 && z < D / 2 - .5;

  // ceiling light strips + lights
  const strip = new THREE.MeshBasicMaterial({ color: 0xbfcad6 });
  for (const x of [-14, -5, 5, 14]) box(.25, .04, D - 2, strip, x, H - .03, 0, { cast: false, receive: false });
  const beam = new THREE.MeshStandardMaterial({ color: 0xb9c2cd, roughness: .85, metalness: 0, envMapIntensity: .5 });
  for (let i = 1; i < 6; i++) box(W, .3, .22, beam, 0, H - .15, -D / 2 + i * D / 6, { cast: false });
  // ring lamps over the walk to the window
  for (const z of [-9, -1, 7]) {
    const r = new THREE.Mesh(new THREE.TorusGeometry(1.5, .05, 8, 64), new THREE.MeshBasicMaterial({ color: 0xffe3b8 })); r.rotation.x = Math.PI / 2; r.position.set(0, 5.1, z); scene.add(r);
    for (const a of [0, 2.094, 4.189]) box(.015, H - 5.1, .015, metal, Math.sin(a) * 1.5, (H + 5.1) / 2, z + Math.cos(a) * 1.5, { cast: false });
  }
  scene.add(new THREE.HemisphereLight(0xdbe8ff, 0x3a3f4a, .55));
  const key = new THREE.DirectionalLight(0xbcd2ff, 1.2); // starlight through the window
  key.position.set(-9, 14, -26); key.target.position.set(0, 0, 2);
  key.castShadow = Q !== 'low'; key.shadow.mapSize.set(2048, 2048);
  Object.assign(key.shadow.camera, { left: -36, right: 24, top: 18, bottom: -18, near: 1, far: 70 }); key.shadow.bias = -0.0004; key.shadow.normalBias = .02;
  scene.add(key, key.target);
  if (Q !== 'low') for (const x of [-12, 12]) { const s = new THREE.SpotLight(0xf3f7ff, 95, 26, 1.12, .7, 1.6); s.position.set(x, H - .2, 0); s.target.position.set(x, 0, 0); s.castShadow = Q === 'high'; s.shadow.mapSize.set(1024, 1024); scene.add(s, s.target); }
  if (Q === 'low') scene.add(new THREE.AmbientLight(0xffffff, .5));

  // warm light of the reading area
  if (Q !== 'low') for (const z of [-8, 3]) { const l = new THREE.PointLight(0xffd9a0, 11, 15, 1.6); l.position.set(0, 3.4, z); scene.add(l); }

  // bookcases: all along the side walls and the back wall, and rows of double-sided ones
  for (let k = -5; k <= 5; k++) {
    if (k !== 3 && k !== 4) bookcase(2.9, 2.6, .38, oak, -W / 2 + .45, k * 3, Math.PI / 2);
    bookcase(2.9, 2.6, .38, oak, W / 2 - .45, k * 3, -Math.PI / 2);
  }
  for (const x of [-16, -13, -10, -7, 7, 10, 13, 16]) bookcase(2.9, 2.6, .38, oak, x, D / 2 - .45, Math.PI);
  for (const x of [-15.6, -11.9, -8.2, 8.2, 11.9, 15.6]) for (const z of [-10.4, -2.4, 5.6]) bookcase(5.6, 2.2, .7, oak, x, z, Math.PI / 2, true);
  // the gallery: a second floor of books above the side walls
  const GY = 3.25, GX = W / 2 - 3.5;
  for (const s of [-1, 1]) {
    box(3.5, .16, D - 1, panel, s * (W / 2 - 1.75), GY - .08, 0);
    box(.1, .3, D - 1, frame, s * GX, GY - .1, 0);
    box(.06, .06, D - 1, lampMat.brass, s * GX, GY + 1.05, 0, { cast: false });
    for (let k = -6; k <= 6; k++) box(.04, 1.05, .04, frame, s * GX, GY + .52, k * 2.7, { cast: false });
    const rail = new THREE.Mesh(new THREE.PlaneGeometry(D - 1, .9), glass.material); rail.position.set(s * GX, GY + .55, 0); rail.rotation.y = s * -Math.PI / 2; scene.add(rail);
    for (const z of [-14.4, -6.4, 1.6, 7.7, 15.4]) { box(.26, GY, .26, frame, s * GX, GY / 2, z); collide(s * GX, z, .3, .3); }
    for (let k = -5; k <= 5; k++) bookcase(2.9, 2.6, .38, oak, s * (W / 2 - .45), k * 3, s * -Math.PI / 2, false, GY);
  }
  // reading area: six rows of long tables on both sides of the walk to the window
  for (const z of [7, 3.2, -.6, -4.4, -8.2, -12]) for (const x of [-3.3, 3.3]) readingTable(x, z, 0, oak, fabric, metal);
  // librarian desk near the entrance
  box(2.2, 1.05, .8, new THREE.MeshStandardMaterial({ color: 0xdfe5ec, metalness: .4, roughness: .3 }), 3.4, .525, 11.4);
  collide(3.4, 11.4, 2.3, .9);
  const holo = new THREE.Mesh(new THREE.PlaneGeometry(1.1, .65), new THREE.MeshBasicMaterial({ color: 0x5eead4, transparent: true, opacity: .55, side: THREE.DoubleSide, blending: THREE.AdditiveBlending }));
  holo.position.set(3.4, 1.55, 11.5); scene.add(holo);
  animated.push((t) => { holo.material.opacity = .45 + .15 * Math.sin(t * 3); });
  const bot = robotLibrarian(3.2, 10.6, 0, 0x5eead4);
  Object.assign(home, { x: 3.2, z: 10.6, yaw: 0 });
  animated.push((t) => { if (!job.path.length) bot.userData.head.rotation.y = Math.sin(t * .6) * .5; });

  // outside: big planet + moon
  const planet = makePlanet(34, new THREE.Vector3(18, -6, -120), 0x1a4d8f, 0x3f7d3a);
  const moon = makePlanet(6, new THREE.Vector3(-40, 22, -160), 0x777777, 0x999999);
  animated.push((t) => { planet.userData.mat.uniforms.uTime.value = t; moon.userData.mat.uniforms.uTime.value = t * .5; });
  pcRoom({ cx: -W / 2 - .15 - 6, cz: DZ, rotY: 0, pass: .3 });
  // a line of light on the floor and a sign show the way
  const guide = new THREE.MeshBasicMaterial({ color: 0x38e8ff }); box(17.4, .012, .07, guide, -11.7, .008, DZ, { cast: false, receive: false });
  wayTo('‹  Computer Room', -3.6, 11.6, .12);
  start = { x: .2, z: 14.2, yaw: .02 };
  views = PANO_VIEWS.station;
}

/** A standing sign. */
function wayTo(text, x, z, rotY) {
  const g = new THREE.Group(); g.position.set(x, 0, z); g.rotation.y = rotY; scene.add(g); const dark = new THREE.MeshStandardMaterial({ color: 0x1b2230, metalness: .7, roughness: .35 });
  box(1.5, .5, .06, dark, 0, 1.45, 0, { parent: g }); box(.07, 1.25, .05, dark, 0, .62, 0, { parent: g }); box(.6, .04, .4, dark, 0, .02, 0, { parent: g });
  const m = new THREE.Mesh(new THREE.PlaneGeometry(1.44, .44), new THREE.MeshBasicMaterial({ map: signTex(text, '', 720, 220, 88, (PC_LOOK[SCENE] || {}).sign) })); m.position.set(0, 1.45, .035); g.add(m); collide(x, z, .7, .5, rotY);
}

// ================================================================= SCENE: glass dome observatory
function buildDome() {
  const R = 22;
  const floor = pbr('large_floor_tiles_02', 14, 14, { roughness: .35, color: 0xd8dde3, envMapIntensity: .9 });
  const plaster = pbr('grey_plaster', 12, 1, { color: 0xbfc6cf, roughness: .8 });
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
  const wallRing = new THREE.Mesh(new THREE.CylinderGeometry(R, R, 1.3, 128, 1, true, Math.PI / 2 + .062, Math.PI * 2 - .124), plaster); // open where the Computer Room begins
  wallRing.material.side = THREE.DoubleSide; wallRing.position.y = .65; wallRing.receiveShadow = true; scene.add(wallRing);
  // glass dome + ribs
  const dome = new THREE.Mesh(new THREE.SphereGeometry(R, 96, 48, 0, Math.PI * 2, 0, Math.PI / 2), new THREE.MeshPhysicalMaterial({ color: 0xbfe6ff, transparent: true, depthWrite: false, opacity: .07, roughness: 0, metalness: 0, side: THREE.DoubleSide, envMapIntensity: 2 }));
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
  moonLight.position.set(14, 32, -12); moonLight.castShadow = Q !== 'low';
  moonLight.shadow.mapSize.set(2048, 2048);
  Object.assign(moonLight.shadow.camera, { left: -36, right: 36, top: 30, bottom: -30, near: 1, far: 90 }); moonLight.shadow.bias = -0.0004; moonLight.shadow.normalBias = .02;
  scene.add(moonLight);
  if (Q === 'low') scene.add(new THREE.AmbientLight(0xffffff, .45));

  // ring of curved bookcases (short straight units around the circle), with 4 entrances
  const units = 44, rr = R - 1.15;
  for (let i = 0; i < units; i++) {
    const a = (i / units) * Math.PI * 2;
    if (i % 11 === 0) continue; // walkways
    const x = Math.sin(a) * rr, z = Math.cos(a) * rr;
    bookcase(2 * Math.PI * rr / units - .1, 3.2, .45, dark, x, z, a + Math.PI);
  }
  // low double-sided cases like the spokes of a wheel
  for (let i = 0; i < 16; i++) {
    const a = (i / 16) * Math.PI * 2 + Math.PI / 16;
    bookcase(4, 1.5, .6, dark, Math.sin(a) * 15.2, Math.cos(a) * 15.2, a + Math.PI / 2, true);
  }
  // long reading tables in two circles around the centre
  for (let i = 0; i < 4; i++) { const a = (i / 4) * Math.PI * 2; readingTable(Math.sin(a) * 5.3, Math.cos(a) * 5.3, a + Math.PI / 2, dark, fabric, metal); }
  for (let i = 0; i < 8; i++) { const a = ((i + .5) / 8) * Math.PI * 2; readingTable(Math.sin(a) * 10, Math.cos(a) * 10, a + Math.PI / 2, dark, fabric, metal); }
  if (Q !== 'low') for (let i = 0; i < 2; i++) { const a = i * Math.PI + .39; const l = new THREE.PointLight(0xffd9a0, 9, 16, 1.6); l.position.set(Math.sin(a) * 8, 2.8, Math.cos(a) * 8); scene.add(l); }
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
  galaxy.position.y = 3.6; galaxy.rotation.x = .35; scene.add(galaxy);
  const core = new THREE.Mesh(new THREE.SphereGeometry(.06, 24, 16), new THREE.MeshBasicMaterial({ color: 0xffe2b0 })); core.position.y = 3.6; scene.add(core);
  animated.push((t) => { galaxy.rotation.y = t * .15; });
  const bot = robotLibrarian(0, 2.2, 0, 0x67e8f9);
  Object.assign(home, { x: 0, z: 2.2, yaw: 0 });
  animated.push((t) => { if (!job.path.length) bot.userData.head.rotation.y = Math.sin(t * .5) * .6; });
  const ringed = makePlanet(14, new THREE.Vector3(-90, 55, -130), 0x9c7a4a, 0xbfa77c);
  const rings = new THREE.Mesh(new THREE.RingGeometry(18, 28, 128), new THREE.MeshBasicMaterial({ color: 0x9c8e74, transparent: true, opacity: .35, side: THREE.DoubleSide }));
  rings.position.copy(ringed.position); rings.rotation.set(1.2, .3, 0); scene.add(rings); skyBodies.push(rings);
  animated.push((t) => { ringed.userData.mat.uniforms.uTime.value = t; });
  pcRoom({ cx: R + .5 + 6, cz: 0, rotY: Math.PI, pass: 1.6 });
  const guide = new THREE.MeshBasicMaterial({ color: 0x38e8ff }); box(12.6, .012, .07, guide, 14.2, .008, 0, { cast: false, receive: false });
  wayTo('Computer Room  ›', 1.8, 11.4, -.12);
  start = { x: 0, z: 16.5, yaw: 0 };
  views = PANO_VIEWS.dome;
}

const hallKit = { THREE, scene, box, collide, animated, Q, LITE, T, pbr, bookcase, seatAt, lampMat, clickables, pcRoom, wayTo, merge: (l) => mergeGeometries(l.map((g) => (g.index ? g.toNonIndexed() : g)), false),
  setBounds: (f) => { bounds = f; },
  planet: (...a) => makePlanet(...a),
  librarian(x, z, yaw) { const bot = robotLibrarian(x, z, yaw, 0x5eead4); Object.assign(home, { x, z, yaw }); animated.push((t) => { if (!job.path.length) bot.userData.head.rotation.y = Math.sin(t * .6) * .5; }); } };
let HALL = null; // what a bookstore library tells about its building: start, roof, height…
if (MODE === 'pano') views = PANO_VIEWS[SCENE] || PANO_VIEWS.station;
else { if (OWN) { HALL = buildHall(SCENE, hallKit); start = HALL.start; } else (DOME ? buildDome : buildStation)(); finishBooks(); }
// one draw call per material for all fixed furniture and walls, instead of one per plank
(function mergeFixed() {
  const byMat = new Map(); scene.updateMatrixWorld(true);
  scene.traverse((o) => { if (o.isMesh && o.userData.fixed && !Array.isArray(o.material) && !clickables.includes(o) && !o.children.length) { const k = o.material.uuid + o.castShadow + o.receiveShadow; (byMat.get(k) || byMat.set(k, []).get(k)).push(o); } });
  for (const list of byMat.values()) {
    if (list.length < 2) continue;
    const g = mergeGeometries(list.map((o) => o.geometry.clone().applyMatrix4(o.matrixWorld)), false); if (!g) continue;
    const m = new THREE.Mesh(g, list[0].material); m.castShadow = list[0].castShadow; m.receiveShadow = list[0].receiveShadow; scene.add(m);
    list.forEach((o) => { o.removeFromParent(); o.geometry.dispose(); });
  }
})();
animated.push(robotTick);
// floating dust in the light
if (Q !== 'low') {
  const m = 1800, p = new Float32Array(m * 3);
  for (let i = 0; i < m; i++) { p[i * 3] = (Math.random() - .5) * 38; p[i * 3 + 1] = Math.random() * 5.5; p[i * 3 + 2] = (Math.random() - .5) * 32; }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(p, 3));
  const dust = new THREE.Points(g, new THREE.PointsMaterial({ size: .012, color: 0xfff6e0, transparent: true, opacity: .35, depthWrite: false }));
  scene.add(dust);
  animated.push((t) => { dust.position.y = Math.sin(t * .2) * .1; dust.rotation.y = t * .01; });
}

// ---------------------------------------------------------------- people already reading at the tables
/** An open book on the table in front of chair [c]; pages turn now and then. */
function openBook(c, cover) {
  const g = new THREE.Group(), dx = c.table.x - c.seat.x, dz = c.table.z - c.seat.z, d = Math.hypot(dx, dz) || 1;
  g.position.set(c.seat.x + dx / d * .47, .787, c.seat.z + dz / d * .47); g.rotation.y = Math.atan2(-dx, -dz); scene.add(g);
  const paper = new THREE.MeshStandardMaterial({ color: 0xf6efdd, roughness: .95, side: THREE.DoubleSide }), ink = new THREE.MeshStandardMaterial({ map: inkTex(), roughness: .95 });
  box(.33, .008, .235, new THREE.MeshStandardMaterial({ color: cover, roughness: .6 }), 0, .004, 0, { parent: g });
  for (const s of [-1, 1]) {
    const b = box(.155, .016, .22, [paper, paper, ink, paper, paper, paper], s * .079, .015, 0, { parent: g }); b.rotation.z = -s * .05;
  }
  const leaf = new THREE.Group(); leaf.position.y = .024; g.add(leaf);
  const l = new THREE.Mesh(new THREE.PlaneGeometry(.152, .215), paper); l.rotation.x = -Math.PI / 2; l.position.x = .077; leaf.add(l); leaf.visible = false;
  let next = 4 + Math.random() * 14, t0 = -1;
  animated.push((t) => {
    if (t0 < 0 && t > next) { t0 = t; leaf.visible = true; }
    if (t0 >= 0) { const k = (t - t0) / 1.1; if (k >= 1) { t0 = -1; next = t + 9 + Math.random() * 16; leaf.visible = false; } else leaf.rotation.z = Math.PI * (k * k * (3 - 2 * k)); }
  });
}
let inkT = null;
function inkTex() {
  if (inkT) return inkT;
  const c = document.createElement('canvas'); c.width = 128; c.height = 180; const g = c.getContext('2d'); g.fillStyle = '#f6efdd'; g.fillRect(0, 0, 128, 180); g.fillStyle = '#6b6457';
  for (let y = 18; y < 166; y += 7) g.fillRect(14, y, (y % 35 === 4 ? 60 : 92) + (y * 7) % 9, 2);
  inkT = new THREE.CanvasTexture(c); inkT.colorSpace = THREE.SRGBColorSpace; inkT.anisotropy = 4; return inkT;
}
// visitors wait until the app around the library is running (its first message), so its menu comes up quickly
let hostHere = null; const hostIn = new Promise((r) => { hostHere = r; setTimeout(() => { r(); hostHere = null; }, 9000); });
if (MODE !== 'pano') {
  // spread over the hall, some next to each other; the first rows stay free for the reader
  const seats = (OWN ? [6, 11, 17, 22, 30, 35, 41, 19] : DOME ? [5, 9, 18, 24, 31, 38, 21, 44] : [10, 13, 8, 23, 28, 31, 37, 46]).slice(0, LITE ? 5 : 8);
  const names = ['kurta', 'woman', 'hijab', 'man_b', 'man_a'].filter((n) => n !== myPerson), who = [...names, ...names.slice().reverse(), ...names];
  if (!LITE) seats.push(pcs[3], pcs[8]);
  seats.forEach((i, n) => {
    const c = chairs[i]; if (!c) return;
    c.taken = true; c.hit.userData.label = c.pc ? 'Someone is using this computer' : 'Someone is reading here';
    if (!c.pc) openBook(c, [0x7b1f2b, 0x1f3a5f, 0x243b2a, 0x6d2e46][n % 4]);
    // the library and the librarian come first; visitors walk into view a moment later
    const add = () => { const g = robotLibrarian(c.seat.x, c.seat.z, c.yaw + Math.PI, 0x5eead4, { reader: true, shell: [0x8d6e63, 0x43a047, 0xd81b60, 0x00acc1][n % 4], person: who[n], clips: ['sit'], offset: 1.7 + n * 1.45 }); g.userData.seated = true; g.userData.reading = !c.pc; if (!HUMANS) g.scale.setScalar(.92); };
    HUMANS ? Promise.all([librarianIn, hostIn]).then(() => setTimeout(add, 300 + n * 350)) : add();
  });
}

// ---------------------------------------------------------------- reading environments
// The reader's chosen environment changes the whole library: sky, light, weather and particles.
// out = weather beyond the glass, inn = gentle particles in the room.
const ENV = {
  space: { mix: 0, exp: 1, hemi: 0xffffff, lamp: 0x7dd3fc, li: 0 },
  rainy_cafe: { sc: 4.2, top: 0x222c38, bot: 0x5d6b7a, mix: .95, exp: .9, hemi: 0xffd7ad, lamp: 0xffa95a, li: 14, out: 'rain', oc: 0xa9c4dd },
  forest: { sc: 2, top: 0x4f9fd8, bot: 0xd6e8dc, mix: 1, exp: 1.02, hemi: 0xd4f5c0, lamp: 0xd9f99d, li: 7, inn: 'leaf', ic: 0x8fbf4d },
  beach: { sc: 1, top: 0x1f7fcf, bot: 0xffdca6, mix: 1, exp: 1.12, hemi: 0xfff0d2, lamp: 0xffe2a8, li: 9, inn: 'mote', ic: 0xfff3c4 },
  royal: { sc: 6, top: 0x4a4f94, bot: 0xf2b48c, mix: .95, exp: 1, hemi: 0xffdfae, lamp: 0xffc46b, li: 16, inn: 'mote', ic: 0xffd98a },
  mountain_cabin: { sc: 3, top: 0x0c1836, bot: 0x3d5080, mix: .85, exp: .92, hemi: 0xffcf9e, lamp: 0xff7a2f, li: 24, flick: 1, out: 'snow', oc: 0xffffff },
  japanese_garden: { sc: 5, top: 0x7fb4dc, bot: 0xffcadb, mix: 1, exp: 1.05, hemi: 0xffe6ee, lamp: 0xffc2d6, li: 8, inn: 'petal', ic: 0xffa9c6 },
  cyberpunk: { sc: 4, top: 0x0d0322, bot: 0x5a1068, mix: .9, exp: .88, hemi: 0xc4a4ff, lamp: 0xff2fd0, lamp2: 0x22e0ff, li: 26, out: 'rain', oc: 0x66e6ff },
  ancient: { sc: 7, top: 0x0d0a10, bot: 0x6b3a1c, mix: .72, exp: 1.05, hemi: 0xffc78a, lamp: 0xff9a3c, li: 22, flick: 1, inn: 'mote', ic: 0xffb866 },
  steam: { sc: 4.2, top: 0x2a1d14, bot: 0xb0703a, mix: .92, exp: .92, hemi: 0xffdcae, lamp: 0xffa742, li: 20, flick: 1, inn: 'mote', ic: 0xffc77a },
  ice: { sc: 3, top: 0x12305a, bot: 0x8fc4e8, mix: .92, exp: 1, hemi: 0xeaf7ff, lamp: 0x9fdcff, li: 12, out: 'snow', oc: 0xffffff, inn: 'snow', ic: 0xffffff },
  desert: { sc: 7, top: 0x2f79c4, bot: 0xffd59a, mix: 1, exp: 1.05, hemi: 0xffecd0, lamp: 0xffd9a0, li: 8, inn: 'mote', ic: 0xffe2b0 },
  undersea: { sc: 8, top: 0x1b9fc0, bot: 0x04344e, mix: 1, exp: 1, hemi: 0xb8f1ff, lamp: 0x6fe3ff, li: 12, inn: 'mote', ic: 0xc9f7ff },
  personal_room: { sc: 4.2, top: 0x151a26, bot: 0x39405a, mix: .8, exp: .95, hemi: 0xffe2bd, lamp: 0xffd08a, li: 14 },
};
let envNow = 'space', envFrom = null, envTo = null, envK = 1, envBits = [];
const hemis = []; scene.traverse((o) => { if (o.isHemisphereLight) hemis.push({ l: o, c: o.color.clone() }); });
const suns = []; scene.traverse((o) => { if (o.isDirectionalLight) suns.push({ l: o, c: o.color.clone() }); });
const baseExp = renderer.toneMappingExposure;
// created dark up front so choosing an environment never recompiles the scene's materials
// (every theme starts in its own surroundings, see the end of this block)
const envLamps = MODE === 'walk' ? (HALL ? HALL.lamps : DOME ? [[0, 5, 8], [0, 5, -8]] : [[0, 4.6, 6], [0, 4.6, -8]]).map((q) => { const l = new THREE.PointLight(0xffffff, 0, 30, 1.4); l.position.set(...q); scene.add(l); return l; }) : [];
function weather(kind, color, outside) {
  const rain = kind === 'rain', heavy = Q === 'low' ? .35 : Q === 'med' ? .7 : 1;
  const n = Math.round((outside ? (rain ? 5200 : 3200) : 950) * heavy);
  const per = rain ? 2 : 1, pos = new Float32Array(n * per * 3), aux = new Float32Array(n * per * 2);
  const dome = DOME, H = outside ? (dome ? 32 : HALL ? 18 : 16) : HALL ? HALL.height : dome ? 10 : 6.8, [ax, az, bx, bz] = HALL ? HALL.area : [0, 0, 0, 0], inn = HALL && (HALL.inside || HALL.roof);
  for (let i = 0; i < n; i++) {
    let x, z;
    if (HALL) { // around the building (and into an open courtyard), or under its roof
      let k = 0; const m = outside ? 16 : 0; do { x = ax - m + Math.random() * (bx - ax + m * 2); z = az - m + Math.random() * (bz - az + m * 2); } while (++k < 40 && (outside ? HALL.roof(x, z) || [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([u, v]) => HALL.roof(x + u, z + v)) : !inn(x, z)));
    } else if (outside && dome) { const a = Math.random() * 6.283, r = 3 + Math.random() * 38; x = Math.sin(a) * r; z = Math.cos(a) * r; }
    else if (outside) { x = (Math.random() - .5) * 62; z = -17.8 - Math.random() * 18; }
    else if (dome) { const a = Math.random() * 6.283, r = Math.sqrt(Math.random()) * 18; x = Math.sin(a) * r; z = Math.cos(a) * r; }
    else { x = (Math.random() - .5) * 38; z = (Math.random() - .5) * 32; }
    const y = Math.random() * H, sd = Math.random();
    for (let k = 0; k < per; k++) { const j = i * per + k; pos.set([x, y, z], j * 3); aux.set([sd, k], j * 2); }
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('aux', new THREE.BufferAttribute(aux, 2));
  const speed = { rain: 13, snow: 1.1, leaf: .55, petal: .5, mote: -.07 }[kind], sway = { rain: 0, snow: .5, leaf: .7, petal: .8, mote: .35 }[kind], size = { rain: 1, snow: 70, leaf: 95, petal: 85, mote: 26 }[kind];
  const mat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: kind === 'mote' || rain ? THREE.AdditiveBlending : THREE.NormalBlending,
    uniforms: { uT: { value: 0 }, uC: { value: new THREE.Color(color) }, uA: { value: 0 }, uPx: { value: renderer.getPixelRatio() * innerHeight / 900 } },
    vertexShader: `attribute vec2 aux; uniform float uT; uniform float uPx; varying float vS;
      void main(){ vS = aux.x; vec3 p = position; float sp = ${speed.toFixed(2)} * (.7 + .6*aux.x);
        p.y = mod(p.y - uT*sp, ${H.toFixed(1)}) ${rain ? '+ aux.y*.8' : ''} ${outside && !dome && !HALL ? '- 4.' : ''};
        p.x += sin(uT*(.5+aux.x) + aux.x*40.) * ${sway.toFixed(2)}; p.z += cos(uT*(.4+aux.x) + aux.x*70.) * ${sway.toFixed(2)};
        gl_Position = projectionMatrix * modelViewMatrix * vec4(p, 1.);
        ${outside && dome ? 'if (length(vec3(p.x, p.y - 1.3, p.z)) < 22.3) gl_Position = vec4(2., 2., 2., 1.);' : ''}
        ${rain ? '' : `gl_PointSize = clamp(${size.toFixed(1)} * uPx * (.6+.8*aux.x) / max(gl_Position.w, .6), 1.5, 26.);`} }`,
    fragmentShader: `uniform vec3 uC; uniform float uA; uniform float uT; varying float vS;
      void main(){ ${rain ? 'gl_FragColor = vec4(uC, uA*.6);' : kind === 'leaf' || kind === 'petal'
        ? 'float a = uT*(1.+vS) + vS*30.; vec2 q = gl_PointCoord - .5; q = vec2(q.x*cos(a)-q.y*sin(a), q.x*sin(a)+q.y*cos(a)); float d = length(q*vec2(1., 2.1)); if (d > .46) discard; gl_FragColor = vec4(uC*(.75+.5*vS), uA*.95);'
        : `float d = length(gl_PointCoord - .5); gl_FragColor = vec4(uC, uA * smoothstep(.5, .1, d) * ${kind === 'mote' ? '(.35 + .35*sin(uT*1.5 + vS*50.))' : '.9'});`} }`,
  });
  const o = rain ? new THREE.LineSegments(g, mat) : new THREE.Points(g, mat);
  o.frustumCulled = false; o.renderOrder = 3; o.userData.t0 = Math.random() * 100; scene.add(o); return o;
}
function setEnvironment(id) {
  const e = ENV[id]; if (!e || MODE !== 'walk' || id === envNow) return;
  const u = skyMat.uniforms;
  envFrom = { top: u.uTop.value.clone(), bot: u.uBot.value.clone(), mix: u.uMix.value, exp: renderer.toneMappingExposure, hemi: hemis.map((h) => h.l.color.clone()), sun: suns.map((h) => h.l.color.clone()), sc: u.uScape.value, rise: u.uRise.value, li: envLamps.map((l) => l.userData.i || 0), lc: envLamps.map((l) => l.color.clone()) };
  if (u.uMix.value < .02 && e.top !== undefined) { envFrom.top.set(e.top); envFrom.bot.set(e.bot); }
  envNow = id; envTo = e; envK = 0;
  envBits.forEach((b) => { b.userData.dying = true; });
  if (e.out) envBits.push(weather(e.out, e.oc, true));
  if (e.inn) envBits.push(weather(e.inn, e.ic, false));
}
if (T.env) { setEnvironment(T.env); envK = .995; } // the library's own weather and view, until the reader chooses another
let envLast = 0;
animated.push((t) => {
  const dt = Math.min(.1, Math.max(0, t - envLast)); envLast = t;
  if (envTo && envK < 1) {
    envK = Math.min(1, envK + dt / 2.6); const k = envK * envK * (3 - 2 * envK), u = skyMat.uniforms, e = envTo, c = new THREE.Color();
    if (e.top !== undefined) { u.uTop.value.copy(envFrom.top).lerp(c.set(e.top), k); u.uBot.value.copy(envFrom.bot).lerp(c.set(e.bot), k); }
    u.uMix.value = envFrom.mix + (e.mix - envFrom.mix) * k;
    renderer.toneMappingExposure = envFrom.exp + (baseExp * e.exp - envFrom.exp) * k;
    hemis.forEach((h, i) => { h.l.color.copy(envFrom.hemi[i]).lerp(e.mix ? c.set(e.hemi) : c.copy(h.c), k); });
    suns.forEach((h, i) => { h.l.color.copy(envFrom.sun[i]).lerp(e.mix ? c.set(e.hemi) : c.copy(h.c), k); });
    // the old scenery sinks, then the new one rises
    const rise = envFrom.rise * Math.max(0, 1 - k * 2.5);
    if (envFrom.sc && rise > 0) { u.uScape.value = envFrom.sc; u.uRise.value = rise; } else { u.uScape.value = e.sc || 0; u.uRise.value = e.sc ? (envFrom.rise > 0 ? Math.max(0, (k - .4) / .6) : k) : 0; }
    envLamps.forEach((l, i) => { l.color.copy(envFrom.lc[i]).lerp(c.set(i && e.lamp2 ? e.lamp2 : e.lamp), k); l.userData.i = envFrom.li[i] + (e.li - envFrom.li[i]) * k; });
    skyBodies.forEach((b) => { b.visible = u.uMix.value < .45; });
  }
  envLamps.forEach((l, i) => { l.intensity = (l.userData.i || 0) * (envTo && envTo.flick ? .82 + .12 * Math.sin(t * 9 + i * 2) + .08 * Math.sin(t * 23 + i) : 1); });
  for (let i = envBits.length - 1; i >= 0; i--) {
    const b = envBits[i], u = b.material.uniforms; u.uT.value = t + b.userData.t0;
    u.uA.value = Math.max(0, Math.min(1, u.uA.value + (b.userData.dying ? -dt : dt) / 1.8));
    if (b.userData.dying && u.uA.value <= 0) { scene.remove(b); b.geometry.dispose(); b.material.dispose(); envBits.splice(i, 1); }
  }
});

// ---------------------------------------------------------------- post-processing
let composer = null;
function setupComposer() {
  composer = null;
  if (Q === 'low') return;
  composer = new EffectComposer(renderer);
  composer.addPass(new RenderPass(scene, camera));
  composer.addPass(new UnrealBloomPass(new THREE.Vector2(innerWidth, innerHeight), DOME ? .42 : .28, .5, 1.25));
  composer.addPass(new OutputPass());
}
setupComposer();

// ---------------------------------------------------------------- player / camera
const player = { x: start.x, z: start.z, yaw: start.yaw, pitch: start.pitch ?? -0.04, eye: 1.62, seated: null, target: null, after: null };
const keys = new Set();
let paused = false; // another page covers the library
// ---- the reader's own robot (third-person) and other readers in this library
const PALETTE = [0x6c4cf5, 0xe53935, 0x43a047, 0xfb8c00, 0x00acc1, 0x8d6e63, 0xf5f5f5, 0xd81b60];
const myColor = PALETTE[Math.max(0, Math.min(7, parseInt(P.get('color') || '0', 10) || 0))];
const me = MODE === 'walk' ? robotLibrarian(player.x, player.z, player.yaw + Math.PI, 0x5eead4, { reader: true, shell: myColor, person: myPerson }) : null;
if (me && !HUMANS) me.scale.setScalar(.92);
/** The app tells us which person this reader is (from their avatar) once it has loaded. */
function setMe(name) {
  if (!me || !HUMANS || !PEOPLE.includes(name) || name === me.userData.want) return;
  if (me.userData.model) { me.userData.model.removeFromParent(); const i = people.indexOf(me); if (i >= 0) people.splice(i, 1); }
  me.userData.person = me.userData.rig = null; attachPerson(me, name, ['idle', 'walk', 'sit'], {});
}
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
    if (!e) { const g = robotLibrarian(p.x, p.z, 0, 0x5eead4, { reader: true, shell: PALETTE[(p.color | 0) % 8], person: PEOPLE[(p.color | 0) % PEOPLE.length], clips: ['idle', 'walk'] }); if (!HUMANS) g.scale.setScalar(.92); g.add(nameTag(p.name || 'Reader')); e = { g, tx: p.x, tz: p.z }; peers.set(p.id, e); }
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
  for (const c of colliders) {
    const dx = x - c.x, dz = z - c.z;
    if (Math.abs(dx * c.c - dz * c.s) < c.hw + .28 && Math.abs(dx * c.s + dz * c.c) < c.hd + .28) return false;
  }
  return true;
}
const walkable = new Map();
/** Shortest walkable way (A* on a 0.35 m grid, then straightened), or null when there is none. */
function findWay(x0, z0, x1, z1) {
  const G = .35, key = (i, j) => (i + 256) * 512 + (j + 256);
  const at = (i, j) => { const k = key(i, j); let v = walkable.get(k); if (v === undefined) walkable.set(k, v = free(i * G, j * G)); return v; };
  const snap = (x, z) => { const ci = Math.round(x / G), cj = Math.round(z / G); let best = null, bd = 1e9; for (let i = -4; i <= 4; i++) for (let j = -4; j <= 4; j++) if (at(ci + i, cj + j)) { const d = Math.hypot((ci + i) * G - x, (cj + j) * G - z); if (d < bd) { bd = d; best = [ci + i, cj + j]; } } return best; };
  const s0 = snap(x0, z0), g = snap(x1, z1); if (!s0 || !g) return null;
  const cost = new Map([[key(...s0), 0]]), from = new Map(), done = new Set(), open = [[0, s0]];
  while (open.length) {
    let bi = 0; for (let i = 1; i < open.length; i++) if (open[i][0] < open[bi][0]) bi = i;
    const [, [i, j]] = open.splice(bi, 1)[0], k = key(i, j); if (done.has(k)) continue; done.add(k);
    if (i === g[0] && j === g[1]) {
      const pts = []; let c = [i, j]; while (c) { pts.unshift({ x: c[0] * G, z: c[1] * G }); c = from.get(key(...c)); }
      const clear = (p, q) => { const n = Math.ceil(Math.hypot(q.x - p.x, q.z - p.z) / .12); for (let m = 1; m < n; m++) if (!free(p.x + (q.x - p.x) * m / n, p.z + (q.z - p.z) * m / n)) return false; return true; };
      const out = []; let cur = { x: x0, z: z0 }, n = 0;
      while (n < pts.length) { let m = pts.length - 1; while (m > n && !clear(cur, pts[m])) m--; out.push(pts[m]); cur = pts[m]; n = m + 1; }
      return out;
    }
    for (let di = -1; di <= 1; di++) for (let dj = -1; dj <= 1; dj++) {
      if (!di && !dj) continue; const ni = i + di, nj = j + dj; if (!at(ni, nj) || (di && dj && (!at(ni, j) || !at(i, nj)))) continue;
      const nk = key(ni, nj), nc = cost.get(k) + (di && dj ? 1.414 : 1); if (nc >= (cost.get(nk) ?? 1e9)) continue;
      cost.set(nk, nc); from.set(nk, [i, j]); open.push([nc + Math.hypot(g[0] - ni, g[1] - nj), [ni, nj]]);
    }
  }
  return null;
}
function walkTo(x, z, after) {
  // stop just outside the obstacle if the point itself is blocked
  let tx = x, tz = z;
  for (let i = 0; i < 40 && !free(tx, tz); i++) { tx += (player.x - tx) * .08; tz += (player.z - tz) * .08; }
  player.target = { x: tx, z: tz, pts: (findWay(player.x, player.z, tx, tz) || []).slice(0, -1) }; player.after = after || null;
}
/** Walk round the furniture to the back of chair [i], then sit down. */
function walkToChair(i, quiet) {
  const c = chairs[i], bx = c.seat.x + Math.sin(c.yaw) * .8, bz = c.seat.z + Math.cos(c.yaw) * .8;
  player.target = { x: c.seat.x, z: c.seat.z, force: true, ghost: true, pts: findWay(player.x, player.z, bx, bz) || [] };
  player.after = () => sit(i, quiet);
  if (!quiet && !c.pc) headToChair(i);
}
function sit(i, quiet) {
  const c = chairs[i];
  player.seated = i; player.target = null;
  player.x = c.seat.x; player.z = c.seat.z; player.yaw = c.yaw; player.pitch = -.32;
  document.getElementById('seat').style.display = 'flex';
  if (c.pc) { player.pitch = -.1; if (attending !== null && !fetching && librarian) goHome(); pc.show(); return; }
  if (!quiet && !fetching) attendReader(i);
}
const atPc = () => player.seated !== null && !!chairs[player.seated].pc;
function stand() {
  if (player.seated === null) return;
  if (pc.open) pc.close();
  const c = chairs[player.seated];
  player.seated = null; player.pitch = -.04;
  if (tableBook) tableBook.visible = false;
  player.x = c.seat.x + Math.sin(c.yaw) * .7; player.z = c.seat.z + Math.cos(c.yaw) * .7;
  document.getElementById('seat').style.display = 'none';
  if (librarian && attending !== null && !fetching) goHome();
  post({ type: 'stand' });
}
document.getElementById('stand').onclick = stand;
/** Seated: the librarian does everything – call them back to the table at any time. */
function callLibrarian(extra) { if (player.seated === null || atPc()) return; if (fetching) waiting = extra || {}; else attendReader(player.seated, extra); }
const callBtn = document.getElementById('call');
callBtn.onclick = () => (atPc() ? pc.show() : callLibrarian());
animated.push(() => {
  callBtn.style.display = atPc() || (attending === null && !fetching) ? '' : 'none';
  const s = (TOUCH ? '' : '⏎ ') + (atPc() ? 'Use the computer' : 'Call the librarian'); if (callBtn.textContent !== s) callBtn.textContent = s;
});
// ---- the computers
const pc = createPc({ post, inApp: !!window.BV, onOpen: () => { keys.clear(); hideTip(); }, onClose: () => { clock.getDelta(); el.focus({ preventScroll: true }); } });
/** Walk to the nearest free computer. */
function goToPc() {
  if (player.seated !== null) stand();
  let best = -1, bd = 1e9; for (const i of pcs) { const c = chairs[i]; if (c.taken) continue; const d = Math.hypot(c.seat.x - player.x, c.seat.z - player.z); if (d < bd) { bd = d; best = i; } }
  if (best >= 0) { showLine('This way to the Computer Room…'); walkToChair(best); }
}
const pcGo = document.getElementById('pcgo'); pcGo.onclick = () => goToPc();
animated.push(() => { if (MODE !== 'walk') return; const v = loaded && player.seated === null && !(pcDoor && pcDoor.inside) && !(player.target && player.after) ? 'block' : 'none'; if (pcGo.style.display !== v) pcGo.style.display = v; });
// ---------------------------------------------------------------- keyboard, joystick and the action button
// Arrows / WASD walk, Enter does the obvious next thing, Esc stands up. The website passes keys on
// to this page while it is on top (window.bvKey), so nobody has to click into the 3D view first.
const MOVE = /^(Arrow(Up|Down|Left|Right)|Key[WASD]|ShiftLeft)$/;
const covered = () => { try { return !!window.frameElement && (window.frameElement.style.pointerEvents === 'none' || paused); } catch (_) { return false; } };
window.bvKey = (type, code, repeat) => {
  if (MODE !== 'walk' || !loaded || covered()) return false;
  if (pc.open) { // the computer has the keyboard; keys come here only when nothing on it has the focus
    if (type === 'down' && code === 'Escape') { if (!repeat) pc.esc(); return true; }
    if (type === 'down' && /^(Arrow|Enter|Tab)/.test(code)) { pc.focus(); return true; }
    return false;
  }
  if (type === 'up') { keys.delete(code); return false; }
  if (MOVE.test(code)) { byKey = true; keys.add(code); return true; }
  if (code === 'Enter' || code === 'NumpadEnter' || code === 'Space') { if (!repeat) { byKey = true; act(); } return true; }
  if (code === 'KeyP' && player.seated === null) { if (!repeat) { byKey = true; goToPc(); } return true; }
  if (code === 'KeyM') { if (!repeat) { byKey = true; post({ type: 'menu' }); } return true; }
  if (code === 'Escape' && player.seated !== null) { byKey = true; stand(); return true; }
  return false;
};
addEventListener('keydown', (e) => { if (/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) return; if (window.bvKey('down', e.code, e.repeat)) e.preventDefault(); });
addEventListener('keyup', (e) => window.bvKey('up', e.code));
addEventListener('blur', () => keys.clear());
addEventListener('pointerdown', () => { byKey = false; }, true);
const joy = { x: 0, y: 0 };
const TOUCH = MODE === 'walk' && (matchMedia('(pointer: coarse)').matches || P.get('touch') === '1');
if (TOUCH) {
  document.body.classList.add('touch');
  const base = document.getElementById('joy'), knob = base.firstElementChild; let id = null;
  const move = (e) => { const r = base.getBoundingClientRect(), R = r.width / 2; let x = (e.clientX - r.left - R) / (R * .8), y = (e.clientY - r.top - R) / (R * .8); const l = Math.hypot(x, y); if (l > 1) { x /= l; y /= l; } joy.x = Math.abs(x) < .16 ? 0 : x; joy.y = Math.abs(y) < .16 ? 0 : y; knob.style.transform = `translate(${x * R * .55}px, ${y * R * .55}px)`; };
  const end = (e) => { if (e.pointerId !== id) return; id = null; joy.x = joy.y = 0; knob.style.transform = ''; };
  base.addEventListener('pointerdown', (e) => { id = e.pointerId; base.setPointerCapture(id); move(e); e.preventDefault(); });
  base.addEventListener('pointermove', (e) => { if (e.pointerId === id) move(e); });
  base.addEventListener('pointerup', end); base.addEventListener('pointercancel', end); base.addEventListener('lostpointercapture', end);
}
/** What Enter (or the action button) would do right now. */
let near = null;
function lookAround() {
  if (atPc()) return { kind: 'pc', label: 'Use the computer' };
  if (player.seated !== null) return attending === null && !fetching ? { kind: 'call', label: 'Call the librarian' } : null;
  let best = null, bs = 1e9;
  const see = (kind, index, x, z, reach, label) => {
    const dx = x - player.x, dz = z - player.z, d = Math.hypot(dx, dz); if (d > reach) return;
    const ahead = d < .3 ? 1 : (-Math.sin(player.yaw) * dx - Math.cos(player.yaw) * dz) / d, s = d - ahead * .9;
    if (ahead > -.35 && s < bs) { bs = s; best = { kind, index, x, z, label }; }
  };
  chairs.forEach((c, i) => { if (!c.taken) see('chair', i, c.seat.x, c.seat.z, c.pc ? 1.7 : 2.1, c.pc ? 'Use this computer' : 'Sit here'); });
  // somebody who just came in is taken to a seat, also where a bookcase stands beside the entrance
  if (Math.hypot(player.x - start.x, player.z - start.z) > .3) shelfSpots.forEach((s, i) => { if (s) see('shelf', i, s.x, s.z, 1.7, 'Open this shelf'); });
  if (librarian) see('librarian', 0, librarian.position.x, librarian.position.z, 2.6, 'Talk to the librarian');
  return best || (pcDoor && pcDoor.inside ? { kind: 'gopc', label: 'Take me to a computer' } : { kind: 'seat', label: 'Take me to a free seat' });
}
function act() {
  if (player.after && player.target) return; // already on the way
  const n = lookAround(); if (!n) return;
  if (n.kind === 'call') callLibrarian();
  else if (n.kind === 'pc') pc.show();
  else if (n.kind === 'gopc') goToPc();
  else if (n.kind === 'chair') walkToChair(n.index);
  else if (n.kind === 'seat') { const i = nearestChair(); if (i >= 0) walkToChair(i); }
  else if (n.kind === 'shelf') post({ type: 'shelf', index: n.index });
  else if (n.kind === 'librarian') { gesture(librarian, 'Wave'); post({ type: 'librarian' }); }
}
const actBtn = document.getElementById('act');
actBtn.onclick = () => act();
const ring = new THREE.Mesh(new THREE.TorusGeometry(.42, .025, 8, 40), new THREE.MeshBasicMaterial({ color: 0x5eead4, transparent: true, opacity: .9 }));
ring.rotation.x = Math.PI / 2; ring.visible = false; if (MODE === 'walk') scene.add(ring);
let usedKeys = false, lastLook = -1;
animated.push((t) => {
  if (MODE !== 'walk') return;
  if (keys.size && covered()) keys.clear(); // a dialog opened while a key was held
  usedKeys ||= byKey; // the prompt appears once the reader touches the keyboard (or always on phones)
  if (t - lastLook > .12) {
    lastLook = t; near = lookAround();
    const on = (TOUCH || usedKeys) && near && !(player.target && player.after) && !(near.kind === 'call' && !byKey);
    actBtn.style.display = on && near.kind !== 'call' && near.kind !== 'pc' ? 'block' : 'none';
    if (on) { const s = (TOUCH ? '' : '⏎ ') + near.label; if (actBtn.textContent !== s) actBtn.textContent = s; }
    ring.visible = !!(on && near.x !== undefined);
    if (ring.visible) ring.position.set(near.x, .03, near.z);
  }
  if (ring.visible) ring.scale.setScalar(1 + .08 * Math.sin(t * 5));
  document.body.classList.toggle('seated', player.seated !== null);
});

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
  if (atPc() && d.kind !== 'floor') { pc.show(); return; }
  if (player.seated !== null) { // the reader stays seated; the librarian does the walking
    if (d.kind === 'shelf') post({ type: 'shelf', index: d.index, seated: true });
    else if (d.kind === 'librarian') callLibrarian();
    else if (d.kind === 'floor') showLine(atPc() ? 'Press "Stand up" (Esc) to walk.' : 'Stay seated – the librarian brings you everything. Press "Stand up" (Esc) to walk.');
    return;
  }
  if (d.kind === 'chair' && chairs[d.index].taken) { showLine(chairs[d.index].pc ? 'Someone is using this computer – please choose a free one' : 'Someone is reading here – please choose a free chair'); return; }
  if (d.kind !== 'chair' && attending !== null && player.seated === null && !fetching && librarian) goHome();
  if (d.kind === 'floor') { if (player.seated !== null) stand(); walkTo(h.point.x, h.point.z); return; }
  if (player.seated !== null) stand();
  const close = Math.hypot(h.point.x - player.x, h.point.z - player.z) < 2.2;
  if (d.kind === 'shelf') {
    // open the shelf straight away; the reader's robot turns and steps towards it meanwhile
    post({ type: 'shelf', index: d.index, titles: shelfBooks[d.index] || null });
    if (!close) { const s = shelfSpots[d.index]; if (s) walkTo(s.x, s.z); }
  }
  if (d.kind === 'chair') walkToChair(d.index);
  if (d.kind === 'librarian') { gesture(librarian, 'Wave'); const go = () => post({ type: 'librarian' }); close ? go() : walkTo(h.point.x, h.point.z, go); }
}

// ---------------------------------------------------------------- quality switch + auto
const hudBtns = [...document.querySelectorAll('#hud button')];
const markQ = () => hudBtns.forEach((b) => b.classList.toggle('on', b.dataset.q === Q));
markQ();
hudBtns.forEach((b) => (b.onclick = () => { try { store && store.setItem('bv_lib_q3', b.dataset.q); } catch (_) {} post({ type: 'quality', quality: b.dataset.q }); const u = new URL(location.href); u.searchParams.set('q', b.dataset.q); location.replace(u); }));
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
  await Promise.race([librarianIn, new Promise((r) => setTimeout(r, 60000))]); await new Promise((r) => setTimeout(r, 1000 * (P.get('wait') || 25))); // everybody has sat down
  for (let i = 0; i < 40; i++) for (const m of mixers) m.update(.05);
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
  window.__pano = renderer.domElement.toDataURL('image/jpeg', .84);
}

function startPanoViewer() {
  // hide the 3D world, show a photo sphere of the chosen viewpoint
  scene.children.slice().forEach((o) => { if (o !== sky) o.visible = false; });
  sky.visible = false;
  const tex = new THREE.TextureLoader(manager).load(`pano/${SCENE}_${VIEW}.jpg?v=3`);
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
    const ang = Math.atan2(v.x - me.x, -(v.z - me.z)) + me.yaw, pcs = i === 3; // the picture's middle is where that viewpoint looks
    const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: pcs ? signTex('Computer Room', '', 640, 160, 74) : arrowTex(), depthTest: false, transparent: true }));
    s.position.set(Math.sin(ang) * 8, pcs ? .5 : -1.4, -Math.cos(ang) * 8); s.scale.set(pcs ? 2.6 : 1.2, pcs ? .65 : 1.2, 1);
    s.userData = { jump: i }; scene.add(s); hotspots.push(s);
  });
  player.x = 0; player.z = 0; player.eye = 0;
  document.getElementById('hint').textContent = VIEW === 3 ? 'Drag to look around · tap a computer to use it' : 'Drag to look around · tap an arrow to move · tap a shelf to browse';
  pcGo.style.display = 'block'; pcGo.textContent = VIEW === 3 ? '🖥️ Use a computer' : '🖥️ Computer Room'; pcGo.onclick = () => (VIEW === 3 ? pc.show() : jumpTo(3));
}
function arrowTex() {
  const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d');
  g.fillStyle = 'rgba(11,16,34,.75)'; g.beginPath(); g.arc(64, 64, 58, 0, 7); g.fill();
  g.strokeStyle = '#5eead4'; g.lineWidth = 6; g.stroke();
  g.fillStyle = '#5eead4'; g.beginPath(); g.moveTo(64, 26); g.lineTo(96, 70); g.lineTo(74, 70); g.lineTo(74, 100); g.lineTo(54, 100); g.lineTo(54, 70); g.lineTo(32, 70); g.closePath(); g.fill();
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
function jumpTo(i) { const u = new URL(location.href); u.searchParams.set('view', i); location.replace(u); }
function panoTap(e) {
  ray.setFromCamera(new THREE.Vector2((e.clientX / innerWidth) * 2 - 1, -(e.clientY / innerHeight) * 2 + 1), camera);
  const h = ray.intersectObjects(hotspots, false)[0];
  if (h) return jumpTo(h.object.userData.jump);
  if (VIEW === 3) { if (Math.abs(ray.ray.direction.y) < .45) pc.show(); return; }
  // anywhere below the horizon on the sides = shelves in these rooms
  if (ray.ray.direction.y > -.45 && ray.ray.direction.y < .25) post({ type: 'shelf', index: Math.floor(((Math.atan2(ray.ray.direction.x, -ray.ray.direction.z) + Math.PI) / (Math.PI * 2)) * 8) });
}

// ---------------------------------------------------------------- app → page messages
function setBooks(list) { if (Array.isArray(list)) list.forEach((t, i) => { shelfBooks[i] = t; }); }
function handleApp(d) {
  d = d || {};
  if (d.bvBooks) setBooks(d.bvBooks);
  if (d.bvStand) stand();
  if (d.bvFetch !== undefined) fetchBook(d.bvFetch, d.color, d.of | 0);
  if (d.bvPack) packAtDesk();
  if (d.bvEnv !== undefined) setEnvironment(d.bvEnv);
  if (d.bvSay) say(d.bvSay, 6000);
  if (d.bvInset !== undefined) document.documentElement.style.setProperty('--inset', `${Math.max(0, +d.bvInset || 0)}px`);
  if (hostHere) { hostHere(); hostHere = null; }
  if (d.bvPause !== undefined) { paused = !!d.bvPause; if (!paused) clock.getDelta(); }
  if (d.bvAttend) callLibrarian({ again: true });
  if (d.bvMe) setMe(d.bvMe);
  if (d.bvAdmin && MODE === 'walk') document.getElementById('hud').style.display = 'flex';
  if (d.bvHome && librarian && !fetching) { say(player.seated !== null ? 'Just call me whenever you need me.' : 'Call me whenever you need me.', 3500);
    const back = d.bvBack && tableBook && tableBook.visible; if (back) tableBook.visible = false; // takes the finished book back
    goHome(); if (back) librarian.userData.book.visible = true; }
  if (d.bvPc) pc.setHost(d.bvPc);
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
window.bvChairScreen = (i) => { const c = chairs[i], v = new THREE.Vector3(c.seat.x, .6, c.seat.z).project(camera); return v.z < 1 && Math.abs(v.x) < .95 && Math.abs(v.y) < .95 ? [(v.x * .5 + .5) * innerWidth, (-v.y * .5 + .5) * innerHeight] : null; };
window.bvSit = (i) => { const c = chairs[i | 0]; if (c) sit(i | 0); };
window.bvPeople = () => people.length;
window.bvState = () => ({ seated: player.seated, robot: window.bvRobotAt(), walking: job.path.length > 0, fetching, env: envNow, book: !!(tableBook && tableBook.visible) });
window.bvRes = () => +renderer.getPixelRatio().toFixed(2);
window.bvPcs = () => ({ seats: pcs, open: pc.open, door: pcDoor && +pcDoor.open.toFixed(2), inside: !!(pcDoor && pcDoor.inside), at: [+player.x.toFixed(2), +player.z.toFixed(2)] });
window.bvShelfCount = () => shelfCount;

// ---------------------------------------------------------------- loop
const clock = new THREE.Clock();
if (MODE === 'pano') startPanoViewer();
renderer.shadowMap.autoUpdate = MODE !== 'walk';
let frameNo = 0, going = false, push = 1, sN = 0, sT = 0, slow = 0, lastAt = 0, drawnAt = 0, heavy = false;
function frame() {
  if (paused || pc.open) { setTimeout(() => requestAnimationFrame(frame), 120); return; } // another page covers the library
  // a slow computer cannot draw the hall and start the app at the same time: the app goes first
  const now = performance.now(), gap = now - lastAt; lastAt = now;
  if (hostHere && loaded && frameNo > 3 && (heavy ||= gap > 70) && now - drawnAt < 450) { requestAnimationFrame(frame); return; }
  drawnAt = now;
  if (frameNo++ % 3 === 0) renderer.shadowMap.needsUpdate = true;
  const dt = Math.min(clock.getDelta(), .05), t = clock.elapsedTime;
  skyMat.uniforms.uTime.value = t;
  animated.forEach((f) => f(t));
  for (const m of mixers) m.update(dt);
  for (let i = people.length - 1; i >= 0; i--) { const g = people[i]; if (!g.parent) people.splice(i, 1); else g.userData.person.update(dt, t); }
  if (MODE === 'walk' && player.seated === null) {
    let fx = 0, fz = 0;
    const fw = (keys.has('KeyW') || keys.has('ArrowUp') ? 1 : 0) - (keys.has('KeyS') || keys.has('ArrowDown') ? 1 : 0) - joy.y;
    // left / right walk to that side while the view swings round, so one hand is enough to go anywhere
    const turn = (keys.has('ArrowRight') ? 1 : 0) - (keys.has('ArrowLeft') ? 1 : 0) + joy.x;
    const st = (keys.has('KeyD') ? 1 : 0) - (keys.has('KeyA') ? 1 : 0) + turn * .55;
    player.yaw -= turn * 1.5 * dt;
    push = Math.min(1, Math.hypot(fw, st));
    if (fw || st) {
      if (attending !== null && !fetching && librarian) goHome(); // changed their mind on the way to the chair
      player.after = null; player.target = null; fx = -Math.sin(player.yaw) * fw + Math.cos(player.yaw) * st; fz = -Math.cos(player.yaw) * fw - Math.sin(player.yaw) * st; }
    else if (player.target) {
      const tg = player.target, way = tg.pts && tg.pts.length ? tg.pts[0] : tg;
      const dx = way.x - player.x, dz = way.z - player.z, d = Math.hypot(dx, dz);
      // never stay stuck behind something: after a second without progress go on to the next point
      if (tg.best === undefined || d < tg.best - .02) { tg.best = d; tg.stuck = 0; } else tg.stuck = (tg.stuck || 0) + dt;
      if (way !== tg && (d < .18 || tg.stuck > 1)) { tg.pts.shift(); tg.best = undefined; }
      else if (d < .12 || (!tg.force && tg.stuck > 1)) { if (player.target.force) { player.x = player.target.x; player.z = player.target.z; } player.target = null; const a = player.after; player.after = null; if (a) a(); }
      else {
        fx = dx / d; fz = dz / d;
        const want = Math.atan2(-dx, -dz); let diff = ((want - player.yaw + Math.PI) % (Math.PI * 2) + Math.PI * 2) % (Math.PI * 2) - Math.PI;
        player.yaw += Math.max(-3 * dt, Math.min(3 * dt, diff));
      }
    }
    going = !!(fx || fz);
    if (fx || fz) {
      const v = (keys.has('ShiftLeft') ? 4.4 : player.target ? 2.9 : 2.6) * (player.target ? 1 : push), sp = v * dt, l = Math.hypot(fx, fz);
      const nx = player.x + fx / l * sp, nz = player.z + fz / l * sp;
      const force = player.target && player.target.force && !(player.target.pts && player.target.pts.length) && (player.target.ghost || Math.hypot(player.target.x - player.x, player.target.z - player.z) < 1.2);
      if (force || free(nx, player.z)) player.x = nx;
      if (force || free(player.x, nz)) player.z = nz;
      if (me) pace(me, Math.max(1.2, v));
      player.bob = (player.bob || 0) + sp * 5.5;
    }
  }
  if (MODE === 'walk' && player.seated !== null) { // seated: the arrows (or the joystick) look around
    player.yaw -= ((keys.has('ArrowRight') || keys.has('KeyD') ? 1 : 0) - (keys.has('ArrowLeft') || keys.has('KeyA') ? 1 : 0)) * 1.2 * dt;
    player.pitch = Math.max(-.7, Math.min(.35, player.pitch + ((keys.has('ArrowUp') || keys.has('KeyW') ? 1 : 0) - (keys.has('ArrowDown') || keys.has('KeyS') ? 1 : 0)) * .7 * dt));
  }
  if (me) {
    const moving = !!(player.target || going);
    me.userData.walking = moving && player.seated === null;
    me.userData.seated = player.seated !== null;
    me.userData.reading = player.seated !== null && !!(tableBook && tableBook.visible);
    me.position.set(player.x, 0, player.z);
    me.rotation.y = player.yaw + Math.PI;
    // camera behind and above the reader's robot, never inside a wall
    const back = player.seated !== null ? 2.2 : 4.0, up = player.seated !== null ? 2.0 : 2.7;
    let cx = player.x, cz = player.z;
    for (let i = 1; i <= 24; i++) { const x = player.x + Math.sin(player.yaw) * back * i / 24, z = player.z + Math.cos(player.yaw) * back * i / 24; if (!bounds(x, z)) break; cx = x; cz = z; }
    camera.position.set(cx, up, cz);
    camera.rotation.set(0, 0, 0); camera.rotation.order = 'YXZ'; camera.rotation.y = player.yaw; camera.rotation.x = player.pitch - .22;
  } else {
    const eye = MODE === 'pano' ? 0 : player.seated !== null ? 1.18 : 1.62 + Math.sin(player.bob || 0) * .018;
    camera.position.set(player.x, eye, player.z);
    camera.rotation.set(0, 0, 0); camera.rotation.order = 'YXZ'; camera.rotation.y = player.yaw; camera.rotation.x = player.pitch;
  }
  if (composer) composer.render(); else renderer.render(scene, camera);
  // auto quality (first visit only): drop a level when the frame rate stays low
  // smooth walking first: on a slower graphics card the picture gets a little softer, step by step
  if (loaded && MODE === 'walk' && t > 9 && Q !== 'high') {
    sN++; sT += dt;
    if (sT > 2.5) {
      const fps = sN / sT; sN = 0; sT = 0; const r = renderer.getPixelRatio();
      if (fps < 40 && r > .72 && ++slow > 1) { slow = 0; renderer.setPixelRatio(Math.max(.72, r * .86)); if (composer) { composer.setPixelRatio(renderer.getPixelRatio()); composer.setSize(innerWidth, innerHeight); } } else if (fps >= 40) slow = 0;
    }
  }
  if (loaded && !downgraded && MODE === 'walk' && t > 10) {
    frames++; acc += dt;
    if (acc > 4) {
      const fps = frames / acc; frames = 0; acc = 0;
      if (fps < 18 && Q !== 'low') {
        // lighten the picture in place – never reload (that would lose the reader's spot)
        downgraded = true;
        Q = Q === 'high' ? 'med' : 'low';
        try { store && store.setItem('bv_lib_q3', Q); } catch (_) {}
        renderer.setPixelRatio(Math.min(devicePixelRatio, 1));
        renderer.setSize(innerWidth, innerHeight);
        if (Q === 'low') { composer = null; scene.traverse((o) => { if (o.isLight && o.castShadow) o.castShadow = false; }); }
        markQ();
      }
    }
  }
  requestAnimationFrame(frame);
}
if (MODE === 'capture') {
  manager.onLoad = async () => { if (loaded) return; loaded = true; roomReady(); if (me) me.visible = false; document.getElementById('load').remove(); await capturePanorama(); window.__panoDone = true; };
  // the capture page may have no textures left to load
  setTimeout(() => { if (!loaded) manager.onLoad(); }, 20000);
} else requestAnimationFrame(frame);
