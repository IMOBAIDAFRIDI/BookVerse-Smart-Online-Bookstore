// Real people for the BookVerse libraries: Microsoft Rocketbox avatars (MIT licence, see
// models/people/LICENSE.txt), loaded straight from their FBX files with three.js' own FBXLoader.
// Everything is loaded after the library itself, so people never slow down the opening.
import * as THREE from 'three';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';

const DIR = 'models/people/';
const FACE = /Eye|Nose|Lip|Mouth|Cheek|Caninus|Jaw|Tongue|Masseter|Footsteps|Nub/;
let loaderP = null;
function fbx(name) {
  loaderP ||= import('three/addons/loaders/FBXLoader.js').then(({ FBXLoader }) => {
    const m = new THREE.LoadingManager();
    // the FBX files name their original .tga textures; ours are set below
    m.setURLModifier((u) => (/\.fbx$/.test(u) ? u : 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+M8AAQUBAScY42YAAAAASUVORK5CYII='));
    return new FBXLoader(m);
  });
  return loaderP.then((l) => l.loadAsync(`${DIR}${name}.fbx`));
}
const clipCache = new Map();
/** Body rotation (and the root's height) only, so one clip fits every person. */
function clip(name) {
  if (!clipCache.has(name)) clipCache.set(name, fbx(`anim_${name}`).then((g) => {
    const c = g.animations[0];
    c.tracks = c.tracks.filter((t) => !FACE.test(t.name) && (t.name.endsWith('.quaternion') || t.name === 'Bip01.position'));
    c.name = name; return c;
  }));
  return clipCache.get(name);
}
const tl = new THREE.TextureLoader();
const tex = (f, srgb) => tl.loadAsync(DIR + f).then((t) => { if (srgb) t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t; });
const bodyCache = new Map();
function body(name, low) {
  if (!bodyCache.has(name)) bodyCache.set(name, (async () => {
    const [g, b, h, bn, hn, hair] = await Promise.all([fbx(name), tex(`${name}_body.webp`, true), tex(`${name}_head.webp`, true),
      low ? null : tex(`${name}_body_n.webp`), low ? null : tex(`${name}_head_n.webp`), name === 'kurta' ? null : tex(`${name}_hair.webp`, true)]);
    const mk = (map, n, r) => new THREE.MeshStandardMaterial({ map, normalMap: n || null, roughness: r, metalness: 0, envMapIntensity: .8 });
    const mats = { body: mk(b, bn, .82), head: mk(h, hn, .6), opacity: hair ? new THREE.MeshStandardMaterial({ map: hair, roughness: .7, alphaTest: .35, side: THREE.DoubleSide }) : null };
    const lights = [];
    g.traverse((o) => {
      if (o.isLight) lights.push(o);
      if (!o.isMesh) return;
      const pick = (m) => mats[/opacity/.test(m.name) ? 'opacity' : /head/.test(m.name) ? 'head' : 'body'] || mats.body;
      o.material = Array.isArray(o.material) ? o.material.map(pick) : pick(o.material);
      o.castShadow = !low; o.frustumCulled = false;
    });
    lights.forEach((l) => l.removeFromParent());
    return g;
  })());
  return bodyCache.get(name);
}
const X = new THREE.Vector3(1, 0, 0), Y = new THREE.Vector3(0, 1, 0), q = new THREE.Quaternion(), pq = new THREE.Quaternion();
/** Turn a bone about an axis of the person (not of the bone), after the animation has run. */
function turn(root, bone, axis, a) {
  if (!bone || !a) return;
  root.getWorldQuaternion(q); const ax = axis.clone().applyQuaternion(q);
  bone.parent.getWorldQuaternion(pq); ax.applyQuaternion(pq.invert());
  bone.quaternion.premultiply(q.setFromAxisAngle(ax, a));
}
/**
 * A person in group [g]. clips: which of idle / walk / wave / sit are needed.
 * g.userData.rig = {mixer, actions, current}; update(dt, t) runs the animation and the small
 * living movements (breathing comes with the clips; looking down at a book, nodding here).
 */
export async function addPerson(g, name, clips, { low = false } = {}) {
  const [src, ...cs] = await Promise.all([body(name, low), ...clips.map(clip)]);
  const model = SkeletonUtils.clone(src); model.scale.setScalar(.01);
  const bones = {}; model.traverse((o) => { if (o.isBone) bones[o.name] = o; });
  const mixer = new THREE.AnimationMixer(model), actions = {};
  const KEY = { idle: 'Idle', walk: 'Walking', wave: 'Wave', sit: 'Sitting' };
  cs.forEach((c) => { const a = mixer.clipAction(c); actions[KEY[c.name]] = a; if (c.name === 'wave') { a.loop = THREE.LoopOnce; a.clampWhenFinished = true; } if (c.name === 'walk') a.timeScale = 1.5; });
  g.add(model);
  const p = { model, bones, look: 0, nod: 0, scan: Math.random() * 100, update: null };
  p.update = (dt, t) => {
    mixer.update(dt);
    const u = g.userData, want = u.reading ? 1 : 0; p.look += (want - p.look) * Math.min(1, dt * 2.5);
    if (p.nod > 0) p.nod = Math.max(0, p.nod - dt);
    const down = p.look * (.42 + .05 * Math.sin(t * .6 + p.scan)) + (p.nod > 0 ? .22 * Math.abs(Math.sin(p.nod * 5)) : 0);
    model.updateWorldMatrix(true, true);
    turn(g, bones.Bip01_Neck, X, down * .45); turn(g, bones.Bip01_Head, X, down * .55);
    turn(g, bones.Bip01_Head, Y, p.look * .10 * Math.sin(t * .9 + p.scan) + (u.headYaw || 0));
  };
  return { ...p, p, mixer, actions };
}
