// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money of a credit note on the account of the bank: what went back to a customer, and what a supplier pays back. It comes on
// a statement of its own, beside the one with the payments of the day (trade.mjs).
import { readStatement, startOver } from '../walk/ways.mjs';
import { broughtBefore, throughStatements } from './before.mjs';
import { table } from './reader.mjs';
import { creditedBySupplier, creditFor, creditOf, creditsCustomer } from './returns.mjs';
import { ownerOf } from './standing.mjs';
import { euros, payment } from './trade.mjs';

/** The line of [action] in the business of [plan] that names the credit note of [line], or undefined. */
export const lineOfNote = (file, { line, plan }, action) => {
  const note = creditOf(file, line)?.doc.ID;
  return note && table(file, 'Calendar').find((row) => row.Space === plan.id && row.Action === action && row.Detail.startsWith(note + ' '))?.ID;
};

/** Whether [line] is money that a supplier pays back for its credit note. */
export const comesFromSupplier = (context, the) => the.line.kind === 'Refund' && creditedBySupplier(context, the);

/** Whether [line] matches the money of a credit note on the bank: with a customer, or with a supplier. */
export const matchesNote = (context, the) => the.line.kind === 'Bank match' && (creditsCustomer(context, the) || creditedBySupplier(context, the));

/** What the bank says of the money of [line]: {text, cents, number}, the cents below zero when it left the account. */
function movementOf({ book, file }, the) {
  const { doc, cents } = creditOf(file, the.line), text = payment(doc, the.line.party);
  if (creditedBySupplier({ file }, the)) return { text, cents, number: doc.ID };
  const { number } = book.of(creditFor(file, the)).gave;
  return { text: number + ' ' + text, cents: -cents, number };
}

/** Reads the movement of [the] line in, as a statement of its own, once; answers its ID in the book. */
async function bring(context, the, asOwner) {
  const { book, t, file } = context, { line, plan } = the, { text, cents } = movementOf(context, the), { doc } = creditOf(file, line);
  const id = 'bank/' + plan.id + '/' + line.date + '/' + doc.ID;
  await book.once(id, {
    first: true,
    look: async () => (await asOwner(context, plan)).step('looks whether the bank has ' + doc.ID, async (app) => ((await broughtBefore(app, t, line, [doc.ID])) ? {} : null)),
    act: async () => {
      const owner = await asOwner(context, plan);
      await startOver(owner, t);
      await readStatement(owner, t, [{ date: line.date, amount: (cents / 100).toFixed(2), text }]);
      return {};
    },
  });
  return id;
}

/** The bank has the money that the supplier of [line] pays back. */
export async function bringRefund(context, the, asOwner = ownerOf) {
  const by = await bring(context, the, asOwner);
  await context.book.once(the.line.id, { look: async () => null, act: async () => ({ by }) });
}

/** Chooses the credit note of [line] for its movement on the bank, and confirms the amount. */
export async function matchNote(context, the, asOwner = ownerOf) {
  const { book, t } = context, { line, plan } = the, supplier = creditedBySupplier(context, the);
  await bring(context, the, asOwner);
  const { text, cents, number } = movementOf(context, the), amount = euros(Math.abs(cents));
  const owner = await asOwner(context, plan);
  /** The movement in the words of the statement; what was matched has the number of the note once more. */
  const row = async (app) => {
    await throughStatements(app, t, (words) => words.some((one) => one.includes(text)));
    return (await app.words()).find((one) => one.includes(text)) ?? '';
  };
  const isMatched = (words) => words.replace(text, '').includes(number);
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the money of ' + number + ' is matched', async (app) => (isMatched(await row(app)) ? { note: number } : null)),
    act: () => owner.step('matches ' + amount + ' with the credit note ' + number, async (app) => {
      await row(app);
      await app.tap(text);
      await app.idle();
      if (supplier) await app.tap(t('bankSupplierRefund', { supplier: line.party, number }));
      else {
        const confirm = t('bankOutConfirmRefund', { amount, number });
        if (!await app.has(confirm)) await app.tap(t('bankOutRefundLine', { number, day: '' }).trim()); // its number in the bank's text may have chosen it
        await app.tap(confirm);
      }
      await app.idle();
      for (let i = 0; i < 20; i++) {
        if ((await app.words()).some((one) => one.includes(text) && isMatched(one))) return { note: number };
        await app.sleep(500);
      }
      throw new Error('the movement "' + text + '" does not say ' + number + ' after it was matched');
    }),
  });
}
