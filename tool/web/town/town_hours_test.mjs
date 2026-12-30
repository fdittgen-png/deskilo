// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours on a project: an entry below the edge of the window is found and not recorded again, and hours that were
// recorded twice count once. The page is a stand-in that shows four entries at a time and does what is tapped.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { correctedIn } from './corrections.mjs';
import { billableIn, hoursOnce, recordHours } from './hours.mjs';

const file = { People: [['ID', 'Name'], [['P4', 'Ada Low']]], Roles: [['Space', 'Person', 'Role'], [['AT', 'Ada Low', 'Owner']]] };
const plan = { id: 'AT', owner: { id: 'P4', name: 'Ada Low' }, outfit: { projects: [{ name: 'Barn', basis: ['Billable'], customer: 'Mill', rate: '65', team: [] }] } };
const line = (id, number, qty = 30) => ({ id, kind: 'Time entry', business: 'AT', party: 'Ada', detail: number + ' · Billable · Brief', qty });

/** A project that has [entries], four of them in view; a new one goes to its end, below the edge. */
function office(entries) {
  let top = 0, typed = {};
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
  const seen = () => entries.slice(top, top + 4);
  const app = {
    has: async () => true,
    /** Turns the page until the entry [beside] is in view, as the driver does. */
    reaches: async (words, { beside }) => {
      top = Math.max(0, entries.findIndex((one) => beside.endsWith(one.number + ' ') && !one.off));
      return seen().some((one) => beside.endsWith(one.number + ' ') && !one.off);
    },
    tap: async (words, { beside } = {}) => {
      taps.push(words);
      if (beside) seen().find((one) => beside.endsWith(one.number + ' ') && !one.off).off = true;
      if (words === 'commonSave') entries.push({ number: typed.projectsFieldWorkType.split(' ')[0], minutes: 30 });
    },
    fill: async (label, value) => { typed[label] = value; }, choose: async () => {}, idle: async () => {}, sleep: async () => {}, press: async () => {}, see: async () => {},
    words: async () => {
      const minutes = entries.filter((one) => !one.off).reduce((sum, one) => sum + one.minutes, 0);
      return ['Billable hours ' + Math.floor(minutes / 60) + ' h ' + minutes % 60 + ' min', ...seen().map((one) => 'group: Time · ' + one.number + ' Brief')];
    },
  };
  const owner = { who: 'P4', place: 'business', inside: 'Atelier', step: (_, act) => act(app) };
  const windows = { scroll: async (_, by = 400) => { top = by < 0 ? 0 : Math.min(Math.max(0, entries.length - 4), top + 2); } };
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
