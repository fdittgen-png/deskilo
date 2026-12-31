// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app page's status before Flutter's first frame, without a browser: the
// page says it is opening from its markup, in five languages once the script
// runs, and how much has arrived. While bytes arrive nothing has failed; the
// start has failed after twenty seconds without one, when the server refuses a
// file and when the program ends with an error, each said in its own words.
// What arrived before the line broke is not fetched again, the program starts
// once, and a click meant for "Try again" never reaches the app.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import {gzipSync} from 'node:zlib';

const read = (path) => fs.readFileSync(new URL(path, import.meta.url), 'utf8');
const html = read('../../web/index.html');
const code = read('../../web/boot_status.js');
let cases = 0;
const t = async (name, fn) => {
  try {
    await fn();
  } catch (e) {
    e.message = `${name}: ${e.message}`;
    throw e;
  }
  cases++;
};

/// Lets everything that waits for an answer go on.
const settle = async () => { for (let i = 0; i < 30; i++) await new Promise((next) => setImmediate(next)); };

/// Waits for what [answer] finds: unpacking a piece takes real time.
const until = async (answer) => {
  for (let i = 0; i < 2000; i++) {
    const found = answer();
    if (found) return found;
    await new Promise((next) => setTimeout(next, 1));
  }
  throw new Error(`never: ${answer}`);
};

const base = 'https://example.org/app/';
const ids = ['boot-status', 'boot-status-text', 'boot-status-bar', 'boot-status-progress', 'boot-status-retry'];

/// A page of the status box and a window whose events and clock the test runs.
function page({ languages = ['en-GB'], saved = null, online = true, storage = true, fetch } = {}) {
  const listeners = {};
  const timers = [];
  const element = (id) => ({
    id, attrs: {}, textContent: '', hidden: !['boot-status', 'boot-status-text'].includes(id), disabled: false, focused: false,
    parentNode: null, listeners: {},
    setAttribute(k, v) { this.attrs[k] = String(v); },
    getAttribute(k) { return this.attrs[k] ?? null; },
    removeAttribute(k) { delete this.attrs[k]; },
    addEventListener(type, fn) { this.listeners[type] = fn; },
    focus() { this.focused = true; },
  });
  const body = { children: [], removeChild(el) { this.children = this.children.filter((c) => c !== el); el.parentNode = null; } };
  const els = Object.fromEntries(ids.map((id) => [id, element(id)]));
  els['boot-status'].parentNode = body;
  body.children.push(els['boot-status']);
  let reloads = 0;
  const appended = [];
  class Head { append(tag) { appended.push(tag); } }
  let watch;
  const later = (fn, ms, every) => { timers.push({ fn, ms, every, live: true }); return timers.length - 1; };
  const win = {
    navigator: { languages, onLine: online },
    localStorage: {
      getItem(k) {
        if (!storage) throw new Error('refused');
        return k === 'flutter.locale_override' ? saved : null;
      },
    },
    location: { reload() { reloads++; } },
    fetch, URL, Promise, AbortController, TextDecoder, DecompressionStream, Intl,
    PerformanceObserver: class { constructor(fn) { watch = fn; } observe() {} },
    setTimeout: (fn, ms) => later(fn, ms, false), clearTimeout(id) { if (timers[id]) timers[id].live = false; },
    setInterval: (fn, ms) => later(fn, ms, true), clearInterval(id) { if (timers[id]) timers[id].live = false; },
    addEventListener(type, fn, capture) { (listeners[type] ??= []).push({ fn, capture }); },
    dispatch(type, event = {}) { for (const l of listeners[type] ?? []) l.fn(event); },
  };
  win.document = {
    baseURI: base, head: new Head(), getElementById: (id) => els[id] ?? null, addEventListener() {},
    createElement: (tag) => ({ tagName: tag.toUpperCase(), textContent: '' }),
  };
  win.window = win;
  vm.runInNewContext(code, { window: win, globalThis: win, Uint8Array });
  const p = {
    win, els, body, listeners, appended, status: win.deskiloBootStatus.page,
    text: () => els['boot-status-text'].textContent,
    state: () => els['boot-status'].getAttribute('data-state'),
    said: () => (els['boot-status-progress'].hidden ? null : els['boot-status-progress'].textContent),
    /// [seconds] pass in which nothing arrives and the page is free.
    async quiet(seconds) {
      for (let i = 0; i < seconds; i++) { for (const x of timers) if (x.live && x.every) x.fn(); }
      await settle();
    },
    /// What waits for its moment has it now: asking again, taking the box away.
    async wait() {
      for (const x of [...timers]) if (x.live && !x.every) { x.live = false; x.fn(); }
      await settle();
    },
    resource: () => watch?.(),
    retry: async () => { els['boot-status-retry'].listeners.click(); await settle(); },
    reloads: () => reloads,
  };
  return p;
}

const mb = 1 << 20;
const program = Buffer.from(Array.from({ length: 3 * mb + 5 }, (_, i) => 97 + (i * 7 + (i >> 9)) % 26));
const engine = { 'canvaskit/canvaskit.js': 40, 'canvaskit/canvaskit.wasm': 60 };

/// A server of the start's files the test feeds by hand: `lines` holds the
/// requests, each with `send`, `end` and `cut`.
function server({ stored = true, sizes = true } = {}) {
  const lines = [];
  const at = (url) => url.slice(base.length);
  const fetch = (url, options = {}) => {
    const path = at(url);
    if (options.cache === 'only-if-cached') return stored ? Promise.resolve(new Response('kept')) : Promise.reject(new TypeError('not kept'));
    return new Promise((answer, refuse) => {
      let line;
      const body = new ReadableStream({ start(out) { line = out; } });
      const one = {
        path, aborted: false,
        ok: (headers = { 'content-encoding': 'gzip' }) => answer(new Response(body, { headers })),
        status: (status, headers) => answer(new Response(status === 200 ? '<html>' : null, { status, headers })),
        send: (bytes) => line.enqueue(new Uint8Array(bytes)), end: () => line.close(),
        cut: () => { refuse(new TypeError('no line')); try { line.error(new TypeError('the line broke')); } catch { /* it is over already */ } },
      };
      options.signal?.addEventListener('abort', () => { one.aborted = true; one.cut(); });
      lines.push(one);
    });
  };
  const loads = [];
  const flutter = {
    buildConfig: { builds: [{ compileTarget: 'dart2js', renderer: 'canvaskit', mainJsPath: 'main.dart.js' }, {}], useLocalCanvasKit: true },
    loader: {
      load(options) {
        loads.push(options);
        flutter.head.append({ tagName: 'SCRIPT', src: `${base}main.dart.js` });
      },
    },
  };
  if (sizes) Object.assign(flutter, { deskiloSizes: { 'main.dart.js': program.length, ...engine }, deskiloPiece: mb });
  const asked = (path) => lines.filter((l) => l.path === path);
  return { fetch, flutter, lines, loads, asked, last: (path) => asked(path).at(-1) };
}

/// A page whose loader has begun, and the server it asks.
async function starting(options = {}, of = {}) {
  const s = server(of);
  const p = page({ ...options, fetch: s.fetch });
  s.flutter.head = p.win.document.head;
  p.status.follow(s.flutter);
  s.flutter.loader.load();
  await settle();
  return { p, s };
}

/// The engine of [s] arrives whole.
async function engineArrives(s) {
  for (const [path, size] of Object.entries(engine)) {
    s.last(path).ok();
    s.last(path).send(Buffer.alloc(size));
    s.last(path).end();
  }
  await settle();
}

await t('the markup says it is opening before any script runs, and the script runs before the start', () => {
  assert.match(html, /<div id="boot-status">[\s\S]*<p id="boot-status-text" role="status" aria-live="polite">Opening DesKilo…<\/p>/);
  assert.match(html, /<progress id="boot-status-bar" max="100" aria-labelledby="boot-status-text" hidden>/);
  assert.match(html, /<p id="boot-status-progress" aria-hidden="true" hidden>/, 'a screen reader reads the bar when it is asked, not every per cent');
  assert.match(html, /<button id="boot-status-retry" type="button" hidden>/);
  const scripts = [...html.matchAll(/<script src="([^"]+)"/g)].map((m) => m[1]);
  assert.deepEqual(scripts, ['boot_status.js', 'flutter_bootstrap.js']);
  assert.match(html, /<script src="boot_status.js"><\/script>/, 'not async: listening before the start begins');
});

await t('no motion when the device asks for none, and a dark page in dark mode', () => {
  assert.match(html, /@media \(prefers-reduced-motion: reduce\) \{ #boot-status-spinner \{ animation: none;/);
  assert.match(html, /@media \(prefers-color-scheme: dark\)/);
  assert.match(html, /id="boot-status-spinner" aria-hidden="true"/);
});

await t('every language has every word', () => {
  const { win } = page();
  const { LANGS, TEXT } = win.deskiloBootStatus;
  assert.deepEqual([...LANGS], ['en', 'fr', 'de', 'es', 'it']);
  const keys = Object.keys(TEXT.en).sort();
  for (const l of LANGS) {
    assert.deepEqual(Object.keys(TEXT[l]).sort(), keys, l);
    for (const k of keys) {
      assert.ok(TEXT[l][k].trim().length > 0, `${l}.${k}`);
      assert.equal(TEXT[l][k].includes('{n}'), TEXT.en[k].includes('{n}'), `${l}.${k}`);
    }
  }
});

await t('the language is the one chosen in the app, else the browser\'s, else English', () => {
  assert.equal(page({ languages: ['fr-FR'] }).els['boot-status-text'].textContent, 'Ouverture de DesKilo…');
  const saved = page({ languages: ['fr-FR'], saved: '"de"' });
  assert.equal(saved.els['boot-status-text'].textContent, 'DesKilo wird geöffnet …');
  assert.equal(saved.els['boot-status'].getAttribute('lang'), 'de');
  assert.equal(page({ languages: ['it-IT'], storage: false }).els['boot-status-text'].textContent, 'Apertura di DesKilo…');
  assert.equal(page({ languages: ['ja-JP'] }).els['boot-status-text'].textContent, 'Opening DesKilo…');
});

await t('Flutter\'s first frame removes the status, and nothing can fail any more', async () => {
  const p = page();
  p.win.dispatch('flutter-first-frame');
  assert.equal(p.body.children.length, 0);
  await p.quiet(60);
  assert.equal(p.state(), null);
  assert.equal(p.els['boot-status-retry'].hidden, true);
});

await t('nothing for twenty seconds is said as that, with a way to try again that loads the page once', async () => {
  const p = page({ languages: ['es'] });
  await p.quiet(19);
  assert.equal(p.state(), null);
  await p.quiet(1);
  assert.equal(p.state(), 'failed');
  assert.equal(p.els['boot-status-text'].getAttribute('role'), 'alert');
  assert.equal(p.text(), 'DesKilo no pudo iniciarse: no ha llegado nada en 20 segundos.');
  assert.equal(p.els['boot-status-retry'].hidden, false);
  assert.equal(p.els['boot-status-retry'].focused, true);
  await p.retry();
  assert.equal(p.reloads(), 1);
  assert.equal(p.els['boot-status-retry'].disabled, true, 'a second tap does not load it twice');
});

await t('while bytes arrive nothing has failed, however long it takes, and the page says how far it is', async () => {
  const { p, s } = await starting();
  await engineArrives(s);
  const line = s.last('main.dart.js');
  line.ok();
  const seen = [];
  const step = Math.ceil(program.length / 10);
  for (let at = 0; at < program.length; at += step) {
    line.send(program.subarray(at, at + step));
    await settle();
    seen.push(p.said());
    await p.quiet(19);
    assert.equal(p.state(), null);
  }
  assert.deepEqual(seen, ['Loading 10%', 'Loading 20%', 'Loading 30%', 'Loading 40%', 'Loading 50%', 'Loading 60%', 'Loading 70%',
    'Loading 80%', 'Loading 90%', 'Loading 100%']);
  assert.equal(p.els['boot-status-bar'].value, 100);
  assert.equal(p.text(), 'Opening DesKilo…', 'the sentence a screen reader follows stays');
  assert.equal(s.loads.length, 0, 'the loader waits for the last byte');
  line.end();
  await settle();
  assert.equal(s.loads.length, 1);
  assert.equal(p.said(), null);
  assert.equal(p.appended.length, 1);
  assert.equal(p.appended[0].textContent, undefined, 'the script the loader asks for, from the browser\'s store');
});

await t('without the sizes of the files it says how much has arrived and invents no share', async () => {
  const { p, s } = await starting({ languages: ['fr'] }, { sizes: false });
  s.last('main.dart.js').ok();
  s.last('main.dart.js').send(program.subarray(0, 2.5e6));
  await settle();
  assert.equal(p.said(), 'Chargement : 2,5 Mo reçus');
  assert.equal(p.els['boot-status-bar'].hidden, true);
});

await t('a server that packs nothing says the size itself', async () => {
  const { p, s } = await starting({}, { sizes: false });
  for (const [path, size] of Object.entries({ 'main.dart.js': 200, ...engine })) s.last(path).ok({ 'content-length': String(size) });
  s.last('main.dart.js').send(Buffer.alloc(150));
  await settle();
  assert.equal(p.said(), 'Loading 50%');
});

await t('a file the server has not got is said at once, also when it sends its start page instead', async () => {
  for (const [status, headers] of [[404, {}], [200, { 'content-type': 'text/html; charset=utf-8' }]]) {
    const { p, s } = await starting({ languages: ['de'] });
    s.last('main.dart.js').status(status, headers);
    await settle();
    assert.equal(p.text(), 'DesKilo konnte nicht starten: Der Server hat eine der Dateien nicht geliefert.');
    await engineArrives(s);
    assert.equal(p.state(), 'failed', 'what else arrives does not help');
    await p.retry();
    assert.equal(p.reloads(), 1, 'the server may have another build by now');
  }
});

await t('a script of the start that fails to load fails at once; a later part only shortens the wait; a picture says nothing', async () => {
  const p = page();
  p.win.dispatch('error', { target: { tagName: 'IMG' } });
  assert.equal(p.state(), null);
  assert.ok(p.listeners.error.every((l) => l.capture === true), 'captured: a load error does not bubble');
  p.win.dispatch('error', { target: { tagName: 'SCRIPT', src: `${base}main.dart.js_3.part.js` } });
  assert.equal(p.state(), null);
  p.win.dispatch('error', { target: { tagName: 'SCRIPT', src: `${base}flutter_bootstrap.js` } });
  assert.match(p.text(), /did not hand out one of its files/);
});

await t('a program that ends with an error is said as that; an error of somebody else\'s script is not one', async () => {
  const p = page();
  p.win.dispatch('error', { target: p.win, filename: 'chrome-extension://abc/x.js', message: 'no' });
  p.win.dispatch('error', { target: p.win, filename: base, message: 'ResizeObserver loop completed with undelivered notifications.' });
  await p.quiet(6);
  assert.equal(p.state(), null);
  p.win.dispatch('error', { target: p.win, filename: `${base}main.dart.js`, message: 'no start' });
  p.resource();
  await p.quiet(4);
  assert.equal(p.state(), null, 'the first frame may come all the same');
  await p.quiet(2);
  assert.equal(p.text(), 'DesKilo could not start: the program ended with an error.');
  await p.retry();
  assert.equal(p.reloads(), 1);
});

await t('offline, the failure says the connection is missing', async () => {
  const p = page({ online: false });
  await p.quiet(20);
  assert.match(p.text(), /^You are offline/);
});

await t('after a broken line only the missing pieces are fetched, and the program put together runs once', async () => {
  const { p, s } = await starting();
  await engineArrives(s);
  s.last('main.dart.js').ok();
  s.last('main.dart.js').send(program.subarray(0, mb + 1000));
  await settle();
  s.last('main.dart.js').cut();
  await settle();
  await p.quiet(3);
  assert.equal(p.state(), null, 'a broken line is not a failed start');
  await p.wait();
  assert.equal(s.asked('main.dart.js').length, 1, 'not from its beginning');
  assert.equal(p.said(), 'Loading 33%', 'what arrived counts');
  // The second piece breaks as well, in its middle: it alone is asked for again.
  const packed = (n) => gzipSync(program.subarray(n * mb, (n + 1) * mb));
  s.last('main.dart.js.pieces/1.bin').ok({});
  s.last('main.dart.js.pieces/1.bin').send(packed(1).subarray(0, 5000));
  await settle();
  s.last('main.dart.js.pieces/1.bin').cut();
  await settle();
  await p.wait();
  for (const n of [1, 2, 3]) {
    const line = await until(() => s.last(`main.dart.js.pieces/${n}.bin`));
    line.ok({});
    line.send(packed(n));
    line.end();
  }
  await until(() => s.loads.length);
  assert.deepEqual(s.lines.map((l) => l.path).filter((l) => l.includes('pieces')),
    [1, 1, 2, 3].map((n) => `main.dart.js.pieces/${n}.bin`));
  assert.equal(s.loads.length, 1);
  assert.equal(p.appended.length, 1);
  assert.equal(p.appended[0].textContent === program.toString('latin1'), true, 'the whole program, in order');
  assert.equal(p.appended[0].src, `${base}main.dart.js`, 'it finds its later parts beside the file');
});

await t('a browser that keeps no file this large runs what has arrived instead of fetching it twice', async () => {
  const { p, s } = await starting({}, { stored: false });
  await engineArrives(s);
  s.last('main.dart.js').ok();
  s.last('main.dart.js').send(program);
  s.last('main.dart.js').end();
  await settle();
  assert.equal(p.appended[0].textContent === program.toString('latin1'), true);
});

await t('without pieces such a browser gets the time to fetch the program a second time', async () => {
  const { p, s } = await starting({}, { stored: false, sizes: false });
  await engineArrives(s);
  await p.quiet(15);
  s.last('main.dart.js').ok();
  s.last('main.dart.js').send(program);
  s.last('main.dart.js').end();
  await settle();
  assert.equal(p.appended[0].textContent, undefined);
  await p.quiet(45);
  assert.equal(p.state(), null);
  await p.quiet(10);
  assert.equal(p.state(), 'failed');
});

await t('"Try again" goes on in the same page, and a request that answers late starts no second app', async () => {
  const { p, s } = await starting();
  await engineArrives(s);
  const first = s.last('main.dart.js');
  first.ok();
  first.send(program.subarray(0, 2 * mb));
  await settle();
  await p.quiet(21); // the second in which the bytes came is none of them
  assert.match(p.text(), /nothing has arrived for 20 seconds/);
  assert.equal(p.said(), null);
  await p.retry();
  assert.equal(p.reloads(), 0);
  assert.equal(p.state(), null);
  assert.equal(p.els['boot-status-retry'].hidden, true);
  assert.equal(first.aborted, true);
  for (const n of [2, 3]) {
    const line = await until(() => s.last(`main.dart.js.pieces/${n}.bin`));
    line.ok({});
    line.send(gzipSync(program.subarray(n * mb, (n + 1) * mb)));
    line.end();
  }
  await until(() => s.loads.length);
  assert.equal(s.loads.length, 1);
  assert.equal(p.appended.length, 1);
});

await t('bytes that arrive after all take the failure back, and so does the line when it returns', async () => {
  const { p, s } = await starting();
  s.last('main.dart.js').ok();
  await settle();
  await p.quiet(25);
  assert.equal(p.state(), 'failed');
  s.last('main.dart.js').ok();
  s.last('main.dart.js').send(program.subarray(0, 10));
  await settle();
  assert.equal(p.state(), null);
  assert.equal(p.text(), 'Opening DesKilo…');
  assert.equal(p.els['boot-status-text'].getAttribute('role'), 'status');
  await p.quiet(25);
  const asked = s.asked('main.dart.js').length;
  p.win.dispatch('online');
  await settle();
  assert.equal(s.asked('main.dart.js').length, asked + 1);
  assert.equal(p.state(), 'failed', 'asking alone brings nothing');
});

await t('on a line that died without a word the page asks anew by itself', async () => {
  const { p, s } = await starting();
  await engineArrives(s);
  await p.quiet(21);
  const asked = s.asked('main.dart.js').length;
  await p.quiet(40);
  assert.equal(s.asked('main.dart.js').length, asked + 2);
  assert.equal(s.asked('main.dart.js').at(-2).aborted, true);
  s.last('main.dart.js').ok();
  s.last('main.dart.js').send(program);
  s.last('main.dart.js').end();
  await settle();
  assert.equal(p.state(), null);
  assert.equal(s.loads.length, 1);
});

await t('the message leaves with the first frame, and a click on its way to it ends in the empty box', async () => {
  const p = page();
  await p.quiet(20);
  p.win.dispatch('flutter-first-frame');
  assert.equal(p.state(), 'gone');
  assert.equal(p.els['boot-status'].getAttribute('aria-hidden'), 'true');
  assert.equal(p.els['boot-status-retry'].disabled, true);
  assert.equal(p.body.children.length, 1, 'still over the page');
  assert.match(html, /#boot-status\[data-state="gone"\] \{ background: transparent; \}/);
  assert.match(html, /#boot-status\[data-state="gone"\] > \* \{ visibility: hidden; \}/);
  await p.retry();
  assert.equal(p.reloads(), 0);
  await p.wait();
  assert.equal(p.body.children.length, 0);
});

await t('a build this page does not know starts as Flutter starts it', async () => {
  const { s } = await (async () => {
    const s = server();
    const p = page({ fetch: s.fetch });
    s.flutter.head = p.win.document.head;
    s.flutter.buildConfig = { builds: [{ compileTarget: 'dart2wasm', renderer: 'skwasm' }] };
    p.status.follow(s.flutter);
    s.flutter.loader.load({ config: { assetBase: 'x' } });
    return { p, s };
  })();
  assert.equal(s.lines.length, 0);
  assert.equal(s.loads[0].config.assetBase, 'x');
});

await t('the loader is told the engine the page fetched', async () => {
  const { s } = await starting();
  await engineArrives(s);
  s.last('main.dart.js').ok();
  s.last('main.dart.js').send(program);
  s.last('main.dart.js').end();
  await settle();
  assert.equal(s.loads[0].config.canvasKitVariant, 'full');
});

await t('the script reads no address, logs nothing and sends nothing', () => {
  for (const banned of ['location.search', 'location.href', 'location.hash', 'console.', 'XMLHttpRequest', 'sendBeacon', 'innerHTML', 'eval(', 'method:', 'body:']) {
    assert.ok(!code.includes(banned), banned);
  }
});

console.log(`boot status: ${cases} cases passed`);
