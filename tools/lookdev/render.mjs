// node tools/lookdev/render.mjs <state.json | name> <out.png | out.mp4> [options]
//
//   --size 400x868      --crop x,y,w,h      --set key=json      --assets folder
//   --effect a,b        plays Dots/Effects/a.json and b.json where the state's `stage` says
//   --moment 0.45       one moment of the effects, seconds from the start
//   --strip 12          that many moments in one picture; or name them: --strip 0.3,0.4,0.42 (--columns 6)
//   --film 0,2.4,30     a film: from, to, frames a second
//   --cost              how many times effects paint the screen, moment by moment
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { readFile, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { basename, dirname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '../..');

const [name, out, ...rest] = process.argv.slice(2);
if (!name || !out) {
  console.error((await readFile(fileURLToPath(import.meta.url), 'utf8')).split('\n').filter((line) => line.startsWith('//')).join('\n'));
  process.exit(2);
}
const file = existsSync(name) ? name : join(here, 'states', `${name}.json`);
const state = JSON.parse(await readFile(file, 'utf8'));
const KNOWN = ['assets', 'size', 'crop', 'set', 'effect', 'moment', 'strip', 'columns', 'film', 'cost'];
const options = {};
for (let i = 0; i < rest.length; i++) {
  const option = rest[i].replace(/^--/, '');
  if (!KNOWN.includes(option)) throw new Error(`unknown option ${rest[i]}`);
  if (option === 'cost') { options.cost = true; continue; }
  const value = rest[++i];
  if (option === 'set') {
    const at = value.indexOf('=');
    state[value.slice(0, at)] = JSON.parse(value.slice(at + 1));
  } else options[option] = value;
}
if (options.size) state.size = options.size.split('x').map(Number);
if (options.crop) {
  const [x, y, w, h] = options.crop.split(',').map(Number);
  state.crop = { at: [x, y], whole: state.size ?? [1179, 2556] };
  state.size = [w, h];
}
state.size ??= [590, 1278];
if (options.effect) state.effects = options.effect.split(',').map((effect) => ({ at: [0, 0], ...state.stage, name: effect }));
if (options.moment) state.moment = Number(options.moment);
// Looked in when the repository has no such model or texture yet.
const extra = options.assets ?? null;

/// How long the effects of the state last.
async function lasting() {
  let end = 0;
  for (const effect of state.effects ?? []) {
    const { length } = JSON.parse(await readFile(join(root, 'Dots/Effects', `${effect.name}.json`), 'utf8'));
    end = Math.max(end, (effect.start ?? 0) + length);
  }
  return end;
}

/// Moments for a strip: more of them early, where the blow is.
async function moments(wish) {
  if (/[,.]/.test(wish)) return wish.split(',').map(Number);
  const [count, end] = [Number(wish), await lasting()];
  return Array.from({ length: count }, (_, i) => Math.round(end * ((i + 0.5) / count) ** 1.5 * 100) / 100);
}

const types = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json' };
const server = createServer(async (request, response) => {
  const place = new URL(request.url, 'http://x').pathname;
  let path = normalize(join(root, place));
  if (!path.startsWith(normalize(root))) return response.writeHead(403).end();
  if (extra && !existsSync(path)) path = join(extra, basename(place));
  try {
    const type = types[path.slice(path.lastIndexOf('.'))] ?? 'text/plain';
    const body = await readFile(path);
    response.writeHead(200, { 'content-type': type }).end(body);
  } catch {
    response.writeHead(404).end();
  }
}).listen(0, '127.0.0.1');
await new Promise((ready) => server.once('listening', ready));

const browser = await chromium.launch({
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--disable-gpu-watchdog'],
});
try {
  const page = await browser.newPage();
  page.setDefaultTimeout(0);
  const said = new Set();
  page.on('console', (message) => {
    if (message.type() !== 'warning' || message.text().startsWith('[.WebGL') || said.has(message.text())) return;
    said.add(message.text());
    console.warn(message.text());
  });
  page.on('pageerror', (error) => console.error(error.message));
  await page.goto(`http://127.0.0.1:${server.address().port}/tools/lookdev/index.html`);
  const started = Date.now();
  const bytes = (picture) => Buffer.from(picture.split(',')[1], 'base64');
  let drawn = 1;

  if (options.cost) {
    for (const moment of await moments(options.strip ?? '16')) {
      const covered = await page.evaluate((s) => window.renderState(s), { ...state, cost: true, moment });
      console.log(moment.toFixed(2), covered ? `${covered.screens.toFixed(2)} screens, at most ${covered.most} on one pixel, ${covered.sprites} sprites` : 'nothing');
    }
  } else if (options.film) {
    const [from, to, fps] = options.film.split(',').map(Number);
    // The app draws figures this small with their middle model too.
    if (state.size[1] < 1000) state.lod ??= 1;
    drawn = Math.max(1, Math.round((to - from) * fps));
    const film = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-c:v', 'mjpeg', '-framerate', String(fps), '-i', '-',
      '-vf', 'crop=trunc(iw/2)*2:trunc(ih/2)*2', '-c:v', 'libx264', '-crf', '16', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] });
    const ended = new Promise((done, failed) => film.on('close', (code) => (code ? failed(new Error(`ffmpeg stopped with ${code}`)) : done())));
    for (let i = 0; i < drawn; i++) {
      const picture = await page.evaluate(([s, real]) => window.renderFrame(s, real), [state, from + i / fps]);
      if (!film.stdin.write(bytes(picture))) await new Promise((ready) => film.stdin.once('drain', ready));
    }
    film.stdin.end();
    await ended;
  } else if (options.strip) {
    const times = await moments(options.strip);
    drawn = times.length;
    const columns = Number(options.columns ?? Math.min(6, Math.ceil(Math.sqrt(drawn * 1.6))));
    await writeFile(out, bytes(await page.evaluate(([s, t, c]) => window.renderStrip(s, t, c), [state, times, columns])));
  } else {
    await writeFile(out, bytes(await page.evaluate((s) => window.renderState(s), state)));
  }
  const seconds = (Date.now() - started) / 1000;
  if (!options.cost) console.log(`${out}  ${state.size.join('x')}  ${drawn} picture${drawn > 1 ? 's' : ''}  ${seconds.toFixed(1)} s`);
} catch (error) {
  // The browser's own trace helps nobody who writes an effect.
  console.error(error.message.replace(/^page\.evaluate: (Error: )?/, '').split('\n    at ')[0]);
  process.exitCode = 1;
} finally {
  await browser.close();
  server.close();
}
