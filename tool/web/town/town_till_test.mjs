// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale at the till: what stopped before the card was asked for is rung up again, and nothing is ever sold twice.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { closedReport, sell } from './till.mjs';

const file = { Tickets: [['Space', 'Date', 'Receipt', 'Covers', 'EUR'], [['HO', '2031-02-01', 'F1-01', 2, 28]]] };
const line = { id: 'U1', date: '2031-02-01', business: 'HO', detail: 'F1-01 · card · included in F1' };
const plan = { id: 'HO', outfit: { till: { item: 'Lunch', price: '14.00', float: '150.00' } } };

/** Rings up the line while the press on [stuck] fails so many [times]; answers what was pressed and what the book holds. */
async function ringsUp({ stuck, times = 0, known } = {}) {
  const pressed = [], kept = known ?? {};
  let gave;
  const app = {
    has: async () => true, idle: async () => {}, press: async () => {}, see: async () => {},
    words: async () => ['receipt 2031-0001 of today'],
    reload: async () => { pressed.push('reload'); },
    tap: async (what) => { if (what === stuck && times-- > 0) throw new Error('no control "' + what + '"'); pressed.push(what); },
  };
  const book = {
    of: () => kept, write: (_, entry) => { Object.assign(kept, entry); },
    once: async (id, { act, look }) => { if (id === line.id) gave = (known ? await look(known) : null) ?? await act(); },
  };
  const context = { file, book, t: (key, { number } = {}) => (key === 'tillReceiptNumber' ? 'receipt ' + number : key) };
  await sell(context, { line, plan }, async () => ({ step: (_, does) => does(app) })).catch((e) => { gave = e; });
  return { pressed, kept, gave };
}

test('a table whose sale stopped before the card was asked for is rung up again at once', async () => {
  const { pressed, gave } = await ringsUp({ stuck: 'Lunch', times: 1 });
  assert.equal(pressed.filter((one) => one === 'reload').length, 1);
  assert.equal(pressed.filter((one) => one === 'counterSalePayCard').length, 1);
  assert.deepEqual(gave, { receipt: '2031-0001' });
});

test('a sale that stopped once the card was asked for is never made again', async () => {
  const { pressed, gave, kept } = await ringsUp({ stuck: 'counterSaleCardAccepted', times: 1 });
  assert.match(gave.message, /no control/);
  assert.equal(pressed.includes('reload'), false);
  assert.equal(kept.paying, true);
  for (const known of [kept, { state: 'failed' }]) assert.match((await ringsUp({ known })).gave.message, /not known whether this was sold/);
});

test('a later run rings up what an earlier one stopped with before the card', async () => {
  const { pressed, gave } = await ringsUp({ known: { state: 'failed', paying: false } });
  assert.equal(pressed.includes('counterSalePayCard'), true);
  assert.deepEqual(gave, { receipt: '2031-0001' });
});

test('a day that is closed already is known by the row of its report', async () => {
  const app = { idle: async () => {}, words: async () => ['20 Jan 2031', 'button: 2031-0013 20 Jan 2031', 'button: 2031-0012 19 Jan 2031'] };
  assert.equal(await closedReport(app, '2031-01-20'), '2031-0013');
  assert.equal(await closedReport(app, '2031-01-21'), undefined);
});
