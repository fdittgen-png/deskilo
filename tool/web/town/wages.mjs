// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The wages of a business, and what else leaves its bank without a bill (unbilled.mjs): what people are paid is given, and
// nobody works it out in the app. Their hours are compared with the page of their project, and the money is set aside with
// what it is.
import { compareSheet } from './projects.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf, movementRow, payment } from './trade.mjs';
import { asideOf } from './unbilled.mjs';

/** Whether [line] matches money that leaves the bank of the business without a bill. */
export const isUnbilled = ({ file }, { line, plan }) => {
  const doc = documentOf(file, line);
  return doc?.Buyer === plan.id && !!asideOf(doc.Description);
};

/** Whether the hours of [line] are kept on a project of the business. */
export const approvesHours = (_, { line, plan }) => line.qty && !!plan.outfit?.projects?.some(({ basis }) => basis.includes('Payroll'));

/** Compares the hours of [line] with those that its person has recorded in the month. */
export const compareWageHours = (context, { line, plan }, by) => compareSheet(context, { line: { ...line, qty: Number(line.qty) * 60 }, plan }, by);
compareWageHours.anyDay = true;

/** Sets the movement of the bank that [line] matches aside, with what the scenario says it is. */
export async function setAside(context, { line, plan }, { asOwner = ownerOf } = {}) {
  const { book, t, file } = context, doc = documentOf(file, line), text = payment(doc, line.party), kind = asideOf(doc.Description), owner = await asOwner(context, plan);
  const show = (app) => movementRow(context, { line, plan }, owner.who, app, text);
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether "' + text + '" is set aside', async (app) => ((await show(app)).includes(t('bankLineSetAside', { kind: t(kind) })) ? { aside: kind } : null)),
    act: () => owner.step('sets "' + text + '" aside', async (app) => {
      await show(app);
      await app.tap(text);
      await app.tap(t('bankNotInvoice'));
      await app.tap(t('bankSetAsideAction'));
      await app.choose(t('bankSetAsideKindLabel'), t(kind));
      await app.fill(t('bankSetAsideNoteLabel'), doc.Description);
      await app.tap(t('bankSetAsideAction'), { nth: -1 }); // the button of the form says the same as the one that opened it
      await app.idle();
      return { aside: kind };
    }),
  });
}
