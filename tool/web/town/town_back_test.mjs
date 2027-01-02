// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods and money that come back: a lamp that a customer brings to the counter again, and the two refunds on the bank.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { bringBack, readCondition } from './goodsback.mjs';
import { matchNote } from './moneyback.mjs';
import { needsOf } from './needs.mjs';
import { moveGoods } from './shelves.mjs';
import { explainedIn } from './stops.mjs';

/** The shop sold a lamp at its counter that came back five days later, with the money of its credit note and of the supplier's. */
const file = {
  Workspaces: [['ID', 'Business'], [['LA', 'Lamps']]],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Due', 'Link'], [
    ['F1', 'LA', 'Bo', 'Lamp', 65, 'EUR', '', 'O1'], ['CN-F1', 'LA', 'Bo', 'Return against F1', -65, 'EUR', '', 'O1'],
    ['CN-F2', 'Light South', 'LA', 'Refund against F2', -36, 'EUR', '', 'O1']]],
  Calendar: [['ID', 'Date', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'], [
    ['A1', '2031-01-02', 'LA', 'Quote', 'Bo', 'Desk lamp', 'O1', 65], ['A2', '2031-01-02', 'LA', 'Sales order', 'Bo', 'Collect', 'O1', 1], ['A3', '2031-01-02', 'LA', 'Pickup', 'Bo', 'Counter', 'O1', 1],
    ['A4', '2031-01-02', 'LA', 'Stock', 'Lamp', 'Issue', 'O1', -1],
    ['B1', '2031-01-07', 'LA', 'Stock', 'Lamp', 'Return to quarantine · RMA-F1', 'O1', 1], ['B2', '2031-01-07', 'LA', 'Inspection', 'Ada', 'RMA-F1 · seal intact', 'O1', 0],
    ['B3', '2031-01-07', 'LA', 'Transfer', 'Lamp', 'Quarantine → pickup shelf · RMA-F1', 'O1', 1], ['B4', '2031-01-09', 'LA', 'Inspection', 'Light South', 'RMA-F9 · accepts defect', 'O9', 0],
    ['C1', '2031-01-07', 'LA', 'Credit note', 'Bo', 'CN-F1 · reverse F1', 'O1', -65], ['C2', '2031-01-08', 'LA', 'Refund', 'Bo', 'CN-F1 · card refund', 'O1', 65], ['C3', '2031-01-08', 'LA', 'Bank match', 'Bo', 'CN-F1 · card refund', 'O1', -65],
    ['C4', '2031-01-07', 'LA', 'Credit note', 'Light South', 'CN-F2 · F2', 'O1', -36], ['C5', '2031-01-09', 'LA', 'Refund', 'Light South', 'CN-F2 · SEPA refund', 'O1', 36], ['C6', '2031-01-09', 'LA', 'Bank match', 'Light South', 'CN-F2 · SEPA refund', 'O1', 36]]],
};
const plan = { id: 'LA', name: 'Lamps UAT', functions: ['featureCustomerQuotesTitle', 'featureSalesOrdersTitle'], outfit: { fromStock: { 'Desk lamp': 'Lamp' }, items: [{ name: 'Lamp' }], shelves: { quarantine: 'Quarantine', 'pickup shelf': 'Pickup shelf' } } };
const lines = file.Calendar[1].map(([id, date, business, kind, party, detail, link, qty]) => ({ id, date, business, kind, party, detail, link, qty }));
const the = (id) => ({ line: lines.find((one) => one.id === id), plan, all: lines });

/** Does [step] of [act] for the line [id] in a window whose page says [says] of what was done in it so far. */
async function doneBy(act, id, says, step = 'act') {
  const seen = [], kept = {};
  const app = new Proxy({ words: async () => says(seen), has: async (what) => says(seen).includes('button: ' + what), reaches: async () => true, sleep: async () => {}, layout: async () => ({ panes: [] }) }, {
    get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async (...what) => { seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' ')); })),
  });
  const context = {
    file, t: (key, values) => [key, ...Object.values(values ?? {})].join(' ').trim(),
    book: { of: () => ({ state: 'done', gave: { number: 'CN-2031-0001' } }), once: async (one, all) => { if (one === id) kept.gave = await all[step](); } },
  };
  await act(context, the(id), async () => ({ who: 'P1', step: (_, does) => does(app) }));
  return { seen, gave: kept.gave };
}

test('goods that come back wait for the day they left, and what is looked at or moved on waits for them', () => {
  const context = { file, book: { of: () => undefined } };
  assert.deepEqual(['B1', 'B2', 'B3', 'B4'].map((id) => wayOf(context, the(id))), [bringBack, readCondition, moveGoods, null], 'what the supplier looks at is not here');
  assert.deepEqual(['B1', 'B2', 'B3'].map((id) => needsOf(context, the(id))), [['A3'], ['B1'], ['B1']]);
  assert.equal(wayOf(context, { ...the('B1'), plan: { ...plan, outfit: { ...plan.outfit, shelves: {} } } }), null, 'the plan has no such place');
});

test('a lamp comes back on the movement by which it left, on its day, to its place and with its condition', async () => {
  const moves = (seen) => ['button: Lamp MAIN → Customer 2 Jan 2031 1 piece', 'button: Lamp MAIN → Customer 4 Jan 2031 1 piece', ...(seen.includes('tap stockReversalSubmit') ? ['stockReversalFully'] : [])];
  const { seen, gave } = await doneBy(bringBack, 'B1', moves);
  assert.deepEqual(gave, { to: 'MAIN-QUARANTINE', quantity: '1', condition: 'RMA-F1 · seal intact' });
  const at = (words) => seen.findIndex((one) => one.startsWith(words));
  assert.ok(at('tap 2 Jan 2031') < at('tap stockReversalCustomerOpen') && at('choose stockReversalBackTo QUARANTINE') > 0 && seen.includes('fill stockReversalCondition RMA-F1 · seal intact'), seen.join('\n'));
  assert.ok(at('tap stockReversalAgainNo') > 0 && at('tap stockReversalAgainNo') < at('tap stockReversalSubmit'));
  assert.equal((await doneBy(bringBack, 'B1', moves, 'look')).gave, null);
  assert.ok((await doneBy(bringBack, 'B1', () => [moves([])[0], 'stockReversalFully'], 'look')).gave, 'a run that was stopped finds it back');
  await assert.rejects(doneBy(bringBack, 'B1', () => []), /0 movements/);
});

test('a condition that no page shows is no failure of the step, and stays open with that reason', async () => {
  const row = 'button: Lamp Customer → MAIN-QUARANTINE 7 Jan 2031 1 piece';
  await assert.rejects(doneBy(readCondition, 'B2', () => [row]), (e) => /no page of the app shows it/.test(e.message) && !!explainedIn(e));
  assert.deepEqual((await doneBy(readCondition, 'B2', () => [row, 'Condition RMA-F1 · seal intact'])).gave, { condition: 'RMA-F1 · seal intact' });
});

test('the money of a credit note is matched with it on the bank: one that went out, and one that a supplier pays back', async () => {
  const context = { file, book: { of: () => undefined } };
  assert.deepEqual([wayOf(context, the('C3')), wayOf(context, the('C6'))], [matchNote, matchNote]);
  assert.deepEqual([needsOf(context, the('C3')), needsOf(context, the('C6'))], [['C2'], ['C5']]);
  const out = await doneBy(matchNote, 'C3', (seen) => ['CN-2031-0001 CN-F1 Bo -€65.00' + (seen.some((one) => one.startsWith('tap bankOutConfirmRefund')) ? ' settles CN-2031-0001' : '')]);
  assert.deepEqual(out.gave, { note: 'CN-2031-0001' });
  assert.ok(out.seen.includes('tap bankOutConfirmRefund €65.00 CN-2031-0001'), out.seen.join('\n'));
  const back = await doneBy(matchNote, 'C6', (seen) => ['CN-F2 Light South €36.00' + (seen.some((one) => one.startsWith('tap bankSupplierRefund')) ? ' settles CN-F2' : '')]);
  assert.ok(back.seen.includes('tap bankSupplierRefund Light South CN-F2'), back.seen.join('\n'));
  await assert.rejects(doneBy(matchNote, 'C6', () => ['CN-F2 Light South €36.00']), /does not say CN-F2/);
});
