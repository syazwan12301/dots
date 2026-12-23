// Draws a game state with the shader the app uses, through WebGL 2.
// Game states are JSON; README.md lists the fields.

const MAP = 128;
const wrap = (column, row) => ((row & 127) * MAP + (column & 127)) * 4;

export async function load() {
  const response = await fetch('../../Dots/Render/BoardCore.h', { cache: 'no-store' });
  return response.text();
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
      if (slot !== undefined) cellA[at + slot] = value;
      else cellB[at + { bounty: 0, flash: 1, mark: 2, lift: 3 }[name]] = value;
    }
  }
  return { cellA, cellB, ground };
}

// MARK: Uniforms

function buildUniforms(state, width, height) {
  const camera = { center: [0, 0], distance: 30, tilt: 30, yaw: 0, tangent: 0.32, ...state.camera };
  const tilt = (camera.tilt * Math.PI) / 180, yaw = (camera.yaw * Math.PI) / 180;
  const back = [Math.sin(tilt) * Math.sin(yaw), Math.cos(tilt), Math.sin(tilt) * Math.cos(yaw)];
  const right = [Math.cos(yaw), 0, -Math.sin(yaw)];
  const up = [
    back[1] * right[2] - back[2] * right[1],
    back[2] * right[0] - back[0] * right[2],
    back[0] * right[1] - back[1] * right[0],
  ];
  const place = [
    camera.center[0] + back[0] * camera.distance, back[1] * camera.distance,
    camera.center[1] + back[2] * camera.distance,
  ];
  const sun = state.sun ?? [-0.66, 0.5, -0.56, 3];
  const length = Math.hypot(sun[0], sun[1], sun[2]);
  return {
    cameraToWorld: [...right, 0, ...up, 0, ...back, 0, ...place, 1],
    lens: [camera.tangent, width / height, width, height],
    time: [state.time ?? 12, state.seed ?? 0.37, state.reduceMotion ? 1 : 0, state.quality ?? 2],
    turn: state.turn ?? [0, 0, 0, 1],
    pulse: state.pulse ?? [0, 0, -1, 0],
    twist: state.twist ?? [0, 0, 0, 0],
    mood: state.mood ?? [1.0, 0.8, 0.56, 1],
    mood2: state.mood2 ?? [0.42, 0.52, 0.68, 0.08],
    sun: [sun[0] / length, sun[1] / length, sun[2] / length, sun[3] ?? 3],
    hero: state.hero ?? [0, 0, 0, 0],
    access: state.access ?? [0, 0, 0, 0],
  };
}

// MARK: Drawing

const VERTEX = `#version 300 es
void main() {
  vec2 corner = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
  gl_Position = vec4(corner * 2.0 - 1.0, 0.0, 1.0);
}`;

const HEAD = '#version 300 es\n';
const SCENE = `
uniform vec2 size;
uniform vec2 corner;
out vec4 color;
void main() {
  vec2 pixel = corner + vec2(gl_FragCoord.x, size.y - gl_FragCoord.y);
  color = vec4(shadeBoard(pixel, BOARD_PASS), 1.0);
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
uniform vec2 corner;
uniform vec2 whole;
out vec4 color;
void main() {
  vec2 uv = gl_FragCoord.xy / size;
  vec2 place = (corner + vec2(uv.x, 1.0 - uv.y) * size) / whole;
  color = vec4(finishFrame(texture(image, uv).rgb, texture(bloom, uv).rgb, place, U.lens, U.time, U.access), 1.0);
}`;

function compile(gl, fragment) {
  const program = gl.createProgram();
  for (const [type, text] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, fragment]]) {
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

function texture(gl, width, height, data) {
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

let kit;

function setUp(gl, source, width, height, renderWidth, renderHeight) {
  const target = (w, h) => {
    const id = texture(gl, w, h);
    const frame = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, frame);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, id, 0);
    return { id, frame, w, h };
  };
  const program = (body) => compile(gl, HEAD + source + body);
  return {
    source, width, height, renderWidth, renderHeight,
    scene: program(SCENE), prefilter: program(FILTER('bloomPrefilter')),
    down: program(FILTER('bloomDown')), up: program(FILTER('bloomUp')), finish: program(FINISH),
    hdr: target(renderWidth, renderHeight),
    levels: [2, 4, 8, 16, 32].map((n) => target(Math.ceil(renderWidth / n), Math.ceil(renderHeight / n))),
  };
}

export async function render(canvas, state, source) {
  const [width, height] = state.size ?? [400, 868];
  const scale = state.scale ?? 1;
  const [rw, rh] = [Math.round(width * scale), Math.round(height * scale)];
  if (canvas.width !== width || canvas.height !== height) [canvas.width, canvas.height] = [width, height];
  const gl = canvas.getContext('webgl2', { preserveDrawingBuffer: true, antialias: false });
  gl.getExtension('EXT_color_buffer_float');
  if (!kit || kit.source !== source || kit.width !== width || kit.height !== height || kit.renderWidth !== rw) {
    kit = setUp(gl, source, width, height, rw, rh);
  }

  const maps = buildMaps(state);
  const textures = [maps.cellA, maps.cellB, maps.ground].map((data) => texture(gl, MAP, MAP, data));
  // `crop` draws a part of a larger picture: [x, y] of its corner and the whole size.
  const whole = state.crop?.whole ?? [width, height];
  const corner = state.crop?.at ?? [0, 0];
  const uniforms = buildUniforms(state, whole[0] * scale, whole[1] * scale);

  const use = (program, inputs) => {
    gl.useProgram(program);
    for (const [name, value] of Object.entries(uniforms)) {
      const at = gl.getUniformLocation(program, `U.${name}`);
      if (at && value.length === 16) gl.uniformMatrix4fv(at, false, value);
      else if (at) gl.uniform4fv(at, value);
    }
    Object.entries(inputs).forEach(([name, id], slot) => {
      gl.activeTexture(gl.TEXTURE0 + slot);
      gl.bindTexture(gl.TEXTURE_2D, id);
      gl.uniform1i(gl.getUniformLocation(program, name), slot);
    });
  };
  const paint = (into, program) => {
    gl.bindFramebuffer(gl.FRAMEBUFFER, into?.frame ?? null);
    const [w, h] = into ? [into.w, into.h] : [width, height];
    gl.viewport(0, 0, w, h);
    gl.uniform2f(gl.getUniformLocation(program, 'size'), w, h);
    const zoom = into ? scale : 1;
    gl.uniform2f(gl.getUniformLocation(program, 'corner'), corner[0] * zoom, corner[1] * zoom);
    gl.uniform2f(gl.getUniformLocation(program, 'whole'), whole[0], whole[1]);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  };

  // In bands, so that a slow software renderer never looks like a hung one.
  use(kit.scene, { cellA: textures[0], cellB: textures[1], groundMap: textures[2] });
  gl.enable(gl.SCISSOR_TEST);
  const band = state.band ?? 128;
  for (let y = 0; y < rh; y += band) {
    gl.scissor(0, y, rw, band);
    paint(kit.hdr, kit.scene);
    gl.readPixels(0, y, 1, 1, gl.RGBA, gl.FLOAT, new Float32Array(4));
    if (rh > band * 8) await new Promise((next) => setTimeout(next));
  }
  gl.disable(gl.SCISSOR_TEST);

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
  textures.forEach((id) => gl.deleteTexture(id));
}
