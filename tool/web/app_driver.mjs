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
import os from 'node:os';
import path from 'node:path';

export const MIME = {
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

// The same as the French app writes it: 3 736,80 €, with a narrow or a fixed space between the thousands. An ordinary
// space is none of them, or the number of a paper in front of its amount would become part of it.
const AMOUNT_FR = /(?<![\d.,])([-−]\s?)?(?<![\d.,])(\d{1,3}(?:[\u{202f}\xa0]\d{3})+|\d+),(\d{2})(?!\d|[.,]\d|\s?%)/u;

/** The first amount in [text] as cents, or null. [lang] says how it is written: as in English, or as in French ("fr"). */
export function centsIn(text, lang = 'en') {
  if (lang === 'fr') {
    const f = AMOUNT_FR.exec(text);
    if (!f) return null;
    const cents = Number(f[2].replace(/\D/g, '')) * 100 + Number(f[3]);
    return f[1] ? -cents : cents;
  }
  const m = AMOUNT.exec(text);
  if (!m) return null;
  const cents = Number(m[3].replaceAll(',', '')) * 100 + Number(m[4]);
  return m[1] || m[2] ? -cents : cents;
}

/** The first amount that follows [label] in [text] as cents, or null. */
export function centsAfter(text, label, lang = 'en') {
  const at = text.toLowerCase().indexOf(label.toLowerCase());
  return at < 0 ? null : centsIn(text.slice(at + label.length), lang);
}

/** The last amount in [text] before [label] as cents, or null. */
export function centsBefore(text, label, lang = 'en') {
  const at = text.toLowerCase().indexOf(label.toLowerCase());
  const amounts = at < 0 ? null : text.slice(0, at).match(new RegExp((lang === 'fr' ? AMOUNT_FR : AMOUNT).source, 'gu'));
  return amounts ? centsIn(amounts.at(-1), lang) : null;
}

/** Cents as the app writes them: 373680 is 3,736.80. */
export function amountText(cents) {
  const whole = Math.floor(Math.abs(cents) / 100).toString().replace(/\B(?=(\d{3})+$)/g, ',');
  return (cents < 0 ? '-' : '') + whole + '.' + String(Math.abs(cents) % 100).padStart(2, '0');
}

/** The nodes that say [words]: those that say nothing else first, then the shortest. */
const saying = (all, words) => {
  const lc = words.toLowerCase();
  return all.filter((n) => n.text.toLowerCase().includes(lc)).sort((a, b) => a.text.length - b.text.length || a.y - b.y);
};

export const CONTROLS = new Set(['button', 'tab', 'menuitem', 'menuitemradio', 'menuitemcheckbox', 'link', 'checkbox', 'switch',
  'radio', 'option']);

/** The controls that are only put on or off; none of them opens a page. */
const SET = new Set(['checkbox', 'switch', 'radio']);

/**
 * The controls among [all] that are named [words], best first: the exact name before one that only holds it, and a
 * control that says what it is before one that can merely be tapped. With [beside] only those on the row that says so:
 * a table repeats "More actions" in every row. With [below] only the first of just that name under the control named so:
 * the menu has a "Setup" in several groups. With [nth] only the one at that place among those named alike. With [exact]
 * only those of just that name: the page has a filter "To deliver" long before the button "Deliver" further down is built.
 * With [opens] nothing that is only switched or ticked: the list of functions has a switch named like the page it adds.
 * With [sets] only what is switched or ticked: a button may name the switch behind it, "More … Set: The price includes tax".
 * With [under] only the nearest one under the heading that says just that: cards beside each other have the same button.
 */
export function controlOf(all, words, { beside, below, under, nth, exact, opens, sets } = {}) {
  const lc = words.toLowerCase();
  // a field says its name on one line and what is chosen in it on the next
  const match = (n) => { const text = n.text.toLowerCase(); return text === lc ? 0 : text.split('\n').includes(lc) ? 1 : 2; };
  const rank = (n) => match(n) * 2 + (CONTROLS.has(n.role) ? 0 : 1);
  const found = saying(all, words).filter((n) => (CONTROLS.has(n.role) || n.taps) && !n.wide && (!exact || match(n) < 2)
    && !(opens && SET.has(n.role)) && !(sets && !SET.has(n.role)))
    .sort((a, b) => rank(a) - rank(b) || Number(b.shown ?? 0) - Number(a.shown ?? 0));
  if (below) {
    const head = controlOf(all, below)[0];
    return head ? pick(found.filter((n) => match(n) < 2 && n.y > head.y), 0) : [];
  }
  if (under) {
    const heads = all.filter((n) => n.text.toLowerCase() === under.toLowerCase() && !CONTROLS.has(n.role) && !n.taps);
    const far = (n) => Math.min(...heads.filter((h) => h.y < n.y).map((h) => n.y - h.y + Math.abs(n.x - h.x)));
    return found.filter((n) => far(n) < Infinity).sort((a, b) => far(a) - far(b)).slice(0, 1);
  }
  if (!beside) return nth == null || !found.length ? found : pick(found.filter((n) => rank(n) === rank(found[0])), nth);
  // the row that starts with these words, before one that only speaks of them
  const later = (n) => (n.text.toLowerCase().startsWith(beside.toLowerCase()) ? 0 : 1);
  for (const row of saying(all, beside).filter((n) => !n.typed).sort((a, b) => later(a) - later(b))) {
    // the middle of the control lies in the row: a row may be much higher than its button
    const there = found.filter((n) => n.y + n.height / 2 >= row.y && n.y + n.height / 2 <= row.y + row.height);
    // what holds the rows of others too is no row: the button of the first of them would be taken for the one that is still out of view
    if (later(row) && there.some((n) => rank(n) === rank(there[0]) && Math.abs(n.y - there[0].y) > there[0].height)) continue;
    if (there.length) return there;
  }
  return [];
}

/**
 * The words of every row among [all] that can be opened and begins with [words], from the top down. Two rows may say the
 * same, so each is in the answer, which wordsOf says once.
 */
export function rowsOf(all, words) {
  const lc = words.toLowerCase();
  return all.filter((n) => n.whole && !n.typed && CONTROLS.has(n.role) && n.text.trim().toLowerCase().startsWith(lc))
    .sort((a, b) => a.y - b.y).map((n) => n.text.trim());
}

/** The one of [nodes] at place [nth] from the top, or from the end when [nth] is negative; none when there is none. */
function pick(nodes, nth) {
  const one = [...nodes].sort((a, b) => a.y - b.y || a.x - b.x).at(nth);
  return one ? [one] : [];
}

/**
 * The fields among [all] whose name is [label], else those whose name holds it. What stands under a field is said on a
 * line of its own after the name ("Unit price", "incl. VAT"): the name is still one whole line. With [below] only those
 * under these words, from the top down: the bar code of the first size is asked for like that of the item far above it.
 */
export function fieldsOf(all, label, { below } = {}) {
  if (below) {
    const head = saying(all, below)[0];
    return head ? fieldsOf(all.filter((n) => n.y > head.y), label).sort((a, b) => a.y - b.y || a.x - b.x) : [];
  }
  const lc = label.toLowerCase();
  const fields = all.filter((n) => n.role === 'field' && !n.typed && n.text.toLowerCase().includes(lc));
  const exact = fields.filter((n) => n.text.toLowerCase().split('\n').includes(lc));
  return exact.length ? exact : fields;
}

/**
 * The words of [all] from the top down, one line for each node and once each, never what stands in a field. With [each], rows of a list that say
 * the same are there as often as they stand below each other.
 */
export function wordsOf(all, { each = false } = {}) {
  return linesOf(all.filter((n) => n.shown), each);
}

/** The controls and fields of [all] that are there but not in view, in the same lines. */
export function unseenOf(all) {
  const seen = new Set(wordsOf(all));
  return linesOf(all.filter((n) => !n.shown && (CONTROLS.has(n.role) || n.role === 'field'))).filter((line) => !seen.has(line));
}

/** One line for each of [nodes] that says something of its own: its role, its words and whether it can be used; the same line once, or with [each] once at each height. */
function linesOf(nodes, each = false) {
  const heights = new Set();
  const lines = nodes
    .filter((n) => n.whole && !n.typed)
    .sort((a, b) => Math.round(a.y) - Math.round(b.y) || a.x - b.x)
    .map((n) => ({ y: Math.round(n.y), line: (n.role ? n.role + ': ' : '') + n.text.replace(/\s+/g, ' ') + (n.off ? ' (switched off)' : '') }));
  if (!each) return [...new Set(lines.map(({ line }) => line))];
  return lines.filter(({ y, line }) => !heights.has(y + line) && heights.add(y + line)).map(({ line }) => line);
}

/**
 * The driver of the page that [current] answers; a function, because a caller may open a new page on the way.
 * [txt] turns a label as the caller writes it into words on the page, [lang] is the language of those words.
 * [did] hears of every turn a person would take here, right before it is taken: "typed" for a field that is filled in,
 * "chosen" for an entry picked from a list, "pressed" for any other click or key. What only looks at the page is none.
 * [late] are the words of a part that did not come in time, { says, press }: whoever waits for something in it presses
 * its button, as a person would, up to three times.
 */
export function appDriver(current, { lang = 'en', txt = (s) => s, did = async () => {}, late } = {}) {
  const sleep = (ms) => current().waitForTimeout(ms);

  /**
   * Switches the semantics tree on, so that the page says what it draws. On a computer the switch is a dot outside the
   * window that takes any click; on a phone it lies over the whole page and takes only a real one, in its very middle.
   */
  async function showWords() {
    const middle = await current().evaluate(() => {
      const placeholder = document.querySelector('flt-semantics-placeholder');
      const r = placeholder?.getBoundingClientRect();
      if (r?.width > 1) return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
      placeholder?.click();
      return null;
    });
    if (!middle) return;
    await current().mouse.click(middle.x, middle.y);
    await current().waitForSelector('flt-semantics-placeholder', { state: 'detached', timeout: 10000 });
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

  // Every node that can hold words, in the order of the page. A heading and a link are elements of their own kind, so
  // what all nodes share is how their id begins.
  const NODE = '[id^="flt-semantic-node-"]';
  const NODES = [NODE, NODE + ' input', NODE + ' textarea'].join();

  /** Clicks in the middle of what [locate] finds. */
  async function click(label, nth = 0) {
    const box = await locate(Array.isArray(label) ? label.map(txt) : label, nth);
    await did('pressed');
    await current().mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  }

  /**
   * Puts the cursor into the field named [label]: Flutter fills only a focused one. Where several fields carry the
   * name, [nth] picks one from the top, or from the end when it is negative.
   */
  async function focus(label, { nth = 0, below, timeout = 20000 } = {}) {
    const focused = current().locator('input:focus, textarea:focus');
    for (let i = 0; i < 3 && (i === 0 || !await focused.count()); i++) {
      const found = await reach(async () => fieldsOf(await nodes(), label, { below }).at(nth), 'no field "' + label + '"', timeout);
      await current().mouse.click(found.x + found.width / 2, found.y + found.height / 2);
      await sleep(700); // the page may scroll to the field meanwhile
      // the page moved in between and a list beside the field came up: it would cover the field
      if (!await focused.count() && await current().locator('[role=menu]').count()) { await current().keyboard.press('Escape'); await sleep(500); }
    }
    if (!await focused.count()) throw new Error('the field "' + label + '" does not take the cursor');
  }

  /** Types [value] into the field named [label]; the option: focus. */
  async function fill(label, value, { nth, below } = {}) {
    await focus(label, { nth, below });
    await did('typed');
    await current().locator('input:focus, textarea:focus').fill(value, { timeout: 5000 });
    await sleep(500);
  }

  /** What stands in the field named [label]. The cursor goes there: the page says it of no other field for certain. */
  async function typedIn(label, { nth, timeout } = {}) {
    await focus(label, { nth, timeout });
    return held();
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
   * is its text; a field is an input inside its node, and [typed] says that the text is what stands in it. [whole] is
   * false for a node that only gathers the words of the nodes in it. [shown] is false when the middle of the node lies
   * outside the window, outside the list it scrolls in or under something else.
   */
  function nodes() {
    return current().evaluate(([every, node]) => {
      // A list that scrolls cuts off what stands out of it. For half a second after every click Flutter sets all of them
      // to "hidden", to have the mouse for itself; nothing else on the page is.
      const scrolls = (e) => /scroll|auto|hidden/.test(e.style.overflowX + e.style.overflowY);
      const sideways = (e) => [...e.children].some((c) => c.tagName === 'FLT-SEMANTICS-SCROLL-OVERFLOW' && c.style.height === '1px');
      const inside = (r, x, y) => x >= r.left && x <= r.right && y >= r.top && y <= r.bottom;
      const shown = (e, x, y) => {
        if (x < 0 || y < 0 || x > innerWidth || y > innerHeight) return false;
        // another part of the page may lie over it: the notice that something was saved covers the foot for a while
        const top = document.elementFromPoint(x, y)?.closest(node);
        if (top && !top.contains(e) && !e.contains(top) && (top.ariaLabel || top.textContent).trim()) return false;
        for (let p = e.parentElement; p && p.tagName !== 'FLT-SEMANTICS-HOST'; p = p.parentElement) {
          if (scrolls(p) && !inside(p.getBoundingClientRect(), x, y)) return false;
        }
        return true;
      };
      // the nearest list around a node that scrolls up and down: where the wheel is turned to reach it
      const pane = (e) => {
        for (let p = e.parentElement; p && p.tagName !== 'FLT-SEMANTICS-HOST'; p = p.parentElement) {
          if (/scroll|auto|hidden/.test(p.style.overflowY) && !sideways(p)) {
            const r = p.getBoundingClientRect();
            return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
          }
        }
        return null;
      };
      return [...document.querySelectorAll(every)].map((e, at) => {
        const r = e.getBoundingClientRect();
        const name = (e.getAttribute('aria-label') || '').trim();
        return {
          text: name || (e.value || e.textContent || '').trim(),
          typed: !name && Boolean(e.value),
          whole: Boolean(name) || !e.querySelector(node),
          role: e.getAttribute('role') ?? (e.matches('input, textarea') ? 'field' : e.matches('a') ? 'link' : ''),
          taps: e.hasAttribute('flt-tappable'),
          // the app makes one button of a whole page, named after the way back; nobody means it by words on the page
          wide: r.width * r.height > innerWidth * innerHeight / 2,
          off: e.getAttribute('aria-disabled') === 'true',
          on: e.getAttribute('aria-checked') === 'true',
          at,
          pane: pane(e),
          shown: shown(e, r.x + r.width / 2, r.y + r.height / 2),
          x: r.x, y: r.y, width: r.width, height: r.height,
        };
      }).filter((n) => n.text && n.width > 0 && n.height > 0);
    }, [NODES, NODE]);
  }

  /**
   * The page as it lies in the window, for measuring: its size and how wide the document is, [strips] that scroll
   * sideways and [panes] that scroll up and down, and in [nodes] every control and field, also one without a name, with
   * the edges of the pane it lies in and, in [areas], every list around it with how much it holds [before] and [after]
   * what is in view. A list that scrolls holds an empty element of the size of all it holds; its style
   * does not tell the two kinds apart while the mouse is at work.
   */
  function layout() {
    return current().evaluate(([every, node]) => {
      const area = (e) => {
        const all = [...e.children].find((c) => c.tagName === 'FLT-SEMANTICS-SCROLL-OVERFLOW');
        if (!all) return null;
        const [width, height] = [parseFloat(all.style.width) || 0, parseFloat(all.style.height) || 0];
        return width === 1 ? { down: true, holds: height } : height === 1 ? { down: false, holds: width } : null;
      };
      const around = (e, down) => {
        for (let p = e.parentElement; p && p.tagName !== 'FLT-SEMANTICS-HOST'; p = p.parentElement) {
          if (area(p)?.down === down) return p;
        }
        return null;
      };
      const box = (e) => { const r = e.getBoundingClientRect(); return { x: r.x, y: r.y, width: r.width, height: r.height }; };
      const areas = (e) => {
        const all = [];
        for (let p = e.parentElement; p && p.tagName !== 'FLT-SEMANTICS-HOST'; p = p.parentElement) {
          const a = area(p);
          if (!a) continue;
          const r = box(p);
          const before = a.down ? p.scrollTop : p.scrollLeft;
          all.push({ ...r, down: a.down, before, after: a.holds - before - (a.down ? r.height : r.width) });
        }
        return all;
      };
      const lists = [...document.querySelectorAll(node)].map((e) => ({ e, area: area(e), ...box(e) }))
        .filter((l) => l.area && l.width > 0 && l.height > 0);
      return {
        width: innerWidth, height: innerHeight, document: document.documentElement.scrollWidth,
        strips: lists.filter((l) => !l.area.down)
          .map(({ e, area: { holds }, ...at }) => ({ text: (e.getAttribute('aria-label') || e.textContent).trim().slice(0, 60), holds, ...at })),
        panes: lists.filter((l) => l.area.down).map(({ e, area: { holds }, ...at }) => ({ id: e.id, holds, top: e.scrollTop, ...at })),
        nodes: [...document.querySelectorAll(every)].map((e) => {
          const pane = around(e, true);
          const r = box(e);
          const over = document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2)?.closest(node);
          return {
            text: (e.getAttribute('aria-label') || (e.matches('input, textarea') ? '' : e.textContent) || '').trim(),
            role: e.getAttribute('role') ?? (e.matches('input, textarea') ? 'field' : e.matches('a') ? 'link' : /^H[1-6]$/.test(e.tagName) ? 'heading' : ''),
            whole: e.hasAttribute('aria-label') || !e.querySelector(node),
            value: e.value ?? '',
            taps: e.hasAttribute('flt-tappable'),
            covered: Boolean(over && !over.contains(e) && !e.contains(over) && (over.ariaLabel || over.textContent).trim()),
            strip: Boolean(around(e, false)),
            pane: pane && box(pane),
            areas: areas(e),
            ...r,
          };
        }).filter((n) => n.width > 0 && n.height > 0),
      };
    }, [NODES, NODE]);
  }

  /** Turns the wheel over the pane with this [id] by [step]; false when it does not move. */
  async function scroll(id, step) {
    const where = () => current().evaluate((asked) => {
      const e = document.getElementById(asked);
      const r = e?.getBoundingClientRect();
      return e && { top: e.scrollTop, x: r.x + r.width / 2, y: r.y + r.height / 2 };
    }, id);
    const from = await where();
    if (!from) return false;
    await current().mouse.move(from.x, from.y);
    await current().mouse.wheel(0, step);
    await sleep(350);
    return ((await where())?.top ?? from.top) !== from.top;
  }

  /**
   * Gives the window another size and waits until the page has it. The cursor leaves its field first: on a phone a
   * window that shrinks while somebody types is taken for the keyboard coming up, and the page keeps its old size.
   *
   * Lists go back to their top before. When a list that was scrolled fits whole into the new window, the web engine keeps
   * its old scroll position in the nodes a screen reader uses: they stand lower than what is drawn, by that much.
   */
  async function resize({ width, height }) {
    await current().evaluate(() => document.activeElement?.blur());
    await sleep(300);
    await listsToTop();
    await current().setViewportSize({ width, height });
    await until(() => current().evaluate(() => {
      const r = document.getElementById('flt-semantic-node-0')?.getBoundingClientRect();
      return r && Math.abs(r.width - innerWidth) < 2 && Math.abs(r.height - innerHeight) < 2 ? true : null;
    }), 'the page does not take the size ' + width + 'x' + height, 10000);
    await idle();
  }

  /** Turns every list that was scrolled back to its top; one that does not go there is left as it is. */
  async function listsToTop() {
    const scrolled = () => current().evaluate(() => [...document.querySelectorAll('flt-semantics')]
      .filter((e) => e.scrollTop > 0)
      .map((e) => e.getBoundingClientRect())
      .filter((r) => r.width > 0 && r.height > 0)
      .map((r) => ({ x: r.x + r.width / 2, y: r.y + r.height / 2 })));
    await until(async () => {
      const places = await scrolled();
      for (const p of places) {
        await current().mouse.move(p.x, p.y);
        await current().mouse.wheel(0, -20000);
      }
      return places.length ? null : true;
    }, '', 4000).catch(() => {});
  }

  /** Asks [look] until it answers something, for [timeout] ms; then fails with [otherwise]. */
  async function until(look, otherwise, timeout) {
    let end = Date.now() + timeout;
    for (let asked = 0; ;) {
      const found = await look();
      if (found != null) return found;
      if (asked < 3 && await askAgain()) { asked++; end = Date.now() + timeout; }
      if (Date.now() >= end) throw new Error(otherwise);
      await sleep(250);
    }
  }

  /** Presses the button of a part of the page that says it took too long; answers whether there was one. */
  async function askAgain() {
    if (!late) return false;
    const all = await nodes(), says = saying(all, late.says)[0];
    const button = says && controlOf(all, late.press, { exact: true }).find((n) => n.shown && !n.off);
    if (!button) return false;
    await did('pressed');
    await current().mouse.click(button.x + button.width / 2, button.y + button.height / 2);
    await sleep(700);
    return true;
  }

  /** Waits until the page says [words]. */
  const see = (words, { timeout = 20000 } = {}) =>
    until(async () => saying(await nodes(), words)[0], 'the page does not say "' + words + '"', timeout);

  /**
   * Turns the wheel over the page until [look] answers a node that is in view, or for [timeout] ms: down first, and
   * from the end back to the top. A long page builds its lower half only when it is scrolled to. The node has to lie
   * still for one look: what still moves is missed, and Flutter drops a click that comes within 200 ms of another. After
   * a turn of the wheel it waits once more: on a busy computer the names stand at their new place before the app itself
   * has moved its list, and the click would land on the row that was there before.
   */
  async function reach(look, otherwise, timeout) {
    let step = 300;
    let still = 0;
    let last = null;
    let turned = false;
    const standing = async () => JSON.stringify((await nodes()).map((n) => [n.text, Math.round(n.y)]));
    return until(async () => {
      const found = await look();
      const place = found?.shown ? [found.x, found.y, found.width, found.height].map(Math.round).join() : null;
      if (place) {
        if (turned) { turned = false; await sleep(700); return null; }
        if (place === last) return found;
        last = place;
        return null;
      }
      last = null;
      const places = found?.pane ? [found.pane] : await current().evaluate(() => [...document.querySelectorAll('flt-semantics')]
        .filter((e) => /scroll|auto|hidden/.test(e.style.overflowY) && e.scrollHeight > e.clientHeight + 1)
        .map((e) => e.getBoundingClientRect())
        .filter((r) => r.width > 0 && r.height > 0)
        .map((r) => ({ x: r.x + r.width / 2, y: r.y + r.height / 2 })));
      // a node that is there but out of view says itself which way it lies
      // and how far: one turn of the wheel brings it to the middle, where many small ones would take seconds
      const away = found && found.y + found.height / 2 - (found.pane?.y ?? current().viewportSize().height / 2);
      if (found) step = Math.sign(away || 1) * Math.max(Math.abs(away), 300);
      // Nothing moves any more: the end of the list, so look the other way. A node that is there still has to come: its
      // list stands at that end already, and the page lost the place while something around it was put anew. It is told
      // again only when the list moves, so one turn back is made.
      if (still >= 2) { step = -step; still = 0; }
      const was = await standing();
      for (const p of places) {
        await current().mouse.move(p.x, p.y);
        await current().mouse.wheel(0, step);
      }
      turned = true;
      // On a busy computer the list comes late. It has to have moved and to stand before anybody looks again: who turns the
      // wheel a second time meanwhile moves it twice, and the click lands on another row.
      let now = was;
      for (let i = 0; i < 20; i++) {
        await sleep(200);
        const next = await standing();
        if (next === now && (next !== was || i >= 5)) break;
        now = next;
      }
      still = now === was ? still + 1 : 0;
      return null;
    }, otherwise, timeout);
  }

  /**
   * Waits for the control named [words] to be usable, brings it into view and clicks it; the options: controlOf. [as]
   * is the turn it counts as, null for one that belongs to the turn before it.
   */
  async function tap(words, { timeout = 20000, as = 'pressed', beside, below, under, nth, exact, opens, sets } = {}) {
    let seen = false;
    const look = async () => {
      const named = controlOf(await nodes(), words, { beside, below, under, nth, exact, opens, sets });
      seen ||= named.length > 0;
      return named.find((n) => !n.off);
    };
    const what = '"' + words + '"' + (beside ? ' beside "' + beside + '"' : '') + (under ? ' under "' + under + '"' : '');
    const box = await reach(look, 'no control ' + what + ' can be used', timeout)
      .catch((e) => { throw seen ? new Error('the control ' + what + ' stays switched off or out of view') : e; });
    if (as) await did(as);
    await current().mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  }

  /** Whether the control named [words] can be brought into view, switched off or not; the options: controlOf. */
  async function reaches(words, { timeout = 8000, ...which } = {}) {
    return reach(async () => controlOf(await nodes(), words, which)[0], 'out of view', timeout).then(() => true, () => false);
  }

  /**
   * Opens the list named [label], picks the entry named [option] in it and waits until the list has gone: while it folds
   * it hides the form, and the next words would be found elsewhere, "Customer" in the menu's "Billing customers". It
   * waits for that name before the choice as well, because the form may still be opening.
   */
  async function choose(label, option, { nth } = {}) {
    // Not every list says just its name, and a field may lose it once something is chosen in it; so after a while the
    // caller goes on all the same.
    const formIsThere = () => until(async () => controlOf(await nodes(), label, { exact: true })[0], '', 3000).catch(() => {});
    await formIsThere();
    await tap(label, { nth, as: 'chosen' });
    await sleep(500); // the list unfolds; its entries move until then
    await tap(option, { as: null });
    await formIsThere();
  }

  /** Puts the switch named [label] on or off; one that already stands so is left alone. */
  async function set(label, on, { nth } = {}) {
    const now = async () => controlOf(await nodes(), label, { nth, sets: true })[0];
    if ((await until(now, 'no switch "' + label + '"', 20000)).on === on) return;
    await tap(label, { nth, sets: true });
    await until(async () => ((await now())?.on === on ? true : null), 'the switch "' + label + '" does not move', 5000);
  }

  /** Whether a control named exactly [words] is there now; a counter behind the name ("Invoices 3") does not matter. */
  async function has(words, { below, opens } = {}) {
    const name = new RegExp('^' + esc(words) + '(\\s*\\d+\\+?)?$', 'i');
    return controlOf(await nodes(), words, { below, opens }).some((n) => name.test(n.text));
  }

  /** Whether a field named [label] is there now. A field is no control: [has] never finds one. */
  const hasField = async (label) => fieldsOf(await nodes(), label).length > 0;

  /** Taps [words], which saves a file, and answers its [name] and the [text] in it; [which] of them: controlOf. */
  async function download(words, which = {}) {
    const saved = current().waitForEvent('download', { timeout: 60000 });
    saved.catch(() => {}); // when the tap fails its own error is the one to report
    await tap(words, which);
    const file = await saved;
    const into = fs.mkdtempSync(path.join(os.tmpdir(), 'saved-')), at = path.join(into, 'file');
    try {
      await file.saveAs(at); // a browser that was connected to, and not started here, gives no path
      const bytes = fs.readFileSync(at);
      return { name: file.suggestedFilename(), text: bytes.toString('utf8'), bytes };
    } finally {
      fs.rmSync(into, { recursive: true, force: true });
    }
  }

  /** Taps [words], which asks for a file, and hands over one named [name] that holds [text]; [which] of them: controlOf. */
  async function upload(words, name, text, which = {}) {
    const asked = current().waitForEvent('filechooser', { timeout: 30000 });
    asked.catch(() => {}); // when the tap fails its own error is the one to report
    await tap(words, which);
    await (await asked).setFiles({ name, mimeType: 'text/csv', buffer: Buffer.from(text) });
  }

  /** What the page says now, line by line and without what stands in its fields; for the report of a failed step. */
  const words = async (how) => wordsOf(await nodes(), how);

  /** The words of every row that begins with [words]: rowsOf. */
  const rows = async (words) => rowsOf(await nodes(), words);

  /**
   * The amount that belongs to [label], as cents: after it in the same words, else the nearest one to its right. With
   * [before] the one that stands before it in the same words ("177.60 already settled"). With [after] only what is said
   * after those words: a column of the lines may be headed like the sum under them.
   */
  async function amount(label, { timeout = 20000, before = false, after } = {}) {
    return until(async () => {
      const all = await nodes();
      const named = saying(all, label);
      if (before) return named.map((n) => centsBefore(n.text, label, lang)).find((cents) => cents != null) ?? null;
      if (after) {
        const rest = (n) => n.text.slice(n.text.toLowerCase().indexOf(after.toLowerCase()) + after.length);
        return named.filter((n) => n.text.toLowerCase().includes(after.toLowerCase()))
          .map((n) => centsAfter(rest(n), label, lang)).find((cents) => cents != null) ?? null;
      }
      for (const n of named) {
        const cents = centsAfter(n.text, label, lang);
        if (cents != null) return cents;
      }
      for (const n of named) {
        const middle = n.y + n.height / 2;
        const right = all
          .filter((o) => o.x >= n.x + n.width - 1 && o.y <= middle && o.y + o.height >= middle && centsIn(o.text, lang) != null)
          .sort((a, b) => a.x - b.x || a.text.length - b.text.length)[0];
        if (right) return centsIn(right.text, lang);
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

  /**
   * Whether something turns in the row of the control [words], from its end to the edge of the window: a button that is
   * at work shows a spinner where its name was. The page has no words and no role for a spinner, so it is looked for as
   * a person sees it, in pictures of that place that are not all alike.
   */
  async function busy(words) {
    const beside = (await nodes()).filter((n) => n.text === words && n.shown).at(-1);
    if (!beside) return false;
    const x = Math.ceil(beside.x + beside.width);
    const clip = { x, y: Math.floor(beside.y), width: Math.min(160, current().viewportSize().width - x), height: Math.ceil(beside.height) };
    const first = await current().screenshot({ clip });
    for (let i = 0; i < 4; i++) {
      await sleep(170);
      if (!first.equals(await current().screenshot({ clip }))) return true;
    }
    return false;
  }

  /** What the page offers and does not show: under something else, or further down a list. For the same report. */
  const unseen = async () => unseenOf(await nodes());

  /** What stands in the field that has the cursor; the page does not say it of any other field. */
  const held = () => current().locator('input:focus, textarea:focus').inputValue({ timeout: 5000 });

  /** Presses the key named [key], such as "Enter". "Tab" is no turn: who types goes on to the next field with it. */
  const press = async (key) => {
    if (key !== 'Tab') await did('pressed');
    await current().keyboard.press(key);
    await sleep(500);
  };

  /**
   * Where the person is: the [page], its address without its query, and the [sheet] that lies over it, null without one.
   * A sheet is what a screen reader is told is a dialog, the last one when they lie over each other; one that comes up
   * from below says so by its name, in Flutter's own English word. An open list is none.
   */
  function view() {
    return current().evaluate((node) => {
      const isSheet = (e) => e.getAttribute('aria-modal') === 'true' || e.getAttribute('aria-label') === 'Dialog';
      const over = [...document.querySelectorAll(node)].filter(isSheet).at(-1);
      return { page: location.pathname + location.hash.split('?')[0], sheet: over?.id ?? null };
    }, NODE);
  }

  /** Loads the page again, as the browser's own button does, and waits until the app says something. */
  async function reload() {
    await current().reload();
    await current().waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
    await showWords();
    await until(async () => (await words()).length > 1 || null, 'the page says nothing after it was loaded again', 40000);
    await idle();
  }

  return { sleep, showWords, locate, click, fill, settle, see, tap, choose, set, has, hasField, upload, download, amount, rows, idle, words, unseen, held, press, reload,
    busy, typedIn, reaches, layout, scroll, resize, view };
}
