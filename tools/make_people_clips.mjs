// Writes web/universe/models/people/anim_*.json from the Rocketbox FBX animations: only the body
// tracks people.js uses, rounded and without repeated keys. Reading these takes a few milliseconds
// instead of parsing 6 MB of FBX in the visitor's browser.
//   node tools/make_people_clips.mjs <folder with anim_*.fbx> <output folder>
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
const [src, out] = process.argv.slice(2), T = path.resolve('web/universe/three');
globalThis.window = globalThis; globalThis.self = globalThis; globalThis.document = { createElementNS: () => ({ addEventListener() {}, removeEventListener() {}, set src(_) {} }) };
const { FBXLoader } = await import(pathToFileURL(T + '/addons/loaders/FBXLoader.js'));
const FACE = /Eye|Nose|Lip|Mouth|Cheek|Caninus|Jaw|Tongue|Masseter|Footsteps|Nub/;
for (const n of ['idle', 'walk', 'wave', 'sit']) {
  const b = fs.readFileSync(`${src}/anim_${n}.fbx`), g = new FBXLoader().parse(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength), '');
  const c = g.animations[0];
  c.tracks = c.tracks.filter((t) => !FACE.test(t.name) && (t.name.endsWith('.quaternion') || t.name === 'Bip01.position'));
  const j = { name: n, duration: +c.duration.toFixed(4), tracks: c.tracks.map((t) => {
    const s = t.getValueSize(), r = (v) => +v.toFixed(s === 4 ? 4 : 3), times = [], values = [];
    const at = (i) => Array.from(t.values.slice(i * s, i * s + s), r), same = (a, b) => a.every((v, k) => Math.abs(v - b[k]) < 2e-4);
    for (let i = 0; i < t.times.length; i++) {
      if (i && i < t.times.length - 1 && same(at(i), values.slice(-s)) && same(at(i), at(i + 1))) continue;
      times.push(+t.times[i].toFixed(3)); values.push(...at(i));
    }
    return { name: t.name, type: t.ValueTypeName, times, values };
  }) };
  fs.writeFileSync(`${out}/anim_${n}.json`, JSON.stringify(j)); console.log(n, j.duration, j.tracks.length, 'tracks', fs.statSync(`${out}/anim_${n}.json`).size);
}
