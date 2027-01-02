// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods that leave the stock with an invoice of their own: who sells them, what is typed, and what the stock waits for.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { deliver } from './deliveries.mjs';
import { needsOf } from './needs.mjs';
import { nameGoods, sendQuote } from './quotes.mjs';
import { checkStock } from './stock.mjs';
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
  assert.equal(seen.at(-1), 'press Escape', 'the sheet of the invoice would hide the menu from the next step');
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

/** The shop has a lamp fetched at its counter, which lies on its shelf, and one that its supplier sends to the customer. */
const shop = {
  ...file,
  Workspaces: [['ID', 'Business', 'Area'], [['LA', 'Lamps UAT', 'Small Town · 10000']]], Roles: [['Space', 'Person', 'Role'], [['LA', 'Ada Low', 'Owner']]], Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Due', 'Link'], []],
  Calendar: [['ID', 'Date', 'Start', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'], [
    ['Q1', '2031-01-02', '09:00', 'LA', 'Quote', 'Bo', 'Desk lamp', 'O1', 65], ['Q2', '2031-01-02', '09:10', 'LA', 'Sales order', 'Bo', 'Collect', 'O1', 1],
    ['Q3', '2031-01-02', '16:00', 'LA', 'Stock', 'Lamp', 'Issue', 'O1', -1], ['Q4', '2031-01-02', '16:00', 'LA', 'Pickup', 'Bo', 'Counter', 'O1', 1],
    ['Q5', '2031-01-02', '09:00', 'LA', 'Quote', 'Cy', 'Desk lamp', 'O2', 65], ['Q6', '2031-01-02', '09:10', 'LA', 'Sales order', 'Cy', 'Direct', 'O2', 1], ['Q7', '2031-01-04', '11:00', 'LA', 'Delivery', 'Cy', 'Carrier', 'O2', 1]]],
};
const lamps = { ...plan, id: 'LA', name: 'Lamps UAT', functions: ['featureCustomerQuotesTitle', 'featureSalesOrdersTitle'], outfit: { identity: {}, fromStock: { 'Desk lamp': 'Lamp' } } };
const shopLines = shop.Calendar[1].map(([id, date, start, business, kind, party, detail, link, qty]) => ({ id, date, start, business, kind, party, detail, link, qty }));
const shopLine = (id) => shopLines.find((one) => one.id === id);

test('a confirmed order that was written in words gets its item by a revision over the same amount, once', async () => {
  const done = new Map([['Q2', { state: 'done', gave: { number: 'SO-1' } }]]);
  const book = { entries: done, of: (id) => done.get(id), once: async (id, { look, act }) => { if (id in book.kept) return; book.kept[id] = await look() ?? await act(); }, kept: {} };
  const context = { file: shop, t: (key) => key, book }, seen = [];
  let revised = false, begun = false;
  const page = { words: async () => ['Order SO-1', 'Total', '€65.00', ...(revised ? ['button: goodsDeliverAction · 1 of 1 left'] : [])],
    has: async () => false, reaches: async (words) => (words === 'salesGoOnEditing' ? begun : words !== 'standaloneInvoiceLineGoods' || seen.includes('tap lineMore')), sleep: async () => {} };
  const app = new Proxy(page, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async (...what) => { seen.push([name, ...what.filter((one) => typeof one === 'string')].join(' ')); if (what[0] === 'orderConfirm') revised = true; })) });
  const asOwner = async () => ({ step: (_, act) => act(app) }), the = { line: shopLine('Q4'), plan: lamps, order: 'Q2' };
  await nameGoods(context, the, asOwner);
  assert.ok(seen.indexOf('tap quoteAmend') < seen.indexOf('choose standaloneInvoiceLineGoods Lamp') && seen.indexOf('fill standaloneInvoiceLinePrice 65.00') < seen.indexOf('tap orderConfirm'), seen.join('\n'));
  assert.ok(seen.includes('tap lineMore'), 'a line that is filled folds what it is sold from');
  assert.deepEqual(book.kept['Q2/goods'], { goods: 'Lamp' });
  delete book.kept['Q2/goods'], seen.length = 0;
  await nameGoods(context, the, asOwner); // the book lost it: the page has it
  assert.ok(!seen.includes('tap quoteAmend'));
  delete book.kept['Q2/goods'], revised = false, begun = true;
  await nameGoods(context, the, asOwner); // a run was stopped in the editor
  assert.ok(seen.includes('tap salesGoOnEditing') && !seen.includes('tap quoteAmend'));
  done.set('Q1', { gave: { number: 'QU-1', goods: 'Lamp' } }), seen.length = 0;
  delete book.kept['Q2/goods'];
  await nameGoods(context, the, asOwner);
  assert.deepEqual(seen, [], 'the quote had the item from the beginning');
});

test('what a customer fetches is on the quote as an item of the stock, and leaves with the pickup of the order', async () => {
  const book = { entries: new Map(), of: () => ({ gave: { number: 'SO-1', goods: 'Lamp' } }), once: (_, { act }) => act() }, context = { file: shop, t: (key) => key, book };
  const the = (id) => ({ line: shopLine(id), plan: lamps, all: shopLines });
  assert.equal(wayOf(context, the('Q4')), deliver);
  assert.equal(wayOf(context, the('Q3')), checkStock);
  assert.deepEqual([needsOf(context, the('Q3')), needsOf(context, the('Q4'))], [['Q4'], ['Q2']]);
  assert.equal(wayOf(context, the('Q7')), null, 'what the supplier sends to the customer himself never lies in the stock');
  const seen = [];
  let gone = false, looks = 0; // the page shows the button at once, and lets it be pressed a moment later
  const draft = () => !seen.includes('tap orderConfirm'); // a slow page left the order a draft, which offers no delivery
  const app = windowOf(seen, () => (draft() ? ['button: orderConfirm'] : gone ? ['goodsDeliveredTitle · not invoiced'] : ['button: goodsDeliverAction · 1 of 1 left' + (looks++ > 4 ? '' : ' (switched off)')]), () => { gone = seen.at(-1) === 'tap goodsDeliverAction'; });
  await deliver(context, the('Q4'), async () => ({ step: (_, act) => act(app) }));
  assert.ok(seen.indexOf('tap SO-1') < seen.indexOf('fill goodsDeliverQuantity 1'), seen.join('\n'));
  assert.ok(seen.includes('tap goodsDeliverAction · 1 of 1 left'), seen.join('\n'));
  for (const [id, goods] of [['Q1', 'Lamp'], ['Q5', undefined]]) {
    const typed = [], page = windowOf(typed, () => ['Quote QU-2031-0001', 'Total', '€65.00']);
    await sendQuote(context, the(id), async () => ({ step: (_, act) => act(page) })).catch(() => {}); // what the page answers is another test's
    assert.equal(typed.includes('choose standaloneInvoiceLineGoods ' + goods), !!goods, typed.join('\n'));
    assert.equal(typed.some((one) => one.startsWith('choose standaloneInvoiceLineUnit')), !goods);
  }
});

test('the invoice for the pieces that an order sells from the stock has a way, one for another number of them has none', () => {
  const file = {
    Documents: [['ID', 'Seller', 'Buyer', 'EUR', 'CCY', 'Description'], [['F1', 'BA', 'Ada', 540, 'EUR', '2 lamps'], ['F2', 'BA', 'Ada', 540, 'EUR', '3 lamps']]],
    Calendar: [['ID', 'Space', 'Link', 'Action', 'Party', 'Detail', 'Qty'], [['E1', 'BA', 'L1', 'Quote', 'Ada', 'Lamps for the hall', 540], ['E2', 'BA', 'L1', 'Sales order', 'Ada', 'Approved', 2],
      ['E3', 'BA', 'L1', 'Stock', 'Lamp', 'Issue', -2], ['E4', 'BA', 'L1', 'Delivery', 'Ada', 'Lamp', 2]]],
  };
  const plan = { id: 'BA', outfit: { fromStock: { 'Lamps for the hall': 'Lamp' } } };
  const bill = (doc, of = plan) => wayOf({ file }, { line: { id: 'E5', kind: 'Document', business: 'BA', link: 'L1', party: 'Ada', detail: doc + ' · lamps', qty: '540' }, plan: of });
  assert.equal(bill('F1'), invoice);
  assert.equal(bill('F2'), null);
  assert.equal(bill('F1', { id: 'BA', outfit: {} }), null, 'the plan names no goods behind the words');
});
