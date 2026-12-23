// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Measures every form a journey fills in at the window sizes of a phone, a tablet and a computer. The journey does not
// ask for it: the driver it works with is wrapped once (measureForms), and the measure is taken when somebody has typed
// or chosen something and goes on to a button. By then every field is unfolded, there is something to lose, and the
// button they press is the one that has to be within reach.
import { CONTROLS } from '../app_driver.mjs';

/** The sizes, the journey's own one last: it goes on where the measure ends. A finger needs [touch] pixels. */
export const SIZES = [
  { width: 390, height: 844, touch: 44 },
  { width: 768, height: 1024 },
  { width: 1440, height: 900 },
];

/**
 * Faults with an open issue: { form, kind, what, issue }, the words of the form's title ('*' is any form), the kind of
 * the fault and words of the control it is about. A mark is only for the fault it names, and goes with it.
 */
export const KNOWN = [];

const isControl = (n) => CONTROLS.has(n.role) || n.role === 'field' || n.taps;
const named = (n) => '"' + (n.text.replace(/\s+/g, ' ').slice(0, 60) || 'a ' + (n.role || 'control') + ' without a name') + '"';
const px = (n) => Math.round(n * 10) / 10;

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
    const whole = n.y >= top - 0.5 && n.y + n.height <= bottom + 0.5 && !n.covered && !(n.strip && (n.x < 0 || right > page.width));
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
  button: 'main button out of reach', lost: 'typed text lost',
};

/** The title of the form on [page], the words that stand highest on it, and the names of its fields. */
export function formOf(page) {
  const highest = (nodes) => [...nodes].sort((a, b) => a.y - b.y || a.x - b.x)[0]?.text.split('\n')[0].trim();
  const words = page.nodes.filter((n) => n.whole && n.text && !n.value && !isControl(n));
  return {
    title: highest(words.filter((n) => n.role === 'heading')) ?? highest(words.filter((n) => !n.role)) ?? '',
    fields: [...new Set(page.nodes.filter((n) => n.role === 'field' && n.text).map((n) => n.text))],
  };
}

/** What stands in each field of [page]: its name, which one of that name it is, and the value. */
const valuesOf = (page) => {
  const count = {};
  return page.nodes.filter((n) => n.role === 'field' && n.text)
    .map(({ text, value }) => ({ text, nth: (count[text] = (count[text] ?? -1) + 1), value }));
};

/**
 * [app] with the measure built in. [found] is told of every form: {form, size, faults, names}, the names being those of
 * all its controls. A form is measured once, and again when it has unfolded other fields; a button that is pressed on
 * it for the first time is looked for at every size.
 */
export function measureForms(app, found) {
  const known = [];
  let typed = null; // where something was entered since the last look: {label, nth}, without a label for a choice

  async function measure(button, options = {}) {
    if (!typed) return;
    const last = typed;
    typed = null;
    const own = await app.layout();
    const { title, fields } = formOf(own);
    if (!fields.length && last.label) fields.push(last.label); // a field that has lost its name once it is filled
    const seen = known.find((k) => k.title === title && fields.every((f) => k.fields.has(f)));
    // beside a row or below a group stands no button of the form
    let words = options.beside || options.below ? null : button;
    if (words && seen?.buttons.has(words)) words = null;
    if (seen && !words) return;
    const form = seen ?? { title, fields: new Set(fields), buttons: new Set() };
    if (!seen) known.push(form);
    if (words) form.buttons.add(words);

    const names = new Set();
    const faults = [];
    const add = (size, more) => {
      for (const f of more) {
        const at = size.width + 'x' + size.height;
        if (!faults.some((g) => g.size === at && g.kind === f.kind && g.what === f.what)) faults.push({ size: at, ...f });
      }
    };
    const look = (size) => async (page) => {
      for (const f of formOf(page).fields) form.fields.add(f);
      for (const n of page.nodes.filter(isControl)) names.add(n.text);
      add(size, sizeFaults(page, { touch: size.touch }));
    };
    const home = { width: own.width, height: own.height };
    const before = valuesOf(own);
    try {
      // a suggestion under a field goes when the cursor leaves it: that one is no button of the form
      await app.resize(home);
      if (words && !await app.reaches(words, { ...options, timeout: 3000 })) words = null;
      for (const size of SIZES) {
        await app.resize(size);
        if (!seen) await through(app, look(size));
        if (words) add(size, sizeFaults({ ...size, document: 0, nodes: [], strips: [] }, { button: { words, reached: await app.reaches(words, options) } }));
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
    // the cursor goes back to where it was: what the page shows for that field is there again
    if (last.label) await app.typedIn(last.label, { nth: last.nth, timeout: 5000 }).catch(() => {});
    found({ form: title, fields: [...form.fields], faults, names: [...names] });
  }

  return {
    ...app,
    async fill(label, value, options) { await app.fill(label, value, options); typed = { label, nth: options?.nth }; },
    async choose(label, option, options) { await app.choose(label, option, options); typed = {}; },
    async tap(words, options) { await measure(words, options); return app.tap(words, options); },
    async upload(words, ...file) { await measure(words); return app.upload(words, ...file); },
    /** Measures what was filled in and is left without a button of its own, such as for another page of the menu. */
    leave: () => measure(null),
  };
}

/** Looks at the page from the top to the end of every list on it that scrolls, and goes back to the top. */
async function through(app, look) {
  const first = await app.layout();
  await look(first);
  for (const pane of first.panes.filter((p) => p.holds > p.height + 1 && p.height > 100).slice(0, 3)) {
    // a step leaves enough of the last look for a control that was cut by its end
    for (let i = 0; i < 12 && await app.scroll(pane.id, pane.height * 0.6); i++) await look(await app.layout());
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
    const line = f.size + ' ' + KINDS[f.kind] + ': ' + f.says + (f.issue ? ' (issue ' + f.issue + ')' : '');
    lines.set(line, [...new Set([...lines.get(line) ?? [], f.form || 'a form without a title'])]);
  }
  return [...lines].map(([line, forms]) => line + ' -- in ' + forms.map((f) => '"' + f + '"').join(', '));
}
