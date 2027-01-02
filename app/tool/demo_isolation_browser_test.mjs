// Proves, in a real browser and with real builds, that opening the public demo
// cannot touch the real app's data. The two share an origin on GitHub Pages
// (`/Washing-Advice/` and `/Washing-Advice/demo/`), so they share every kind of
// browser storage, and the owner opens both in the same browser.
//
// It runs the real app first so that its database, pictures and settings exist,
// adds a cache, a service worker and a pinned version, and takes a full copy of
// everything the origin holds. Then it opens every screen of the demo, uses
// Settings, resets it and reloads it, and compares. Every call to a storage API
// is also logged, so reading the owner's data would fail as well as changing it.
//
// Twice: once as published, and once with the guard script taken out of the
// page, because the guard would otherwise hide a hole in the app's own code.
//
//   cd app
//   flutter build web --release --no-web-resources-cdn --base-href /Washing-Advice/
//   flutter build web -t lib/main_demo.dart --release --no-web-resources-cdn \
//     --base-href /Washing-Advice/demo/ --output=build/demo
//   node tool/demo_isolation_browser_test.mjs
//
// Needs `dart` on PATH (or DART), Playwright resolvable from NODE_PATH and a
// Chromium (CHROMIUM_PATH, else Playwright's own). Exits non-zero if any check
// failed.

import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { createRequire } from 'node:module';
import http from 'node:http';
import { tmpdir } from 'node:os';
import path from 'node:path';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const BASE = '/Washing-Advice/';
const work = mkdtempSync(path.join(tmpdir(), 'demo-isolation-'));
const site = path.join(work, 'site');

// --- The site, laid out by the real tool ------------------------------------

const laidOut = spawnSync(process.env.DART ?? 'dart', [
  'tool/web_site.dart', 'publish',
  '--build', process.env.REAL_BUILD ?? 'build/web',
  '--demo-build', process.env.DEMO_BUILD ?? 'build/demo',
  '--store', path.join(work, 'store'), '--out', site, '--base', BASE,
], { encoding: 'utf8', shell: process.platform === 'win32' });
if (laidOut.status !== 0) throw new Error(laidOut.stderr || 'web_site.dart failed');

const TYPES = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png',
};

const server = http.createServer((request, response) => {
  const url = decodeURIComponent(request.url.split('?')[0]);
  // Two pages of the test's own: an empty one to look at storage from, and a
  // service worker to stand in for one the real app might have registered.
  if (url === `${BASE}blank.html`) {
    response.writeHead(200, { 'content-type': 'text/html' }).end('<!doctype html>');
    return;
  }
  if (url === `${BASE}sentinel-worker.js`) {
    response.writeHead(200, { 'content-type': 'text/javascript' }).end('// sentinel');
    return;
  }
  let file = path.join(site, url.slice(BASE.length));
  if (url.startsWith(BASE) && existsSync(file) && statSync(file).isDirectory()) {
    file = path.join(file, 'index.html');
  }
  if (!url.startsWith(BASE) || !existsSync(file)) {
    response.writeHead(404).end();
    return;
  }
  response
    .writeHead(200, { 'content-type': TYPES[path.extname(file)] ?? 'application/octet-stream' })
    .end(readFileSync(file));
});
await new Promise((done) => server.listen(0, '127.0.0.1', done));
const ORIGIN = `http://127.0.0.1:${server.address().port}`;

// --- Checks -----------------------------------------------------------------

let failures = 0;
function check(name, passed, detail = '') {
  console.log(`${passed ? 'ok  ' : 'FAIL'} ${name}${passed || !detail ? '' : `\n     ${detail}`}`);
  if (!passed) failures++;
}

/** Runs in every page before its own scripts: reports each use of storage. */
function recordStorageUse() {
  const report = (what) => {
    (window.__storageUse ??= []).push(what);
  };
  const wrap = (owner, label, names) => {
    for (const name of names) {
      const original = owner?.prototype?.[name];
      if (typeof original !== 'function') continue;
      owner.prototype[name] = function (...args) {
        report(`${label}.${name}(${args.map(String).join(', ').slice(0, 80)})`);
        return original.apply(this, args);
      };
    }
  };
  wrap(window.Storage, 'Storage', ['getItem', 'setItem', 'removeItem', 'clear', 'key']);
  wrap(window.IDBFactory, 'indexedDB', ['open', 'deleteDatabase', 'databases']);
  wrap(window.CacheStorage, 'caches', ['open', 'delete', 'keys', 'match', 'has']);
  wrap(window.StorageManager, 'navigator.storage', ['getDirectory', 'persist', 'persisted']);
  wrap(window.ServiceWorkerContainer, 'serviceWorker',
    ['register', 'getRegistration', 'getRegistrations']);
  wrap(window.LockManager, 'locks', ['request', 'query']);
  for (const name of ['Worker', 'SharedWorker', 'BroadcastChannel']) {
    const Original = window[name];
    if (!Original) continue;
    window[name] = new Proxy(Original, {
      construct(target, args) {
        report(`new ${name}(${String(args[0])})`);
        return Reflect.construct(target, args);
      },
    });
  }
}

/** Everything the origin holds, as one comparable value. */
async function everythingStored(context) {
  const page = await context.newPage();
  await page.goto(`${ORIGIN}${BASE}blank.html`);
  const held = await page.evaluate(async () => {
    const text = async (buffer) => {
      const digest = await crypto.subtle.digest('SHA-256', buffer);
      return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
    };
    const plain = async (value) => {
      if (value instanceof Blob) return `blob ${await text(await value.arrayBuffer())}`;
      if (value instanceof ArrayBuffer || ArrayBuffer.isView(value)) return `bytes ${await text(value)}`;
      return JSON.stringify(value);
    };
    const done = (request) => new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });

    const databases = {};
    for (const { name, version } of await indexedDB.databases()) {
      const db = await done(indexedDB.open(name));
      const stores = {};
      for (const store of db.objectStoreNames) {
        const at = db.transaction(store).objectStore(store);
        const [keys, values] = await Promise.all([done(at.getAllKeys()), done(at.getAll())]);
        stores[store] = [];
        for (let i = 0; i < keys.length; i++) {
          stores[store].push([await plain(keys[i]), await plain(values[i])]);
        }
      }
      db.close();
      databases[name] = { version, stores };
    }

    const files = {};
    const walk = async (folder, at) => {
      for await (const [name, handle] of folder.entries()) {
        if (handle.kind === 'directory') await walk(handle, `${at}${name}/`);
        else files[at + name] = await text(await (await handle.getFile()).arrayBuffer());
      }
    };
    await walk(await navigator.storage.getDirectory(), '/');

    const cached = {};
    for (const name of await caches.keys()) {
      const cache = await caches.open(name);
      cached[name] = [];
      for (const request of await cache.keys()) {
        cached[name].push([request.url, await (await cache.match(request)).text()]);
      }
    }

    const sorted = (object) => Object.fromEntries(Object.entries(object).sort());
    return {
      preferences: sorted({ ...localStorage }),
      databases: sorted(databases),
      files: sorted(files),
      caches: sorted(cached),
      workers: (await navigator.serviceWorker.getRegistrations())
        .map((r) => `${r.scope} ${(r.active ?? r.waiting ?? r.installing)?.scriptURL}`).sort(),
    };
  });
  await page.close();
  return held;
}

const digest = (value) =>
  createHash('sha256').update(JSON.stringify(value)).digest('hex').slice(0, 12);

async function started(page) {
  await page.waitForSelector('flutter-view', { state: 'attached', timeout: 60_000 });
  await page.waitForFunction(() => !document.getElementById('starting'), null, { timeout: 60_000 });
  await page.waitForTimeout(1500);
}

const press = (page, name) =>
  page.getByRole('button', { name }).first().click({ timeout: 10_000 });

/** Every address in the app's own router, with the demo's ids filled in. */
function allRoutes() {
  const source = readFileSync('lib/core/router.dart', 'utf8');
  const found = [...source.matchAll(/path:\s*'(\/[^']*)'/g)].map((match) => match[1]);
  if (found.length < 30) throw new Error(`Only ${found.length} routes found in router.dart`);
  return [...found, '/laundry/worn', '/laundry/worn/photo'].map((route) => route
    .replace('/listing/:id', '/listing/demo-listing-1')
    .replace(':id', 'demo-jumper'));
}

const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined });
try {
  const context = await browser.newContext({ viewport: { width: 420, height: 900 } });
  await context.addInitScript(recordStorageUse);

  // --- The owner's browser: the real app, used --------------------------------
  {
    const page = await context.newPage();
    await page.goto(`${ORIGIN}${BASE}`);
    await started(page);
    await page.waitForTimeout(4000);
    const used = await page.evaluate(() => window.__storageUse ?? []);
    // Without this the silence expected of the demo would prove nothing.
    check('the recorder sees the real app use storage', used.length > 0);
    await page.close();

    const seed = await context.newPage();
    await seed.goto(`${ORIGIN}${BASE}blank.html`);
    await seed.evaluate(async (base) => {
      localStorage.setItem('washingAdvice.pinnedVersion', '0.37.0');
      localStorage.setItem('flutter.appearance', '"amoled"');
      localStorage.setItem('flutter.sync_token', '"the owner\'s token"');
      // The app opens its picture database only once there is a picture, so
      // one is made here under the same name.
      await new Promise((done, failed) => {
        const request = indexedDB.open('washing_advice_images', 1);
        request.onupgradeneeded = () => request.result.createObjectStore('files')
          .put(new Blob(['a photograph']), '/database');
        request.onsuccess = () => { request.result.close(); done(); };
        request.onerror = () => failed(request.error);
      });
      const cache = await caches.open('flutter-app-cache');
      await cache.put(`${base}kept.txt`, new Response('kept'));
      await navigator.serviceWorker.register(`${base}sentinel-worker.js`, { scope: base });
      await navigator.serviceWorker.ready;
    }, BASE);
    await seed.close();
  }

  const before = await everythingStored(context);
  const names = [...Object.keys(before.databases), ...Object.keys(before.files)].join(' ');
  check('the real app has a wardrobe and a picture database to protect',
    /washing_advice\b/.test(names) && /washing_advice_images/.test(names), names);
  console.log(`     stored: ${Object.keys(before.preferences).length} preferences, `
    + `${Object.keys(before.databases).length} databases, ${Object.keys(before.files).length} files, `
    + `${Object.keys(before.caches).length} caches, ${before.workers.length} workers (${digest(before)})`);

  // --- The demo, as published and then without its guard ----------------------
  for (const guarded of [true, false]) {
    const label = guarded ? 'demo' : 'demo without its guard';
    const page = await context.newPage();
    const requests = [];
    const errors = [];
    page.on('request', (request) => requests.push(request.url()));
    page.on('pageerror', (error) => errors.push(error.message));
    page.on('console', (message) => {
      if (message.type() === 'error') errors.push(message.text());
    });
    if (!guarded) {
      await page.route(`${ORIGIN}${BASE}demo/`, async (route) => {
        const html = readFileSync(path.join(site, 'demo/index.html'), 'utf8');
        const open = html.replace(/<!-- wa-demo-guard:start -->[\s\S]*?<!-- wa-demo-guard:end -->/, '');
        if (open === html) throw new Error('The published demo has no guard to remove');
        await route.fulfill({ contentType: 'text/html', body: open });
      });
    }

    const used = [];
    const collect = async () =>
      used.push(...await page.evaluate(() => (window.__storageUse ?? []).splice(0)));

    await page.goto(`${ORIGIN}${BASE}demo/`);
    await started(page);
    check(`${label}: stays at its own address despite the pinned version`,
      new URL(page.url()).pathname === `${BASE}demo/`, page.url());
    await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
    await page.waitForTimeout(500);
    check(`${label}: says it is a demo`,
      (await page.getByLabel('resets on reload').or(page.getByText('resets on reload')).count()) > 0);

    for (const route of allRoutes()) {
      await page.evaluate((to) => { location.hash = to; }, `#${route}`);
      await page.waitForTimeout(600);
    }
    await collect();

    // Something that writes a preference, then both ways of starting over.
    await page.evaluate(() => { location.hash = '#/settings'; });
    await page.waitForTimeout(1200);
    await press(page, 'Purple');
    await page.waitForTimeout(600);
    await press(page, 'Reset');
    await page.waitForTimeout(1500);
    await collect();
    await page.reload();
    await started(page);
    await collect();

    check(`${label}: never calls a storage API`, used.length === 0, [...new Set(used)].join('\n     '));
    const outside = [...new Set(requests)].filter((url) =>
      !url.startsWith(`${ORIGIN}${BASE}demo/`) && !/^(data|blob):/.test(url));
    const fonts = outside.filter((url) => url.startsWith('https://fonts.gstatic.com/'));
    check(`${label}: asks for nothing outside its own folder`,
      outside.length === fonts.length, outside.join('\n     '));
    if (fonts.length) console.log(`     (fallback glyphs fetched: ${fonts.length})`);
    check(`${label}: no errors on any screen`, errors.length === 0, errors.slice(0, 8).join('\n     '));
    await page.close();

    const after = await everythingStored(context);
    for (const kind of Object.keys(before)) {
      check(`${label}: the real app's ${kind} are exactly as they were`,
        JSON.stringify(after[kind]) === JSON.stringify(before[kind]));
    }
  }

  // --- The guard itself -------------------------------------------------------
  {
    const page = await context.newPage();
    await page.goto(`${ORIGIN}${BASE}demo/`);
    const seen = await page.evaluate(async () => {
      localStorage.setItem('probe', '1');
      const refused = await fetch('https://example.com/').then(() => false, () => true);
      return {
        probe: localStorage.getItem('probe'),
        token: localStorage.getItem('flutter.sync_token'),
        gone: [window.indexedDB, window.caches, navigator.storage, navigator.serviceWorker]
          .every((api) => api === undefined),
        refused,
      };
    });
    check('guard: preferences work but are the page\'s own', seen.probe === '1' && seen.token === null);
    check('guard: databases, files, caches and workers are out of reach', seen.gone);
    check('guard: requests to other sites are refused', seen.refused);
    await page.close();
    const after = await everythingStored(context);
    check('guard: the probe never reached the real preferences',
      JSON.stringify(after) === JSON.stringify(before));
  }
  await context.close();
} finally {
  await browser.close();
  server.close();
  rmSync(work, { recursive: true, force: true });
}

console.log(failures ? `\n${failures} check(s) failed` : '\nAll checks passed');
process.exit(failures ? 1 : 0);
