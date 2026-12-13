import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";

const [source, destination] = process.argv.slice(2);
if (!source || !destination) throw new Error("Usage: node tools/rig_sofia_3d.mjs source.glb destination.glb");

const input = readFileSync(source);
const jsonSize = input.readUInt32LE(12);
const scene = JSON.parse(input.toString("utf8", 20, 20 + jsonSize));
const binary = input.subarray(28 + jsonSize);
if (scene.skins?.length || scene.nodes.length !== 1 || scene.meshes.length !== 1) {
  throw new Error("Expected the original, unrigged Sofia mesh.");
}
const primitive = scene.meshes[0].primitives[0];
const positions = scene.accessors[primitive.attributes.POSITION];
const size = 1.610654 / (positions.max[2] - positions.min[2]);
const floor = -positions.max[2];
const center = (positions.min[0] + positions.max[0]) / 2;
const point = ([x, y, z]) => [(x - center) * size, (y - floor) * size, z * size];
const add = (a, b) => a.map((v, i) => v + b[i]);
const subtract = (a, b) => a.map((v, i) => v - b[i]);
const times = (a, k) => a.map(v => v * k);
const dot = (a, b) => a.reduce((sum, v, i) => sum + v * b[i], 0);
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const unit = a => times(a, 1 / Math.hypot(...a));
const identity = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
const basisCoordinates = (basis, v) => basis.map(axis => dot(axis, v));
const smooth = (lo, hi, value) => {
  const t = Math.max(0, Math.min(1, (value - lo) / (hi - lo)));
  return t * t * (3 - 2 * t);
};

function quaternion(basis) {
  const [[a, d, g], [b, e, h], [c, f, i]] = basis;
  const q = [Math.sqrt(Math.max(0, 1 + a - e - i)) / 2,
    Math.sqrt(Math.max(0, 1 - a + e - i)) / 2,
    Math.sqrt(Math.max(0, 1 - a - e + i)) / 2,
    Math.sqrt(Math.max(0, 1 + a + e + i)) / 2];
  if (h < f) q[0] *= -1;
  if (c < g) q[1] *= -1;
  if (d < b) q[2] *= -1;
  return q;
}

const bones = new Map();
function bone(name, parent, raw, basis = identity) {
  const global = point(raw);
  const parentBone = bones.get(parent);
  const node = {
    name,
    translation: parentBone ? basisCoordinates(parentBone.basis, subtract(global, parentBone.global)) : global,
    rotation: quaternion(parentBone ? basis.map(axis => basisCoordinates(parentBone.basis, axis)) : basis),
  };
  const index = scene.nodes.push(node) - 1;
  if (parentBone) (scene.nodes[parentBone.index].children ??= []).push(index);
  bones.set(name, { index, joint: bones.size, global, basis });
}

bone("hip", null, [0, .626, -.004]);
bone("pelvis", "hip", [0, .65, .006]);
bone("spine1", "hip", [0, .71, -.022]);
bone("neck1", "spine1", [0, .954, .012]);
bone("head", "neck1", [0, .993, .024]);
const handFits = {};
for (const [prefix, sign] of [["r_", -1], ["l_", 1]]) {
  const side = (x, y, z) => [sign * x, y, z];
  const shoulder = side(.113, .918, .002);
  const elbow = side(.208, .792, .016);
  const wrist = side(.319, .682, .037);
  const palm = side(.353, .641, .039);
  const long = unit(subtract(palm, wrist));
  const across = unit(cross(long, [sign, 0, 0]));
  const handBasis = [across, long, cross(across, long)];
  bone(prefix + "upperarm", "spine1", shoulder);
  bone(prefix + "eye", "head", side(.029, 1.052, .077));
  bone(prefix + "forearm", prefix + "upperarm", elbow);
  bone(prefix + "hand", prefix + "forearm", wrist, handBasis);
  bone(prefix + "hand_anchor", prefix + "hand", palm, handBasis);
  const fingers = [["index", .019, -.004], ["mid", .005, .006], ["ring", -.008, .004], ["pinky", -.019, -.006]];
  const fingerStarts = [];
  for (const [name, depth, extra] of fingers) {
    const root = add(palm, [0, 0, depth]);
    bone(prefix + name + "metacarpal", prefix + "hand", add(wrist, [0, 0, depth * .6]), handBasis);
    for (let joint = 1; joint <= 3; joint++) {
      bone(prefix + name + joint, joint === 1 ? prefix + name + "metacarpal" : prefix + name + (joint - 1),
        add(root, times(long, .011 + extra + (joint - 1) * .014)), handBasis);
    }
    fingerStarts.push({ name, depth, distance: dot(subtract(root, wrist), long) + .011 + extra });
  }
  bone(prefix + "thumb1", prefix + "hand", side(.326, .658, .056), handBasis);
  bone(prefix + "thumb2", prefix + "thumb1", side(.339, .636, .057), handBasis);
  bone(prefix + "thumb3", prefix + "thumb2", side(.352, .620, .057), handBasis);
  bone(prefix + "thigh", "pelvis", side(.066, .608, -.004));
  bone(prefix + "shin", prefix + "thigh", side(.077, .356, .024));
  bone(prefix + "foot", prefix + "shin", side(.087, .083, -.018));
  bone(prefix + "toes", prefix + "foot", side(.091, .022, .072));
  handFits[prefix] = { wrist, long, palm, fingerStarts };
}

function weights(raw) {
  const [x, y, z] = raw;
  const side = x < 0 ? "r_" : "l_";
  const lateral = Math.abs(x);
  const { wrist, long, palm, fingerStarts } = handFits[side];
  const influence = new Map();
  function put(name, amount) {
    if (amount > 0) influence.set(name, (influence.get(name) ?? 0) + amount);
  }
  // Follow the silhouette where sleeves join the shoulder, leaving pack,
  // belt and pouches on the body. Raw units correspond to the source scans.
  // Under the armpit the sleeve is already separate from the shirt. The
  // edge follows the gap, then widens lower down to protect the belt pouches.
  const shoulderEdge = .114 + Math.max(0,.875-y)*.12 + .085*(1-smooth(.64,.76,y));
  const bodyDepth = smooth(-.10,-.045,z)*(1-smooth(.075,.112,z));
  const sleeveDepth = Math.max(bodyDepth,smooth(.17,.23,lateral));
  const sleeveHeight = smooth(.57,.60,y) * (1 - smooth(.923,.975,y));
  const arm = smooth(shoulderEdge-.021,shoulderEdge+.032,lateral) * sleeveDepth * sleeveHeight;
  if (arm > 0) {
    const wristDistance = dot(subtract(raw, wrist), long);
    const forearm = smooth(.176, .234, lateral);
    const hand = smooth(-.021, .021, wristDistance);
    put(side + "upperarm", arm * (1 - hand) * (1 - forearm));
    put(side + "forearm", arm * (1 - hand) * forearm);
    const fingerBlend = smooth(.041, .070, wristDistance);
    const thumb = smooth(.040,.055,z) * (1 - smooth(.339,.365,lateral)) * (1 - smooth(.630,.654,y));
    const thumbTip = 1 - smooth(.617,.641,y);
    put(side + "thumb2",arm * hand * thumb * (1 - thumbTip));
    put(side + "thumb3",arm * hand * thumb * thumbTip);
    put(side + "hand", arm * hand * (1 - thumb) * (1 - fingerBlend));
    if (fingerBlend > 0) {
      const depth = z - palm[2];
      const amount = arm * hand * fingerBlend * (1 - thumb);
      const candidates = fingerStarts.map(finger => Math.exp(-(((depth-finger.depth)/.008)**2)));
      const total = candidates.reduce((sum, value) => sum + value, 0);
      for (const [i,lane] of fingerStarts.entries()) {
        const joint = wristDistance - lane.distance;
        const middle = smooth(.005,.021,joint);
        const tip = smooth(.019,.040,joint);
        const weight = amount * candidates[i] / total;
        put(side + lane.name + "1",weight * (1 - middle));
        put(side + lane.name + "2",weight * middle * (1 - tip));
        put(side + lane.name + "3",weight * middle * tip);
      }
    }
  }
  const body = 1 - arm;
  const pack = (1 - smooth(-.105,-.077,z)) * smooth(.59,.66,y);
  const legs = (1 - pack) * (1 - smooth(.577,.643,y));
  const shin = 1 - smooth(.310, .402, y);
  const foot = 1 - smooth(.059, .122, y);
  const toes = smooth(.053, .088, z) * (1 - smooth(.027, .067, y));
  const left = smooth(-.026, .026, x);
  for (const [prefix, weight] of [["r_", 1 - left], ["l_", left]]) {
    const leg = body * legs * weight;
    put(prefix + "thigh", leg * (1 - shin));
    put(prefix + "shin", leg * shin * (1 - foot));
    put(prefix + "foot", leg * shin * foot * (1 - toes));
    put(prefix + "toes", leg * shin * foot * toes);
  }
  const torso = body * (1 - legs);
  const upper = Math.max(pack,smooth(.655,.764,y));
  const neck = smooth(.929, .988, y);
  const head = smooth(.96, 1.013, y);
  put("pelvis", torso * (1 - upper));
  put("spine1", torso * upper * (1 - neck));
  put("neck1", torso * upper * neck * (1 - head));
  put("head", torso * upper * neck * head);
  return influence;
}

const chunks = [binary];
let offset = binary.length;
function accessor(data, componentType, type, count, target) {
  const padding = (4 - offset % 4) % 4;
  if (padding) chunks.push(Buffer.alloc(padding));
  offset += padding;
  const view = scene.bufferViews.push({ buffer: 0, byteOffset: offset, byteLength: data.length, ...(target ? { target } : {}) }) - 1;
  chunks.push(data);
  offset += data.length;
  return scene.accessors.push({ bufferView: view, componentType, type, count }) - 1;
}

const joints = Buffer.alloc(positions.count * 8);
const skinWeights = Buffer.alloc(positions.count * 16);
const bounds = [[Infinity, Infinity, Infinity], [-Infinity, -Infinity, -Infinity]];
const welded = new Map();
const vertices = [];
const anchors = [];
function transformed(index, isPosition) {
  const attribute = scene.accessors[index];
  const view = scene.bufferViews[attribute.bufferView];
  const vertexOffset = (view.byteOffset ?? 0) + (attribute.byteOffset ?? 0);
  const stride = view.byteStride ?? 12;
  const result = Buffer.alloc(attribute.count * 12);
  for (let i = 0; i < attribute.count; i++) {
    const at = vertexOffset + i * stride;
    const raw = [binary.readFloatLE(at), -binary.readFloatLE(at + 8), binary.readFloatLE(at + 4)];
    const vector = isPosition ? point(raw) : raw;
    vector.forEach((v, k) => result.writeFloatLE(v, i * 12 + k * 4));
    if (!isPosition) continue;
    vector.forEach((v, k) => {
      bounds[0][k] = Math.min(bounds[0][k], v);
      bounds[1][k] = Math.max(bounds[1][k], v);
    });
    // UV and normal seams split vertices in GLTF. Skin both copies from the
    // same position and connectivity so they stay together in motion.
    const key = raw.map(v => Math.round(v*100000)).join(",");
    if (!welded.has(key)) {
      welded.set(key,anchors.length);
      anchors.push({ raw, neighbors:new Set() });
    }
    vertices.push(welded.get(key));
  }
  return accessor(result, 5126, "VEC3", attribute.count, 34962);
}

function bindMesh() {
  const index = scene.accessors[primitive.indices];
  const view = scene.bufferViews[index.bufferView];
  const origin = (view.byteOffset ?? 0)+(index.byteOffset ?? 0);
  const width = {5121:1,5123:2,5125:4}[index.componentType];
  const vertexAt = i => vertices[binary.readUIntLE(origin+i*width,width)];
  for (let i=0;i<index.count;i+=3) {
    const triangle = [vertexAt(i),vertexAt(i+1),vertexAt(i+2)];
    for (let side=0;side<3;side++) {
      const a = triangle[side];
      const b = triangle[(side+1)%3];
      if (a===b || Math.hypot(...subtract(anchors[a].raw,anchors[b].raw))>.055) continue;
      anchors[a].neighbors.add(b);
      anchors[b].neighbors.add(a);
    }
  }
  let blends = anchors.map(anchor => weights(anchor.raw));
  // Smooth the transition at folds and the roots of the fingers without
  // moving vertices or mixing separate parts solely because they are nearby.
  for (let pass=0;pass<14;pass++) {
    blends = anchors.map(({ neighbors,raw },i) => {
      const cloth = Math.abs(raw[0])<.29 && raw[1]>.11 && raw[1]<.955;
      if (!neighbors.size || (pass>=6 && !cloth)) return blends[i];
      const averaged = new Map([...blends[i]].map(([name,value]) => [name,value*.55]));
      for (const neighbor of neighbors) {
        for (const [name,value] of blends[neighbor]) averaged.set(name,(averaged.get(name) ?? 0)+value*.45/neighbors.size);
      }
      return averaged;
    });
  }
  for (const [i,vertex] of vertices.entries()) {
    const blend = [...blends[vertex]].sort((a,b) => b[1]-a[1]).slice(0,4);
    const sum = blend.reduce((total, [, weight]) => total + weight, 0);
    for (const [slot, [name, weight]] of blend.entries()) {
      joints.writeUInt16LE(bones.get(name).joint, i * 8 + slot * 2);
      skinWeights.writeFloatLE(weight / sum, i * 16 + slot * 4);
    }
  }
}

primitive.attributes.POSITION = transformed(primitive.attributes.POSITION, true);
scene.accessors[primitive.attributes.POSITION].min = bounds[0];
scene.accessors[primitive.attributes.POSITION].max = bounds[1];
primitive.attributes.NORMAL = transformed(primitive.attributes.NORMAL, false);
bindMesh();
primitive.attributes.JOINTS_0 = accessor(joints, 5123, "VEC4", positions.count, 34962);
primitive.attributes.WEIGHTS_0 = accessor(skinWeights, 5126, "VEC4", positions.count, 34962);
const inverse = Buffer.alloc(bones.size * 64);
for (const { joint, global, basis } of bones.values()) {
  const [x, y, z] = basis;
  const t = basisCoordinates(basis, times(global, -1));
  [x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, ...t, 1]
    .forEach((value, i) => inverse.writeFloatLE(value, joint * 64 + i * 4));
}
scene.skins = [{ name: "Sofia", joints: [...bones.values()].map(b => b.index), skeleton: bones.get("hip").index,
  inverseBindMatrices: accessor(inverse, 5126, "MAT4", bones.size) }];
scene.nodes[0] = { name: "SofiaMesh", mesh: 0, skin: 0 };
scene.scenes[scene.scene ?? 0].nodes = [bones.get("hip").index, 0];
scene.asset.generator = "UBERSHRIKE Sofia rig";
const combined = Buffer.concat(chunks);
for (const image of scene.images) {
  const view = scene.bufferViews[image.bufferView];
  image.uri = "Sofia_" + image.name + ".png";
  writeFileSync(join(dirname(destination), image.uri),
    combined.subarray(view.byteOffset, view.byteOffset + view.byteLength));
  delete image.bufferView;
  delete image.mimeType;
}
// Only keep the buffers that are reachable from the generated mesh and skin.
const used = new Set([...Object.values(primitive.attributes), primitive.indices, scene.skins[0].inverseBindMatrices]);
const views = [];
const accessors = [];
const packed = [];
let packedSize = 0;
const remap = new Map();
for (const index of used) {
  const attribute = scene.accessors[index];
  const view = scene.bufferViews[attribute.bufferView];
  const alignment = (4 - packedSize % 4) % 4;
  if (alignment) packed.push(Buffer.alloc(alignment));
  packedSize += alignment;
  packed.push(combined.subarray(view.byteOffset ?? 0, (view.byteOffset ?? 0) + view.byteLength));
  const viewIndex = views.push({ ...view, byteOffset: packedSize }) - 1;
  packedSize += view.byteLength;
  remap.set(index, accessors.push({ ...attribute, bufferView: viewIndex }) - 1);
}
for (const key of Object.keys(primitive.attributes)) primitive.attributes[key] = remap.get(primitive.attributes[key]);
primitive.indices = remap.get(primitive.indices);
scene.skins[0].inverseBindMatrices = remap.get(scene.skins[0].inverseBindMatrices);
scene.accessors = accessors;
scene.bufferViews = views;
scene.buffers[0].byteLength = packedSize;
const text = Buffer.from(JSON.stringify(scene));
const json = Buffer.concat([text, Buffer.alloc((4 - text.length % 4) % 4, 0x20)]);
const data = Buffer.concat([...packed, Buffer.alloc((4 - packedSize % 4) % 4)]);
const header = Buffer.alloc(20);
header.writeUInt32LE(0x46546c67);
header.writeUInt32LE(2, 4);
header.writeUInt32LE(28 + json.length + data.length, 8);
header.writeUInt32LE(json.length, 12);
header.writeUInt32LE(0x4e4f534a, 16);
const binHeader = Buffer.alloc(8);
binHeader.writeUInt32LE(data.length);
binHeader.writeUInt32LE(0x004e4942, 4);
writeFileSync(destination, Buffer.concat([header, json, binHeader, data]));
