// Runs the real web build under its Content-Security-Policy, in a real browser.
//
// A policy that is too tight does not fail the build or any widget test. It
// fails on somebody's phone: a blank page, photos that will not attach, a
// backup that will not open. So this serves build/web the way GitHub Pages
// does, at /Washing-Advice/, does the things that lean on what a policy can
// forbid, and fails if the browser refused anything.
//
//   cd app
//   tool/prepare_web_cutout.sh
//   flutter build web --release --no-web-resources-cdn --base-href /Washing-Advice/
//   node tool/csp_browser_test.mjs
//
// Needs Playwright on NODE_PATH and a Chromium, as web_site_browser_test.mjs
// does. Starts a stand-in server of its own on another port, which is what
// shows that a configured address can be reached.

import { createRequire } from 'node:module';
import { existsSync, mkdirSync, readFileSync, statSync } from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const BASE = '/Washing-Advice/';
const site = path.resolve(process.env.BUILD ?? 'build/web');
const PHOTO = readFileSync('../contracts/compat/assets/photo.png');
const SCAN = readFileSync('../contracts/compat/samples/scan_garment.json');

const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png',
};
const pages = http.createServer((request, response) => {
  const url = new URL(request.url, 'http://x');
  let file = decodeURIComponent(url.pathname);
  if (file.startsWith(BASE)) {
    file = path.join(site, file.slice(BASE.length));
    if (existsSync(file) && statSync(file).isDirectory()) file = path.join(file, 'index.html');
    if (file.startsWith(site) && existsSync(file)) {
      response.setHeader('content-type', types[path.extname(file)] ?? 'application/octet-stream');
      response.end(readFileSync(file));
      return;
    }
  }
  response.statusCode = 404;
  response.end();
});

// The person's own server, at an address the build has never heard of.
const reached = [];
const api = http.createServer((request, response) => {
  reached.push(`${request.method} ${new URL(request.url, 'http://x').pathname}`);
  response.setHeader('access-control-allow-origin', '*');
  response.setHeader('access-control-allow-headers', '*');
  response.setHeader('access-control-allow-methods', '*');
  request.resume();
  request.on('end', () => {
    // Reads every photograph as the same garment, and can do nothing else.
    if (request.method === 'POST' && request.url === '/v1/scan/garment') {
      response.setHeader('content-type', 'application/json');
      response.end(SCAN);
      return;
    }
    response.statusCode = request.method === 'OPTIONS' ? 204 : 503;
    response.end();
  });
});
const listen = (server) => new Promise((resolve) => {
  server.listen(0, '127.0.0.1', () => resolve(server.address().port));
});
const ORIGIN = `http://127.0.0.1:${await listen(pages)}`;
const API = `http://127.0.0.1:${await listen(api)}`;

let failures = 0;
function check(name, ok, detail = '') {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${ok ? '' : `  ${detail}`}`);
  if (!ok) failures++;
}

const browser = await chromium.launch({
  executablePath: process.env.CHROMIUM_PATH ?? '/opt/pw-browsers/chromium-1194/chrome-linux/chrome',
  args: ['--no-sandbox'],
});
const context = await browser.newContext({ viewport: { width: 420, height: 900 } });
const refused = [];
await context.exposeFunction('__refused', (what) => refused.push(what));
await context.addInitScript(() => {
  document.addEventListener('securitypolicyviolation', (e) =>
    window.__refused(`${e.violatedDirective} ${e.blockedURI}`));
});
const page = await context.newPage();
const errors = [];
page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
page.on('pageerror', (e) => errors.push(String(e)));

async function shot(name) {
  if (!process.env.SHOTS) return;
  mkdirSync(process.env.SHOTS, { recursive: true });
  await page.screenshot({ path: path.join(process.env.SHOTS, `${name}.png`) });
}

/** Waits for Flutter's first frame, then turns on the tree a screen reader
 *  would use, which is what gives this script buttons to press by name. */
async function ready() {
  await page.waitForFunction(
    () => document.querySelector('flutter-view') && !document.getElementById('starting'),
    null, { timeout: 60_000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  await page.waitForTimeout(1500);
}
const press = async (name) => {
  await page.getByRole('button', { name }).first().click({ timeout: 15_000 });
  await page.waitForTimeout(800);
};
/** Opens Settings and scrolls until [name] is there: the list builds as it goes. */
async function settingsDownTo(name) {
  await page.getByRole('tab', { name: 'More' }).click();
  await page.waitForTimeout(1000);
  await press(/^Settings/);
  const wanted = page.getByRole('button', { name });
  for (let i = 0; i < 40 && (await wanted.count()) === 0; i++) {
    await page.mouse.move(200, 500);
    await page.mouse.wheel(0, 300);
    await page.waitForTimeout(250);
  }
}

try {
  const asked = [];
  page.on('request', (request) => asked.push(new URL(request.url())));
  await context.addInitScript((url) => {
    localStorage.setItem('flutter.backendUrl', JSON.stringify(url));
  }, API);

  await page.goto(`${ORIGIN}${BASE}`);
  await ready();
  await shot('start');
  check('the app starts and draws', (await page.getByRole('tab', { name: 'Wardrobe' }).count()) === 1);

  // A photograph: the browser hands it over as a blob address.
  await press(/Add garments/);
  await press(/One garment/);
  const photos = page.waitForEvent('filechooser');
  await press(/library/i);
  await (await photos).setFiles({ name: 'photo.png', mimeType: 'image/png', buffer: PHOTO });
  await page.waitForTimeout(2000);
  await press(/Identify/i);
  await page.getByRole('button', { name: 'Add to wardrobe' }).waitFor({ timeout: 15_000 });
  await shot('scanned');
  check('the configured server is reached', reached.includes('POST /v1/scan/garment'), reached.join(', '));

  await press('Add to wardrobe');
  await page.getByRole('button', { name: 'View it' }).waitFor({ timeout: 30_000 });
  if (existsSync(path.join(site, 'ort'))) {
    // The model is WebAssembly in a module of its own, the likeliest thing here
    // for a policy to stop. Asked directly for an answer, since the app would
    // quietly go to the server instead.
    const size = await page.evaluate(async () =>
      (await window.waCutout.infer(new Float32Array(3 * 320 * 320), 320)).length);
    check('the cutout model runs on the device', size === 320 * 320, String(size));
  } else {
    console.log('skip the cutout model: tool/prepare_web_cutout.sh was not run');
  }

  await page.goto(`${ORIGIN}${BASE}`);
  await ready();
  await page.waitForTimeout(2000);
  await shot('reopened');
  const kept = page.getByRole('button', { name: /Gray tShirt/ });
  check('what was saved is there after reopening', (await kept.count()) > 0);

  // A backup leaves as a download and comes back as a chosen file.
  await settingsDownTo(/Save a backup/);
  const download = page.waitForEvent('download');
  await press(/Save a backup/);
  const file = await (await download).path();
  const backup = { name: 'backup.zip', mimeType: 'application/zip', buffer: readFileSync(file) };
  check('a backup is saved', backup.buffer.length > PHOTO.length, String(backup.buffer.length));
  await page.waitForTimeout(1500);

  const chosen = page.waitForEvent('filechooser');
  await press(/Restore from a backup/);
  await (await chosen).setFiles(backup);
  await page.waitForTimeout(3000);
  await shot('restore');
  check('and can be opened again', (await page.getByText('Restore this backup?').count()) > 0
    || (await page.getByRole('button', { name: 'Cancel' }).count()) > 0);

  const outside = asked.filter((url) =>
    url.protocol.startsWith('http') && url.origin !== ORIGIN && url.origin !== API);
  check('nothing was fetched from anywhere else', outside.length === 0, outside.join(', '));

  // And it is a policy: markup that got into the page runs nothing.
  const before = refused.length;
  check('the browser refused nothing the app does', before === 0, refused.join('; '));
  const ran = await page.evaluate(async () => {
    const script = document.createElement('script');
    script.textContent = 'window.__ran = true';
    document.head.append(script);
    const image = document.createElement('img');
    image.setAttribute('onerror', 'window.__ran = true');
    image.src = 'data:image/png;base64,AA';
    document.body.append(image);
    await new Promise((resolve) => setTimeout(resolve, 500));
    return window.__ran === true;
  });
  check('injected script does not run', !ran && refused.length > before);
  // versions.json exists only once the site is laid out by web_site.dart.
  const real = errors.slice().filter((e) => !/404|503|Content Security Policy/.test(e));
  check('no errors in the console', real.length === 0, real.join(' | '));
} finally {
  await browser.close();
  pages.close();
  api.close();
}

console.log(failures === 0 ? '\nAll checks passed.' : `\n${failures} check(s) failed.`);
process.exit(failures === 0 ? 0 : 1);
