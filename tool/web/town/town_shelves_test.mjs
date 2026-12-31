// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of the goods: what is moved, thrown away and counted, and that the page has to show it. The page is a
// stand-in that keeps what lies at each place.
import assert from 'node:assert/strict';
import test from 'node:test';
import { wayOf } from './acts.mjs';
import { codeOfPlace, countGoods, discard, heldAt, makeShelves, moveGoods, routeOf, went } from './shelves.mjs';
import { Difference, stopIn } from './stops.mjs';
import { order } from './trade.mjs';

const plan = { id: 'BA', name: 'Baker UAT', owner: { id: 'P1' }, outfit: { items: [{ name: 'Cola', price: '2.00' }], shelves: { bar: 'Bar', 'back room': 'Back room' } } };
const line = (id, kind, detail, qty) => ({ id, kind, business: 'BA', date: '2031-01-31', party: 'Cola', detail, qty, link: 'Cola01' });
const move = line('T1', 'Transfer', 'Store → bar · internal only', 3);
const waste = line('W1', 'Stock', 'Damaged can · discard', -1);
const count = line('C1', 'Count', 'Physical count · variance zero', 8);

/** A stock with [held] by place; [deaf] is a page that takes what is typed and changes nothing, [closed] one that says why. */
function stock(held, { deaf = false, closed = false } = {}) {
  const typed = {}, counts = [], known = new Map(), page = { closed };
  let refused = [];
  const app = new Proxy({
    words: async () => refused.concat(Object.entries(held).map(([place, quantity]) => 'row: Cola ' + place + ' ' + quantity + ' pcs')),
    has: async (words) => words === 'stockCountsApply',
    fill: async (label, value) => { typed[label] = value; }, choose: async (label, value) => { typed[label] = value; },
    tap: async (words) => {
      const quantity = Number(typed.purchasesQuantity);
      if (/Submit$/.test(words)) refused = page.closed ? ['refusalBooksClosedPeriodDated'] : [];
      if (refused.length) return;
      if (words === 'stockCountsSubmit') counts.push(typed.stockCountsPlace + ' ' + typed.stockCycleLineCounted);
      if (deaf) return;
      if (words === 'stockMoveSubmit') { held[typed.stockMoveFrom] -= quantity; held[typed.stockTransferReceiveTo] = (held[typed.stockTransferReceiveTo] ?? 0) + quantity; }
      if (words === 'stockTakeOutSubmit') held[typed.stockMoveFrom] -= quantity;
    },
  }, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
  const book = { of: (id) => known.get(id), write: (id, entry) => known.set(id, { ...known.get(id), ...entry }),
    once: async (id, { look, act }) => { const gave = (known.has(id) && await look(known.get(id))) || await act(); book.write(id, { state: 'done', gave }); } };
  const file = { Calendar: [['ID', 'Date', 'Space', 'Action', 'Party', 'Detail', 'Qty'], []] };
  return { page, typed, counts, held, book, context: { book, file, t: (key) => key }, asOwner: async () => ({ step: (_, act) => act(app) }) };
}

test('goods go to the place that the plan has for the word of the scenario, and any other word is the main store', async () => {
  assert.deepEqual(routeOf(plan, move), { from: 'MAIN', to: 'MAIN-BAR' });
  assert.deepEqual(routeOf(plan, line('T2', 'Transfer', 'Back room → bar', 1)), { from: 'MAIN-BACK', to: 'MAIN-BAR' });
  assert.equal(wayOf({}, { line: line('T3', 'Transfer', 'Store → attic', 1), plan }), null, 'the plan has no attic');
  assert.equal(wayOf({}, { line: move, plan }), moveGoods);
  const { context, asOwner, held } = stock({ MAIN: 9 });
  await moveGoods(context, { line: move, plan }, asOwner);
  assert.deepEqual(held, { MAIN: 6, 'MAIN-BAR': 3 });
});

test('a move that the page does not show, or that the store cannot give, is no move', async () => {
  const deaf = stock({ MAIN: 9 }, { deaf: true });
  await assert.rejects(moveGoods(deaf.context, { line: move, plan }, deaf.asOwner), /MAIN-BAR does not hold 3 more/);
  const empty = stock({ MAIN: 2 });
  await assert.rejects(moveGoods(empty.context, { line: move, plan }, empty.asOwner), /MAIN holds 2 "Cola" and not 3/);
  assert.deepEqual(empty.held, { MAIN: 2 });
});

test('a move into a closed month is refused with the words of the app, and is made once when the month is open', async () => {
  const { page, context, asOwner, held, book } = stock({ MAIN: 9 }, { closed: true });
  await assert.rejects(moveGoods(context, { line: move, plan }, asOwner), /refusalBooksClosedPeriodDated/);
  assert.deepEqual([held, book.of('T1').before], [{ MAIN: 9 }, 0]);
  page.closed = false;
  await moveGoods(context, { line: move, plan }, asOwner);
  assert.deepEqual(held, { MAIN: 6, 'MAIN-BAR': 3 });
  book.write('T1', { state: 'failed' }); // the step broke off after the goods had gone
  await moveGoods(context, { line: move, plan }, asOwner);
  assert.deepEqual(held, { MAIN: 6, 'MAIN-BAR': 3 }, 'they do not go twice');
  assert.throws(() => went(move, { before: 0 }, 2, 3), /not known/);
  assert.throws(() => went(move, {}, 4, 3), /not known/);
  assert.equal(went(waste, { before: 9 }, 8, -1), true);
});

test('what is thrown away leaves the stock as a loss with its cause', async () => {
  const { context, asOwner, held, typed } = stock({ MAIN: 9 });
  assert.equal(wayOf({ file: {} }, { line: waste, plan: { outfit: {} }, all: [] }), discard);
  await discard(context, { line: waste, plan }, asOwner);
  assert.equal(held.MAIN, 8);
  assert.deepEqual([typed.stockLossCauseLabel, typed.stockLossNoteLabel], ['stockLossCauseDamaged', 'Damaged can · discard']);
});

test('the count goes over every place, and another number in all than the scenario has is a difference', async () => {
  const { context, asOwner, counts, book } = stock({ MAIN: 5, 'MAIN-BAR': 3 });
  assert.equal(wayOf({}, { line: count, plan }), countGoods);
  await countGoods(context, { line: count, plan }, asOwner);
  assert.deepEqual(counts, ['MAIN 5', 'BAR 3']);
  assert.deepEqual(book.of('C1').gave, { compared: { held: 8 } });
  const other = stock({ MAIN: 5 });
  await assert.rejects(countGoods(other.context, { line: count, plan }, other.asOwner), (e) => stopIn(e) instanceof Difference);
  assert.deepEqual(other.counts, [], 'nothing is counted right that is wrong');
  const none = stock({});
  await countGoods(none.context, { line: { ...count, qty: 0 }, plan }, none.asOwner);
  assert.deepEqual(none.counts, ['MAIN 0']);
});

test('a place is read by its whole address, and each is made once inside the main store', async () => {
  assert.deepEqual([...heldAt(['button: Cola MAIN-BAR · Lot 3 pieces', 'button: Cola MAIN · Lot 5 pieces', 'button: Tea MAIN · Lot 7 pieces'], 'Cola')], [['MAIN-BAR', 3], ['MAIN', 5]]);
  assert.deepEqual([...heldAt(['button: Cola MAIN-BAR · Lot 1 piece', 'button: Cola MAIN-BAR · Lot 1 piece'], 'Cola')], [['MAIN-BAR', 2]], 'two lots at one place');
  assert.equal(codeOfPlace('Back room'), 'BACK');
  const made = [], typed = {};
  const app = new Proxy({ fill: async (label, value) => { typed[label] = value; }, choose: async (label, value) => { typed[label] = value; }, tap: async (words) => { if (words === 'stockEditSave') made.push({ ...typed }); } },
    { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
  await makeShelves({ t: (key) => key, book: { once: (_, { act }) => act() } }, { step: (_, act) => act(app) }, plan);
  assert.deepEqual(made.map((one) => one.stockPlaceCode + ' in ' + one.stockPlaceParent), ['BAR in MAIN', 'BACK in MAIN']);
});

test('a meal for the house is ordered in words at the business that cooks it, and no item is made for it', async () => {
  const meal = { ...line('O1', 'Order', 'Team lunch · Ada, Bo', 2), link: 'Pizza01' }, typed = [];
  const file = { Workspaces: [['ID', 'Business'], [['MI', 'The mill']]], Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'Link'], [['F1', 'MI', 'BA', 'Lunch × 2', 22, 'Pizza01']]] };
  assert.equal(wayOf({ file }, { line: meal, plan }), order);
  const app = new Proxy({ words: async () => ['PO-2031-0001'], fill: async (label, value) => { typed.push(label + ': ' + value); }, choose: async (label, value) => { typed.push(label + ': ' + value); } },
    { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
  await order({ file, t: (key) => key, book: { of: () => undefined, once: (_, { act }) => act() } }, { line: meal, plan, all: [meal] }, async () => ({ step: (_, act) => act(app) }));
  assert.ok(typed.includes('purchaseOrderSupplier: The mill') && typed.includes('purchaseOrderDescription: Team lunch · Ada, Bo') && typed.includes('purchaseOrderColumnPriceWithTax: 11.00'), typed.join('\n'));
  assert.ok(!typed.some((one) => one.startsWith('purchaseOrderItem')));
});
