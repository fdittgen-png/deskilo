// SPDX-License-Identifier: AGPL-3.0-or-later
// #3622 -- a request trace of the web build's first load, not a sum of the
// build folder. Serves build/web the way a static host does (gzip for text,
// SPA fallback), opens it in a cold browser context (no cache, no service
// worker) and records every response until two moments:
//   first_frame -- Flutter says that it has drawn its first page: everything
//                  asked for before that is what a visitor waits for; a load
//                  the page's content policy refuses fails the run;
//   settled     -- no request for 3 s after that (what a visitor has fetched
//                  once the app sits idle on its first screen).
// Bytes are what this server sends: gzip level 6 for compressible types, the
// raw file for images, with the ten minutes in the browser's store that GitHub
// Pages allows, so a file the page asks for twice travels once.
//
//   node tool/web/first_load_trace.mjs [--dir build/web] [--json out.json]
//   BROWSER_EXECUTABLE=<path> picks a browser the runner already has.
import {createServer} from 'node:http';
import {readFile, stat, writeFile} from 'node:fs/promises';
import {gzipSync} from 'node:zlib';
import {extname, join, normalize, resolve} from 'node:path';
import {chromium} from 'playwright';
import {traceGroup} from './build_layout.mjs';

const args = process.argv.slice(2);
const opt = (name, fallback) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : fallback;
};
const dir = resolve(opt('--dir', 'build/web'));
const jsonOut = opt('--json', null);
const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png', '.ico': 'image/x-icon',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.txt': 'text/plain', '.md': 'text/markdown',
  '.css': 'text/css', '.svg': 'image/svg+xml', '.bin': 'application/octet-stream',
};
const compressible = new Set(['.html', '.js', '.json', '.wasm', '.txt', '.md', '.css', '.svg', '.otf', '.ttf', '.bin']);
// The build may be made for a sub-path (--base-href /repo/); serve it there.
const prefix = /<base href="([^"]*)"/.exec(await readFile(join(dir, 'index.html'), 'utf8'))?.[1] ?? '/';
const strip = (p) => (p.startsWith(prefix) ? '/' + p.slice(prefix.length) : p);
const log = []; // {path, bytes, atMs, askedAt}
const t0 = Date.now();

const server = createServer(async (req, res) => {
  const askedAt = Date.now();
  const raw = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  const path = strip(raw);
  let file = join(dir, normalize(path));
  try {
    if (!file.startsWith(dir) || !(await stat(file)).isFile()) throw new Error('no');
  } catch {
    file = join(dir, 'index.html'); // the SPA fallback of the static host
  }
  const body = await readFile(file);
  const ext = extname(file);
  const out = compressible.has(ext) ? gzipSync(body, {level: 6}) : body;
  res.on('finish', () => log.push({path, bytes: out.length, atMs: Date.now() - t0, askedAt}));
  res.writeHead(200, {
    'Content-Type': types[ext] ?? 'application/octet-stream',
    'Cache-Control': 'max-age=600',
    ...(out !== body ? {'Content-Encoding': 'gzip'} : {}),
  });
  res.end(out);
});
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const base = `http://127.0.0.1:${server.address().port}${prefix}`;

const browser = await chromium.launch(process.env.BROWSER_EXECUTABLE ?
  {executablePath: process.env.BROWSER_EXECUTABLE} : {});
const context = await browser.newContext({serviceWorkers: 'block', viewport: {width: 1440, height: 900}});
const page = await context.newPage();
// #3915 -- the page's content policy is part of the start-up: a source it
// refuses fails this step, before the first frame and after it, never only
// a blank page in a visitor's browser.
await page.addInitScript(() => {
  window.__policyRefused = [];
  window.addEventListener('flutter-first-frame', () => { window.__firstFrame ??= Date.now(); });
  document.addEventListener('securitypolicyviolation', (e) => {
    window.__policyRefused.push(`${e.effectiveDirective} refused ${e.blockedURI || '(inline)'}`);
  });
});
const refused = () => page.evaluate(() => window.__policyRefused ?? []);
const failOnRefusal = async (when) => {
  const found = await refused();
  if (found.length === 0) return;
  console.error(`FAIL: the content policy refused ${found.length} load(s) ${when}:`);
  for (const f of new Set(found)) console.error('  ' + f);
  await browser.close();
  server.close();
  process.exit(1);
};
await page.goto(base, {waitUntil: 'commit'});
for (let waited = 0; !(await page.evaluate(() => window.__firstFrame)); waited += 250) {
  await failOnRefusal('before the first frame');
  if (waited > 120000) throw new Error('no first frame within 120 s');
  await page.waitForTimeout(250);
}
await failOnRefusal('before the first frame');
const firstFrame = await page.evaluate(() => window.__firstFrame);
let last = log.length;
for (let quiet = 0; quiet < 3000;) { // settle: 3 s without a new request
  await page.waitForTimeout(250);
  quiet = log.length === last ? quiet + 250 : 0;
  last = log.length;
}
// #5136 -- a file a person picks reaches the app as a blob address, which
// the app reads with a request: the policy must let the page read its own
// blob, or no import, attachment or picture can be opened in a browser.
const pickedFileRead = await page.evaluate(() => new Promise((resolve) => {
  const request = new XMLHttpRequest();
  request.open('GET', URL.createObjectURL(new Blob(['picked'])));
  request.onload = () => resolve(request.responseText);
  request.onerror = () => resolve(null);
  request.send();
}));
if (pickedFileRead !== 'picked') {
  console.error('FAIL: the page cannot read a file a person picks (a blob address, under connect-src)');
  await browser.close();
  server.close();
  process.exit(1);
}
await failOnRefusal('after the first frame');
await browser.close();
server.close();

const sum = (rows) => rows.reduce((a, r) => a + r.bytes, 0);
const before = log.filter((r) => r.askedAt <= firstFrame);
const group = (rows) => {
  const g = {};
  for (const r of rows) {
    const key = traceGroup(r.path);
    g[key] = (g[key] ?? 0) + r.bytes;
  }
  return g;
};
const result = {
  first_frame_ms: firstFrame - t0,
  first_frame_bytes: sum(before),
  settled_bytes: sum(log),
  settled_requests: log.length,
  first_frame_by_group: group(before),
  settled_by_group: group(log),
  requests: log,
};
console.log(JSON.stringify({...result, requests: undefined}, null, 2));
if (jsonOut) await writeFile(jsonOut, JSON.stringify(result, null, 2) + '\n');
