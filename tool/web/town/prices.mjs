// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the prices of a business have the VAT in them. The scenario calls all its prices gross; what its own totals say
// of that is looked up here for each business before a day is lived, and what the app made of a price is compared at once.
import { fixedWords } from '../walk/guard.mjs';
import { table } from './reader.mjs';
import { Stop, WrongDocument } from './stops.mjs';

/** Of each business: whether it charges VAT, which its prices then have in them. The scenario says it, and proofOf proves the prices. */
export const CHARGES_VAT = { CO: false, IM: true, PI: true, YO: true, AR: true, BE: true, IT: true, FR: true, TU: true, DS: true };

/** Whether the prices of the business of [plan] have VAT in them; a plan that says otherwise than the table ends the run. */
export function vatInPrice(plan) {
  const planned = !!plan.outfit?.identity?.vatId;
  if (Object.hasOwn(CHARGES_VAT, plan.id) && plan.outfit && CHARGES_VAT[plan.id] !== planned) {
    throw new Stop(plan.id + ': the scenario ' + (planned ? 'charges no VAT, and the plan has a VAT number' : 'charges VAT, and the plan has no VAT number'));
  }
  return planned;
}

/** An amount of the scenario in cents. */
const cents = (amount) => Math.round(Number(amount) * 100);
/** The sum of the amounts of [rows] in cents. */
const sum = (rows) => rows.reduce((all, row) => all + cents(row.EUR), 0);

/**
 * What the totals of [file] say of the prices of the business [id]: {documents, parts, months, wrong}. The price for the hour
 * times the hours, and the receipts of a day together, have to be the amount of their document ("parts"), and the documents of
 * a month what is billed, those paid in it what comes in ("months"). Then nothing comes on top of a price: whoever
 * charges VAT has it in there. Each sum that does not fit stands in "wrong"; without a document nothing is proven.
 */
export function proofOf(file, id) {
  const documents = table(file, 'Documents').filter((d) => d.Seller === id), wrong = [];
  let parts = 0, months = 0;
  const same = (what, is, due) => { if (is !== due) wrong.push(id + ' ' + what + ': ' + is / 100 + ' instead of ' + due / 100); };
  for (const doc of documents) {
    const [, hours, rate] = /(\d+) h × (\d+(?:\.\d+)?)/.exec(doc.Description) ?? [];
    const receipts = file.Tickets ? table(file, 'Tickets').filter((one) => one.Batch === doc.ID) : [];
    if (hours) { parts++; same(doc.ID, Math.round(hours * rate * 100), cents(doc.EUR)); }
    if (receipts.length) { parts++; same(doc.ID, sum(receipts), cents(doc.EUR)); }
  }
  for (const row of file.Cash ? table(file, 'Cash').filter((one) => one.Space === id) : []) {
    const of = (day) => Number(/^\d{4}-(\d\d)/.exec(day ?? '')?.[1]) === Number(row.Month);
    months++;
    same('billed in month ' + row.Month, sum(documents.filter((d) => of(d.Issued))), cents(row.Billed));
    same('received in month ' + row.Month, sum(documents.filter((d) => of(d.Paid))), cents(row.In));
  }
  if (!documents.length || !(parts + months)) wrong.push(id + ': the scenario has nothing that proves its prices');
  return { documents: documents.length, parts, months, wrong };
}

/** Ends the run before its first line where the totals of [file] do not prove the prices of the business of [plan]. */
export function provePrices(file, plan) {
  vatInPrice(plan);
  const { wrong } = proofOf(file, plan.id);
  if (wrong.length) throw new Stop('the prices are not proven: ' + wrong.join('; '));
}

/** One line for each business of [file]: what its prices are, and what proves it. */
export const pricesTable = (file) => table(file, 'Workspaces').map(({ ID }) => {
  const { documents, parts, months, wrong } = proofOf(file, ID);
  const said = !Object.hasOwn(CHARGES_VAT, ID) ? 'not in the table' : CHARGES_VAT[ID] ? 'VAT in the price' : 'no VAT';
  return ID.padEnd(4) + said.padEnd(18) + (wrong.length ? 'NOT PROVEN: ' + wrong.join('; ') : documents + ' documents, ' + parts + ' of them from their parts, ' + months + ' months of billed and received');
}).join('\n');

/** The words of the open record among [words]: the list beside it has its rows as buttons and its sums as a group. */
export const ownWords = (words) => words.filter((one) => !/^(button|group|checkbox|field|menuitem): /.test(one));

/** The total with VAT that the open page of a quote or an order says: the largest amount of its own words. */
export const totalIn = (words) => ownWords(words).flatMap((one) => one.match(/€[\d,]+\.\d\d/g) ?? [])
  .reduce((most, one) => Math.max(most, cents(one.replace(/[€,]/g, ''))), 0) || null;

/** The total with VAT of the invoice whose page is open and which nobody has paid yet. */
export const invoiceTotal = (app, t) => app.amount(fixedWords(t('invoicePageOpenOf')));

/** Ends the run where the document of [line], just made or found, has another total than the scenario: nothing may build on it. */
export function sameTotal(line, number, seen, due) {
  if (seen !== due) throw new WrongDocument(line.id + ': ' + number + ' says ' + (seen ?? 0) / 100 + ' with VAT, the scenario ' + due / 100 + '; "correct" puts it right');
}
