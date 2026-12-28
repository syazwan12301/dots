// Draws a game state with the shader, meshes and textures the app uses, through WebGL 2.
// Game states are JSON; README.md lists the fields.

import { curve, heldTime, playEffects } from './effects.js';

export { heldTime };

const MAP = 128;
const wrap = (column, row) => ((row & 127) * MAP + (column & 127)) * 4;

export async function load() {
  const [core, fx] = await Promise.all(['WorldCore', 'FxCore'].map(async (name) =>
    (await fetch(`/Dots/Render/${name}.h`, { cache: 'no-store' })).text()));
  return core.replace('#include "FxCore.h"', () => fx);
}

/// A state as it is at its `moment`: wherever a number belongs, `{"keys": [[seconds, value], …]}` may stand.
function atMoment(value, moment) {
  if (Array.isArray(value)) return value.map((v) => atMoment(v, moment));
  if (!value || typeof value !== 'object') return value;
  if (value.keys) return curve(value.keys, moment);
  return Object.fromEntries(Object.entries(value).map(([name, v]) => [name, atMoment(v, moment)]));
}

// MARK: Places

const SURFACES = ['stone', 'ice', 'wet'], ABYSSES = ['fog', 'water', 'cloud', 'ember', 'sea'], AIRS = ['ash', 'snow', 'rain'];
const swift = new Map();
const readSwift = async (path) => {
  if (!swift.has(path)) swift.set(path, await (await fetch(path, { cache: 'no-store' })).text());
  return swift.get(path);
};

/// What the app's own tables say of a place: the plan of its field, its light and what lies below.
async function readPlace(name) {
  const [fields, moods, looks] = await Promise.all(['Rules/Field', 'Rules/StageMood', 'Render/PlaceLook'].map((file) => readSwift(`/Dots/${file}.swift`)));
  const plan = fields.match(new RegExp(`case \\.${name}: (\\[[^\\]]*\\])`));
  const mood = moods.match(new RegExp(`case \\.${name}: StageMood\\(([\\s\\S]*?)\\)\\n\\s*(?://|case|\\})`));
  const look = looks.match(new RegExp(`case \\.${name}: PlaceLook\\((.*)\\)`));
  if (!plan || !mood || !look) throw new Error(`no place "${name}": Field.swift, StageMood.swift and PlaceLook.swift must each have it`);
  const three = (text, key) => text.match(new RegExp(`${key}: SIMD3\\(([^)]*)\\)`))[1].split(',').map(Number);
  const one = (text, key, other) => Number(text.match(new RegExp(`${key}: ([-0-9.]+)`))?.[1] ?? other);
  const word = (text, key, words) => words.indexOf(text.match(new RegExp(`${key}: \\.(\\w+)`))?.[1] ?? words[0]);
  const rows = JSON.parse(plan[1]);
  const wide = Math.max(...rows.map((row) => row.length));
  return {
    rows, origin: [-Math.floor(wide / 2), -Math.floor(rows.length / 2)],
    mood: [...three(mood[1], 'sun'), one(mood[1], 'fog', 1)], mood2: [...three(mood[1], 'sky'), one(mood[1], 'embers', 0)],
    sun: [...three(mood[1], 'sunDirection'), 3 * one(mood[1], 'sunStrength', 1)],
    place: [...three(look[1], 'fog'), one(look[1], 'depth')],
    place2: [word(mood[1], 'surface', SURFACES), word(mood[1], 'abyss', ABYSSES), one(mood[1], 'underlight', 0), one(look[1], 'thickness')],
    place4: [...three(look[1], 'below'), 0], place5: [...three(look[1], 'smoke'), word(look[1], 'air', AIRS)],
  };
}

/// `field` is the name of a place, or `{place, rows, origin}` for ground of its own. What the state sets itself wins.
async function settle(state) {
  if (!state.field) return state;
  const own = typeof state.field === 'string' ? { place: state.field } : state.field;
  const { rows, origin, ...light } = await readPlace(own.place);
  const field = { rows: own.rows ?? rows, origin: own.origin ?? (own.rows ? [0, 0] : origin) };
  const wide = Math.max(...field.rows.map((row) => row.length));
  const half = [wide / 2, field.rows.length / 2];
  const middle = [0, 1].map((k) => field.origin[k] + half[k] - 0.5);
  const turn = state.turn?.[3] === 2;
  const [near, far] = state.rim ?? (turn ? [0, 1] : [1, 0]);
  const settled = { ...light, place3: [near, far, 1, state.matchPoint ?? 0], place6: [...middle, ...half], ...state, field };
  settled.place4 = [...settled.place4.slice(0, 3), state.lightning ?? settled.place4[3]];
  settled.camera = fit(settled, middle, half);
  return settled;
}

/// The camera that shows the whole field between the scores and the skills, unless the state has its own.
/// `camera.span` is where its far and near edge come to lie, from 1 at the top of the picture to -1.
function fit(state, middle, half) {
  const camera = { tilt: 28, tangent: 0.20, yaw: 0, span: [0.44, -0.76], margin: 0.22, ...state.camera };
  if (camera.distance) return camera;
  const [width, height] = state.crop?.whole ?? state.size ?? [590, 1278];
  const across = camera.tangent * (width / height), tilt = (camera.tilt * Math.PI) / 180;
  const up = (z, distance) => (-z * Math.cos(tilt)) / (distance - z * Math.sin(tilt)) / camera.tangent;
  let shift = 0, distance = 0;
  for (let i = 0; i < 30; i++) {
    const near = half[1] - shift;
    distance = near * Math.sin(tilt) + (half[0] + camera.margin) / across;
    while (up(-half[1] - shift, distance) - up(near, distance) > camera.span[0] - camera.span[1]) distance *= 1.01;
    const off = (camera.span[0] + camera.span[1] - up(-half[1] - shift, distance) - up(near, distance)) / 2;
    shift += (off * distance * camera.tangent) / Math.cos(tilt);
  }
  const points = width / 393, scale = height / 2 / camera.tangent / points;
  const far = -half[1] - shift;
  const deep = (up(far, distance) - up(far + 1, distance)) * (height / 2) / points;
  camera.report = `tilt ${camera.tilt} tangent ${camera.tangent}: distance ${distance.toFixed(1)}, middle ${shift.toFixed(2)} below the field's, near row ${(scale / (distance - (half[1] - shift) * Math.sin(tilt))).toFixed(1)} pt wide, far row ${(scale / (distance - far * Math.sin(tilt))).toFixed(1)} wide and ${deep.toFixed(1)} deep`;
  return { ...camera, distance, center: [middle[0], middle[1] + shift] };
}

// MARK: Board

const KINDS = { o: [1], x: [2], w: [3], O: [1, 'ghost'], X: [2, 'ghost'], q: [1, 'bounty'], k: [2, 'bounty'] };

function readStones(state) {
  const [left, top] = state.origin ?? [0, 0];
  const stones = new Map();
  (state.rows ?? []).forEach((line, y) => {
    [...line.replaceAll(' ', '')].forEach((letter, x) => {
      if (!KINDS[letter]) return;
      const [kind, extra] = KINDS[letter];
      const spot = [left + x, top + y];
      stones.set(String(spot), { spot, kind, ghost: extra === 'ghost', bounty: extra === 'bounty' });
    });
  });
  return stones;
}

/// Points a player has closed off around at least one enemy stone.
function findCaptures(stones) {
  const all = [...stones.values()];
  if (!all.length) return [];
  const xs = all.map((s) => s.spot[0]), ys = all.map((s) => s.spot[1]);
  const box = [Math.min(...xs) - 1, Math.min(...ys) - 1, Math.max(...xs) + 1, Math.max(...ys) + 1];
  const captures = [];
  for (const player of [1, 2]) {
    const seen = new Set();
    for (const prisoner of all.filter((s) => s.kind === 3 - player)) {
      if (seen.has(String(prisoner.spot))) continue;
      const region = [], queue = [prisoner.spot], here = new Set([String(prisoner.spot)]);
      let isClosed = true;
      while (queue.length) {
        const [x, y] = queue.pop();
        if (x <= box[0] || y <= box[1] || x >= box[2] || y >= box[3]) { isClosed = false; break; }
        region.push([x, y]);
        for (const next of [[x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]]) {
          const key = String(next);
          if (here.has(key) || stones.get(key)?.kind === player) continue;
          here.add(key);
          queue.push(next);
        }
      }
      if (!isClosed) continue;
      region.forEach((p) => seen.add(String(p)));
      captures.push({ player, region });
    }
  }
  return captures;
}

/// The same squares and border lines as CaptureOutline.swift, as the codes GROUND holds.
function outline({ player, region }, ground) {
  const inside = new Set(region.map(String));
  const has = (x, y) => inside.has(String([x, y]));
  const squares = new Map();
  for (const [x, y] of region) {
    for (const [i, j] of [[-1, -1], [0, -1], [-1, 0], [0, 0]]) squares.set(String([x + i, y + j]), [x + i, y + j]);
  }
  const line = (a, b) => {
    if (b[1] < a[1] || (b[1] === a[1] && b[0] < a[0])) [a, b] = [b, a];
    const [dx, dy] = [b[0] - a[0], b[1] - a[1]];
    const bit = dy === 0 ? 1 : dx === 0 ? 2 : dx > 0 ? 4 : 8;
    const at = wrap(...a) + 2;
    ground[at] = ground[at] | (player === 1 ? bit : bit << 4);
  };
  for (const [x, y] of squares.values()) {
    const corners = [[x, y], [x + 1, y], [x + 1, y + 1], [x, y + 1]];
    const within = [0, 1, 2, 3].filter((i) => has(...corners[i]));
    const at = wrap(x, y);
    for (const corner of corners) ground[wrap(...corner) + 3] = 1;
    if (within.length === 1) {
      ground[at + player - 1] = 2 + within[0];
      line(corners[(within[0] + 3) % 4], corners[(within[0] + 1) % 4]);
    } else {
      ground[at + player - 1] = 1;
      corners.forEach((a, i) => {
        const b = corners[(i + 1) % 4];
        if (!has(...a) && !has(...b)) line(a, b);
      });
    }
  }
}

function buildMaps(state) {
  const cellA = new Float32Array(MAP * MAP * 4);
  const cellB = new Float32Array(MAP * MAP * 4);
  const ground = new Float32Array(MAP * MAP * 4);

  const mark = new Float32Array(MAP * MAP * 4);
  const fallen = [];
  if (state.field) {
    const [left, top] = state.field.origin;
    for (let i = 0; i < cellA.length; i += 4) cellA[i] = 4;
    state.field.rows.forEach((line, y) => [...line].forEach((letter, x) => {
      const at = wrap(left + x, top + y);
      if (letter === 'o') cellA[at + 1] = 1;
      if (letter === '.' || letter === 'f' || letter === '#') cellA[at] = 0;
      if (letter === 'f') fallen.push([left + x, top + y]);
    }));
  }
  // A position from a real match, as the rules print it.
  for (const [x, y, kind, dead, ghost, bounty] of state.dots ?? []) {
    cellA.set([kind, 1, dead || ghost ? 1 : 0, ghost ? 1 : 0], wrap(x, y));
    cellB[wrap(x, y)] = bounty ? 1 : 0;
  }
  for (const [x, y] of state.walls ?? []) cellA.set([3, 1, 0, 0], wrap(x, y));
  for (const [x, y, onyx, ember, links] of state.ground ?? []) {
    ground.set([onyx, ember, links], wrap(x, y));
    for (const [i, j] of [[0, 0], [1, 0], [0, 1], [1, 1]]) ground[wrap(x + i, y + j) + 3] = 1;
  }

  const stones = readStones(state);
  const captures = findCaptures(stones);

  for (const { spot, kind, ghost, bounty } of stones.values()) {
    const at = wrap(...spot);
    const dead = captures.some((c) => c.player !== kind && kind < 3 && c.region.some((p) => String(p) === String(spot)));
    cellA.set([kind, 1, dead || ghost ? 1 : 0, ghost ? 1 : 0], at);
    cellB[at] = bounty ? 1 : 0;
  }
  captures.forEach((capture) => outline(capture, ground));

  for (const spot of fallen) if (!stones.has(String(spot))) cellA.set([5, 1, 1, 0], wrap(...spot));
  for (const spot of state.broken ?? []) cellA.set([4, 0, 0, 0], wrap(...spot));
  if (state.field) {
    const AROUND = [[1, 0], [0, 1], [-1, 0], [0, -1], [1, 1], [-1, 1], [-1, -1], [1, -1]];
    for (let y = 0; y < MAP; y++) for (let x = 0; x < MAP; x++) {
      mark[wrap(x, y)] = AROUND.reduce((bits, [i, j], k) => bits | (cellA[wrap(x + i, y + j)] === 4 ? 1 << k : 0), 0);
    }
  }

  // The newest capture spreads out from the last stone.
  if (state.reveal) {
    const { from, age } = state.reveal;
    for (let row = from[1] - 20; row < from[1] + 20; row++) {
      for (let column = from[0] - 20; column < from[0] + 20; column++) {
        const at = wrap(column, row);
        if (!ground[at + 3]) continue;
        const delay = Math.hypot(column - from[0], row - from[1]) * 0.05;
        ground[at + 3] = Math.min(1, Math.max(0, (age - delay) / 0.6));
      }
    }
  }
  for (const [spot, values] of Object.entries(state.cells ?? {})) {
    const at = wrap(...spot.split(',').map(Number));
    for (const [name, value] of Object.entries(values)) {
      const slot = { kind: 0, presence: 1, captured: 2, ghost: 3 }[name];
      const sign = { crack: 1, notch: 2, refused: 3 }[name];
      if (slot !== undefined) cellA[at + slot] = value;
      else if (sign !== undefined) mark[at + sign] = value;
      else cellB[at + { bounty: 0, flash: 1, mark: 2, press: 3 }[name]] = value;
    }
  }
  const links = linkUp(cellA, ground);
  for (const [x, y, slot, value] of state.wishes ?? []) links[wrap(x, y) + ['e', 's', 'se', 'sw'].indexOf(slot)] = value;
  return { cellA, cellB, ground, links, mark, stones };
}

/// The box around every fighter, as its middle and half its size: where the battle is lit.
function around(state) {
  const spots = [
    ...(state.dots ?? []).map(([x, y]) => [x, y]),
    ...[...readStones(state).values()].filter((stone) => stone.kind < 3).map((stone) => stone.spot),
  ];
  if (!spots.length) return [...(state.camera?.center ?? [0, 0]), 0, 0];
  const low = [0, 1].map((k) => Math.min(...spots.map((spot) => spot[k])));
  const high = [0, 1].map((k) => Math.max(...spots.map((spot) => spot[k])));
  return [(low[0] + high[0]) / 2, (low[1] + high[1]) / 2, (high[0] - low[0]) / 2, (high[1] - low[1]) / 2];
}

/// Links from each living fighter to its neighbours east, south, south-east and south-west:
/// above zero for the Vigil, below for the Brood. A closed ring's own border stands in for its links.
function linkUp(cellA, ground) {
  const links = new Float32Array(MAP * MAP * 4);
  const living = (x, y) => {
    const at = wrap(x, y);
    const taken = cellA[at + 2] > 0 && !cellA[at + 3];
    return (cellA[at] === 1 || cellA[at] === 2) && cellA[at + 1] > 0.5 ? (taken ? 0 : cellA[at]) : 0;
  };
  for (let y = 0; y < MAP; y++) for (let x = 0; x < MAP; x++) {
    const kind = living(x, y);
    if (!kind) continue;
    [[1, 0], [0, 1], [1, 1], [-1, 1]].forEach(([i, j], slot) => {
      if (living(x + i, y + j) !== kind) return;
      // Two straight steps say as much as the diagonal beside them.
      if (i && j && (living(x + i, y) === kind || living(x, y + j) === kind)) return;
      if (ground[wrap(x, y) + 2] & (1 << (slot + (kind === 2 ? 4 : 0)))) return;
      links[wrap(x, y) + slot] = kind === 1 ? 1 : -1;
    });
  }
  return links;
}

// MARK: Matrices, column by column, clip space as Metal has it (z 0…1)

const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const unit = (a) => a.map((v) => v / Math.hypot(...a));
const view = (x, y, z, p) => [x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, -dot(x, p), -dot(y, p), -dot(z, p), 1];
const multiply = (a, b) => {
  const out = new Array(16).fill(0);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) for (let k = 0; k < 4; k++) out[c * 4 + r] += a[k * 4 + r] * b[c * 4 + k];
  return out;
};

function buildUniforms(state, width, height, fx) {
  const camera = { center: [0, 0], distance: 21, tilt: 38, yaw: 0, tangent: 0.32, height: 0, ...state.camera };
  camera.center = [camera.center[0] + fx.shake[0], camera.center[1] + fx.shake[1]];
  camera.height += fx.shake[2];
  camera.distance *= 1 - fx.push;
  const tilt = (camera.tilt * Math.PI) / 180, yaw = (camera.yaw * Math.PI) / 180;
  const back = [Math.sin(tilt) * Math.sin(yaw), Math.cos(tilt), Math.sin(tilt) * Math.cos(yaw)];
  const right = [Math.cos(yaw), 0, -Math.sin(yaw)];
  const up = cross(back, right);
  const place = [
    camera.center[0] + back[0] * camera.distance, camera.height + back[1] * camera.distance,
    camera.center[1] + back[2] * camera.distance,
  ];
  const aspect = width / height, [near, far] = [0.5, 400];
  const lens = [
    1 / (camera.tangent * aspect), 0, 0, 0, 0, 1 / camera.tangent, 0, 0,
    0, 0, far / (near - far), -1, 0, 0, (near * far) / (near - far), 0,
  ];
  const sun = state.sun ?? [-0.66, 0.5, -0.56, 3];
  const toSun = unit(sun.slice(0, 3));

  // The shadow map covers the part of the ground the camera sees.
  const x = unit(cross([0, 1, 0], toSun)), y = cross(toSun, x);
  let low = [1e9, 1e9, 1e9], high = [-1e9, -1e9, -1e9];
  for (const [i, j] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) {
    const ray = [0, 1, 2].map((k) => right[k] * i * camera.tangent * aspect + up[k] * j * camera.tangent - back[k]);
    const reach = Math.min(ray[1] < -0.02 ? -place[1] / ray[1] : 1e9, camera.distance * 2.2);
    for (const h of [0, 1.7]) {
      const at = [place[0] + ray[0] * reach, h, place[2] + ray[2] * reach];
      [x, y, toSun].forEach((axis, k) => { low[k] = Math.min(low[k], dot(axis, at)); high[k] = Math.max(high[k], dot(axis, at)); });
    }
  }
  if (state.hero) { low = [-14, -14, -20]; high = [14, 14, 20]; }
  const [w, h, d] = [0, 1, 2].map((k) => high[k] - low[k]);
  const shadowMatrix = [
    2 * x[0] / w, 2 * y[0] / h, -toSun[0] / (d + 4), 0, 2 * x[1] / w, 2 * y[1] / h, -toSun[1] / (d + 4), 0,
    2 * x[2] / w, 2 * y[2] / h, -toSun[2] / (d + 4), 0,
    -(high[0] + low[0]) / w, -(high[1] + low[1]) / h, (high[2] + 2) / (d + 4), 1,
  ];
  return {
    cameraToWorld: [...right, 0, ...up, 0, ...back, 0, ...place, 1],
    lens: [camera.tangent, aspect, width, height],
    viewProjection: multiply(lens, view(right, up, back, place)),
    shadowMatrix,
    time: [(state.time ?? 12) + (state.moment ?? 0), state.seed ?? 0.37, state.reduceMotion ? 1 : 0, state.quality ?? 2],
    turn: state.turn ?? [0, 0, 0, 1],
    pulse: state.pulse ?? [0, 0, -1, 0],
    twist: state.twist ?? [0, 0, 0, 0],
    mood: state.mood ?? [1.0, 0.8, 0.56, 1],
    mood2: state.mood2 ?? [0.42, 0.52, 0.68, 0.08],
    sun: [...toSun, sun[3] ?? 3],
    hero: state.hero ?? [0, 0, 0, 1],
    access: state.access ?? [0, 0, 0, 0],
    capture: state.capture ?? [0, 0, 0, -1],
    pool: state.pool ?? around(state),
    dim: fx.dim,
    ...Object.fromEntries([0, 1, 2, 3, 4, 5].flatMap((i) => [
      [`lamp${i}`, fx.lamps[i]?.place ?? [0, 0, 0, 0]], [`tint${i}`, fx.lamps[i]?.tint ?? [0, 0, 0, 0]],
    ])),
    ...Object.fromEntries(['place', 'place2', 'place3', 'place4', 'place5', 'place6'].map((name) => [name, state[name] ?? [0, 0, 0, 0]])),
  };
}

// MARK: Assets

async function readUnit(name) {
  const response = await fetch(`/Dots/Models/${name}.unit`);
  if (!response.ok) return null;
  const buffer = await response.arrayBuffer();
  const length = new DataView(buffer).getUint32(4, true);
  const about = JSON.parse(new TextDecoder().decode(new Uint8Array(buffer, 8, length)));
  return { name, about, blob: buffer.slice(Math.ceil((8 + length) / 16) * 16) };
}

const picture = async (name) => {
  const response = await fetch(`/assets/textures/${name}.png`);
  return response.ok ? createImageBitmap(await response.blob(), { premultiplyAlpha: 'none', colorSpaceConversion: 'none' }) : null;
};

function uploadTexture(gl, image, isColor, blank) {
  const id = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, id);
  const format = isColor ? gl.SRGB8_ALPHA8 : gl.RGBA8;
  if (image) gl.texImage2D(gl.TEXTURE_2D, 0, format, gl.RGBA, gl.UNSIGNED_BYTE, image);
  else gl.texImage2D(gl.TEXTURE_2D, 0, format, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(blank));
  gl.generateMipmap(gl.TEXTURE_2D);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
  const sharp = gl.getExtension('EXT_texture_filter_anisotropic');
  if (sharp) gl.texParameterf(gl.TEXTURE_2D, sharp.TEXTURE_MAX_ANISOTROPY_EXT, 4);
  return id;
}

// Small props share one set of textures, and so do the far arches.
const sharedSurface = (name) => (name.startsWith('prop-') ? 'props' : name.startsWith('debris-') ? 'debris' : name.startsWith('arch-') ? 'arch' : name.startsWith('slab') ? 'ground' : name);

const surfaces = new Map();
async function surface(gl, name) {
  if (!surfaces.has(name)) {
    const images = await Promise.all(['color', 'normal', 'orm'].map((kind) => picture(`${name}_${kind}`)));
    surfaces.set(name, {
      color: uploadTexture(gl, images[0], true, [120, 115, 110, 0]),
      normal: uploadTexture(gl, images[1], false, [128, 128, 255, 255]),
      orm: uploadTexture(gl, images[2], false, [255, 200, 0, 255]),
    });
  }
  return surfaces.get(name);
}

const parts = new Map();
/// One picture of numbers. Cells of an atlas must not run into each other, so its smallest copies are left out.
async function surfacePart(gl, name, isAtlas) {
  if (!parts.has(name)) {
    const image = await picture(name);
    if (!image) throw new Error(`assets/textures/${name}.png is missing`);
    parts.set(name, uploadTexture(gl, image, false));
    if (isAtlas) gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LOD, 4);
  }
  return parts.get(name);
}

let skyId;
async function skyTexture(gl) {
  skyId ??= uploadTexture(gl, await picture('sky'), false, [60, 65, 72, 255]);
  gl.bindTexture(gl.TEXTURE_2D, skyId);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  return skyId;
}

const models = new Map();
async function model(gl, name) {
  if (models.has(name)) return models.get(name);
  const file = await readUnit(name);
  if (!file) { models.set(name, null); return null; }
  const { about, blob } = file;
  const array = gl.createVertexArray();
  gl.bindVertexArray(array);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Uint8Array(blob, about.vertexOffset, about.vertexCount * 32), gl.STATIC_DRAW);
  gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 32, 0);
  gl.vertexAttribPointer(1, 2, gl.SHORT, true, 32, 12);
  gl.vertexAttribPointer(2, 2, gl.SHORT, true, 32, 16);
  gl.vertexAttribPointer(3, 2, gl.HALF_FLOAT, false, 32, 20);
  gl.vertexAttribIPointer(4, 4, gl.UNSIGNED_BYTE, 32, 24);
  gl.vertexAttribPointer(5, 4, gl.UNSIGNED_BYTE, true, 32, 28);
  for (let i = 0; i < 6; i++) gl.enableVertexAttribArray(i);
  const instances = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, instances);
  for (let i = 0; i < 4; i++) {
    gl.vertexAttribPointer(6 + i, 4, gl.FLOAT, false, 64, i * 16);
    gl.vertexAttribDivisor(6 + i, 1);
    gl.enableVertexAttribArray(6 + i);
  }
  const last = about.lods.reduce((most, lod) => Math.max(most, lod.first + lod.count), 0);
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint8Array(blob, about.indexOffset, last * about.indexSize), gl.STATIC_DRAW);
  gl.bindVertexArray(null);

  const bones = Array.isArray(about.bones) ? about.bones.length : about.bones ?? 0;
  let skin = null;
  if (bones) {
    const frames = Object.values(about.clips).reduce((most, clip) => Math.max(most, clip.first + clip.count), 0);
    skin = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, skin);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, bones * 3, frames, 0, gl.RGBA, gl.HALF_FLOAT,
      new Uint16Array(blob, about.skinOffset, bones * 3 * frames * 4));
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  }
  const made = { name, about, array, instances, skin, indexType: about.indexSize === 4 ? gl.UNSIGNED_INT : gl.UNSIGNED_SHORT };
  models.set(name, made);
  return made;
}

// MARK: Who stands where

const CLIPS = ['idle', 'arrive', 'brace', 'strike', 'cheer', 'roar', 'cast', 'strike2', 'flinch', 'petrify', 'wake', 'die', 'fidget', 'rest'];
const LOOKS = { 1: ['shieldbearer', 'halberdier', 'veteran'], 2: ['ravener', 'brute', 'maw'] };
const chance = (x, y, salt) => {
  const v = Math.sin(x * 127.1 + y * 311.7 + salt * 74.7) * 43758.5453;
  return v - Math.floor(v);
};

const uniformDepth = (state) => state.place?.[3] ?? 0;

/// The instances of each model, 16 floats each, as `UnitInstance` in the app.
async function placeUnits(gl, state, maps, fx) {
  const groups = new Map();
  const add = (name, values) => { if (!groups.has(name)) groups.set(name, []); groups.get(name).push(...values); };
  const row = (about, clip, seconds) => {
    const c = about.clips?.[clip] ?? Object.values(about.clips ?? {})[0];
    if (!c) return 0;
    const at = seconds * c.fps, last = Math.max(1, c.count - 1);
    return c.first + (c.loop ? at % last : Math.min(at, last));
  };
  const named = (about, clip, who) => {
    const other = { strike2: 'strike', rest: 'idle' }[clip];
    const name = about.clips[clip] ? clip : about.clips[other] ? other : null;
    if (name) return { name, ...about.clips[name] };
    if (!CLIPS.includes(clip)) throw new Error(`unknown clip "${clip}". There are ${CLIPS.join(' ')}`);
    // Not made yet for this figure.
    console.warn(`${who} has no clip "${clip}" and rests instead`);
    return { name: 'idle', ...about.clips.idle };
  };
  const walls = [];
  for (const name of ['wall', 'wall-a', 'wall-b', 'wall-c', 'wall-d']) if (await model(gl, name)) walls.push(name);
  const fighters = [];
  for (let r = 0; r < MAP; r++) for (let c = 0; c < MAP; c++) {
    const at = (r * MAP + c) * 4;
    if (!maps.cellA[at] || maps.cellA[at] === 4) continue;
    const middle = state.camera?.center ?? [0, 0];
    const near = (v, m) => v + Math.round((m - v) / MAP) * MAP;
    fighters.push({ x: near(c, middle[0]), y: near(r, middle[1]), a: maps.cellA.slice(at, at + 4), b: maps.cellB.slice(at, at + 4) });
  }
  for (const f of fighters) {
    const seed = chance(f.x, f.y, 1);
    if (f.a[0] === 3) {
      const name = walls.length ? walls[Math.floor(chance(f.x, f.y, 5) * walls.length)] : 'wall';
      add(name, [f.x, 0, f.y, Math.floor(seed * 4) * Math.PI / 2, 0, 0, 1, 1, 0, 0, 0, f.a[1], 0, seed, 0, 0]);
      continue;
    }
    const extra = state.units?.[`${f.x},${f.y}`] ?? {};
    if (f.a[0] === 5) {
      // One of the fallen: a soldier in stone with gold in his cracks.
      const name = extra.model ?? (f.y < 0 ? 'halberdier' : 'shieldbearer');
      const { about } = await model(gl, name);
      const pose = row(about, about.clips[extra.clip] ? extra.clip : 'idle', extra.at ?? 0.4);
      add(name, [f.x, 0, f.y, ((extra.turn ?? (f.y < 0 ? 20 : 200)) * Math.PI) / 180, pose, pose, 1, 1.12, 1, 0, 2 + f.a[3], f.a[1], 1, seed, 0, 0]);
      continue;
    }
    let look = extra.model ?? LOOKS[f.a[0]][Math.floor(chance(f.x, f.y, 2) * 3)];
    let made = await model(gl, look);
    for (const other of LOOKS[f.a[0]]) if (!made) { look = other; made = await model(gl, other); }
    if (!made) continue;
    // Everyone faces the nearest enemy, a little off so that ranks look alive.
    let turn = 0, best = 1e9;
    for (const e of fighters) {
      const away = Math.hypot(e.x - f.x, e.y - f.y);
      if (e.a[0] === 3 - f.a[0] && away < best) { best = away; turn = Math.atan2(e.x - f.x, e.y - f.y); }
    }
    turn += (chance(f.x, f.y, 3) - 0.5) * 0.7;
    if (extra.turn !== undefined) turn = (extra.turn * Math.PI) / 180;
    const now = (state.time ?? 0) + (state.moment ?? 0);
    const resting = row(made.about, 'idle', now * (0.9 + 0.2 * seed) + seed * 9);
    let [pose, held, weight] = [resting, resting, 1];
    if (extra.start !== undefined) {
      // Starts within the film, and blends out of rest and back into it as in the app.
      const clip = named(made.about, extra.clip, look), since = (state.moment ?? 0) - extra.start, length = (clip.count - 1) / clip.fps;
      if (since > 0 && (since < length || extra.hold)) {
        pose = row(made.about, clip.name, since);
        weight = Math.min(1, since / 0.10, extra.hold ? 1 : (length - since) / 0.15);
      }
    } else if (extra.clip || extra.at !== undefined) {
      pose = held = row(made.about, extra.clip ? named(made.about, extra.clip, look).name : 'idle', extra.at ?? 0);
    }
    const stone = extra.stone ?? f.a[2];
    add(look, [f.x, extra.lift ?? 0, f.y, turn, pose, held, weight, 1.05 + 0.08 * chance(f.x, f.y, 4),
      stone, f.a[3], f.b[0], f.a[1], f.a[0], seed, extra.flash ?? f.b[1], extra.linked ?? Math.min(f.b[2], 0)]);
  }
  // Dressing between the crossings, away from anyone's feet, as the app scatters it.
  for (const [i, name] of (state.scatter ?? []).entries()) {
    const [cx, cy] = (state.camera?.center ?? [0, 0]).map(Math.round);
    for (let y = cy - 14; y < cy + 12; y++) for (let x = cx - 9; x < cx + 9; x++) {
      if (chance(x, y, 11) > 0.30 || [[0, 0], [1, 0], [0, 1], [1, 1]].some(([i, j]) => maps.cellA[wrap(x + i, y + j)] === 4) || Math.floor(chance(x, y, 12) * state.scatter.length) !== i) continue;
      const at = [x + 0.38 + 0.24 * chance(x, y, 13), y + 0.38 + 0.24 * chance(x, y, 14)];
      add(name, [at[0], 0, at[1], chance(x, y, 15) * 6.283, 0, 0, 1, 0.8 + 0.4 * chance(x, y, 16), 0, 0, 0, 1, 0, chance(x, y, 17), 0, 0]);
    }
  }
  for (const [i, p] of (state.props ?? []).entries()) {
    if (p.name.startsWith('slab')) {
      // A piece of ground beyond the field: its pattern comes from a square nobody can reach.
      add(p.name, [p.at[0], p.at[2] ?? 0, p.at[1], ((p.turn ?? 0) * Math.PI) / 180, 0, 0, 1, p.scale ?? 1, 40 + i, 0, 40 + i * 3, 1, 4, 0.3, 0, 0]);
      continue;
    }
    add(p.name, [p.at[0], p.at[2] ?? 0, p.at[1], ((p.turn ?? 0) * Math.PI) / 180, 0, 0, 1, p.scale ?? 1, 0, 0, 0, 1, p.force ?? 0, p.seed ?? 0.3, 0, 0]);
    if (p.mirror) add(`${p.name} mirror`, [p.at[0], -2 * uniformDepth(state) - (p.at[2] ?? 0), p.at[1], ((p.turn ?? 0) * Math.PI) / 180 + Math.PI, 0, 0, 1, -(p.scale ?? 1), 0, 0, 0, 1, 0, p.seed ?? 0.3, 0, 0]);
  }
  // Squares on their way down: [the square, how far it has fallen, turn, tumble, presence].
  for (const s of state.slabs ?? []) {
    const shape = ['slab', 'slab-b', 'slab-c'][Math.floor(chance(s.of[0], s.of[1], 21) * 3)];
    const [x, z] = s.at ?? s.of;
    add(shape, [x, -(s.fall ?? 0), z, ((s.turn ?? 0) * Math.PI) / 180, ...(s.tumble ?? [0, 0]), 1, s.scale ?? 1, s.of[0], 0, s.of[1], s.presence ?? 1, 4, chance(s.of[0], s.of[1], 22), s.place ?? 0, s.light ?? 0]);
  }
  for (const u of state.giants ?? []) {
    const made = await model(gl, u.name);
    if (!made) continue;
    const pose = row(made.about, u.clip ?? 'idle', u.time ?? 1);
    const held = u.held ? row(made.about, u.held.clip, u.held.time) : pose;
    add(u.name, [u.at[0], u.at[2] ?? 0, u.at[1], ((u.turn ?? 0) * Math.PI) / 180, pose, held, 1 - (u.held?.weight ?? 0), u.scale ?? 1, u.stone ?? 0, u.ghost ?? 0, u.bounty ?? 0, u.presence ?? 1, u.lies ? 5 : u.force, u.seed ?? 0.4, 0, u.linked ?? 0]);
  }
  for (const p of fx.pieces) {
    const other = `debris-${p.model}-b`;
    const name = p.seed > 0.5 && (await model(gl, other)) ? other : `debris-${p.model}`;
    if (!(await model(gl, name))) throw new Error(`Dots/Models/${name}.unit is missing`);
    const about = (await model(gl, name)).about;
    const wide = Math.max(...[0, 1, 2].map((k) => about.bounds.max[k] - about.bounds.min[k]));
    add(name, [...p.place, ...p.spin, 1, p.size / wide, 0, 0, 0, 1, 0, p.seed, 0, p.heat]);
  }
  const out = [];
  for (const [key, values] of groups) {
    const [name, isMirror] = key.split(' ');
    const made = await model(gl, name);
    if (made) out.push({ made, isSlab: name.startsWith('slab'), hasShadow: !isMirror && !name.startsWith('slab') && values[12] !== 5, values: new Float32Array(values), surface: await surface(gl, sharedSurface(name)) });
  }
  return out;
}

// MARK: Programs

const VARYINGS = (way) => `
${way} vec3 vWorld; ${way} vec3 vNormal; ${way} vec4 vTangent; ${way} vec2 vUV; ${way} vec3 vLocal; ${way} vec3 vGlow;
flat ${way} vec4 vState; flat ${way} vec4 vLook;`;
const TO_METAL_DEPTH = 'gl_Position.z = 2.0 * gl_Position.z - gl_Position.w;';
const UNIT_VERTEX = (isShadow, isSlab) => `
layout(location = 0) in vec3 aPosition; layout(location = 1) in vec2 aNormal; layout(location = 2) in vec2 aTangent;
layout(location = 3) in vec2 aUV; layout(location = 4) in uvec4 aBones; layout(location = 5) in vec4 aWeights;
layout(location = 6) in vec4 aPlace; layout(location = 7) in vec4 aPose; layout(location = 8) in vec4 aState; layout(location = 9) in vec4 aLook;
uniform bool isSkinned;
${VARYINGS('out')}
void main() {
  UnitPoint p;
  if (isSkinned) p = skinUnit(aPosition, aNormal, aTangent, aUV, ivec4(aBones), aWeights, aPlace, aPose, aState, aLook, SKIN_PASS);
  else p = ${isSlab ? 'placeSlab' : 'placeProp'}(aPosition, aNormal, aTangent, aUV, aPlace, aPose, aState, aLook, WORLD_PASS);
  vWorld = p.world; vNormal = p.normal; vTangent = p.tangent; vUV = p.uv; vLocal = p.local; vGlow = p.glow; vState = p.state; vLook = p.look;
  gl_Position = ${isShadow ? 'shadowPoint(p.world, WORLD_PASS)' : 'p.clip'};
  ${isShadow ? 'gl_Position.y = -gl_Position.y;' : ''}
  ${TO_METAL_DEPTH}
}`;
const UNIT_POINT = `
  UnitPoint p; p.world = vWorld; p.normal = vNormal; p.tangent = vTangent; p.uv = vUV; p.local = vLocal; p.glow = vGlow; p.state = vState; p.look = vLook;`;
const UNIT_FRAGMENT = `
uniform bool isSkinned;
${VARYINGS('in')}
out vec4 color;
void main() {${UNIT_POINT}
  color = isSkinned ? shadeUnit(p, SURFACE_PASS) : shadeProp(p, SURFACE_PASS);
  if (color.a < 0.5) discard;
  color = vec4(clamp(color.rgb, 0.0, 1000.0), 1.0);
}`;
const SLAB_FRAGMENT = `
${VARYINGS('in')}
out vec4 color;
void main() {${UNIT_POINT}
  p.clip = gl_FragCoord;
  color = shadeSlab(p, GROUND_PASS);
  if (color.a < 0.5) discard;
  color = vec4(clamp(color.rgb, 0.0, 1000.0), 1.0);
}`;
const SHADOW_FRAGMENT = `
${VARYINGS('in')}
void main() {${UNIT_POINT} if (p.state.w < 0.999 && unitCoverage(p) < 0.5) discard; }`;
const SPECTRE_FRAGMENT = `
${VARYINGS('in')}
out vec4 color;
void main() {${UNIT_POINT} if (p.state.y < 0.01) discard; color = shadeSpectre(p, WORLD_PASS); }`;
const GROUND_VERTEX = `
out vec3 vWorld;
void main() { GroundPoint p = placeGround(gl_VertexID, WORLD_PASS); vWorld = p.world; gl_Position = p.clip; ${TO_METAL_DEPTH} }`;
const GROUND_FRAGMENT = `
in vec3 vWorld;
out vec4 color;
void main() {
  GroundPoint p; p.world = vWorld; p.clip = gl_FragCoord;
  color = shadeGround(p, gl_FragDepth, GROUND_PASS);
  if (color.a < 0.0) discard;
  color = clamp(color, 0.0, 1000.0);
}`;
const SCREEN_VERTEX = `
void main() { gl_Position = vec4(vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2)) * 2.0 - 1.0, 1.0, 1.0); }`;
const SKY_FRAGMENT = `
uniform vec2 corner;
out vec4 color;
void main() { vec2 at = gl_FragCoord.xy - corner; color = vec4(shadeSky(vec2(at.x, U.lens.w - at.y), WORLD_PASS), 1.0); }`;
const SPARK_VERTEX = `
out vec2 vCorner; flat out vec4 vColor; flat out vec4 vKind;
void main() { SparkPoint p = placeSpark(gl_VertexID, gl_InstanceID, WORLD_PASS); vCorner = p.corner; vColor = p.color; vKind = p.kind; gl_Position = p.clip; ${TO_METAL_DEPTH} }`;
const SPARK_FRAGMENT = `
in vec2 vCorner; flat in vec4 vColor; flat in vec4 vKind;
out vec4 color;
void main() { SparkPoint p; p.corner = vCorner; p.color = vColor; p.kind = vKind; color = shadeSpark(p, WORLD_PASS); }`;
const FX_NAMES = ['place', 'aim', 'clock', 'kind', 'birth', 'motion', 'drift', 'body', 'turn', 'strip', 'sheet', 'grow', 'times', 'fade', 'more', 'path'];
const FX_VERTEX = `
uniform FxLayer layer;
out vec3 vWorld; out vec2 vUV; out vec2 vAcross; flat out vec4 vColor; flat out vec4 vWear; out vec4 vLight; flat out float vSoft;
void main() {
  FxPoint p = placeFx(gl_VertexID, gl_InstanceID, layer, FX_PASS);
  vWorld = p.world; vUV = p.uv; vAcross = p.across; vColor = p.color; vWear = p.wear; vLight = p.light; vSoft = p.soft;
  gl_Position = p.clip; ${TO_METAL_DEPTH}
}`;
const FX_FRAGMENT = (result) => `
uniform FxLayer layer;
in vec3 vWorld; in vec2 vUV; in vec2 vAcross; flat in vec4 vColor; flat in vec4 vWear; in vec4 vLight; flat in float vSoft;
out vec4 color;
void main() {
  FxPoint p; p.world = vWorld; p.uv = vUV; p.across = vAcross; p.color = vColor; p.wear = vWear; p.light = vLight; p.soft = vSoft;
  color = ${result};
}`;
const FILTER = (name) => `
uniform sampler2D image;
uniform vec2 size;
out vec4 color;
void main() { color = vec4(${name}(gl_FragCoord.xy / size, 1.0 / vec2(textureSize(image, 0)), image), 1.0); }`;
const FINISH = `
uniform sampler2D image;
uniform sampler2D bloom;
uniform vec2 size;
out vec4 color;
void main() {
  vec2 uv = gl_FragCoord.xy / size;
  color = vec4(finishFrame(texture(image, uv).rgb, texture(bloom, uv).rgb, vec2(uv.x, 1.0 - uv.y), U.lens, U.time, U.access), 1.0);
}`;

function compile(gl, vertex, fragment) {
  const program = gl.createProgram();
  for (const [type, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, text);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
    gl.attachShader(program, shader);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
  return program;
}

function plainTexture(gl, width, height, data) {
  const id = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, id);
  if (data) gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, width, height, 0, gl.RGBA, gl.FLOAT, data);
  else gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, width, height, 0, gl.RGBA, gl.HALF_FLOAT, null);
  const filter = data ? gl.NEAREST : gl.LINEAR;
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  return id;
}

const SHADOW = 2048;
let kit;

function setUp(gl, source, width, height) {
  const target = (w, h) => {
    const id = plainTexture(gl, w, h);
    const frame = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, frame);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, id, 0);
    return { id, frame, w, h };
  };
  const program = (vertex, fragment) => compile(gl, `#version 300 es\n${source}${vertex}`, `#version 300 es\n${source}${fragment}`);

  // Four samples a pixel, as in the app.
  const samples = gl.createFramebuffer();
  gl.bindFramebuffer(gl.FRAMEBUFFER, samples);
  for (const [format, at] of [[gl.RGBA16F, gl.COLOR_ATTACHMENT0], [gl.DEPTH_COMPONENT24, gl.DEPTH_ATTACHMENT]]) {
    const buffer = gl.createRenderbuffer();
    gl.bindRenderbuffer(gl.RENDERBUFFER, buffer);
    gl.renderbufferStorageMultisample(gl.RENDERBUFFER, 4, format, width, height);
    gl.framebufferRenderbuffer(gl.FRAMEBUFFER, at, gl.RENDERBUFFER, buffer);
  }

  const shadow = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, shadow);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.DEPTH_COMPONENT32F, SHADOW, SHADOW, 0, gl.DEPTH_COMPONENT, gl.FLOAT, null);
  for (const [name, value] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE],
    [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL]]) {
    gl.texParameteri(gl.TEXTURE_2D, name, value);
  }
  const shadowFrame = gl.createFramebuffer();
  gl.bindFramebuffer(gl.FRAMEBUFFER, shadowFrame);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, shadow, 0);

  return {
    source, width, height, samples, shadow, shadowFrame, empty: gl.createVertexArray(),
    blank: uploadTexture(gl, null, false, [0, 0, 0, 0]),
    shadowUnit: program(UNIT_VERTEX(true), SHADOW_FRAGMENT), unit: program(UNIT_VERTEX(false), UNIT_FRAGMENT),
    spectre: program(UNIT_VERTEX(false), SPECTRE_FRAGMENT), ground: program(GROUND_VERTEX, GROUND_FRAGMENT), slab: program(UNIT_VERTEX(false, true), SLAB_FRAGMENT),
    sky: program(SCREEN_VERTEX, SKY_FRAGMENT), spark: program(SPARK_VERTEX, SPARK_FRAGMENT),
    fx: program(FX_VERTEX, FX_FRAGMENT('min(shadeFx(p, layer, dFdx(vUV), dFdy(vUV), FX_PASS), vec4(1000.0))')), count: program(FX_VERTEX, FX_FRAGMENT('vec4(1.0, 0.0, 0.0, 0.0)')),
    cells: [0, 1, 2, 3, 4].map(() => plainTexture(gl, MAP, MAP, new Float32Array(MAP * MAP * 4))),
    prefilter: program(SCREEN_VERTEX, FILTER('bloomPrefilter')), down: program(SCREEN_VERTEX, FILTER('bloomDown')),
    up: program(SCREEN_VERTEX, FILTER('bloomUp')), finish: program(SCREEN_VERTEX, FINISH),
    hdr: target(width, height),
    levels: [2, 4, 8, 16, 32].map((n) => target(Math.ceil(width / n), Math.ceil(height / n))),
  };
}

// MARK: Drawing

/// Draws a state. With `state.cost` it only counts how often effects paint each pixel, and says so.
export async function render(canvas, given, source) {
  const state = await settle({ ...atMoment({ ...given, effects: undefined }, given.moment ?? 0), effects: given.effects });
  if (state.camera?.report && state.tell) console.warn(state.camera.report);
  const fx = await playEffects(state);
  const [width, height] = state.size ?? [590, 1278];
  if (canvas.width !== width || canvas.height !== height) [canvas.width, canvas.height] = [width, height];
  const gl = canvas.getContext('webgl2', { preserveDrawingBuffer: true, antialias: false });
  gl.getExtension('EXT_color_buffer_float');
  if (!kit || kit.source !== source || kit.width !== width || kit.height !== height) kit = setUp(gl, source, width, height);

  const maps = buildMaps(state);
  const cells = kit.cells;
  [maps.cellA, maps.cellB, maps.ground, maps.links, maps.mark].forEach((data, i) => {
    gl.bindTexture(gl.TEXTURE_2D, cells[i]);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, MAP, MAP, gl.RGBA, gl.FLOAT, data);
  });
  // `crop` draws a part of a larger picture: [x, y] of its corner and the whole size.
  const whole = state.crop?.whole ?? [width, height];
  const uniforms = buildUniforms(state, whole[0], whole[1], fx);
  const groups = await placeUnits(gl, state, maps, fx);
  const ground = await surface(gl, 'ground');
  const mud = await surface(gl, 'mud');
  const sky = await skyTexture(gl);

  const use = (program, inputs, flags = {}) => {
    gl.useProgram(program);
    for (const [name, value] of Object.entries(uniforms)) {
      const at = gl.getUniformLocation(program, `U.${name}`);
      if (at && value.length === 16) gl.uniformMatrix4fv(at, false, value);
      else if (at) gl.uniform4fv(at, value);
    }
    Object.entries({ cellA: cells[0], cellB: cells[1], groundMap: cells[2], skyMap: sky, ...inputs }).forEach(([name, id], slot) => {
      const at = gl.getUniformLocation(program, name);
      if (!at) return;
      gl.activeTexture(gl.TEXTURE0 + slot);
      gl.bindTexture(gl.TEXTURE_2D, id);
      gl.uniform1i(at, slot);
    });
    for (const [name, value] of Object.entries(flags)) gl.uniform1i(gl.getUniformLocation(program, name), value ? 1 : 0);
  };
  const maps3 = (s) => ({ colorMap: s.color, normalMap: s.normal, ormMap: s.orm });
  const drawUnits = (program, lit, filter = () => true, more = {}) => {
    for (const { made, values, surface: skin } of groups.filter(filter)) {
      use(program, { ...(lit ? { shadowMap: kit.shadow, ...maps3(skin) } : {}), skinMap: made.skin ?? kit.blank, ...more }, { isSkinned: !!made.skin });
      gl.bindVertexArray(made.array);
      gl.bindBuffer(gl.ARRAY_BUFFER, made.instances);
      gl.bufferData(gl.ARRAY_BUFFER, values, gl.DYNAMIC_DRAW);
      const lod = made.about.lods[Math.min(state.lod ?? 0, made.about.lods.length - 1)];
      gl.drawElementsInstanced(gl.TRIANGLES, lod.count, made.indexType, lod.first * made.about.indexSize, values.length / 16);
      gl.finish();
    }
    gl.bindVertexArray(kit.empty);
  };

  gl.enable(gl.DEPTH_TEST);
  gl.depthFunc(gl.LEQUAL);
  gl.bindFramebuffer(gl.FRAMEBUFFER, kit.shadowFrame);
  gl.viewport(0, 0, SHADOW, SHADOW);
  gl.clear(gl.DEPTH_BUFFER_BIT);
  drawUnits(kit.shadowUnit, false, (group) => group.hasShadow);

  gl.bindFramebuffer(gl.FRAMEBUFFER, kit.samples);
  const at = state.crop?.at ?? [0, 0];
  gl.viewport(-at[0], height + at[1] - whole[1], whole[0], whole[1]);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  const floor = { ...maps3(ground), mudColor: mud.color, mudNormal: mud.normal, mudOrm: mud.orm, linkMap: cells[3], markMap: cells[4] };
  drawUnits(kit.unit, true, (group) => !group.isSlab);
  drawUnits(kit.slab, true, (group) => group.isSlab, floor);
  // In bands, so that a slow software renderer never looks like a hung one.
  const inBands = (vertices) => {
    gl.enable(gl.SCISSOR_TEST);
    for (let y = 0; y < height; y += 256) {
      gl.scissor(0, y, width, 256);
      gl.drawArrays(gl.TRIANGLES, 0, vertices);
      gl.finish();
    }
    gl.disable(gl.SCISSOR_TEST);
  };
  // The sky comes first: the edge of the field and clear ice are blended over it.
  use(kit.sky, {});
  gl.uniform2f(gl.getUniformLocation(kit.sky, 'corner'), -at[0], height + at[1] - whole[1]);
  inBands(3);
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  use(kit.ground, { shadowMap: kit.shadow, ...floor });
  inBands(6);
  gl.depthMask(false);
  drawUnits(kit.spectre, false, ({ values }) => values.some((v, i) => i % 16 === 9 && v > 0));
  use(kit.spark, {});
  gl.drawArraysInstanced(gl.TRIANGLES, 0, 6, [400, 900, 1400][uniforms.time[3]]);
  let covered = null;
  if (fx.layers.length) {
    const inputs = { fxShapes: await surfacePart(gl, 'fx_shapes', true), fxNoise: await surfacePart(gl, 'fx_noise', false),
      fxRamp: plainTexture(gl, 32, fx.ramp.height, fx.ramp.data),
      fxPath: plainTexture(gl, 256, 1, new Float32Array(1024).map((_, i) => fx.path[i >> 2]?.[i & 3] ?? 0)) };
    const program = state.cost ? kit.count : kit.fx;
    if (state.cost) {
      gl.blendFunc(gl.ONE, gl.ONE);
      gl.clear(gl.COLOR_BUFFER_BIT);
    }
    use(program, inputs);
    // What hides comes first, light on top of it.
    for (const layer of [...fx.layers.filter((l) => l.over), ...fx.layers.filter((l) => !l.over)]) {
      for (const name of FX_NAMES) {
        const at = gl.getUniformLocation(program, `layer.${name}`);
        if (at) gl.uniform4fv(at, layer.values[name]);
      }
      gl.drawArraysInstanced(gl.TRIANGLES, 0, layer.vertices, layer.count);
      gl.finish();
    }
    gl.deleteTexture(inputs.fxRamp);
    gl.deleteTexture(inputs.fxPath);
  }
  gl.disable(gl.BLEND);
  gl.depthMask(true);
  gl.disable(gl.DEPTH_TEST);

  gl.bindFramebuffer(gl.READ_FRAMEBUFFER, kit.samples);
  gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, kit.hdr.frame);
  gl.blitFramebuffer(0, 0, width, height, 0, 0, width, height, gl.COLOR_BUFFER_BIT, gl.NEAREST);
  if (state.cost && fx.layers.length) {
    const pixels = new Float32Array(width * height * 4);
    gl.bindFramebuffer(gl.FRAMEBUFFER, kit.hdr.frame);
    gl.readPixels(0, 0, width, height, gl.RGBA, gl.FLOAT, pixels);
    let [total, most] = [0, 0];
    for (let i = 0; i < pixels.length; i += 4) { total += pixels[i]; most = Math.max(most, pixels[i]); }
    covered = { screens: total / (width * height), most, sprites: fx.sprites };
  }

  const paint = (into, program) => {
    gl.bindFramebuffer(gl.FRAMEBUFFER, into?.frame ?? null);
    const [w, h] = into ? [into.w, into.h] : [width, height];
    gl.viewport(0, 0, w, h);
    gl.uniform2f(gl.getUniformLocation(program, 'size'), w, h);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  };
  use(kit.prefilter, { image: kit.hdr.id });
  paint(kit.levels[0], kit.prefilter);
  for (let i = 1; i < kit.levels.length; i++) {
    use(kit.down, { image: kit.levels[i - 1].id });
    paint(kit.levels[i], kit.down);
  }
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.ONE, gl.ONE);
  for (let i = kit.levels.length - 1; i > 0; i--) {
    use(kit.up, { image: kit.levels[i].id });
    paint(kit.levels[i - 1], kit.up);
  }
  gl.disable(gl.BLEND);
  use(kit.finish, { image: kit.hdr.id, bloom: kit.levels[0].id });
  paint(null, kit.finish);
  const error = gl.getError();
  if (error) throw new Error(`WebGL error ${error}`);
  return covered;
}
