// Reads Dots/Effects/*.json the way the app does and turns them into layers for FxCore.h.
// docs/EFFECTS.md describes the format. A typing mistake is an error here, never a silent default.

const SHAPES = ['sprite', 'decal', 'column', 'dome', 'slash', 'beam', 'soul'];
const VERTICES = [6, 6, 144, 1152, 144, 48, 48];
const FROM = ['point', 'disc', 'ring', 'box', 'sphere', 'line', 'path'];
const LAYER = [
  'note', 'shape', 'texture', 'blend', 'count', 'start', 'spread', 'loop', 'life', 'size', 'aspect', 'grow', 'alpha', 'erode', 'color', 'from',
  'radius', 'height', 'speed', 'up', 'inward', 'gravity', 'drag', 'swirl', 'wobble', 'stretch', 'angle', 'spin', 'arc', 'sweep', 'scroll', 'frames',
  'tall', 'flare', 'lift', 'edge', 'heat', 'repeat', 'toward', 'bounce', 'lean', 'open', 'tilt', 'snap', 'fall', 'run',
];
const LIGHT = ['note', 'start', 'life', 'loop', 'height', 'radius', 'color', 'power'];
const CAMERA = ['note', 'kind', 'start', 'life', 'amount', 'radius'];
const DEBRIS = ['note', 'model', 'count', 'start', 'life', 'speed', 'up', 'size', 'from', 'radius', 'spin', 'glow', 'inward', 'lean'];
const PIECES = ['chunk', 'shard', 'splinter', 'plate'];
const TOP = ['note', 'length', 'reads', 'layers', 'lights', 'camera', 'debris'];

const RADIANS = Math.PI / 180;
const clamp = (v, low = 0, high = 1) => Math.min(high, Math.max(low, v));
const mix = (a, b, t) => a + (b - a) * t;

/// A curve: keys of [time, value], constant before the first and after the last.
export function curve(keys, at) {
  if (typeof keys === 'number') return keys;
  if (at <= keys[0][0]) return keys[0][1];
  for (let i = 1; i < keys.length; i++) {
    const [[t0, a], [t1, b]] = [keys[i - 1], keys[i]];
    if (at < t1) return mix(a, b, (at - t0) / Math.max(t1 - t0, 0.0001));
  }
  return keys.at(-1)[1];
}

const linear = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);

class Reader {
  constructor(name, atlas, palette) { Object.assign(this, { name, atlas, palette, faults: [] }); }

  fault(where, text) { this.faults.push(`${this.name}.json  ${where}: ${text}`); }

  known(where, object, fields) {
    for (const field of Object.keys(object)) {
      if (!fields.includes(field)) this.fault(where, `unknown field "${field}". It knows ${fields.join(' ')}`);
    }
  }

  number(where, value, fallback) {
    if (value === undefined) return fallback;
    if (typeof value === 'number' && Number.isFinite(value)) return value;
    this.fault(where, `needs a number, not ${JSON.stringify(value)}`);
    return fallback;
  }

  pair(where, value, fallback) {
    if (value === undefined) return fallback;
    if (Array.isArray(value) && value.length === 2 && value.every(Number.isFinite)) return value;
    this.fault(where, `needs two numbers [least, most], not ${JSON.stringify(value)}`);
    return fallback;
  }

  keys(where, value, fallback, width) {
    if (value === undefined) return fallback;
    if (width === 2 && typeof value === 'number') return [[0, value]];
    const good = Array.isArray(value) && value.length > 0 && value.length <= 4
      && value.every((key) => Array.isArray(key) && key.length === width && Number.isFinite(key[0]) && Number.isFinite(key.at(-1)));
    if (!good) { this.fault(where, `needs 1 to 4 keys of ${width === 2 ? '[share, value]' : '[share, colour, strength]'}`); return fallback; }
    if (value.some((key, i) => key[0] < 0 || key[0] > 1 || (i && key[0] < value[i - 1][0]))) this.fault(where, 'shares must rise from 0 to 1');
    return value;
  }

  color(where, value, force) {
    if (value === 'force') return this.palette[force === 2 ? 'ember' : 'corona'];
    if (this.palette[value]) return this.palette[value];
    if (/^#[0-9a-f]{6}$/i.test(value)) return [1, 3, 5].map((i) => linear(parseInt(value.slice(i, i + 2), 16) / 255));
    this.fault(where, `unknown colour ${JSON.stringify(value)}. It knows force ${Object.keys(this.palette).join(' ')} "#RRGGBB"`);
    return [1, 0, 1];
  }

  one(where, value, list, fallback) {
    if (value === undefined) return fallback;
    if (list.includes(value)) return value;
    this.fault(where, `unknown "${value}". It knows ${list.join(' ')}`);
    return fallback;
  }
}

/// Checks a whole file and fills in what it leaves out.
export function readEffect(name, file, atlas, palette) {
  const r = new Reader(name, atlas, palette);
  r.known('file', file, TOP);
  const length = r.number('length', file.length, 0);
  if (!length) r.fault('length', 'missing');
  if (r.number('reads', file.reads, 1) > 1.2) r.fault('reads', 'the board has to be clear again after 1.2 s at most');
  const layers = (file.layers ?? []).map((l, i) => {
    const at = (field) => `layer ${i + 1} ${field}`;
    r.known(at(''), l, LAYER);
    const texture = l.texture ?? 'glow';
    if (!atlas.cells[texture]) r.fault(at('texture'), `unknown "${texture}". It knows ${Object.keys(atlas.cells).join(' ')}`);
    const cell = atlas.cells[texture] ?? { cell: 0 };
    if (l.frames && !cell.frames) r.fault(at('frames'), `"${texture}" has only one picture`);
    if ((l.count ?? 1) > 1200) r.fault(at('count'), 'at most 1200');
    const start = r.number(at('start'), l.start, 0), spread = r.number(at('spread'), l.spread, 0), life = r.pair(at('life'), l.life, [1, 1]);
    if (!l.loop && start + spread + life[1] > length + 0.001) {
      r.fault(at('life'), `ends at ${(start + spread + life[1]).toFixed(2)} s, but the effect's length is ${length}`);
    }
    const shape = SHAPES.indexOf(r.one(at('shape'), l.shape, SHAPES, 'sprite'));
    if (l.run && l.from !== 'path') r.fault(at('run'), 'only works with "from": "path"');
    if (shape === 2 && !l.tall) r.fault(at('tall'), 'a column needs its height');
    return {
      shape, cell: cell.cell, frames: l.frames ? cell.frames : 0, over: r.one(at('blend'), l.blend, ['add', 'over'], 'add') === 'over',
      loop: !!l.loop, inward: !!l.inward, run: !!l.run, count: r.number(at('count'), l.count, 1), start, spread, life,
      size: r.pair(at('size'), l.size, [1, 1]), aspect: r.number(at('aspect'), l.aspect, 1),
      grow: r.keys(at('grow'), l.grow, [[0, 1]], 2), alpha: r.keys(at('alpha'), l.alpha, [[0, 1]], 2),
      erode: r.keys(at('erode'), l.erode, [[0, 0]], 2), heat: r.keys(at('heat'), l.heat, [[0, 0]], 2),
      color: r.keys(at('color'), typeof l.color === 'string' ? [[0, l.color, 1]] : l.color, [[0, 'white', 1]], 3)
        .map(([t, c, s]) => ({ t, tints: [1, 2].map((force) => r.color(at('color'), c, force).map((v) => v * s)) })),
      from: FROM.indexOf(r.one(at('from'), l.from, FROM, 'point')), speed: r.pair(at('speed'), l.speed, [0, 0]),
      angle: r.pair(at('angle'), l.angle, [0, 0]), spin: r.pair(at('spin'), l.spin, [0, 0]), scroll: r.pair(at('scroll'), l.scroll, [0, 0]), tilt: r.pair(at('tilt'), l.tilt, [0, 0]),
      ...Object.fromEntries(Object.entries({
        radius: 0, height: 0, up: 0, gravity: 0, drag: 0, swirl: 0, wobble: 0, stretch: 0, arc: 180, sweep: shape === 4 ? 0.15 : 0,
        tall: 1, flare: 0, lift: 0, edge: 1, repeat: 1, toward: 0.3, bounce: 0, lean: 0, open: 0.5, snap: 0, fall: 0.06,
      }).map(([field, fallback]) => [field, r.number(at(field), l[field], fallback)])),
    };
  });
  const lights = (file.lights ?? []).map((l, i) => {
    const at = (field) => `light ${i + 1} ${field}`;
    r.known(at(''), l, LIGHT);
    return {
      start: r.number(at('start'), l.start, 0), life: r.number(at('life'), l.life, 1), loop: !!l.loop, height: r.number(at('height'), l.height, 0.4),
      radius: r.number(at('radius'), l.radius, 3), power: r.keys(at('power'), l.power, [[0, 1], [1, 0]], 2),
      tints: [1, 2].map((force) => r.color(at('color'), l.color ?? 'force', force)),
    };
  });
  if (lights.length > 2) r.fault('lights', 'at most 2');
  const camera = (file.camera ?? []).map((c, i) => {
    r.known(`camera ${i + 1}`, c, CAMERA);
    r.one(`camera ${i + 1} kind`, c.kind, ['shake', 'push', 'hold', 'dim']);
    if (c.kind === 'hold' && c.life > 0.12) r.fault(`camera ${i + 1}`, 'a hold lasts at most 0.12 s');
    return { start: 0, life: 0.3, amount: 1, radius: 1.5, ...c };
  });
  const debris = (file.debris ?? []).map((d, i) => {
    const at = (field) => `debris ${i + 1} ${field}`;
    r.known(at(''), d, DEBRIS);
    return {
      model: r.one(at('model'), d.model, PIECES, 'chunk'), count: r.number(at('count'), d.count, 1), start: r.number(at('start'), d.start, 0),
      life: r.pair(at('life'), d.life, [1.4, 2.0]), speed: r.pair(at('speed'), d.speed, [1, 2]), up: r.number(at('up'), d.up, 0.5),
      size: r.pair(at('size'), d.size, [0.06, 0.12]), from: FROM.indexOf(r.one(at('from'), d.from, FROM, 'point')),
      radius: r.number(at('radius'), d.radius, 0), spin: r.pair(at('spin'), d.spin, [200, 700]), glow: r.number(at('glow'), d.glow, 0),
      inward: !!d.inward, lean: r.number(at('lean'), d.lean, 0),
    };
  });
  if (r.faults.length) throw new Error(r.faults.join('\n'));
  return { name, length, layers, lights, camera, debris };
}

const files = new Map();
async function json(name) {
  const response = await fetch(`/Dots/Effects/${name}.json`, { cache: 'no-store' });
  if (!response.ok) throw new Error(`Dots/Effects/${name}.json doesn't exist`);
  try { return JSON.parse(await response.text()); } catch (error) { throw new Error(`Dots/Effects/${name}.json: ${error.message}`); }
}

async function load(name) {
  if (!files.has(name)) files.set(name, readEffect(name, await json(name), await json('atlas'), await json('palette')));
  return files.get(name);
}

const chance = (n, salt) => {
  const v = Math.sin(n * 127.1 + salt * 311.7) * 43758.5453;
  return v - Math.floor(v);
};

/// The stage's clock after `real` seconds: a hold nearly stops it.
export async function heldTime(state, real) {
  let lost = 0;
  for (const e of state.effects ?? []) {
    for (const c of (await load(e.name)).camera.filter(({ kind }) => kind === 'hold')) {
      const since = real - lost - (e.start ?? 0) - c.start;
      if (since > 0) lost += 0.92 * Math.min(since, c.life);
    }
  }
  return real - lost;
}

/// Everything the effects of a state do at its `moment`.
export async function playEffects(state) {
  const moment = state.moment ?? 0;
  const out = { layers: [], lamps: [], dim: [0, 0, 1, 0], shake: [0, 0, 0], push: 0, pieces: [], ramp: null, path: [], sprites: 0 };
  const rows = [];
  for (const [number, e] of (state.effects ?? []).entries()) {
    for (const field of Object.keys(e)) {
      if (!['name', 'at', 'start', 'age', 'scale', 'force', 'aim', 'path'].includes(field)) throw new Error(`effects ${number + 1}: unknown field "${field}"`);
    }
    const effect = await load(e.name);
    const age = (e.age ?? 0) + moment - (e.start ?? 0);
    const force = e.force === 2 || e.force === 'brood' || (e.force === undefined && e.name.endsWith('-brood')) ? 2 : 1;
    const [x, z, h = 0] = e.at ?? [0, 0];
    const [ax, az, ah = 0] = e.aim ?? [x, z + 1, h];
    const scale = e.scale ?? 1;
    const first = out.path.length;
    out.path.push(...(e.path ?? []).map(([px, pz, ph = 0]) => [px, ph, pz, 0]));
    if (age < 0) continue;

    effect.layers.forEach((l, i) => {
      const since = age - l.start;
      const row = rows.length;
      for (let k = 0; k < 2; k++) {
        const line = new Float32Array(32 * 4);
        for (let n = 0; n < 32; n++) {
          const t = n / 31;
          if (k === 0) {
            for (let c = 0; c < 3; c++) line[n * 4 + c] = curve(l.color.map((key) => [key.t, key.tints[force - 1][c]]), t);
            line[n * 4 + 3] = curve(l.alpha, t);
          } else line.set([curve(l.erode, t), curve(l.heat, t), 0, 0], n * 4);
        }
        rows.push(line);
      }
      if (since < 0 || (!l.loop && since > l.spread + l.life[1]) || age > effect.length && !l.loop) return;
      const four = (keys, slot) => [0, 1, 2, 3].map((n) => keys[Math.min(n, keys.length - 1)][slot]);
      out.sprites += l.count;
      out.layers.push({
        over: l.over, count: l.count, vertices: VERTICES[l.shape], name: `${e.name} ${i + 1}`,
        values: {
          place: [x, h, z, scale], aim: [ax, ah, az, force], clock: [since, l.spread, ...l.life],
          kind: [l.shape, chance(number * 31 + i, 1), l.count, (l.loop ? 1 : 0) + (l.over ? 2 : 0) + (l.frames ? 4 : 0) + (l.inward ? 8 : 0) + (l.run ? 16 : 0)],
          birth: [l.from, l.radius, l.height, l.lift], motion: [...l.speed, l.up, l.gravity], drift: [l.drag, l.swirl, l.wobble, l.stretch],
          body: [...l.size, l.aspect, l.tall], turn: [...l.angle, ...l.spin].map((v) => v * RADIANS), strip: [l.shape ? l.arc * RADIANS : l.fall, l.shape ? l.sweep : l.snap, l.flare, l.cell],
          sheet: [...l.scroll, l.frames, 1], grow: four(l.grow, 1), times: four(l.grow, 0), fade: [l.edge, l.repeat, l.toward, l.bounce],
          more: [l.lean, l.open, l.tilt[0] * RADIANS, l.tilt[1] * RADIANS], path: [first, (e.path ?? []).length, row, 1],
        },
      });
    });

    for (const l of effect.lights) {
      let share = (age - l.start) / l.life;
      if (l.loop && share > 0) share -= Math.floor(share);
      if (share < 0 || share >= 1) continue;
      const power = curve(l.power, share);
      if (power > 0) out.lamps.push({ place: [x, h + l.height * scale, z, l.radius * scale], tint: [...l.tints[force - 1].map((v) => v * power), 0], power });
    }
    for (const c of effect.camera) {
      const share = (age - c.start) / c.life;
      if (share < 0 || share >= 1) continue;
      if (c.kind === 'shake' && !state.reduceMotion) {
        const t = (age - c.start) * 15, left = (1 - share) ** 2 * c.amount;
        const wave = (salt) => Math.sin(t * 2.1 + salt * 5) * 0.6 + Math.sin(t * 3.7 + salt * 11) * 0.4;
        out.shake = out.shake.map((v, k) => v + wave(k + number) * left);
      }
      if (c.kind === 'push') out.push += c.amount * (share < 0.25 ? 1 - (1 - share * 4) ** 2 : 0.5 + 0.5 * Math.cos((share - 0.25) / 0.75 * Math.PI));
      if (c.kind === 'dim') {
        const now = c.amount * clamp(share / 0.2) * clamp((1 - share) / 0.4);
        if (now > out.dim[3]) out.dim = [x, z, c.radius * scale, now];
      }
    }
    effect.debris.forEach((d, i) => {
      for (let n = 0; n < d.count; n++) {
        const piece = fly(d, n, age - d.start, [x, h, z], [ax, ah, az], scale, number * 7 + i);
        if (piece) out.pieces.push({ model: d.model, ...piece });
      }
    });
  }
  out.lamps.sort((a, b) => b.power - a.power).splice(6);
  if (rows.length) {
    out.ramp = { height: rows.length, data: new Float32Array(rows.length * 32 * 4) };
    rows.forEach((line, i) => out.ramp.data.set(line, i * 128));
  }
  return out;
}

/// One piece of debris: thrown, bounces once, lies, and sinks away.
function fly(d, n, age, at, aim, scale, salt) {
  const c = (k) => chance(n + 1, salt * 9 + k);
  const life = mix(...d.life, c(1));
  if (age < 0 || age > life) return null;
  const GRAVITY = 9.8;
  const round = (2 * Math.PI * (n + c(2))) / d.count;
  let out = [Math.cos(round), 0, Math.sin(round)];
  const from = { 1: Math.sqrt(c(3)), 2: 1, 3: 0.4 + 0.6 * c(3), 4: Math.sqrt(c(3)) }[d.from] ?? 0;
  const spot = out.map((v) => v * from * d.radius * scale);
  if (d.lean) {
    const ahead = [aim[0] - at[0], 0, aim[2] - at[2]], far = Math.hypot(...ahead) || 1;
    out = out.map((v, k) => mix(v, ahead[k] / far, d.lean));
  }
  const size = mix(...d.size, c(4)) * scale;
  const speed = mix(...d.speed, c(5)) * scale;
  const up = clamp(d.up * (0.65 + 0.7 * c(6)));
  const long = Math.hypot(...out) * (1 - up) || 1, whole = Math.hypot(long, up);
  const [rise, run] = [(up / whole) * speed, (long / whole) * speed];
  const land = (2 * rise) / GRAVITY + 0.04;
  const hop = land * 0.38;
  const air = Math.min(age, land), after = clamp(age - land, 0, hop);
  let y = age < land ? rise * age - 0.5 * GRAVITY * age * age : after < hop ? 0.5 * GRAVITY * after * (hop - after) : 0;
  const sink = clamp((age - life + 0.45) / 0.45) ** 2;
  y = Math.max(y, 0) + size * 0.28 - sink * size * 1.2;
  const reach = (d.inward ? -Math.min(run * air, from * d.radius * scale) : run * (air + after * 0.45));
  const turned = air + after * 0.5;
  const spin = [0, 1].map((k) => mix(...d.spin, c(7 + k)) * RADIANS * turned * (c(9 + k) < 0.5 ? -1 : 1) + c(11 + k) * 6);
  return {
    place: [at[0] + spot[0] + out[0] * reach, at[1] + y, at[2] + spot[2] + out[2] * reach, c(13) * 6.283],
    spin, size, heat: d.glow * Math.exp(-age * 2.2), seed: c(14),
  };
}
