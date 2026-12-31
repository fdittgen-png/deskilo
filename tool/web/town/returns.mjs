// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer sends back: the credit note for the invoice, the money that goes back, and the credit note by which a supplier takes back a
// part of a bill. The scenario names each credit note with a document of its own, and the document it corrects in the words of the line.
import { open, typedDate } from '../walk/ways.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt } from './stops.mjs';
import { euros, invoicedBy, openInvoices } from './trade.mjs';

/** The credit note that [line] names: {doc, cents, corrects} with the ID of the document it corrects, or undefined. */
export function creditOf(file, line) {
  const id = /^CN-F\d+/.exec(line.detail ?? '')?.[0], doc = id && table(file, 'Documents').find((one) => one.ID === id);
  return doc && { doc, cents: Math.round(Math.abs(Number(doc.EUR)) * 100), corrects: /against (F\d+)/.exec(doc.Description)?.[1] ?? id.slice('CN-'.length) };
}

/** Whether [line] credits a customer an invoice that the business of [plan] issued. */
export const creditsCustomer = ({ file }, { line, plan }) => creditOf(file, line)?.doc.Seller === plan.id;

/** Whether [line] is the credit note of a supplier for a bill that the business of [plan] has. */
export const creditedBySupplier = ({ file }, { line, plan }) => creditOf(file, line)?.doc.Buyer === plan.id;

/** The line of the scenario [file] that makes the credit note whose money [line] pays back, for a business that issued it. */
export const creditFor = (file, { line, plan }) => {
  const credit = creditOf(file, line);
  return credit?.doc.Seller === plan.id ? table(file, 'Calendar').find((row) => row.Space === plan.id && row.Action === 'Credit note' && row.Detail.startsWith(credit.doc.ID))?.ID : undefined;
};

/** Whether [line] pays a customer the money of a credit note back. */
export const paysBack = ({ file }, the) => !!creditFor(file, the);

/** Shows every invoice and credit note in the list of [app], each in a row of its own, and opens [number]. */
export async function openDocument(app, t, number, filter) {
  await openInvoices(app, t);
  await app.idle();
  await app.tap(t('featureInvoicing'), { exact: true, beside: t('invoicingViewCustomers') }); // the menu has an entry of the same name
  if (filter) await app.tap(t(filter));
  await app.fill(t('recordsFilter'), number); // a long list holds only the rows in view
  await app.idle();
  if (!filter && await app.has(t('recordsShowAll'))) { // the list begins with what is still open, and a paid one is not in it
    await app.tap(t('recordsShowAll'));
    await app.fill(t('recordsFilter'), number);
  }
  await app.tap(number);
  await app.idle();
}

/** What a step asks when nobody knows whether it was done: a second credit note would be worse than a stop. */
const byHand = (line) => async () => { throw new Doubt(line.id + ': it is not known whether this was done; look at the pages by hand'); };

/** Fills the form of the credit note for the whole invoice [number] and has its amounts worked out; they have to be [cents]. */
export async function fillCredit(app, t, { number, cents, reason }) {
  await openDocument(app, t, number);
  await app.tap('More', { exact: true, nth: -1 }); // the list beside it has a menu of its own
  await app.tap(t('invoiceCreditNoteAction'));
  await app.tap(t('invoiceCreditNoteAll'));
  await app.choose(t('creditReasonLabel'), t('creditReasonOther'));
  await app.fill(t('creditReasonNote'), reason);
  await app.tap(t('creditCheckAction'));
  await app.see(euros(cents));
}

/** Credits a customer the whole invoice that [line] names, with the words of the return as the reason; [asOwner] is for a test. */
export async function credit(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, { doc, cents, corrects } = creditOf(file, line);
  const { number } = book.of(invoicedBy(file, plan, { detail: corrects }).id).gave;
  const reason = table(file, 'Calendar').find((row) => row.Space === plan.id && row.Link === line.link && row.Action === 'Return request')?.Detail.split(' · ').slice(1).join(', ');
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: byHand(line),
    act: () => owner.step('credits ' + doc.Buyer + ' the invoice ' + number, async (app) => {
      await fillCredit(app, t, { number, cents, reason: reason || doc.Description });
      await app.tap(t('invoiceCreditNoteSubmit'));
      // "Credit note CN-2031-0001 issued." stands below for a while, on a page that holds the old numbers too
      const said = new RegExp(t('invoiceCreditNoteIssued', { number: '([A-Z][\\w-]*\\d)' }));
      for (let i = 0; i < 20; i++) {
        const made = said.exec((await app.words()).join('\n'))?.[1];
        if (made) return { number: made, corrects: number };
        await app.sleep(300);
      }
      throw new Doubt(line.id + ': the page does not say the number of the credit note');
    }),
  });
}

/** Pays the customer of [line] the money of the credit note back, by the card it was paid with; [asOwner] is for a test. */
export async function payBack(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, { cents } = creditOf(file, line), { number } = book.of(creditFor(file, { line, plan })).gave;
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    // as long as the whole amount is offered nothing of it went back; anything else is looked at by hand
    look: () => owner.step('looks whether ' + number + ' is paid back', async (app) => {
      await openDocument(app, t, number, 'invoicingFilterCreditNotes');
      if (!await app.has(t('payBackAction'))) return byHand(line)();
      await app.tap(t('payBackAction'), { exact: true });
      const whole = (await app.words()).some((one) => one.includes(t('payBackIntro', { amount: euros(cents) })));
      await app.press('Escape');
      return whole ? null : byHand(line)();
    }),
    act: () => owner.step('pays ' + euros(cents) + ' of ' + number + ' back', async (app) => {
      await openDocument(app, t, number, 'invoicingFilterCreditNotes');
      await app.tap(t('payBackAction'), { exact: true });
      await app.see(t('payBackTitle', { number }));
      await app.fill(t('payBackAmount'), (cents / 100).toFixed(2));
      if (/card/i.test(line.detail)) await app.tap(t('paymentMethodCard'), { exact: true }); // the ways stand side by side, one tap each
      await app.see(t('payBackNothingLeft'));
      await app.tap(t('payBackAction'), { exact: true, nth: -1 });
      await app.see(t('payBackDone', { amount: euros(cents) }));
      return { number };
    }),
  });
}

/** Fills the form for the credit note that a supplier sent for the bill of [line], over the whole of it. */
export async function fillSupplierCredit(app, t, { supplier, bill, doc, cents, date }) {
  await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
  await app.tap(t('purchaseEntryAdd'));
  await app.tap(t('supplierCreditNoteTitle'));
  await app.choose(t('purchasesSupplier'), supplier);
  await app.tap(bill);
  await app.fill(t('supplierCreditNoteNumber'), doc.ID);
  await app.fill(t('supplierCreditNoteDate'), typedDate(date));
  await app.fill(t('supplierCreditNoteAmount'), (cents / 100).toFixed(2));
}

/** Records the credit note by which a supplier takes back the bill of [line], and applies it to the bill; [asOwner] is for a test. */
export async function takeSupplierCredit(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, { doc, cents, corrects } = creditOf(file, line);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: byHand(line),
    act: () => owner.step('records the credit note ' + doc.ID + ' of "' + doc.Seller + '"', async (app) => {
      await fillSupplierCredit(app, t, { supplier: line.party, bill: corrects, doc, cents, date: line.date });
      await app.tap(t('supplierCreditNoteSaveApply'));
      await app.see(t('supplierCreditNoteStateApplied'));
      return { number: doc.ID, corrects };
    }),
  });
}
