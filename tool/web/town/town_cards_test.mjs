// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests of the town for the card takings that the bank pays, and for a month that is opened again.
import assert from 'node:assert/strict';
import test from 'node:test';
import { ACTS, wayOf } from './acts.mjs';
import { dayOnPage } from './cards.mjs';
import { openMonth } from './closing.mjs';

const plan = { id: 'BA', name: 'The hall UAT', owner: { id: 'P9', name: 'Ada' }, outfit: { till: { name: 'Till 1', item: 'Bread' } } };
const file = {
  Documents: [['ID', 'Issued', 'Seller', 'Buyer', 'EUR', 'CCY', 'Channel'], [['F1', '2031-02-08', 'BA', 'Walk-ins', 50, 'EUR', 'card batch'], ['F2', '2031-02-08', 'BA', 'Ben', 50, 'EUR', 'SEPA']]],
  Calendar: [['ID', 'Space', 'Date', 'Action', 'Detail'], [['E1', 'BA', '2031-02-08', 'Document', 'F1 · Till'], ['E2', 'BA', '2031-02-08', 'Document', 'F2 · Dues']]],
  Tickets: [['ID', 'Space', 'Date', 'Batch'], [['R1', 'BA', '2031-02-08', 'F1']]],
};
const line = (kind, detail) => ({ id: 'U1', kind, business: 'BA', date: '2031-02-08', party: 'Walk-ins', detail });

/** A page whose words are [words], given what was done on it, and a book in which [done] are done. */
function world(words, done = ['E1']) {
  const did = [], entries = new Map(done.map((id) => [id, { state: 'done' }]));
  const app = { press: async () => {}, idle: async () => {}, sleep: async () => {}, layout: async () => ({ panes: [] }), words: async () => words(did), has: async (what) => words(did).some((one) => one.includes(what)), see: async () => {},
    tap: async (what) => void did.push(what), fill: async (field, value) => void did.push(field + ' ' + value) };
  const person = { who: 'P9', place: 'business', inside: plan.name, app, step: (_, act) => act(app) };
  const book = { of: (id) => entries.get(id), write: (id, entry) => entries.set(id, entry), once: async (id, { look, act }) => { const gave = await look() ?? await act(); entries.set(id, { state: 'done', gave }); return gave; } };
  return { did, entries, context: { book, file, t: (key, of) => key + (of ? ' ' + Object.values(of).join(' ') : ''), windows: { of: async () => person, server: async () => 'http://127.0.0.1:1' } } };
}

test('the money of the card sales has a way once the till of that day is closed, a customer who pays by bank has not this one', () => {
  const way = (kind, detail, done) => wayOf(world(() => [], done).context, { line: line(kind, detail), plan })?.name;
  assert.equal(way('Settlement', 'F1 · card batch'), 'bringCards');
  assert.equal(way('Bank match', 'F1 · card batch'), 'matchCards');
  assert.notEqual(way('Bank match', 'F1 · card batch', []), 'matchCards');
  assert.notEqual(way('Settlement', 'F2 · SEPA', ['E1', 'E2']), 'bringCards');
});

/** The page of the bank with the movement, which has [day] as its card sales once it is marked. */
const bank = (day) => (did) => [did.includes('bankTillCardsMatch') ? 'button: F1 Walk-ins €50.00 Card sales Till 1, ' + day : 'button: F1 Walk-ins €50.00 bankLineOpen',
  ...(did.includes('F1 Walk-ins') ? ['bankTillCardsMatch', 'bankTillCardsSum ' + (did.includes(', 8 Feb 2031') ? '€50.00' : '€0.00') + ' €50.00'] : [])];

test('the day is chosen where the app has not chosen it, and the movement has to name this day afterwards', async () => {
  assert.equal(dayOnPage('2031-02-08'), '8 Feb 2031');
  const right = world(bank('8 Feb 2031')), the = { line: line('Bank match', 'F1 · card batch'), plan };
  await wayOf(right.context, the)(right.context, the);
  assert.deepEqual(right.did, ['F1 Walk-ins', ', 8 Feb 2031', 'bankTillCardsMatch']);
  assert.deepEqual(right.entries.get('U1').gave, { day: '2031-02-08' });
  const wrong = world(bank('9 Feb 2031'));
  await assert.rejects(ACTS['Bank match'][0].act(wrong.context, the), /does not say the card sales of 8 Feb 2031/);
});

test('a month is opened again with its reason, and the book closes it anew; one that is open is refused', async () => {
  const words = (did) => (did.includes('bookPeriodsReason late') ? ['bookPeriodsReopened late'] : ['bookPeriodsClosedOwner']);
  const { did, entries, context } = world(words, ['U1']);
  await openMonth(context, { line: line('Lock', ''), plan }, 'late');
  assert.deepEqual(did.slice(-3), ['bookPeriodsReopen', 'bookPeriodsReason late', 'bookPeriodsReopen']);
  assert.equal(entries.get('U1').state, 'undone');
  await assert.rejects(openMonth(context, { line: line('Lock', ''), plan }, 'late'), /not closed in the book/);
});
