// node tools/lookdev/render.mjs <state.json | name> <out.png> [--size 400x868] [--crop x,y,w,h] [--assets folder] [--set key=json ...]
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
  console.error('usage: render.mjs <state.json | name> <out.png> [--size 400x868] [--crop x,y,w,h] [--assets folder] [--set key=json ...]');
  process.exit(2);
}
const file = existsSync(name) ? name : join(here, 'states', `${name}.json`);
const state = JSON.parse(await readFile(file, 'utf8'));
let extra = null;
for (let i = 0; i < rest.length; i += 2) {
  // Looked in when the repository has no such model or texture yet.
  if (rest[i] === '--assets') extra = rest[i + 1];
  if (rest[i] === '--size') state.size = rest[i + 1].split('x').map(Number);
  if (rest[i] === '--crop') {
    const [x, y, w, h] = rest[i + 1].split(',').map(Number);
    state.crop = { at: [x, y], whole: state.size ?? [1179, 2556] };
    state.size = [w, h];
  }
  if (rest[i] === '--set') {
    const at = rest[i + 1].indexOf('=');
    state[rest[i + 1].slice(0, at)] = JSON.parse(rest[i + 1].slice(at + 1));
  }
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
  page.on('pageerror', (error) => console.error(error.message));
  await page.goto(`http://127.0.0.1:${server.address().port}/tools/lookdev/index.html`);
  const started = Date.now();
  const picture = await page.evaluate((s) => window.renderState(s), state);
  await writeFile(out, Buffer.from(picture.split(',')[1], 'base64'));
  console.log(`${out}  ${(state.size ?? [590, 1278]).join('x')}  ${((Date.now() - started) / 1000).toFixed(1)} s`);
} finally {
  await browser.close();
  server.close();
}
