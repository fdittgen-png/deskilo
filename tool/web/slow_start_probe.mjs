// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first start of the published build in a real browser, on a line this
// script makes slow or cuts: the page says how far it is, says that the start
// failed only when it did and why, and goes on with what has arrived. The
// sign-in opens without the rest of the app, which comes the same way.
//
//   node tool/web/slow_start_probe.mjs [--dir build/web] [--only slow,break]
//   BROWSER_EXECUTABLE=<path> picks a browser the runner already has.
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile, stat} from 'node:fs/promises';
import {gzipSync} from 'node:zlib';
import {extname, join, normalize, resolve} from 'node:path';
import {chromium} from 'playwright';
import {appDriver} from './app_driver.mjs';
import {currentFolder, option} from './build_layout.mjs';

const dir = resolve(option(process.argv, '--dir', 'build/web'));
const only = option(process.argv, '--only')?.split(',');
const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm',
  '.png': 'image/png', '.otf': 'font/otf', '.ttf': 'font/ttf', '.bin': 'application/octet-stream',
};
const prefix = /<base href="([^"]*)"/.exec(await readFile(join(dir, 'index.html'), 'utf8'))?.[1] ?? '/';
const folder = await currentFolder(dir);
const program = `${prefix}${folder}main.dart.js`;
/// The largest file of the rest of the app, as the start file names them.
const app = JSON.parse(/deskiloApp = (\[[^\]]*\])/.exec(await readFile(join(dir, 'flutter_bootstrap.js'), 'utf8'))[1]);
const sizes = Object.fromEntries(await Promise.all(app.map(async (name) => [name, (await stat(join(dir, folder, name))).size])));
const rest = `${prefix}${folder}${app.toSorted((a, b) => sizes[b] - sizes[a])[0]}`;
const pathsOf = (file) => (path) => path === file || path.startsWith(`${file}.pieces/`);

/// Bytes a second of a line of 1.5 Mbit/s, and of one that is no bottleneck.
const slow = 1.5e6 / 8;
const fast = 5e6;

const packed = new Map();

/// The file at [path] as a public host keeps it: packed once, with its size.
async function fileAt(path) {
  if (!packed.has(path)) {
    let file = join(dir, normalize(path));
    if (!file.startsWith(dir) || !await stat(file).then((s) => s.isFile(), () => false)) file = join(dir, 'index.html');
    const raw = await readFile(file);
    const pack = extname(file) in types && extname(file) !== '.png' && !file.includes('.pieces');
    packed.set(path, {body: pack ? gzipSync(raw, {level: 6}) : raw, pack, type: types[extname(file)] ?? 'application/octet-stream'});
  }
  return packed.get(path);
}

/// A host of the build that sends [rate] bytes a second over all connections
/// together. [cut] says after how many bytes of [file] the line breaks, and
/// `down` keeps it so; [answer] may answer a path itself.
async function host({rate, cut = Infinity, file: watched = program, answer = () => null}) {
  const line = {down: false, asked: [], askedAt: [], sent: 0, file: 0, cut};
  const ofWatched = pathsOf(watched);
  let free = 0; // when the line has room for the next bytes
  const server = createServer(async (req, res) => {
    if (line.down) return req.socket.destroy();
    const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    line.asked.push(path);
    line.askedAt.push(Date.now());
    const own = answer(path);
    if (own) return res.writeHead(own.status, {'content-type': own.type ?? 'text/plain'}).end(own.body ?? '');
    const file = await fileAt('/' + path.slice(prefix.length));
    const {body} = file;
    res.writeHead(200, {
      'content-type': file.type, 'content-length': body.length, 'cache-control': 'max-age=600', vary: 'Accept-Encoding',
      ...(file.pack ? {'content-encoding': 'gzip'} : {}),
    });
    res.setMaxListeners(0);
    const piece = Math.max(4096, Math.round(rate / 20));
    for (let at = 0; at < body.length; at += piece) {
      const now = performance.now();
      free = Math.max(free, now) + piece / rate * 1000;
      if (free - now > 4) await new Promise((next) => setTimeout(next, free - now));
      if (path === watched && at >= line.cut) {
        line.cut = Infinity;
        line.down = true;
      }
      if (line.down) return req.socket.destroy();
      if (res.destroyed) return;
      const part = body.subarray(at, at + piece);
      line.sent += part.length;
      if (ofWatched(path)) line.file += part.length;
      if (!res.write(part)) await new Promise((next) => { res.once('drain', next); res.once('close', next); });
    }
    res.end();
  });
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
  line.base = `http://127.0.0.1:${server.address().port}${prefix}`;
  line.close = () => { server.closeAllConnections(); server.close(); };
  return line;
}

const browser = await chromium.launch(process.env.BROWSER_EXECUTABLE ? {executablePath: process.env.BROWSER_EXECUTABLE} : {});

/// Opens [address] of [line] in a browser that has never been there. The page
/// notes everything its status says, and how often the program ran.
async function visit(line, address = '', locale = 'en-GB') {
  const context = await browser.newContext({viewport: {width: 1280, height: 800}, locale});
  const page = await context.newPage();
  await page.addInitScript(() => {
    window.said = [];
    window.loads = 0;
    window.shares = [];
    window.addEventListener('flutter-first-frame', () => { window.firstFrame = Date.now(); });
    window.addEventListener('deskilo-part', (event) => window.shares.push(event.detail));
    const note = () => {
      const box = document.getElementById('boot-status');
      const state = !box ? 'gone' : box.dataset.state ?? 'loading';
      const words = (id) => { const e = document.getElementById(id); return e && !e.hidden ? e.textContent : ''; };
      const now = [state, words('boot-status-text'), words('boot-status-progress')].join('|');
      if (window.said.at(-1) !== now) window.said.push(now);
    };
    new MutationObserver((changes) => {
      note();
      for (const c of changes) for (const n of c.addedNodes) if (n.tagName === 'SCRIPT' && /main\.dart\.js$/.test(n.src)) window.loads++;
    }).observe(document, {subtree: true, childList: true, attributes: true, characterData: true});
  });
  await page.goto(line.base + address, {waitUntil: 'commit'});
  return {
    page,
    said: () => page.evaluate(() => window.said),
    loads: () => page.evaluate(() => window.loads),
    failure: (words, timeout) => page.waitForFunction((w) =>
      document.querySelector('#boot-status[data-state=failed] #boot-status-text')?.textContent.includes(w), words, {timeout}),
    opened: (timeout) => page.waitForFunction(() =>
      !document.getElementById('boot-status') && document.querySelector('flt-glass-pane'), null, {timeout}),
    close: () => context.close(),
  };
}

/// What the app says on [page], once it says anything.
async function wordsOnPage(page) {
  await appDriver(() => page).showWords();
  await says(page, /\S/, 60000);
  return wordsOf(page);
}

const wordsOf = (page) => page.evaluate(() => [...document.querySelectorAll('flt-semantics')]
  .map((e) => e.ariaLabel || e.textContent).join(' ').trim());

/// Waits until the app says [words].
async function says(page, words, timeout) {
  for (const end = Date.now() + timeout; !words.test(await wordsOf(page)); await page.waitForTimeout(100)) {
    if (Date.now() > end) throw new Error(`the page does not say ${words}; it says: ${await wordsOf(page)}`);
  }
}

/// The shares the page named, in order.
const shares = (said) => said.map((s) => /Loading (\d+)%/.exec(s)?.[1]).filter(Boolean).map(Number);

const cases = {
  /// 1.5 Mbit/s: the sign-in opens, and the page never says that it failed.
  async slow() {
    const line = await host({rate: slow});
    const v = await visit(line);
    await v.opened(240000);
    const firstFrame = await v.page.evaluate(() => window.firstFrame);
    const before = line.asked.filter((_, at) => line.askedAt[at] < firstFrame);
    const said = await v.said();
    assert.deepEqual(said.filter((s) => s.startsWith('failed')), [], 'it never says that the start failed');
    const seen = shares(said);
    assert.ok(seen.length > 50 && seen[0] < 10 && seen.at(-1) > 90, `it says how far it is: ${seen}`);
    assert.deepEqual(seen, [...seen].sort((a, b) => a - b), 'and never goes back');
    const engine = line.asked.filter((path) => path.includes('canvaskit'));
    assert.equal(engine.length, new Set(engine).size, `the engine travels once: ${engine}`);
    assert.equal(line.asked.filter(pathsOf(program)).length, 1, 'the program travels once');
    assert.ok(!before.some((path) => app.some((name) => path.includes(name))), 'the sign-in does not wait for the rest of the app');
    assert.match(await wordsOnPage(v.page), /sign in/i);
    return `${Math.round(line.sent / 1e4) / 100} MB, opened`;
  },

  /// The line breaks in the middle of the program and comes back after five
  /// seconds: nothing is said, and only the rest is asked for.
  async break() {
    const whole = (await fileAt('/' + program.slice(prefix.length))).body.length;
    const line = await host({rate: fast, cut: whole * 0.5});
    const v = await visit(line, '', 'fr-FR');
    while (!line.down) await v.page.waitForTimeout(50);
    await v.page.waitForTimeout(5000);
    line.down = false;
    await v.opened(120000);
    assert.deepEqual((await v.said()).filter((s) => s.startsWith('failed')), []);
    assert.equal(await v.loads(), 1, 'one app');
    assert.equal(line.asked.filter((path) => path === program).length, 1, 'the program is not asked for from its beginning');
    assert.ok(line.file < whole * 1.2, `only the rest is sent: ${line.file} of ${whole}`);
    // The program that was put together finds the parts beside it, here the words of the visitor's language.
    assert.ok(line.asked.some((path) => /main\.dart\.js_\d+\.part\.js$/.test(path)));
    assert.match(await wordsOnPage(v.page), /se connecter/i);
    return `${Math.round(line.file / whole * 100)} % of the program sent`;
  },

  /// The line stays broken: the page says so after its patience, and "Try
  /// again" goes on in the same page, at the address that was asked for.
  async silent() {
    const whole = (await fileAt('/' + program.slice(prefix.length))).body.length;
    const line = await host({rate: fast, cut: whole * 0.5});
    const v = await visit(line, '#/demo?space=studio&persona=owner&to=/sessions/roster');
    await v.failure('nothing has arrived for 20 seconds', 60000);
    await v.page.evaluate(() => { window.samePage = true; });
    // The press comes first: once the line is back the page also goes on by itself, and takes the button away.
    await v.page.click('#boot-status-retry');
    line.down = false;
    await v.opened(120000);
    assert.equal(await v.page.evaluate(() => window.samePage), true, 'the page was not loaded anew');
    assert.equal(await v.loads(), 1, 'one app');
    assert.match(v.page.url(), /demo\?space=studio/, 'the address stays');
    assert.ok(line.file < whole * 1.2, 'what had arrived is not sent again');
    return `${Math.round(line.file / whole * 100)} % of the program sent`;
  },

  /// The line breaks in the middle of the rest of the app, which comes behind
  /// the sign-in: the sign-in stays, the page that needs the rest says how
  /// much is there and that nothing arrives, and "Try again" goes on.
  async rest() {
    const whole = (await fileAt('/' + rest.slice(prefix.length))).body.length;
    const line = await host({rate: fast, cut: whole * 0.5, file: rest});
    const v = await visit(line);
    await v.opened(120000);
    const app = appDriver(() => v.page);
    assert.match(await wordsOnPage(v.page), /sign in/i);
    while (!line.down) await v.page.waitForTimeout(50);
    await app.click('Explore the demo workspace');
    await says(v.page, /Loading this part of DesKilo/, 10000);
    // The share is drawn beside these words, and not read aloud at every step.
    const shares = await v.page.evaluate(() => window.shares);
    assert.ok(shares.at(-1) > 20 && shares.at(-1) < 100, `the app hears how much is there: ${shares}`);
    await says(v.page, /Try again/, 40000);
    await v.page.evaluate(() => { window.samePage = true; });
    line.down = false;
    await app.click('Try again');
    await v.page.waitForFunction(() => /#\/demo/.test(location.href), null, {timeout: 20000});
    await says(v.page, /A workspace to look around/, 60000);
    assert.equal(await v.page.evaluate(() => window.samePage), true, 'the page was not loaded anew');
    assert.ok(line.file < whole * 1.2, `only the rest is sent: ${line.file} of ${whole}`);
    return `${Math.round(line.file / whole * 100)} % of the part sent`;
  },

  /// The server has not got the program: said at once, and by its name.
  async missing() {
    const line = await host({rate: fast, answer: (path) => (path === program ? {status: 404} : null)});
    const v = await visit(line);
    await v.failure('did not hand out one of its files', 15000);
    return 'said';
  },

  /// The program ends with an error before the first frame.
  async error() {
    const line = await host({
      rate: fast, answer: (path) => (path === program ? {status: 200, type: 'text/javascript', body: 'throw new Error("no start");'} : null),
    });
    const v = await visit(line);
    await v.failure('ended with an error', 40000);
    return 'said';
  },
};

const names = Object.keys(cases).filter((name) => !only || only.includes(name));
// The slow line needs its minute; the others run beside it.
const results = await Promise.allSettled(names.map((name) => cases[name]()));
await browser.close();
results.forEach((r, i) => console.log(`${r.status === 'fulfilled' ? 'ok  ' : 'FAIL'} ${names[i]}: ${r.value ?? r.reason?.message}`));
if (!results.length || results.some((r) => r.status === 'rejected')) process.exit(1);
console.log(`slow start: ${results.length} cases passed`);
process.exit(0);
