// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer sends back: the credit note for the invoice, the money that goes back, and the credit note by which a supplier takes back a
// part of a bill. The scenario names each credit note with a document of its own, and the document it corrects in the words of the line.
import { open, typedDate } from '../walk/ways.mjs';
import { creditNote, documentNumber, table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt, Explained } from './stops.mjs';
import { euros, invoicedBy, openInvoices } from './trade.mjs';

/** The credit note that [line] names: {doc, cents, corrects} with the ID of the document it corrects, or undefined. */
export const creditOf = (file, line) => creditNote(file, line.detail);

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

/**
 * Enters [part], a share of its one line, in the open form of a credit note: the app credits quantities and no amounts, so €10 of a
 * rent of €1,080 is 0.009259 of a month.
 */
async function fillPart(app, t, number, part) {
  const label = new RegExp(t('invoiceCreditNoteLineLabel', { line: '.+', left: '([\\d.,]+).*' }));
  const lines = [...new Set((await app.words()).map((one) => label.exec(one.replace(/^field: /, ''))).filter(Boolean).map(([name, left]) => name + '\n' + left))].map((one) => one.split('\n'));
  if (lines.length !== 1) throw new Error('a part is credited of an invoice with one line, and ' + number + ' has ' + lines.length);
  await app.fill(lines[0][0], String(Number((Number(lines[0][1].replaceAll(',', '')) * part).toFixed(6))));
}

/**
 * Fills the form of the credit note for the invoice [number], for all of it or for the share [part], and has its amounts worked out;
 * they have to be [cents].
 */
export async function fillCredit(app, t, { number, cents, reason, part }) {
  await openDocument(app, t, number);
  await app.tap('More', { exact: true, nth: -1 }); // the list beside it has a menu of its own
  await app.tap(t('invoiceCreditNoteAction'));
  if (part) await app.idle(); // the lines are read from the page
  await (part ? fillPart(app, t, number, part) : app.tap(t('invoiceCreditNoteAll')));
  await app.choose(t('creditReasonLabel'), t('creditReasonOther'));
  await app.fill(t('creditReasonNote'), reason);
  await app.tap(t('creditCheckAction'));
  await app.see(euros(cents));
}

/** Credits a customer the invoice that [line] names, or the part of it, with the words of the return as the reason; [asOwner] is for a test. */
export async function credit(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, { doc, cents, corrects, part } = creditOf(file, line);
  const share = part && cents / Math.round(Number(table(file, 'Documents').find((one) => one.ID === corrects).EUR) * 100);
  const { number } = book.of(invoicedBy(file, plan, { detail: corrects }).id).gave;
  const reason = table(file, 'Calendar').find((row) => row.Space === plan.id && row.Link === line.link && row.Action === 'Return request')?.Detail.split(' · ').slice(1).join(', ');
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: byHand(line),
    act: () => owner.step('credits ' + doc.Buyer + (part ? ' ' + euros(cents) + ' of' : '') + ' the invoice ' + number, async (app) => {
      await fillCredit(app, t, { number, cents, reason: reason || doc.Description, part: share });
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
      if (!await app.has(t('payBackAction'))) {
        // the invoice was not paid yet when it was credited, so the note owes nothing; money that came after it is the customer's credit
        if ((await app.words()).some((one) => one.endsWith(t('invoicingStatusTakenOff')))) throw new Explained(number + ' took its amount off an unpaid invoice, and no page pays the credit of a customer back');
        return byHand(line)();
      }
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

/** The step of [app] that records [credit], the credit note of a supplier that [line] names, and applies it to its bill. */
async function applySupplierCredit(app, t, line, { doc, cents, corrects }) {
  await fillSupplierCredit(app, t, { supplier: line.party, bill: corrects, doc, cents, date: line.date });
  await app.tap(t('supplierCreditNoteSaveApply'));
  await app.see(t('supplierCreditNoteStateApplied'));
  return { number: doc.ID, corrects };
}

/** Records the credit note by which a supplier takes back the bill of [line], and applies it to the bill; [asOwner] is for a test. */
export async function takeSupplierCredit(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, credit = creditOf(file, line);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: byHand(line),
    act: () => owner.step('records the credit note ' + credit.doc.ID + ' of "' + credit.doc.Seller + '"', (app) => applySupplierCredit(app, t, line, credit)),
  });
}

/** The credit note, {id, date, party, detail}, that took back the whole of the bill which [line] pays all the same, once it is done; or undefined. */
export function creditedBeforePaid({ book, file }, { line, plan }) {
  const bill = documentNumber(line.detail);
  const row = bill && table(file, 'Calendar').find((one) => one.Space === plan.id && one.Action === 'Credit note' && one.Detail.startsWith('CN-' + bill + ' '));
  const note = row && { id: row.ID, date: row.Date, party: row.Party, detail: row.Detail };
  return note && creditedBySupplier({ file }, { line: note, plan }) && book.of(note.id)?.state === 'done' ? note : undefined;
}

/**
 * The bank paid a bill that the supplier had taken back: the payment and the credit note crossed. The app offers such a payment no
 * bill any more, so the owner does what its page of the credit note offers: takes the note back, lets [pay] match the payment
 * with the bill, and records the note again. The supplier then owes its amount, and pays it back later.
 */
export async function payCredited(context, the, pay, asOwner = ownerOf) {
  const { book, t, file } = context, { line, plan } = the, note = creditedBeforePaid(context, the), credit = creditOf(file, note);
  const owner = await asOwner(context, plan);
  await book.once(line.id + '/back', {
    look: byHand(line),
    act: () => owner.step('takes the credit note ' + credit.doc.ID + ' back, since the bill was paid', async (app) => {
      await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
      await app.tap(credit.doc.ID);
      await app.tap(t('supplierCreditNoteTakeBack'));
      await app.fill(t('supplierCreditNoteTakeBackReason'), 'The bill was paid in full on ' + line.date);
      await app.tap(t('supplierCreditNoteTakeBack'), { nth: -1 }); // the question's own button says the same
      await app.see(t('supplierCreditNoteTakenBack'));
      return { number: credit.doc.ID };
    }),
  });
  await pay(context, the);
  await book.once(line.id + '/again', {
    look: byHand(line),
    act: () => owner.step('records the credit note ' + credit.doc.ID + ' again, now for a bill that is paid', (app) => applySupplierCredit(app, t, note, credit)),
  });
}
