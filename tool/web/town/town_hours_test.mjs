// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours on a project: an entry below the edge of the window is found and not recorded again, and hours that were
// recorded twice count once. The page is a stand-in that shows four entries at a time and does what is tapped.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { typedDate } from '../walk/ways.mjs';
import { correctedIn } from './corrections.mjs';
import { billableIn, hoursMissed, hoursOnce, notYet, recordHours } from './hours.mjs';
import { Doubt, stopIn } from './stops.mjs';

const file = { People: [['ID', 'Name'], [['P4', 'Ada Low']]], Roles: [['Space', 'Person', 'Role'], [['AT', 'Ada Low', 'Owner']]] };
const plan = { id: 'AT', owner: { id: 'P4', name: 'Ada Low' }, outfit: { projects: [{ name: 'Barn', basis: ['Billable'], customer: 'Mill', rate: '65', team: [] }] } };
const line = (id, number, qty = 30) => ({ id, kind: 'Time entry', business: 'AT', date: '2031-01-06', party: 'Ada', detail: number + ' · Billable · Brief', qty });

/**
 * A project that has [entries], four of them in view; a new one goes to its end, below the edge. The page shows it only
 * after it was read [late] times from the top.
 */
function office(entries, { savesTo, late = 0 } = {}) {
  let top = 0, typed = {}, inside; // inside: the project whose work is open
  const known = new Map(), taps = [];
  const book = {
    entries: known, of: (id) => known.get(id), write: (id, entry) => known.set(id, { ...known.get(id), ...entry }),
    async once(id, { act, look }) {
      if (this.of(id)?.state === 'done') return this.of(id).gave;
      const found = this.of(id) ? await look() : null, gave = found ?? await act();
      this.write(id, { state: 'done', gave, ...(found ? { found: true } : {}) });
      return gave;
    },
  };
  let waits = 0; // how often the page is still to be read from its top until it has the newest entry
  const work = () => entries.slice(0, entries.length - (waits > 0 ? 1 : 0)).filter((one) => (one.project ?? inside) === inside);
  const seen = () => work().slice(top, top + 4);
  const app = {
    has: async () => !!inside,
    tap: async (words, { beside } = {}) => {
      taps.push(words);
      if (['Barn', 'Office'].includes(words)) inside = words;
      if (words === 'projectsAddKind') assert.equal(top, 0, 'the buttons stand at the top of the list');
      // as in the driver: a row out of view is taken for the whole list, and its first button is another entry's
      if (beside) (seen().find((one) => beside.endsWith(one.number + ' ') && !one.off) ?? seen().find((one) => !one.off)).off = true;
      if (words === 'commonSave') {
        entries.push({ number: typed.projectsFieldWorkType.split(' ')[0], minutes: 30, project: inside = savesTo ?? inside });
        waits = late + 1;
      }
    },
    set: async (label, on) => { taps.push(label + ' ' + on); }, fill: async (label, value) => { typed[label] = value; if (label === 'sessionHoursExceptionDate') taps.push(value); }, choose: async () => {}, idle: async () => {}, sleep: async () => {}, press: async () => {}, see: async () => {},
    words: async () => {
      const minutes = work().filter((one) => !one.off).reduce((sum, one) => sum + one.minutes, 0);
      return ['Billable hours ' + Math.floor(minutes / 60) + ' h ' + minutes % 60 + ' min', ...(inside ? [inside] : []), ...seen().map((one) => 'group: projectsKindTime · ' + one.number + ' Brief')];
    },
  };
  const owner = { who: 'P4', place: 'business', inside: 'Atelier', step: (_, act) => act(app) };
  const windows = { scroll: async (_, by = 400) => { if (by < 0) waits--; top = by < 0 ? 0 : Math.min(Math.max(0, entries.length - 4), top + 2); } };
  return { book, taps, entries, asOwner: async () => owner, context: { book, windows, file, t: (key) => key } };
}

/** [count] other entries of half an hour each. */
const others = (count) => Array.from({ length: count }, (_, i) => ({ number: 'T' + (i + 10), minutes: 30 }));

test('an entry below the edge of the window is seen, at once and by the next run', async () => {
  const { context, entries, asOwner, book } = office(others(7));
  await recordHours(context, { line: line('U1', 'T1'), plan }, asOwner);
  assert.equal(entries.length, 8);
  book.write('U1', { state: 'failed' });
  await recordHours(context, { line: line('U1', 'T1'), plan }, asOwner);
  assert.equal(entries.length, 8, 'it is not recorded again');
});

test('an entry that the page shows late is looked for again from the top', async () => {
  const { context, entries, asOwner, book } = office(others(7), { late: 2 });
  await recordHours(context, { line: line('U1', 'T1'), plan }, asOwner);
  assert.deepEqual([entries.length, book.of('U1').state], [8, 'done']);
});

test('the work is read only back to the day that is looked for', async () => {
  const { context, asOwner, book } = office(others(60));
  const owner = await asOwner(), read = [];
  const dated = { ...context, windows: { scroll: async (_, by = 400) => { read.push(by); } } };
  book.write('U1', { state: 'failed' });
  const old = async () => ({ ...owner, step: (_, act) => act({ words: async () => ['Barn', 'group: Time · T9 Brief 5 Jan 2031 · 30 min'], has: async () => true, tap: async (words) => { if (words === 'projectsAddKind') throw new Error('enough'); }, idle: async () => {}, sleep: async () => {}, press: async () => {}, see: async () => {} }) });
  await assert.rejects(recordHours(dated, { line: line('U1', 'T1'), plan }, old), /enough/);
  assert.ok(read.length >= 3 && !read.includes(400), 'an older day is in view at once, so nothing is below it: ' + read);
});

test('hours that failed on their day are recorded later, for that day', async () => {
  const { context, entries, asOwner, book, taps } = office(others(7));
  book.write('U1', { state: 'failed' });
  assert.deepEqual(await hoursMissed(context, plan, [line('U1', 'T1'), line('U2', 'T2')], asOwner), ['U1 T1 of 2031-01-06 recorded later']);
  assert.equal(entries.length, 8);
  assert.ok(taps.includes('06/01/2031') || taps.includes('01/06/2031'), 'the day of the line is typed: ' + taps);
});

test('hours that were recorded twice count once, and nothing is removed', async () => {
  const { context, entries, asOwner, book, taps } = office([...others(5), { number: 'T1', minutes: 30 }, { number: 'T1', minutes: 30 }]);
  const lines = [...others(5).map(({ number }) => line('U' + number, number)), line('U1', 'T1')];
  for (const { id } of lines) book.write(id, { state: 'done', gave: {} });
  book.write('U1', { reason: 'the page does not say "T1 "' });
  assert.deepEqual(await hoursOnce(context, plan, lines, asOwner), ['U1 T1 was recorded twice, one of them is not billable now']);
  assert.deepEqual([entries.length, entries.filter((one) => one.off).length], [7, 1]);
  assert.deepEqual(correctedIn(book, 'AT'), ['U1 T1 was recorded twice, one of them is not billable']);
  assert.deepEqual(await hoursOnce(context, plan, lines, asOwner), [], 'a second run finds nothing any more');
  assert.equal(taps.filter((one) => one === 'projectsNotBillable').length, 1);
});

test('where the page has no more hours than the book, nothing is taken off', async () => {
  const { context, asOwner, book, taps } = office([{ number: 'T1', minutes: 30 }]);
  book.write('U1', { state: 'done', gave: {}, reason: 'the page does not say "T1 "' });
  await assert.rejects(hoursOnce(context, plan, [line('U1', 'T1')], asOwner), /0 minutes more than the book/);
  assert.ok(!taps.includes('projectsNotBillable'));
});

test('the billable hours are read with and without minutes', () => {
  assert.equal(billableIn(['Hours 3 h', 'Billable hours 33 h 30 min']), 2010);
  assert.equal(billableIn(['Billable hours 27 h']), 1620);
  assert.equal(billableIn(['Billable hours 30 min']), 30);
  assert.throws(() => billableIn(['Hours 3 h']), /does not say its billable hours/);
});

test('an entry at the end of a long list is found', async () => {
  const { context, entries, asOwner, book } = office([...others(60), { number: 'T1', minutes: 30 }]);
  book.write('U1', { state: 'failed' });
  await recordHours(context, { line: line('U1', 'T1'), plan }, asOwner);
  assert.equal(entries.length, 61, 'it is not recorded again');
});

test('the price of an hour is entered with the VAT in it by who charges VAT, and as it is by who charges none', async () => {
  const typedBy = async (identity) => {
    const typed = [];
    const app = new Proxy({ words: async () => ['Barn', 'T1 Drawing'], has: async () => true, set: async (label, on) => { typed.push(label + ' ' + on); },
      fill: async (label, value) => { if (label.startsWith('projectsFieldSell')) typed.push(label + ' ' + value); } }, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
    const context = { t: (key) => key, file: office([]).context.file, windows: { scroll: async () => {} }, book: { of: () => undefined, once: (_, { act }) => act() } };
    await recordHours(context, { line: line('U1', 'T1'), plan: { ...plan, outfit: { ...plan.outfit, identity } } }, async () => ({ step: (_, act) => act(app) }));
    return typed;
  };
  assert.deepEqual(await typedBy({ vatId: 'X' }), ['standaloneInvoiceLineGross true', 'projectsFieldSellHourlyGross 65']);
  assert.deepEqual(await typedBy({}), ['projectsFieldSellHourly 65']);
});

test('hours go to their own project, also when the work of another one is still open', async () => {
  const { context, entries, asOwner } = office([]);
  const both = { ...plan, outfit: { projects: [...plan.outfit.projects, { name: 'Office', basis: ['Overhead'], team: [] }] } };
  await recordHours(context, { line: { ...line('U1', 'T1'), detail: 'T1 · Overhead · Accounts' }, plan: both }, asOwner);
  await recordHours(context, { line: line('U2', 'T2'), plan: both }, asOwner);
  assert.deepEqual(entries.map((one) => one.number + ' ' + one.project), ['T1 Office', 'T2 Barn']);
});

test('hours that the page saved to another project than their own end the run', async () => {
  const { context, asOwner } = office([], { savesTo: 'Office' });
  await assert.rejects(recordHours(context, { line: line('U1', 'T1'), plan }, asOwner), (e) => stopIn(e) instanceof Doubt);
});

test('hours of the house are not billable and get no price; each day that is over gets its own later', async () => {
  const { context, entries, asOwner, book, taps } = office([]);
  const house = { ...plan, outfit: { projects: [{ name: 'Office', basis: ['Overhead'], team: [] }] } };
  const own = (id, number, date) => ({ ...line(id, number), date, detail: number + ' · Overhead · Accounts' });
  book.write('U1', { state: 'done', gave: { number: 'T1' } });
  book.write('day/AT/2031-02-01', { state: 'done' });
  const rows = await hoursMissed(context, house, [own('U1', 'T1', '2031-01-06'), own('U2', 'T2', '2031-01-07'), own('U3', 'T3', '2031-02-02'), line('U4', 'T4')], asOwner, notYet);
  assert.deepEqual(rows, ['U2 T2 of 2031-01-07 recorded later']); // done, not due yet, and of no project of the plan
  assert.deepEqual(entries.map((one) => one.number), ['T2']);
  assert.ok(taps.includes('projectsNotBillable true'));
  assert.ok(taps.includes(typedDate('2031-01-07')));
});
