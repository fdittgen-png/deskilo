// SPDX-License-Identifier: AGPL-3.0-or-later
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { billBottles, deliveriesOf, orderBottles, receiveBottles } from './cellar.mjs';
import { figuresOf } from './compare.mjs';
import { needsOf } from './needs.mjs';
import { closeDay, sellWeek } from './till.mjs';
import { basketOf, bottlesOf, weekDocOf, weekTakings } from './weektill.mjs';

const PLAN = { id: 'BA', outfit: { till: { name: 'Till 1', float: '100.00', item: 'Bread', price: '2.50' }, week: {
  goods: [{ name: 'Cider bottle', price: '10.00', buy: '4.00', alcohol: true }, { name: 'Juice bottle', price: '3.00', buy: '1.25' }],
  rest: [{ name: 'Cake', price: '5.00' }, { name: 'Tea', price: '1.00' }], rate: 'Reduced 10 %' } } };
const doc = (ID, EUR, Channel, Description = 'Drinks and desserts · ' + Channel, more = {}) => ({ ID, Issued: '2031-01-10', Seller: 'BA', Buyer: 'Walk-ins', Description, EUR, Channel, ...more });
const row = (ID, Date, Action, Party, Detail, Qty, Link = 'W1') => ({ ID, Date, Start: '', End: '', Space: 'BA', Action, Party, Detail, Link, Qty });
const tableOf = (records) => [Object.keys(records[0]), records.map((one) => Object.values(one))];
const FILE = {
  Documents: tableOf([doc('XF1', 38, 'card batch'), doc('XF2', 27, 'cash deposit'), doc('XF3', 20, 'voucher issuer'), doc('F9', 50, 'card batch', 'Lunch till · 20 covers'),
    { ID: 'XF7', Issued: '2031-01-05', Seller: 'Mill', Buyer: 'BA', Description: 'Drinks · 36 bottles', EUR: 78, Channel: 'SEPA' }]),
  Tickets: [['Receipt', 'Batch', 'Space', 'Date', 'Covers', 'EUR'], [['F9-01', 'F9', 'BA', '2031-01-10', 20, 50]]],
  Calendar: tableOf([row('P1', '2031-01-04', 'PO', 'Mill', 'Cider 12 · juice bottles 24', 36, 'D1'), row('S1', '2031-01-05', 'Stock', 'Cider bottle', 'Receipt', 11, 'D1'), row('S2', '2031-01-05', 'Stock', 'Juice bottle', 'Receipt', 24, 'D1'),
    row('B1', '2031-01-05', 'Document', 'Mill', 'XF7 · Drinks · 36 bottles', 78, 'D1'),
    row('I1', '2031-01-10', 'Stock', 'Cider bottle', 'Issue · week', -3), row('I2', '2031-01-10', 'Stock', 'Juice bottle', 'Issue · week', -4), row('C1', '2031-01-10', 'Cash count', 'Walk-ins', 'Drinks till · Week to 10 January · cash 27 · vouchers 20 · card 38', 85),
    row('T1', '2031-01-10', 'Document', 'Walk-ins', 'F9 · Lunch till · 20 covers', 50, 'L1'), row('D1', '2031-01-10', 'Document', 'Walk-ins', 'XF1 · Drinks and desserts · card batch', 38), row('D2', '2031-01-10', 'Document', 'Walk-ins', 'XF2 · Drinks and desserts · cash takings', 27),
    row('D3', '2031-01-10', 'Document', 'Walk-ins', 'XF3 · Drinks and desserts · meal vouchers', 20), row('M1', '2031-01-12', 'Settlement', 'Walk-ins', 'XF2 · cash deposit', 27)]),
  People: [['ID', 'Name'], []], Workspaces: [['ID', 'Business'], [['BA', 'Baker UAT']]], Time: [['Entry', 'Basis'], []],
};
const lineOf = (id) => {
  const [columns, rows] = FILE.Calendar, r = Object.fromEntries(columns.map((c, i) => [c, rows.find(([ID]) => ID === id)[i]]));
  return { id, date: r.Date, business: 'BA', kind: r.Action, party: r.Party, detail: r.Detail, link: r.Link, qty: r.Qty, as: id === 'T1' ? 'figure' : 'step' };
};
const ALL = FILE.Calendar[1].map(([id]) => lineOf(id)).filter((l) => l.date === '2031-01-10');
const the = (id) => ({ line: lineOf(id), plan: PLAN, all: ALL });

/** A page that writes down what is done on it; [words] is what it says. */
const pageOf = (seen, words = [], has = () => false) => new Proxy({
  words: async () => words, has: async (what) => has(what), reaches: async () => true, press: async (key) => seen.push(key),
  tap: async (what, { nth } = {}) => seen.push('tap ' + what + (nth === undefined ? '' : ' #' + nth)), choose: async (field, what) => seen.push(field + ': ' + what),
  fill: async (field, what, { nth } = {}) => seen.push(field + ' = ' + what + (nth > 0 ? ' #' + nth : '')), set: async () => {},
}, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
const t = (key, values) => (values ? key + ' ' + Object.values(values).join(' ') : key);

test('the bottles of a week go with the money that may pay them, and the rest fills each amount up', () => {
  const baskets = ['XF1', 'XF2', 'XF3'].map((id) => basketOf(FILE, PLAN, weekDocOf(FILE, { line: { detail: id + ' · card' }, plan: PLAN })).map(({ name, quantity }) => quantity + ' ' + name).join(', '));
  assert.deepEqual(baskets, ['3 Cider bottle, 1 Cake, 3 Tea', '5 Cake, 2 Tea', '4 Juice bottle, 1 Cake, 3 Tea']);
  assert.throws(() => basketOf(FILE, PLAN, doc('XF1', 20, 'card batch')), /do not make 20/);
  assert.deepEqual(weekTakings(FILE, PLAN, '2031-01-10'), { cash: 2700, all: 8500 });
  assert.deepEqual(weekTakings(FILE, { id: 'BA', outfit: {} }, '2031-01-10'), { cash: 0, all: 0 }, 'a business without such a week sells nothing of it');
});

test('a day is closed after everything that its till sold, and its money comes after that', () => {
  const needs = (id) => needsOf({ file: FILE, book: { of: () => undefined } }, the(id)).sort();
  assert.deepEqual(needs('T1'), ['D1', 'D2', 'D3']);
  assert.deepEqual(needs('C1'), ['D1', 'D2', 'D3', 'T1']);
  assert.deepEqual(needs('I1'), ['D1', 'D2', 'D3'], 'what left the cellar is read when it is sold');
  assert.deepEqual(needs('M1'), ['C1', 'D2']);
  assert.deepEqual([needs('S2'), needs('B1')], [['P1'], ['P1', 'S1', 'S2']]);
});

test('what the till sold is no invoice, and nobody owes it', () => {
  const euro = { ...FILE, Documents: [[...FILE.Documents[0], 'CCY'], FILE.Documents[1].map((one) => [...one, 'EUR'])] };
  const figures = (gave) => figuresOf(euro, { of: (id) => (['D1', 'D2', 'D3', 'M1'].includes(id) ? { state: 'done', gave } : undefined) }, 'BA', '2031-01-12');
  assert.deepEqual([figures({ receipt: 'R-1' }).invoiced, figures({ receipt: 'R-1' }).owed, figures({ receipt: 'R-1' }).received], [0, 0, 0]);
  assert.equal(figures({ number: 'INV-1' }).invoiced, 8500);
});

test('each of these lines has its way', () => {
  const context = { file: FILE, book: { of: (id) => (id === 'D2' ? { state: 'done' } : undefined) } };
  assert.deepEqual(['P1', 'S1', 'B1', 'D1', 'C1'].map((id) => wayOf(context, the(id))), [orderBottles, receiveBottles, billBottles, sellWeek, closeDay]);
  assert.equal(wayOf(context, { ...the('D1'), plan: { id: 'BA', outfit: {} } }), null);
});

test('cash is taken to the amount, and goes to the bank when the drawer is counted', async () => {
  const seen = [], says = ['tillReceiptNumber R-7 x', 'Juice €3.00', 'Cake €5.00', 'Tea €1.00', 'the day €135.00'], owner = { step: (_, act) => act(pageOf(seen, says)) };
  const book = { of: () => ({ paying: true }), write: () => {}, once: async (_, { act }) => act() };
  await sellWeek({ file: FILE, t, book, fault: () => {} }, the('D2'), async () => owner);
  assert.ok(seen.includes('vatServiceRate: Reduced 10 %'), 'the juice and the cake have their rate');
  assert.deepEqual(seen.filter((one) => /stockCounts(Item|Place)|Counted/.test(one)), ['stockCountsItem: Cake', 'stockCountsPlace: MAIN', 'stockCycleLineCounted = 5', 'stockCountsItem: Tea',
    'stockCountsPlace: MAIN', 'stockCycleLineCounted = 2'], 'the kitchen made them first');
  assert.deepEqual(seen.slice(-12), ['tap Cake #0', 'tap Cake\n1  #0', 'Backspace', '5', 'Enter', 'tap Tea #0', 'tap Tea\n1  #0', 'Backspace', '2', 'Enter', 'tap tillPayCash', 'tap tillCashExactAmount €27.00']);
  seen.length = 0;
  const closing = { file: FILE, t, book, fault: () => {} };
  await closeDay(closing, the('T1'), async () => owner);
  assert.ok(seen.includes('tillDrawerCounted = 127.00') && seen.includes('tillDrawerBanked = 27.00'), 'the float stays');
  await closeDay(closing, the('C1'), async () => owner); // the day says its tables too: 50.00 and 85.00
});

test('an order holds each thing on a line, and what the scenario brings less of is refused', async () => {
  assert.deepEqual(bottlesOf(FILE, the('S1')), { order: 'P1', supplier: 'Mill', goods: [{ item: 'Cider bottle', quantity: '12', price: '4.00' }, { item: 'Juice bottle', quantity: '24', price: '1.25' }] });
  assert.equal(bottlesOf(FILE, { line: { link: 'L1', date: '2031-01-10' }, plan: PLAN }), undefined);
  assert.deepEqual(deliveriesOf(FILE, the('B1')).map(({ ID }) => ID), ['S1', 'S2']);
  const seen = [], owner = { step: (_, act) => act(pageOf(seen, ['PO-2031-0001'])) };
  const context = { file: FILE, t, book: { of: () => ({ gave: { number: 'PO-2031-0001' } }), once: async (_, { act }) => act() } };
  await orderBottles(context, the('P1'), async () => owner);
  assert.deepEqual(seen.filter((one) => /Item|Quantity|Vat|Price|AddLine/.test(one)), ['purchaseOrderItem: Cider bottle', 'purchasesQuantity = 12', 'purchaseOrderSummaryVat: Taux normal 20 %', 'purchaseOrderColumnPriceWithTax = 4.00',
    'tap purchaseOrderAddLine', 'purchaseOrderItem: Juice bottle', 'purchasesQuantity = 24', 'purchaseOrderSummaryVat: Reduced 10 %', 'purchaseOrderColumnPriceWithTax = 1.25']);
  seen.length = 0;
  await receiveBottles(context, the('S1'), async () => owner);
  assert.deepEqual(seen.filter((one) => /Arrived|Reject|Different|Submit/.test(one)), ['tap purchaseOrderReceiveDifferent', 'purchaseOrderReceiveArrived = 12', 'purchaseOrderReceiveRejected = 1', 'purchaseOrderReceiveRejectionReason = Broken',
    'purchaseOrderReceiveArrived = 24 #1', 'tap purchaseOrderReceiveSubmit']);
});
