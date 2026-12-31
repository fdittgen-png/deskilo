// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice of an order: from which day it is made on the page of the order, what it waits for, and what is read of it.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { needsOf } from './needs.mjs';
import { invoiceOrder, orderBilledBy } from './orderbills.mjs';
import { invoice } from './trade.mjs';

/** A shop sells a lamp by quote and order, and an office hours up to a cap. */
const file = {
  Documents: [['ID', 'Seller', 'Buyer', 'EUR', 'CCY', 'Description'], [['F1', 'BA', 'Ada', 65, 'EUR', 'Lamp'], ['F2', 'BA', 'Ada', 60, 'EUR', 'Lamp'], ['F3', 'BA', 'Ada', 65, 'EUR', 'Lamp'], ['F4', 'MI', 'BA', 65, 'EUR', 'Lamp']]],
  Calendar: [['ID', 'Date', 'Space', 'Link', 'Action', 'Party', 'Detail', 'Qty'], [
    ['E1', '2031-02-01', 'BA', 'L1', 'Quote', 'Ada', 'Desk lamp', 65], ['E2', '2031-02-01', 'BA', 'L1', 'Sales order', 'Ada', 'Direct', 1],
    ['E3', '2031-02-01', 'BA', 'L2', 'Quote', 'Ada', 'Hall · hourly cap 10 h', 65], ['E4', '2031-02-01', 'BA', 'L2', 'Sales order', 'Ada', 'Approved', 0]]],
};
const plan = { id: 'BA', outfit: { rules: { invoicesOrdersFrom: '2031-02-01' } } };
const line = (doc, more) => ({ id: 'E5', kind: 'Document', business: 'BA', date: '2031-02-01', link: 'L1', party: 'Ada', detail: doc + ' · Lamp', qty: '65', ...more });

test('a document over the whole amount of an order is the invoice of that order, from the day that the plan names', () => {
  const way = (the, of = plan) => wayOf({ file }, { line: the, plan: of });
  assert.equal(way(line('F1')), invoiceOrder);
  assert.equal(way(line('F1', { date: '2031-01-31' })), invoice, 'what is older stays an invoice beside its order');
  assert.equal(way(line('F1'), { id: 'BA', outfit: {} }), invoice, 'a plan that names no day');
  assert.equal(way(line('F2')), invoice, 'another amount than the order');
  assert.equal(way(line('F1', { link: 'L3' })), invoice, 'no order at all');
  assert.equal(orderBilledBy(file, { line: line('F3', { link: 'L2' }), plan }), undefined, 'hours are billed from their project');
  assert.equal(orderBilledBy(file, { line: line('F4'), plan }), undefined, 'the bill of a supplier');
});

test('the invoice of an order waits for the order', () => {
  assert.deepEqual(needsOf({ file }, { line: line('F1'), plan, all: [] }), ['E2']);
  assert.deepEqual(needsOf({ file }, { line: line('F1', { date: '2031-01-31' }), plan, all: [] }), []);
});

/** Lives the line over a page that has an [invoiced] order or not, whose invoice says [cents]; answers what was tapped and what the book keeps. */
async function bill({ invoiced, cents = 6500, known = false }) {
  const taps = [], kept = {};
  let there = invoiced;
  const app = {
    tap: async (words) => { taps.push(words); if (words === 'quoteConvertIssue') there = true; },
    words: async () => ['button: ' + (there ? 'quoteConvertOpenInvoice' : 'orderInvoice'), 'billInvoiceCard INV-2031-0007'],
    idle: async () => {}, sleep: async () => {}, see: async () => {}, has: async () => true, reaches: async () => true, amount: async () => cents,
  };
  const t = (key, values) => (key === 'invoicePageOpenOf' ? 'open of {total}' : key + (values?.number === '' ? ' ' : ''));
  const book = {
    of: (id) => (id === 'E2' ? { state: 'done', gave: { number: 'ORD-2031-0001' } } : kept[id]),
    once: async (id, { look, act }) => { kept[id] = { state: 'done', gave: (known ? await look() : null) ?? await act() }; },
  };
  await invoiceOrder({ book, t, file }, { line: line('F1'), plan }, async () => ({ step: (_, act) => act(app) }));
  return { taps, gave: kept.E5.gave };
}

test('the order is invoiced on its own page, and the book keeps the number of the invoice', async () => {
  const { taps, gave } = await bill({ invoiced: false });
  assert.deepEqual(gave, { number: 'INV-2031-0007', order: 'ORD-2031-0001' });
  assert.deepEqual(taps.slice(-5), ['ORD-2031-0001', 'orderInvoice', 'quoteConvertCheck', 'quoteConvertIssue', 'quoteConvertOpenInvoice']);
});

test('an order that a stopped run invoiced is found and not invoiced again, and one that is invoiced unknown to the book is refused', async () => {
  const { taps, gave } = await bill({ invoiced: true, known: true });
  assert.equal(gave.number, 'INV-2031-0007');
  assert.ok(!taps.includes('quoteConvertIssue'));
  await assert.rejects(bill({ invoiced: true }), /is invoiced already/);
});

test('an invoice over another amount than the scenario ends the run', async () => {
  await assert.rejects(bill({ invoiced: false, cents: 7800 }), /says 78 with VAT, the scenario 65/);
});
