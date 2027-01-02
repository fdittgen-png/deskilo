// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Compares a day once its lines are lived: what the business invoiced and received in the month so far, what its
// customers owe and what it owes its suppliers. A line without a way is left out of the figures and named beside them.
// No page of the app says how much is on a bank account, so that figure of the scenario stays uncompared.
import { open } from '../walk/ways.mjs';
import { correctedIn } from './corrections.mjs';
import { ownerOf } from './standing.mjs';
import { creditNote, documentNumber, table } from './reader.mjs';
import { Difference } from './stops.mjs';
import { euros } from './trade.mjs';

/** The documents of [file] that sum up a day of a till: its receipts are paid at the counter and nobody owes them, and the till has a report of its own. */
export const tillDays = (file) => new Set((file.Tickets ? table(file, 'Tickets') : []).map((one) => one.Batch));

/** The kinds of line that change what is owed, on either side. */
const MONEY = ['Document', 'Supplier bill', 'Settlement', 'Bank match', 'Credit note'];

/**
 * The last day of which the business [id] has something recorded, where that is after [date]: whoever goes back to a day has the
 * bills and payments of the later ones on the pages already, on the last day of a month too. Null for a day that is lived for the
 * first time.
 */
export const knownUpTo = (file, book, id, date) => (table(file, 'Calendar').filter((row) => row.Space === id && row.Date > date && MONEY.includes(row.Action) && book.of(row.ID)?.state === 'done')
    .reduce((last, row) => (last && last > row.Date ? last : row.Date), null));

/**
 * What the pages of the business [id] have to say at the end of [date], in cents, by the lines that [book] has as done.
 * With [upTo], a later day (knownUpTo), the lines that are done up to it count too; one of them that is not done is no gap of [date].
 */
export function figuresOf(file, book, id, date, upTo = date) {
  const documents = new Map(table(file, 'Documents').map((d) => [d.ID, d]));
  const batches = tillDays(file);
  const settled = new Set(table(file, 'Calendar').filter((row) => row.Space === id && row.Action === 'Settlement').map((row) => documentNumber(row.Detail)));
  const documentLine = new Map(table(file, 'Calendar').filter((row) => row.Space === id && row.Action === 'Document').map((row) => [documentNumber(row.Detail), row.ID]));
  const sum = { invoiced: 0, received: 0, owed: 0, toPay: 0, open: [] };
  const left = new Map(); // what each supplier's bill still asks for: paid and taken back, it asks for nothing, and the supplier owes the rest
  for (const row of table(file, 'Calendar')) {
    const back = row.Action === 'Credit note' ? creditNote(file, row.Detail) : undefined; // it lowers what was invoiced in its own month
    if (back?.doc.Seller === id && row.Space === id && row.Date <= upTo && row.Date.slice(0, 7) === date.slice(0, 7) && book.of(row.ID)?.state === 'done') sum.invoiced -= back.cents;
    if (back?.doc.Buyer === id && row.Space === id && row.Date <= upTo && book.of(row.ID)?.state === 'done') {
      left.set(back.corrects, (left.get(back.corrects) ?? 0) - back.cents);
    }
    if (row.Space !== id || row.Date > upTo || !['Document', 'Supplier bill', 'Settlement', 'Bank match'].includes(row.Action)) continue;
    const doc = documents.get(documentNumber(row.Detail));
    // between two businesses of the town only the seller has a line for the payment: for the buyer the match stands for it
    if (row.Action === 'Bank match' && (doc?.Buyer !== id || settled.has(doc.ID))) continue;
    if (!doc || doc.CCY !== 'EUR' || batches.has(doc.ID)) continue;
    const leaveOut = () => { if (row.Date <= date) sum.open.push(row.ID); };
    if (book.of(row.ID)?.state !== 'done') { leaveOut(); continue; }
    const sold = documentLine.get(doc.ID); // a pass on its month counts with the bill of that month, and its payment with the match
    if (sold && book.of(sold)?.gave?.receipt) continue; // sold at the till beside its tables: paid at the counter as well
    if (sold && book.of(sold)?.gave?.onMonth && !book.of(sold).gave.number) { leaveOut(); continue; }
    const cents = Math.round(Number(doc.EUR) * 100);
    const paid = row.Action === 'Settlement' || row.Action === 'Bank match';
    const thisMonth = row.Date.slice(0, 7) === date.slice(0, 7);
    if (doc.Seller === id) {
      sum.owed += paid ? -cents : cents;
      // money that no invoice could take, since a credit note had settled it, is the customer's own: the month received says nothing of it
      if (thisMonth && !(paid && book.of(row.ID).gave?.onAccount)) sum[paid ? 'received' : 'invoiced'] += cents;
    } else {
      left.set(doc.ID, (left.get(doc.ID) ?? 0) + (paid ? -cents : cents));
    }
  }
  for (const cents of left.values()) sum.toPay += Math.max(0, cents);
  return sum;
}

/**
 * The sum of the amounts in [words], the lines below the heading of what is owed to suppliers; a list without it says its
 * own total. The list keeps a bill that is paid, with its whole amount: a line with the word [paid] is owed no more. The
 * list also says its sum in a line of its own, which begins with [total] and is no bill.
 */
export const centsBelow = (words, heading, paid = 'Paid on', total = 'Still to pay: ') => (words.some((line) => line.endsWith(heading))
  ? words.slice(words.findIndex((line) => line.endsWith(heading)) + 1).filter((line) => !line.includes(paid) && !line.startsWith(total)) : words.filter((line) => / shown .*Total/.test(line)))
  .flatMap((line) => line.match(/€[\d,]+\.\d\d/g)?.slice(-1) ?? [])
  .reduce((sum, amount) => sum + Math.round(Number(amount.replace(/[€,]/g, '')) * 100), 0);

/** What [book] says of the comparison of the business [id] on [date]: "equal", with how many lines were left out and up to which later day the page knew more, or "-". */
export function comparedOn(book, id, date) {
  const key = 'compared/' + id + '/' + date;
  const last = [...book.entries].filter(([one, { state }]) => (one === key || one.startsWith(key + '/')) && state === 'done').at(-1);
  const without = /\/without (\d+)/.exec(last?.[0] ?? '')?.[1], known = /\/known to ([\d-]+)/.exec(last?.[0] ?? '')?.[1];
  return last ? 'equal' + (without ? ' -' + without : '') + (known ? ' (known to ' + known + ')' : '') : '-';
}

/** Which of the figures [names] of the customers in [due] the page of the invoices does not say for the month of [date], in words. */
export async function customersWrong(app, t, due, date, names = ['invoiced', 'received', 'owed by customers']) {
  if (!due.invoiced && !due.received && !due.owed) return []; // the page without any invoice has no figures
  const month = new Date(date + 'T00:00:00Z').toLocaleString('en-US', { month: 'long', timeZone: 'UTC' });
  await open(app, [t('uxNavSales')], t('featureInvoicing'));
  await app.idle();
  const words = await app.words();
  const there = {
    invoiced: [due.invoiced, (w) => w.startsWith(t('invoicingInvoicedIn', { month })) && w.includes(euros(due.invoiced))],
    received: [due.received, (w) => w.startsWith(t('invoicingReceivedIn', { month })) && w.includes(euros(due.received))],
    'owed by customers': [due.owed, (w) => w === euros(due.owed)],
  };
  return names.filter((name) => !words.some(there[name][1])).map((name) => name + ' is not ' + euros(there[name][0]));
}

/** What the page of the bills says otherwise of what suppliers are owed than [due], in words: nothing, or one line. */
export async function suppliersWrong(app, t, due) {
  if (!await app.has(t('navPurchasesGroup'))) return [];
  await open(app, [t('navPurchasesGroup')], t('cashHubToPay'));
  await app.idle();
  const words = await app.words();
  const total = t('toPayTotal', { amount: '' });
  const owed = centsBelow(words, t('purchasesOwedSuppliers'), t('billStatePaidOn', { date: '' }).trim(), total);
  const own = words.find((line) => line.startsWith(total)); // the sum that the app itself gives, where the list has one
  if (own && !own.includes(euros(due.toPay))) return ['owed to suppliers is not ' + euros(due.toPay) + ' in: ' + own];
  return owed === due.toPay ? [] : ['owed to suppliers is not ' + euros(due.toPay) + ' but ' + euros(owed) + ' in: ' + words.filter((w) => w.includes('€') || w.endsWith(t('purchasesOwedSuppliers'))).join('; ')];
}

/**
 * Reads the figures of [date] on the pages of the business of [plan] and compares them; a difference stops the run. A day that
 * is lived again is compared with what the pages can know by then (knownUpTo). [asOwner] is for a test.
 */
export async function compareDay(context, { plan, date }, asOwner = ownerOf) {
  const { book, t, file } = context, later = knownUpTo(file, book, plan.id, date);
  const due = figuresOf(file, book, plan.id, date, later ?? date);
  // "again" reads the pages of a day anew, for a town that has gone on since they were compared
  const id = 'compared/' + plan.id + '/' + date + (due.open.length ? '/without ' + due.open.length : '') + (later ? '/known to ' + later : '') + (context.again ? '/again ' + new Date().toISOString() : '');
  if (!due.invoiced && !due.toPay && !due.open.length) return;
  if (book.of(id)?.state === 'done') return;
  if (later) context.log?.(plan.id + ' ' + date + ' is lived again: its figures are compared with all that is recorded up to ' + later + ', since the pages count that too');
  const owner = await asOwner(context, plan);
  await book.once(id, {
    look: async () => null,
    act: () => owner.step('compares the figures of ' + date, async (app) => {
      await app.press('Escape');
      const wrong = [...await customersWrong(app, t, due, date), ...await suppliersWrong(app, t, due)];
      await app.press('Escape'); // what is still to pay lies over the page, and would cover what comes next
      if (wrong.length) throw new Difference(wrong.join('; '));
      return { compared: due };
    }),
  });
}

/** The lines of the business [id] up to [date] whose document is in another currency: no figure has them. */
const foreignLines = (file, id, date) => {
  const foreign = new Set(table(file, 'Documents').filter((d) => d.CCY !== 'EUR').map((d) => d.ID));
  return table(file, 'Calendar').filter((row) => row.Space === id && row.Date <= date && row.Action !== 'Bank match' && foreign.has(documentNumber(row.Detail))).map((row) => row.ID);
};

/**
 * What the scenario itself says of the business [id] at the end of [date], beside what the lines that are done make of
 * it, as words: every difference belongs to the lines that are named, or something is wrong.
 */
export function againstFile(file, book, id, date) {
  const now = figuresOf(file, book, id, date), whole = figuresOf(file, { of: () => ({ state: 'done' }) }, id, date);
  const foreign = foreignLines(file, id, date);
  const names = { invoiced: 'invoiced', received: 'received', owed: 'owed by customers', toPay: 'owed to suppliers' };
  return [id + ' ' + date + ':', ...Object.entries(names).map(([key, name]) => '  ' + name.padEnd(20) + 'file ' + euros(whole[key]).padStart(12) + '   done ' + euros(now[key]).padStart(12)
    + (whole[key] === now[key] ? '' : '   differs by ' + euros(whole[key] - now[key]))), '  without: ' + (now.open.join(', ') || 'none'),
  ...correctedIn(book, id).map((row) => '  corrected: ' + row),
  ...(foreign.length ? ['  in another currency: ' + foreign.join(', ')] : [])].join('\n');
}
