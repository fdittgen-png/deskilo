// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Accepted quotes at a wrong price: set aside once, and never one that has the total of the scenario.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { cancelWrongOrder, setAsideWrong, showRecord } from './corrections.mjs';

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

test('a refusal that the sheet says is the reason, not the list that lies under it', async () => {
  const entries = new Map([['corrected/BA/E1', { state: 'done', gave: { number: 'Q1', stays: 'Accepted' } }], ['E1', { state: 'done', gave: { number: 'Q2' } }]]);
  let sheet = false, shown = 0;
  const app = { idle: async () => {}, fill: async () => {}, tap: async (words) => { sheet ||= words === 'quoteSetAsideAction'; },
    words: async () => (sheet ? ['quoteSetAsideIntro', 'quoteKeptByOrder'] : ['quoteStatusAccepted']) };
  const book = { of: (id) => entries.get(id), once: async (id, { look, act }) => { entries.set(id, { state: 'done', gave: await look() ?? await act() }); } };
  const kind = { due: () => 1000, total: async () => 1200, show: async () => { if (sheet) throw new Error('no control "Q1" can be used'); shown++; } };
  const rows = await setAsideWrong({ book, t: (key) => key, file: {}, windows: { renew: async () => {} } }, { id: 'BA' }, [{ id: 'E1', kind: 'Quote' }], async () => ({ step: (_, act) => act(app) }), kind);
  assert.deepEqual(rows, ['E1 Q1 stays: quoteKeptByOrder']);
  assert.equal(shown, 2);
});

/** The page of the wrong order O1, made from the quote E1, that says [words] of its own; the chips of the list beside it count the cancelled ones. */
function orderPage(words, now = 'O2') {
  const file = { Calendar: [['ID', 'Space', 'Link', 'Action', 'Party'], [['E1', 'BA', 'L1', 'Quote', 'Ada'], ['E2', 'BA', 'L1', 'Sales order', 'Ada']]] };
  const entries = new Map([['corrected/BA/E2', { state: 'done', gave: { number: 'O1' } }], ['E2', { state: 'done', gave: { number: now } }]]);
  const lines = [{ id: 'E1', kind: 'Quote', business: 'BA', link: 'L1', party: 'Ada' }, { id: 'E2', kind: 'Sales order', business: 'BA', link: 'L1', party: 'Ada' }];
  const book = { of: (id) => entries.get(id), once: async (id, { look, act }) => { entries.set(id, { state: 'done', gave: await look() ?? await act() }); } };
  let gone = false, cancels = 0;
  const app = { idle: async () => {}, words: async () => ['checkbox: orderStatusCancelled 0', ...(gone ? ['orderStatusCancelled'] : words)] };
  const kind = { gone: 'orderStatusCancelled', show: async () => {}, cancel: async () => { cancels++; gone = true; } };
  return { cancels: () => cancels, run: () => cancelWrongOrder({ book, file, t: (key, { title } = {}) => (title === undefined ? key : key + title) }, { id: 'BA' }, lines[0], lines, async () => ({ step: (_, act) => act(app) }), kind) };
}

test('the wrong order of a quote is cancelled when nothing hangs on it, whatever the list beside it counts', async () => {
  const { cancels, run } = orderPage(['orderStandNotInvoicedAlone', 'orderStatusConfirmed']);
  assert.deepEqual(await run(), { number: 'O1' });
  assert.equal(cancels(), 1);
  await run();
  assert.equal(cancels(), 1, 'not a second time');
});

test('an order with a delivery, a deposit, a project or an invoice stays, and so does the one that the scenario has', async () => {
  for (const words of [['orderStandNotInvoicedAlone', 'goodsDeliveredTitle · 8 Jan'], ['orderStandNotInvoicedAlone', 'orderDepositsTitle'], ['orderStandNotInvoicedAlone', 'quoteDepositTitle'],
    ['orderStandNotInvoicedAlone', 'orderProjectLineHall'], ['orderStatusInvoiced']]) {
    const { cancels, run } = orderPage(words);
    assert.match((await run()).kept, /hangs on it|not say/);
    assert.equal(cancels(), 0);
  }
  const right = orderPage(['orderStandNotInvoicedAlone'], 'O1');
  assert.equal(await right.run(), null);
  assert.equal(right.cancels(), 0);
});

test('a record is read only when its own page stands there, and not the sum of the list before it', async () => {
  const list = ['button: O-10 Ada €65.00', 'Total €2,145.00'], page = [...list, 'Order O-10', 'From Q-10, line 0010'];
  let looks = 0;
  const app = { has: async () => true, see: async () => {}, tap: async () => {}, idle: async () => {}, sleep: async () => {}, words: async () => (++looks > 3 ? page : list) };
  await showRecord(app, (key) => key, 'ordersTitle', 'O-10');
  assert.equal(looks, 4);
  await assert.rejects(showRecord({ ...app, words: async () => list }, (key) => key, 'ordersTitle', 'O-10'), /does not open/);
});
