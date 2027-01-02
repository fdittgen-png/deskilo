// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a restaurant sells beside its dish: the scenario says once a week how many bottles went, and what came in by card, in cash
// and with meal vouchers. The plan says under "week" of its outfit what the pages need besides:
//
//   {"goods": [{"name": "Wine bottle", "price": "20.00", "buy": "8.00", "alcohol": true}, {"name": "Soft drink", "price": "2.00", "buy": "1.00"}],
//    "rest": [{"name": "Dessert", "price": "5.00"}, {"name": "Coffee", "price": "1.00"}], "rate": "Reduced 10 %"}
//
// "buy" is what the supplier takes for one, "rest" what fills an amount up after the bottles, "rate" the VAT of what has no alcohol in it.
//
// The till asks for cash or a card. A meal voucher is a card that the terminal takes as well, and its issuer pays later than the
// bank of the other cards: the movement of the bank pays a part of that day, and the rest of the day stays open.
import { documentNumber, table } from './reader.mjs';

/** What goes over the counter in a week, as the words of its document say it. */
const SOLD = /^(Drinks and desserts|Coffee menu)/;
/** The line that counts the drawer at the end of such a week. */
const COUNTED = /^Drinks till · /;

const cents = (amount) => Math.round(Number(amount) * 100);
const weekOf = (plan) => plan?.outfit?.week;

/** The documents of [date] that say what the business of [plan] sold beside its dish. */
export const weekDocs = (file, plan, date) => (!weekOf(plan) ? [] : table(file, 'Documents')
  .filter((doc) => doc.Seller === plan.id && doc.Issued === date && SOLD.test(doc.Description) && Number(doc.EUR) > 0));

/** The document of the week's sales that [line] names, its sale or its money, or undefined. */
export const weekDocOf = (file, { line, plan }) => {
  const number = weekOf(plan) && documentNumber(line.detail);
  const doc = number && table(file, 'Documents').find((one) => one.ID === number);
  return doc && weekDocs(file, plan, doc.Issued).find((one) => one.ID === number);
};

/** Whether [doc] was paid in cash, which goes to the bank later. */
export const inCash = (doc) => doc.Channel === 'cash deposit';

/** What the till of [plan] took on [date] beside its dish, in cents: {cash, all}. */
export function weekTakings(file, plan, date) {
  const docs = weekDocs(file, plan, date), sum = (some) => some.reduce((all, doc) => all + cents(doc.EUR), 0);
  return { cash: sum(docs.filter(inCash)), all: sum(docs) };
}

/** Whether [line] says what went out of the cellar in the week. */
export const leavesCellar = ({ line, plan }) => line.kind === 'Stock' && line.detail === 'Issue · week' && !!weekOf(plan)?.goods.some(({ name }) => name === line.party);

/**
 * What [doc] sold: [{name, price, quantity}]. The bottles of the week go with it: those with alcohol on the cards, since no meal
 * voucher pays them, the others on the vouchers. What is left of the amount is filled up with the "rest" of the plan.
 */
export function basketOf(file, plan, doc) {
  const { goods, rest } = weekOf(plan), takes = { 'card batch': true, 'voucher issuer': false }[doc.Channel];
  const bottles = takes === undefined ? [] : table(file, 'Calendar')
    .filter((row) => row.Space === plan.id && row.Date === doc.Issued && leavesCellar({ line: { kind: row.Action, detail: row.Detail, party: row.Party }, plan }))
    .map((row) => ({ ...goods.find(({ name }) => name === row.Party), quantity: -Number(row.Qty) })).filter((one) => !!one.alcohol === takes);
  const over = cents(doc.EUR) - bottles.reduce((sum, one) => sum + cents(one.price) * one.quantity, 0);
  const filled = fillUp(plan, over);
  if (!filled) throw new Error(doc.ID + ': the bottles of the week and the prices of the plan do not make ' + doc.EUR);
  return [...bottles, ...filled].map(({ name, price, quantity }) => ({ name, price, quantity }));
}

/** What of the "rest" of [plan] costs [left] cents together, or null. */
export function fillUp(plan, left) {
  const filled = (left < 0 ? [] : weekOf(plan)?.rest ?? []).map((one) => {
    const quantity = Math.floor(left / cents(one.price));
    left -= quantity * cents(one.price);
    return { ...one, quantity };
  });
  return left ? null : filled.filter(({ quantity }) => quantity > 0);
}

/** Whether [line] counts the drawer of the week. */
export const countsWeek = ({ file }, { line, plan }) => line.kind === 'Cash count' && COUNTED.test(line.detail) && weekTakings(file, plan, line.date).all === cents(line.qty);

/** Whether [line] says that the day of the till was closed: what its report says is compared once more. */
export const readsDay = ({ file }, { line, plan }) => line.kind === 'Cash count' && !!weekOf(plan) && /^Day close · .*(terminal)/.test(line.detail) && tablesOf(file, plan, line.date) > 0;

/** What the tables of [date] paid at the till of [plan], in cents. */
export const tablesOf = (file, plan, date) => table(file, 'Tickets').filter((one) => one.Space === plan.id && one.Date === date).reduce((sum, one) => sum + cents(one.EUR), 0);

/** The lines of [rows] that have to be done before the day of [date] is closed: its sales beside the dish. */
export const weekSales = (file, plan, rows, date) => {
  const numbers = new Set(weekDocs(file, plan, date).map((doc) => doc.ID));
  return rows.filter((row) => row.Action === 'Document' && numbers.has(documentNumber(row.Detail))).map((row) => row.ID);
};

/**
 * The goods that [line] orders or brings, when it names several with one price for all in the scenario: {supplier, number,
 * goods: [{item, quantity, price}]}, or undefined. An order says "Wine 24 · beer 48", a delivery each of them on a line of its own.
 */
export function bottlesOf(file, { line, plan }) {
  if (!weekOf(plan)) return undefined;
  const [order] = table(file, 'Calendar').filter((row) => row.Space === plan.id && row.Action === 'PO' && row.Link === line.link && row.Date <= line.date).slice(-1);
  const goods = (order?.Detail ?? '').split(' · ').map((part) => {
    const [, word, quantity] = /^(\D+?)s? (\d+)$/.exec(part) ?? [];
    const one = word && weekOf(plan).goods.find(({ name }) => name.toLowerCase().startsWith(word.toLowerCase()));
    return one && { item: one.name, quantity, price: one.buy };
  });
  if (!goods.length || !goods.every(Boolean)) return undefined;
  return { order: order.ID, supplier: order.Party, goods };
}
