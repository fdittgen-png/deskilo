// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Accepted quotes at a wrong price: set aside once, and never one that has the total of the scenario.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { setAsideWrong } from './corrections.mjs';

/** A page with the quote Q1 at [total] cents, and a book that knows it as wrong with a newer one beside it. */
function desk(total, order = false) {
  let aside = false, renewed = 0;
  const taps = [], entries = new Map([['corrected/BA/E1', { state: 'done', gave: { number: 'Q1', stays: 'Accepted' } }], ['E1', { state: 'done', gave: { number: 'Q2' } }]]);
  const app = { idle: async () => {}, fill: async (_, value) => { assert.ok(value); }, words: async () => (aside ? ['quoteStatusSetAside'] : ['quoteStatusAccepted']),
    tap: async (words) => { taps.push(words); if (order && taps.length === 3) throw new Error('something made from this quote still stands'); if (taps.filter((one) => one === 'quoteSetAsideAction').length === 2) aside = true; } };
  const book = { of: (id) => entries.get(id), once: async (id, { look, act }) => { entries.set(id, { state: 'done', gave: await look() ?? await act() }); } };
  const kind = { due: () => 1000, show: async () => {}, total: async () => total };
  return { taps, renewed: () => renewed, run: () => setAsideWrong({ book, t: (key) => key, file: {}, windows: { renew: async () => { renewed++; } } }, { id: 'BA' }, [{ id: 'E1', kind: 'Quote' }], async () => ({ step: (_, act) => act(app) }), kind) };
}

test('a wrong accepted quote is set aside with a reason, and not a second time', async () => {
  const { taps, run } = desk(1200);
  assert.deepEqual(await run(), ['E1 Q1 set aside']);
  assert.deepEqual(taps, ['More', 'quoteSetAsideAction', 'quoteSetAsideAction']);
  assert.deepEqual(await run(), []);
});

test('an accepted quote with the total of the scenario, or with none to read, stays', async () => {
  for (const [total, words] of [[1000, 'right'], [undefined, 'not there']]) {
    const { taps, run } = desk(total);
    assert.deepEqual(await run(), ['E1 Q1 stays: its total is ' + words]);
    assert.deepEqual(taps, []);
  }
});

test('a quote whose order stands stays, with the words of the refusal, and the next one gets new windows', async () => {
  const { renewed, run } = desk(1200, true);
  assert.deepEqual(await run(), ['E1 Q1 stays: something made from this quote still stands']);
  assert.equal(renewed(), 1);
});
