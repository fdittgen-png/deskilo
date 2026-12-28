// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Measures the forms of the journeys at the window sizes of a phone, a tablet and a computer. A journey names the form
// and says how it is filled in (Person.measure); that is done once more in a window of its own, which says it is a tablet
// and never presses the button. Not in the window of the journey: a form that has been through other sizes may no longer
// save, and then the journey ends there and shows nothing of what comes after.
import { CONTROLS } from '../app_driver.mjs';

/** The sizes, the one a form is filled in at last. A finger needs [touch] pixels. */
export const SIZES = [
  { width: 390, height: 844, touch: 44 },
  { width: 768, height: 1024 },
  { width: 1440, height: 900 },
];

/**
 * Faults with an open issue: { form, kind, what, issue }, the name the journey gives the form ('*' is any form), the kind of
 * the fault and words of the control it is about. A mark is only for the fault it names, and goes with it.
 */
export const KNOWN = [];

const isControl = (n) => CONTROLS.has(n.role) || n.role === 'field' || n.taps;
const named = (n) => '"' + (n.text.replace(/\s+/g, ' ').slice(0, 60) || 'a ' + (n.role || 'control') + ' without a name') + '"';
const px = (n) => Math.round(n * 10) / 10;

/**
 * Whether [n] touches an edge of a list it scrolls in, on a side where the list goes on. The app gives such a control
 * only the box that is in view, so a button of 48 pixels says 12: its size is known once it is scrolled away from there.
 */
export function isCut(n) {
  return Boolean(n.stale) || (n.areas ?? []).some((a) => {
    const [from, to, start, end] = a.down ? [n.y, n.y + n.height, a.y, a.y + a.height] : [n.x, n.x + n.width, a.x, a.x + a.width];
    return (a.before > 1 && from <= start + 1) || (a.after > 1 && to >= end - 1);
  });
}

/**
 * The faults of one look at a page (layout in app_driver.mjs), each as {kind, what, says}. With [touch] every control
 * that is wholly in view has to be that wide and high. [button] is the one that is pressed next and whether it can be
 * [reached].
 */
export function sizeFaults(page, { touch, button } = {}) {
  const faults = [];
  // Pages make one button of all they show, named after the way back. That is no control of the form.
  const controls = page.nodes.filter((n) => isControl(n) && n.width * n.height <= page.width * page.height / 2);
  // A list that scrolls cuts off what stands out of it, so its content ends at the list's edge instead of outside the
  // window. The fields of the same list show the margin it keeps: a control that crosses it to the edge is cut off.
  const edge = (n) => n.pane && n.pane.x + n.pane.width;
  const margin = (pane) => controls.some((n) => n.role === 'field' && n.pane && n.pane.x === pane.x && n.pane.width === pane.width
    && n.x + n.width <= pane.x + pane.width - 8);
  for (const n of controls) {
    const right = n.x + n.width;
    const cut = n.pane && n.x > n.pane.x + 1 && right >= edge(n) - 0.5 && margin(n.pane);
    if (!n.strip && (n.x < -1 || right > page.width + 1 || cut)) {
      faults.push({ kind: 'outside', what: n.text, says: named(n) + ' stands from ' + px(n.x) + ' to ' + px(right) + (cut ? ', cut off at the edge' : '') });
    }
    const [top, bottom] = [Math.max(0, n.pane?.y ?? 0), Math.min(page.height, n.pane ? n.pane.y + n.pane.height : page.height)];
    const whole = n.y >= top - 0.5 && n.y + n.height <= bottom + 0.5 && !isCut(n) && !n.covered && !(n.strip && (n.x < 0 || right > page.width));
    if (touch && whole && Math.min(n.width, n.height) < touch - 0.5) {
      faults.push({ kind: 'small', what: n.text, says: named(n) + ' is ' + px(n.width) + ' by ' + px(n.height) });
    }
  }
  for (const s of page.strips.filter((s) => s.holds > s.width + 1)) {
    faults.push({ kind: 'sideways', what: s.text, says: named(s) + ' is ' + px(s.width) + ' wide and holds ' + px(s.holds) });
  }
  if (page.document > page.width + 1) {
    faults.push({ kind: 'sideways', what: 'the page', says: 'the page is ' + px(page.width) + ' wide and holds ' + px(page.document) });
  }
  if (button && !button.reached) faults.push({ kind: 'button', what: button.words, says: named({ text: button.words }) + ' cannot be brought into view' });
  return faults;
}

/** What a kind of fault is called in the report. */
export const KINDS = {
  outside: 'outside the window', small: 'smaller than ' + SIZES[0].touch + ' pixels', sideways: 'scrolls sideways',
  button: 'main button out of reach', lost: 'typed text lost', broken: 'could not be measured',
};

/** What stands in each field of [page]: its name, which one of that name it is, and the value. */
const valuesOf = (page) => {
  const count = {};
  return page.nodes.filter((n) => n.role === 'field' && n.text)
    .map(({ text, value }) => ({ text, nth: (count[text] = (count[text] ?? -1) + 1), value }));
};

/**
 * Measures the form that is open on [app] and named [form] by the journey, at every size: its faults, the names of all its
 * controls, and in [cut] those that no look showed whole. [button] is the one that ends the form; it is looked for, not
 * pressed. The window is as large as before in the end, and every field has to hold what was typed.
 */
export async function measureForm(app, { form, button, ...which }) {
  const names = new Set();
  const cut = new Set();
  const whole = new Set();
  const faults = [];
  const add = (size, more) => {
    const at = size.width + 'x' + size.height;
    for (const f of more) if (!faults.some((g) => g.size === at && g.kind === f.kind && g.what === f.what)) faults.push({ size: at, ...f });
  };
  const own = await app.layout();
  const home = { width: own.width, height: own.height };
  const before = valuesOf(own);
  try {
    for (const size of SIZES) {
      await app.resize(size);
      const stale = staleIn();
      await through(app, (asked) => {
        const page = stale(asked);
        for (const n of page.nodes.filter(isControl)) {
          names.add(n.text);
          (isCut(n) ? cut : whole).add(size.width + ' ' + n.text);
        }
        add(size, sizeFaults(page, { touch: size.touch }));
      });
      if (button) add(size, sizeFaults({ ...size, document: 0, nodes: [], strips: [] }, { button: { words: button, reached: await app.reaches(button, which) } }));
    }
  } finally {
    await app.resize(home);
  }
  const after = valuesOf(await app.layout());
  const kept = (f) => after.some((g) => g.text === f.text && g.nth === f.nth && g.value === f.value);
  for (const f of before.filter((f) => f.value && !kept(f))) {
    // only the field that has the cursor says for certain what stands in it
    const now = await app.typedIn(f.text, { nth: f.nth, timeout: 5000 }).catch(() => null);
    if (now !== f.value) add(home, [{ kind: 'lost', what: f.text, says: named(f) + (now == null ? ' is gone' : ' no longer holds what was typed') }]);
  }
  return { form, faults, names: [...names], cut: [...cut].filter((n) => !whole.has(n)) };
}

/**
 * Remembers over the looks at one page how big the controls were while an edge cut them. The app may move such a control
 * into view and still give it the box of before, so a button of 48 pixels says 6 there too: with the size it had when it
 * was cut it counts as cut, and is told as one that no look showed whole.
 */
function staleIn() {
  const sizes = new Set();
  const says = (n) => n.text + ' ' + px(n.width) + ' ' + px(n.height);
  return (page) => {
    for (const n of page.nodes.filter(isCut)) sizes.add(says(n));
    return { ...page, nodes: page.nodes.map((n) => (sizes.has(says(n)) ? { ...n, stale: true } : n)) };
  };
}

/** Looks at the page from the top to the end of every list on it that scrolls, and goes back to the top. */
async function through(app, look) {
  const panes = (await app.layout()).panes.filter((p) => p.holds > p.height + 1 && p.height > 100).slice(0, 3);
  for (const pane of panes) await app.scroll(pane.id, -1e6); // it stands where the last field was filled in
  look(await app.layout());
  for (const pane of panes) {
    // a step leaves enough of the last look for a control that was cut by its end
    for (let i = 0; i < 40 && await app.scroll(pane.id, pane.height * 0.6); i++) look(await app.layout());
    await app.scroll(pane.id, -1e6);
  }
}

/** Whether [mark] of KNOWN is about the fault [f] of the form [form]. */
const marks = (mark, form, f) => (mark.form === '*' || mark.form === form) && mark.kind === f.kind && f.what.includes(mark.what);

/**
 * What the measures of one journey mean: [faults] nobody knows of, which turn it red, the [open] ones with their issue,
 * and the marks that can go ([over]): the form was measured with that control, and the fault is not there any more.
 */
export function sizesVerdict(measured, known = KNOWN) {
  const all = measured.flatMap(({ form, faults }) => faults.map((f) => ({ form, ...f })));
  const issueOf = (f) => known.find((mark) => marks(mark, f.form, f))?.issue;
  return {
    faults: all.filter((f) => !issueOf(f)),
    open: all.filter(issueOf).map((f) => ({ ...f, issue: issueOf(f) })),
    over: known.filter((mark) => mark.form !== '*' && !all.some((f) => marks(mark, f.form, f))
      && measured.some((m) => m.form === mark.form && m.names.some((n) => n.includes(mark.what)))),
  };
}

/** One line for each fault of [faults], with every form it shows in. */
export function sizeLines(faults) {
  const lines = new Map();
  for (const f of faults) {
    const line = (f.size ? f.size + ' ' : '') + KINDS[f.kind] + ': ' + f.says + (f.issue ? ' (issue ' + f.issue + ')' : '');
    lines.set(line, [...new Set([...lines.get(line) ?? [], f.form])]);
  }
  return [...lines].map(([line, forms]) => line + ' -- in ' + forms.map((f) => '"' + f + '"').join(', '));
}
