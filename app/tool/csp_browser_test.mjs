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
