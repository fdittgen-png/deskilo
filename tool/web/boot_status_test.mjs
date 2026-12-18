// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5218 -- the app page's status before Flutter's first frame, without a
// browser: the page says it is opening from its markup, in five languages
// once the script runs; Flutter's first frame removes it; a failed script or
// a stalled start (online or offline) turns it into a said failure with a
// retry that reloads once; a late first frame still removes it.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const read = (path) => fs.readFileSync(new URL(path, import.meta.url), 'utf8');
const html = read('../../web/index.html');
const code = read('../../web/boot_status.js');
let cases = 0;
const t = (name, fn) => {
  try {
    fn();
  } catch (e) {
    e.message = `${name}: ${e.message}`;
    throw e;
  }
  cases++;
};

/// A page of three elements and a window whose events and timer the test fires.
function page({ languages = ['en-GB'], saved = null, online = true, storage = true } = {}) {
  const listeners = {};
  const timers = [];
  const element = (id) => ({
    id, attrs: {}, textContent: '', hidden: id === 'boot-status-retry', disabled: false, focused: false,
    parentNode: null, listeners: {},
    setAttribute(k, v) { this.attrs[k] = String(v); },
    getAttribute(k) { return this.attrs[k] ?? null; },
    addEventListener(type, fn) { this.listeners[type] = fn; },
    focus() { this.focused = true; },
  });
  const body = { children: [], removeChild(el) { this.children = this.children.filter((c) => c !== el); el.parentNode = null; } };
  const els = Object.fromEntries(['boot-status', 'boot-status-text', 'boot-status-retry'].map((id) => [id, element(id)]));
  els['boot-status'].parentNode = body;
  body.children.push(els['boot-status']);
  let reloads = 0;
  const win = {
    navigator: { languages, onLine: online },
    localStorage: {
      getItem(k) {
        if (!storage) throw new Error('refused');
        return k === 'flutter.locale_override' ? saved : null;
      },
    },
    location: { reload() { reloads++; } },
    setTimeout(fn, ms) { timers.push({ fn, ms, live: true }); return timers.length - 1; },
    clearTimeout(id) { if (id != null && timers[id]) timers[id].live = false; },
    addEventListener(type, fn, capture) { (listeners[type] ??= []).push({ fn, capture }); },
    dispatch(type, event = {}) { for (const l of listeners[type] ?? []) l.fn(event); },
    stall() { for (const x of timers) if (x.live) { x.live = false; x.fn(); } },
  };
  win.document = { getElementById: (id) => els[id] ?? null };
  win.window = win;
  vm.runInNewContext(code, { window: win, globalThis: win });
  return { win, els, body, listeners, timers, reloads: () => reloads };
}

t('the markup says it is opening before any script runs, and the script runs before the start', () => {
  assert.match(html, /<div id="boot-status">[\s\S]*<p id="boot-status-text" role="status" aria-live="polite">Opening DesKilo…<\/p>/);
  assert.match(html, /<button id="boot-status-retry" type="button" hidden>/);
  const scripts = [...html.matchAll(/<script src="([^"]+)"/g)].map((m) => m[1]);
  assert.deepEqual(scripts, ['boot_status.js', 'flutter_bootstrap.js']);
  assert.match(html, /<script src="boot_status.js"><\/script>/, 'not async: listening before the start begins');
});

t('no motion when the device asks for none, and a dark page in dark mode', () => {
  assert.match(html, /@media \(prefers-reduced-motion: reduce\) \{ #boot-status-spinner \{ animation: none;/);
  assert.match(html, /@media \(prefers-color-scheme: dark\)/);
  assert.match(html, /id="boot-status-spinner" aria-hidden="true"/);
});

t('every language has every word', () => {
  const { win } = page();
  const { LANGS, TEXT } = win.deskiloBootStatus;
  assert.deepEqual([...LANGS], ['en', 'fr', 'de', 'es', 'it']);
  const keys = Object.keys(TEXT.en).sort();
  for (const l of LANGS) {
    assert.deepEqual(Object.keys(TEXT[l]).sort(), keys, l);
    for (const k of keys) assert.ok(TEXT[l][k].trim().length > 0, `${l}.${k}`);
  }
});

t('the language is the one chosen in the app, else the browser\'s, else English', () => {
  assert.equal(page({ languages: ['fr-FR'] }).els['boot-status-text'].textContent, 'Ouverture de DesKilo…');
  const saved = page({ languages: ['fr-FR'], saved: '"de"' });
  assert.equal(saved.els['boot-status-text'].textContent, 'DesKilo wird geöffnet …');
  assert.equal(saved.els['boot-status'].getAttribute('lang'), 'de');
  assert.equal(page({ languages: ['it-IT'], storage: false }).els['boot-status-text'].textContent, 'Apertura di DesKilo…');
  assert.equal(page({ languages: ['ja-JP'] }).els['boot-status-text'].textContent, 'Opening DesKilo…');
});

t('Flutter\'s first frame removes the status, and the stall timer can no longer fail', () => {
  const p = page();
  p.win.dispatch('flutter-first-frame');
  assert.equal(p.body.children.length, 0);
  p.win.stall();
  assert.equal(p.els['boot-status'].getAttribute('data-state'), null);
  assert.equal(p.els['boot-status-retry'].hidden, true);
});

t('a stalled start says so and offers a retry that reloads once', () => {
  const p = page({ languages: ['es'] });
  assert.equal(p.timers[0].ms, p.win.deskiloBootStatus.STALL_MS);
  p.win.stall();
  assert.equal(p.els['boot-status'].getAttribute('data-state'), 'failed');
  assert.equal(p.els['boot-status-text'].getAttribute('role'), 'alert');
  assert.equal(p.els['boot-status-text'].textContent, 'DesKilo no pudo iniciarse.');
  assert.equal(p.els['boot-status-retry'].hidden, false);
  assert.equal(p.els['boot-status-retry'].focused, true);
  p.els['boot-status-retry'].listeners.click();
  assert.equal(p.reloads(), 1);
  assert.equal(p.els['boot-status-retry'].disabled, true, 'a second tap does not reload twice');
});

t('offline, the failure says the connection is missing', () => {
  const p = page({ online: false });
  p.win.stall();
  assert.match(p.els['boot-status-text'].textContent, /^You are offline/);
});

t('a script of the start that fails to load fails at once; other errors do not', () => {
  const p = page();
  p.win.dispatch('error', { target: p.win });
  p.win.dispatch('error', { target: { tagName: 'IMG' } });
  assert.equal(p.els['boot-status'].getAttribute('data-state'), null);
  assert.ok(p.listeners.error.every((l) => l.capture === true), 'captured: a load error does not bubble');
  p.win.dispatch('error', { target: { tagName: 'SCRIPT' } });
  assert.equal(p.els['boot-status'].getAttribute('data-state'), 'failed');
});

t('a first frame after a failure still removes the status', () => {
  const p = page();
  p.win.stall();
  p.win.dispatch('flutter-first-frame');
  assert.equal(p.body.children.length, 0);
});

t('the script reads no address, logs nothing and sends nothing', () => {
  for (const banned of ['location.search', 'location.href', 'location.hash', 'console.', 'fetch(', 'XMLHttpRequest', 'sendBeacon', 'innerHTML', 'eval(']) {
    assert.ok(!code.includes(banned), banned);
  }
});

console.log(`boot status: ${cases} cases passed`);
