// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Compares a day once its lines are lived: what the business invoiced and received in the month so far, what its
// customers owe and what it owes its suppliers. A line without a way is left out of the figures and named beside them.
// No page of the app says how much is on a bank account, so that figure of the scenario stays uncompared.
import { open } from '../walk/ways.mjs';
import { ownerOf } from './standing.mjs';
import { table } from './reader.mjs';
import { euros } from './trade.mjs';

/** What the pages of the business [id] have to say at the end of [date], in cents, by the lines that [book] has as done. */
export function figuresOf(file, book, id, date) {
  const documents = new Map(table(file, 'Documents').map((d) => [d.ID, d]));
  const batches = new Set((file.Tickets ? table(file, 'Tickets') : []).map((one) => one.Batch)); // the till has a report of its own
  const documentLine = new Map(table(file, 'Calendar').filter((row) => row.Space === id && row.Action === 'Document').map((row) => [/^F\d+/.exec(row.Detail)?.[0], row.ID]));
  const sum = { invoiced: 0, received: 0, owed: 0, toPay: 0, open: [] };
  for (const row of table(file, 'Calendar')) {
    if (row.Space !== id || row.Date > date || !['Document', 'Supplier bill', 'Settlement'].includes(row.Action)) continue;
    const doc = documents.get(/^F\d+/.exec(row.Detail)?.[0]);
    if (!doc || doc.CCY !== 'EUR' || batches.has(doc.ID)) continue;
    if (book.of(row.ID)?.state !== 'done') { sum.open.push(row.ID); continue; }
    const sold = documentLine.get(doc.ID); // a pass on its month counts with the bill of that month, and its payment with the match
    if (sold && book.of(sold)?.gave?.onMonth && !book.of(sold).gave.number) { sum.open.push(row.ID); continue; }
    const cents = Math.round(Number(doc.EUR) * 100);
    const paid = row.Action === 'Settlement';
    const thisMonth = row.Date.slice(0, 7) === date.slice(0, 7);
    if (doc.Seller === id) {
      sum.owed += paid ? -cents : cents;
      if (thisMonth) sum[paid ? 'received' : 'invoiced'] += cents;
    } else {
      sum.toPay += paid ? -cents : cents;
    }
  }
  return sum;
}

/** The sum of the amounts in [words], the lines below the heading of what is owed to suppliers; a list without it says its own total. */
export const centsBelow = (words, heading) => (words.some((line) => line.endsWith(heading))
  ? words.slice(words.findIndex((line) => line.endsWith(heading)) + 1) : words.filter((line) => / shown .*Total/.test(line)))
  .flatMap((line) => line.match(/€[\d,]+\.\d\d/g)?.slice(-1) ?? [])
  .reduce((sum, amount) => sum + Math.round(Number(amount.replace(/[€,]/g, '')) * 100), 0);

/** Reads the figures of [date] on the pages of the business of [plan] and compares them; a difference stops the run. */
export async function compareDay(context, { plan, date }) {
  const { book, t, file } = context;
  const due = figuresOf(file, book, plan.id, date);
  const id = 'compared/' + plan.id + '/' + date + (due.open.length ? '/without ' + due.open.length : '');
  if (!due.invoiced && !due.toPay && !due.open.length) return;
  if (book.of(id)?.state === 'done') return;
  const owner = await ownerOf(context, plan);
  await book.once(id, {
    look: async () => null,
    act: () => owner.step('compares the figures of ' + date, async (app) => {
      const month = new Date(date + 'T00:00:00Z').toLocaleString('en-US', { month: 'long', timeZone: 'UTC' });
      const wrong = [];
      const expect = (what, cents, there) => { if (!there) wrong.push(what + ' is not ' + euros(cents)); };
      let words;
      await app.press('Escape');
      if (due.invoiced || due.received || due.owed) { // the page without any invoice has no figures
        await open(app, [t('uxNavSales')], t('featureInvoicing'));
        await app.idle();
        words = await app.words();
        expect('invoiced', due.invoiced, words.some((w) => w.startsWith(t('invoicingInvoicedIn', { month })) && w.includes(euros(due.invoiced))));
        expect('received', due.received, words.some((w) => w.startsWith(t('invoicingReceivedIn', { month })) && w.includes(euros(due.received))));
        expect('owed by customers', due.owed, words.some((w) => w === euros(due.owed)));
      }
      if (await app.has(t('navPurchasesGroup'))) {
        await open(app, [t('navPurchasesGroup')], t('cashHubToPay'));
        await app.idle();
        words = await app.words();
        expect('owed to suppliers', due.toPay, centsBelow(words, t('purchasesOwedSuppliers')) === due.toPay);
      }
      await app.press('Escape'); // what is still to pay lies over the page, and would cover what comes next
      if (wrong.length) throw new Error(wrong.join('; '));
      return { compared: due };
    }),
  });
}
