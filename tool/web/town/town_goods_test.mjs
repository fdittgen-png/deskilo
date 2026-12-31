// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods that leave the stock with an invoice of their own: who sells them, what is typed, and what the stock waits for.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { deliver } from './deliveries.mjs';
import { needsOf } from './needs.mjs';
import { fromStock, invoice } from './trade.mjs';

/** The bakery sells three rolls at its till and brings two to the mill, which gets an invoice for them. */
const file = {
  People: [['ID', 'Name'], [['P1', 'Ada Low']]], Roles: [['Space', 'Person', 'Role'], [['BA', 'Ada Low', 'Owner']]],
  Workspaces: [['ID', 'Business', 'Area'], [['BA', 'Baker UAT', 'Small Town · 10000'], ['MI', 'Mill UAT', 'Small Town · 10000']]],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Due', 'Link'], [
    ['F1', 'BA', 'MI', 'Lunch × 2', 5, 'EUR', '2031-01-09', 'L1'], ['F2', 'BA', 'MI', 'Lunch × 3', 10, 'EUR', '', 'L2'], ['F3', 'MI', 'BA', 'Lunch × 2', 5, 'EUR', '', 'L3']]],
  Tickets: [['Date', 'Space', 'Receipt', 'Covers', 'EUR'], [['2031-01-02', 'BA', 'F9-01', 3, 9]]],
  Calendar: [['ID', 'Date', 'Start', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'], [
    ['E1', '2031-01-02', '19:50', 'BA', 'Document', 'MI', 'F1 · Lunch × 2', 'L1', 5], ['E2', '2031-01-02', '12:15', 'BA', 'Delivery', 'MI', 'By hand', 'L1', 2]]],
};
const plan = { id: 'BA', country: 'countryNameFR', name: 'Baker UAT', owner: { id: 'P1', name: 'Ada Low' }, outfit: { identity: { vatId: 'FR1' }, fromStock: { Lunch: 'Roll' }, till: { name: 'Till 1', float: '10.00', item: 'Roll', price: '3.00' } } };
const line = (detail, more) => ({ id: 'E1', kind: 'Document', business: 'BA', date: '2031-01-02', party: 'MI', detail, link: 'L1', qty: 5, ...more });

test('an invoice takes from the stock what the plan says of its words, at the price of one piece', () => {
  assert.deepEqual(fromStock(file, { line: line('F1 · Lunch × 2'), plan }), { item: 'Roll', quantity: '2', price: '2.50' });
  assert.equal(fromStock(file, { line: line('F2 · Lunch × 3'), plan }), undefined, 'no price is made up: 3.3333');
  assert.equal(fromStock(file, { line: line('F3 · Lunch × 2'), plan }), undefined, 'a bill of a supplier sells nothing');
  assert.equal(fromStock(file, { line: line('F1 · Lunch × 2'), plan: { ...plan, outfit: {} } }), undefined);
  assert.equal(wayOf({ file }, { line: line('F1 · Lunch × 2'), plan }), invoice);
  assert.equal(wayOf({ file }, { line: line('F2 · Lunch × 3'), plan }), null);
});

/** What the bakery brings to the mill. */
const brought = (more) => ({ id: 'E2', kind: 'Delivery', business: 'BA', date: '2031-01-02', party: 'MI', detail: 'By hand', link: 'L1', qty: 2, ...more });

test('the stock of the day waits for the till and for the delivery, and the delivery for its invoice', () => {
  const issue = { id: 'E3', kind: 'Stock', business: 'BA', date: '2031-01-02', party: 'Roll', detail: 'Issue', link: 'D1', qty: -5 };
  const all = [issue, { ...line('F9-01 · card'), id: 'U1', kind: 'Receipt', party: 'Table 1', link: 'D1' }, line('F1 · Lunch × 2'), brought()];
  const context = { file, book: { of: () => undefined } };
  assert.deepEqual(needsOf(context, { line: issue, plan, all }), ['U1', 'E2']);
  assert.deepEqual(needsOf(context, { line: brought(), plan, all }), ['E1']);
});

/** A window that shows [words] and writes down in [seen] what is done in it; a done delivery is told by [then]. */
const windowOf = (seen, words, then = () => {}) => new Proxy({ words: async () => words(), has: async (one) => words().some((w) => w.includes(one)), amount: async () => 500 }, {
  get: (known, name) => (name === 'then' ? undefined : known[name] ?? (async (...what) => { seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' ')); then(seen); })),
});

test('goods brought to a customer leave from the page of their invoice, and never twice', async () => {
  assert.equal(wayOf({ file }, { line: brought(), plan }), deliver);
  assert.equal(wayOf({ file }, { line: brought({ link: 'L9' }), plan }), null, 'nothing of the stock is sold with it');
  assert.equal(wayOf({ file }, { line: brought({ qty: 3 }), plan }), null, 'the invoice sells another number');
  const seen = [];
  let gone = false;
  const app = windowOf(seen, () => (gone ? ['Invoice INV-2031-0001', 'goodsDeliveredTitle'] : ['Invoice INV-2031-0001', 'goodsToDeliverTitle', 'button: goodsDeliverAction']), () => { gone = seen.filter((one) => one === 'tap goodsDeliverAction').length === 2; });
  let way = 'act';
  const context = { file, t: (key, values) => (key === 'billInvoiceCard' ? 'Invoice ' + values.number : key), book: { of: () => ({ gave: { number: 'INV-2031-0001' } }), once: (_, acts) => acts[way]() } };
  const asOwner = async () => ({ step: (_, act) => act(app) });
  assert.deepEqual(await deliver(context, { line: brought(), plan }, asOwner), undefined);
  assert.ok(seen.indexOf('tap INV-2031-0001') < seen.indexOf('tap goodsDeliverAction'));
  assert.ok(seen.includes('fill goodsDeliverQuantity 2'), seen.join('\n'));
  await assert.rejects(deliver(context, { line: brought(), plan }, asOwner), /are gone already/);
  way = 'look';
  await deliver(context, { line: brought(), plan }, asOwner); // a run that was stopped finds them gone, and does nothing
  assert.equal(seen.filter((one) => one === 'tap goodsDeliverAction').length, 2);
});

test('the invoice names the item, its number and the price of one, and leaves the unit to the item', async () => {
  const seen = [], words = ['Invoice INV-2031-0001', '€5.00'];
  const app = new Proxy({ words: async () => words, has: async () => false, amount: async () => 500 }, {
    get: (known, name) => (name === 'then' ? undefined : known[name] ?? (async (...what) => { seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' ')); })),
  });
  const person = { place: 'business', inside: 'Baker UAT', who: 'P1', step: (_, act) => act(app) };
  const context = {
    file, book: { entries: new Map(), of: () => undefined, once: (_, { act }) => act() }, t: (key, values) => (key === 'billInvoiceCard' ? 'Invoice ' + values.number : key),
    windows: { only: async () => {}, of: async () => person, server: async () => 'http://127.0.0.1:1' },
  };
  await invoice(context, { line: line('F1 · Lunch × 2'), plan });
  const at = (words) => seen.indexOf(words);
  assert.ok(at('choose standaloneInvoiceLineGoods Roll') >= 0, seen.join('\n'));
  assert.ok(at('choose standaloneInvoiceLineGoods Roll') < at('fill standaloneInvoiceLinePrice 2.50'), 'the item would bring its own price');
  assert.ok(at('fill standaloneInvoiceLineQuantity 2') > 0);
  assert.ok(!seen.some((one) => one.startsWith('choose standaloneInvoiceLineUnit')));
  assert.ok(at('fill personalInfoPostalCode 10000') > 0 && at('fill personalInfoPostalCode 10000') < at('choose standaloneInvoiceLineGoods Roll'), 'goods go nowhere without a country');
  assert.match(seen.join(), /press Tab,tap countryNameFR · FR,tap commonSave/);
});
