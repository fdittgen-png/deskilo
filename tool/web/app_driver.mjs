// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Drives the built Flutter web app the way a person does: it finds a control by the words on it, clicks in the
// middle of its box and waits until nothing moves. Used by the guide's screenshots (tool/guide_shots/capture.mjs)
// and by the walk through the test businesses (tool/web/walk/run.mjs).
//
// The app draws on a canvas. What it says is only in the DOM once its semantics tree is switched on
// (showWords), and a control without an accessible name cannot be found here: that is a fault of the app.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const MIME = {
  '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm',
  '.png': 'image/png', '.css': 'text/css',
};

/** Text that a regular expression matches literally. */
export const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** The file of [root] that the address path [asked] names; index.html for one without a file; null outside [root]. */
export function fileOf(root, asked) {
  let p;
  try { p = decodeURIComponent(asked.split('?')[0]); } catch { return null; }
  if (p.includes('\0')) return null;
  const base = path.resolve(root);
  const f = path.resolve(base, '.' + path.sep + p);
  if (f !== base && !f.startsWith(base + path.sep)) return null;
  return fs.existsSync(f) && fs.statSync(f).isFile() ? f : path.join(base, 'index.html');
}

/** Serves the web build in [root] to this machine only, on a free port; an app address without a file gets index.html. */
export async function serve(root) {
  const server = http.createServer((q, r) => {
    const f = fileOf(root, q.url);
    if (!f) { r.writeHead(404).end(); return; }
    r.writeHead(200, { 'content-type': MIME[path.extname(f)] || 'application/octet-stream' });
    fs.createReadStream(f).pipe(r);
  });
  await new Promise((ready, failed) => { server.once('error', failed); server.listen(0, '127.0.0.1', ready); });
  return { port: server.address().port, close: () => server.close() };
}

// An amount with two decimals as the English app writes it: 3,736.80, €3,736.80, -€177.60. Not a date (22.12.2026),
// not a rate (20.00%).
const AMOUNT = /(?<![\d.,])([-−]\s?)?(?:[€$£]\s?)?([-−]\s?)?(?<![\d.,])(\d{1,3}(?:,\d{3})+|\d+)\.(\d{2})(?!\d|[.,]\d|\s?%)/;

/** The first amount in [text] as cents, or null. */
export function centsIn(text) {
  const m = AMOUNT.exec(text);
  if (!m) return null;
  const cents = Number(m[3].replaceAll(',', '')) * 100 + Number(m[4]);
  return m[1] || m[2] ? -cents : cents;
}

/** The first amount that follows [label] in [text] as cents, or null. */
export function centsAfter(text, label) {
  const at = text.toLowerCase().indexOf(label.toLowerCase());
  return at < 0 ? null : centsIn(text.slice(at + label.length));
}

/** Cents as the app writes them: 373680 is 3,736.80. */
export function amountText(cents) {
  const whole = Math.floor(Math.abs(cents) / 100).toString().replace(/\B(?=(\d{3})+$)/g, ',');
  return (cents < 0 ? '-' : '') + whole + '.' + String(Math.abs(cents) % 100).padStart(2, '0');
}

/**
 * The driver of the page that [current] answers; a function, because a caller may open a new page on the way.
 * [txt] turns a label as the caller writes it into words on the page, [lang] is the language of those words.
 */
export function appDriver(current, { lang = 'en', txt = (s) => s } = {}) {
  const sleep = (ms) => current().waitForTimeout(ms);

  /** Switches the semantics tree on, so that the page says what it draws. */
  async function showWords() {
    await current().evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  }

  /** The smallest node whose words contain [label], as a box. An array is "any of these". */
  async function locate(label, nth = 0) {
    if (Array.isArray(label)) {
      // Lists are written English first; in another language try the English last,
      // or its short word matches a longer one ("Plan" inside "Planta").
      const order = lang === 'en' ? label : [...label.slice(1), label[0]];
      for (const one of order) { try { return await locate(txt(one), nth); } catch { /* try the next */ } }
      throw new Error('nothing found: any of ' + JSON.stringify(label) + ' (' + lang + ')');
    }
    const boxes = await current().evaluate(([x]) => {
      const lc = x.toLowerCase();
      return [...document.querySelectorAll('flt-semantics')]
        .map((e) => ({ t: (e.getAttribute('aria-label') || e.textContent || '').toLowerCase(), r: e.getBoundingClientRect() }))
        .filter((o) => o.t.includes(lc) && o.r.width > 0 && o.r.height > 0)
        .map((o) => ({ x: o.r.x, y: o.r.y, width: o.r.width, height: o.r.height, len: o.t.length }))
        .sort((a, b) => a.len - b.len || a.y - b.y);
    }, [label]);
    if (!boxes.length) throw new Error('nothing found: "' + label + '" (' + lang + ')');
    return boxes[Math.min(nth, boxes.length - 1)];
  }

  /** Clicks in the middle of what [locate] finds. */
  async function click(label, nth = 0) {
    const box = await locate(Array.isArray(label) ? label.map(txt) : label, nth);
    await current().mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  }

  /** Types [value] into the field named [label]. The field is focused first: Flutter fills only a focused one. */
  async function fill(label, value) {
    const field = current().getByLabel(new RegExp(esc(label), 'i')).and(current().locator('input,textarea')).first();
    await field.click();
    await sleep(700);
    await field.fill(value);
    await sleep(500);
  }

  /** Waits until no spinner is left and two pictures, 700 ms apart, are byte-identical. */
  async function settle() {
    let prev = null;
    for (let i = 0; i < 24; i++) {
      const busy = await current().locator('[role=progressbar]:not([aria-valuenow])').count();
      const frame = await current().screenshot({ type: 'jpeg', quality: 40 });
      if (!busy && prev && frame.equals(prev)) return;
      prev = frame;
      await sleep(700);
    }
    throw new Error('never settled (still moving or loading)');
  }

  /**
   * Every node with words: its text, box, role and whether it can be used. A name stands on the node (aria-label) or
   * is its text; a field is an input inside its node.
   */
  function nodes() {
    return current().evaluate(() => [...document.querySelectorAll('flt-semantics, flt-semantics input, flt-semantics textarea')]
      .map((e) => {
        const r = e.getBoundingClientRect();
        return {
          text: (e.getAttribute('aria-label') || e.value || e.textContent || '').trim(),
          role: e.getAttribute('role') ?? '',
          off: e.getAttribute('aria-disabled') === 'true',
          x: r.x, y: r.y, width: r.width, height: r.height,
        };
      })
      .filter((n) => n.text && n.width > 0 && n.height > 0));
  }

  /** The nodes that say [words]: those that say nothing else first, then the shortest. */
  const saying = (all, words) => {
    const lc = words.toLowerCase();
    return all.filter((n) => n.text.toLowerCase().includes(lc)).sort((a, b) => a.text.length - b.text.length || a.y - b.y);
  };

  /** Asks [look] until it answers something, for [timeout] ms; then fails with [otherwise]. */
  async function until(look, otherwise, timeout) {
    const end = Date.now() + timeout;
    for (;;) {
      const found = await look();
      if (found != null) return found;
      if (Date.now() >= end) throw new Error(otherwise);
      await sleep(250);
    }
  }

  /** Waits until the page says [words]. */
  const see = (words, { timeout = 20000 } = {}) =>
    until(async () => saying(await nodes(), words)[0], 'the page does not say "' + words + '"', timeout);

  const TAPPABLE = new Set(['button', 'tab', 'menuitem', 'menuitemradio', 'link', 'checkbox', 'switch', 'radio', 'option']);

  /** Waits for the control named [words] to be usable, then clicks it. */
  async function tap(words, { timeout = 20000 } = {}) {
    let seen = false;
    const look = async () => {
      const named = saying(await nodes(), words).filter((n) => TAPPABLE.has(n.role));
      seen ||= named.length > 0;
      return named.find((n) => !n.off);
    };
    const box = await until(look, 'no control "' + words + '" can be used', timeout)
      .catch((e) => { throw seen ? new Error('the control "' + words + '" stays switched off') : e; });
    await current().mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  }

  /** The amount that belongs to [label], as cents: after it in the same words, else the nearest one to its right. */
  async function amount(label, { timeout = 20000 } = {}) {
    return until(async () => {
      const all = await nodes();
      const named = saying(all, label);
      for (const n of named) {
        const cents = centsAfter(n.text, label);
        if (cents != null) return cents;
      }
      for (const n of named) {
        const middle = n.y + n.height / 2;
        const right = all
          .filter((o) => o.x >= n.x + n.width - 1 && o.y <= middle && o.y + o.height >= middle && centsIn(o.text) != null)
          .sort((a, b) => a.x - b.x || a.text.length - b.text.length)[0];
        if (right) return centsIn(right.text);
      }
      return null;
    }, 'no amount beside "' + label + '"', timeout);
  }

  /**
   * Waits until no spinner is left, [pending] answers 0 and the words stay the same for 400 ms. Only a spinner that is
   * still there after [timeout] fails: a clock on the page may go on.
   */
  async function idle({ timeout = 10000, pending = () => 0 } = {}) {
    const end = Date.now() + timeout;
    let before = null;
    for (;;) {
      const now = await current().evaluate(() => ({
        busy: document.querySelectorAll('[role=progressbar]:not([aria-valuenow])').length,
        words: document.querySelector('flt-semantics-host')?.textContent ?? '',
      }));
      if (!now.busy && !pending() && now.words === before) return;
      if (Date.now() >= end) {
        if (now.busy) throw new Error('still loading after ' + timeout / 1000 + ' s');
        return;
      }
      before = now.words;
      await sleep(400);
    }
  }

  return { sleep, showWords, locate, click, fill, settle, see, tap, amount, idle };
}
