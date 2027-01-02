// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reminders of invoices that nobody paid in time. The owner shares each one from the queue of the invoicing; the invoice
// keeps the level and the day, and that is where it is read again. No mail server is on here, so the letter is kept as a
// file by the browser (windows.mjs), as a person keeps it who hands it over.
import { invoicedBy, documentOf, openInvoices } from './trade.mjs';
import { openDocument } from './returns.mjs';
import { ownerOf } from './standing.mjs';
import { Difference } from './stops.mjs';

/** The kinds of the scenario in the order in which an invoice is chased. */
const LEVELS = ['Reminder', 'Follow-up', 'Escalation'];

/** The level of the reminder that [line] shares: 1, 2 or 3. */
export const levelOf = (line) => LEVELS.indexOf(line.kind) + 1;

/** Whether [line] is about an invoice that the business of [plan] wrote. */
export const chases = ({ file }, { line, plan }) => documentOf(file, line)?.Seller === plan.id && !!invoicedBy(file, plan, line);

/** The ID of the line that shared the reminder before [line] for the same invoice, or undefined. */
export const reminderBefore = (line, rows) => rows.find((row) => row.Action === LEVELS[levelOf(line) - 2] && row.Detail.split(' ')[0] === line.detail.split(' ')[0])?.ID;

/** Whether [words] speak of the invoice [number] itself, and not of one whose number is longer. */
const names = (words, number) => words.split(/[\s·]+/).includes(number);

/** Opens the queue of reminders when something is in it; answers whether it is open. */
async function openQueue(app, t) {
  await openInvoices(app, t);
  await app.idle();
  if (!await app.has(t('invoicingTodoShareReminders'))) return false;
  await app.tap(t('invoicingTodoShareReminders'), { exact: true });
  await app.see(t('reminderQueueIntro'));
  await app.idle();
  return true;
}

/** Whether the page of the invoice [number] has a reminder of [level] in its history. */
async function isRecorded(app, t, number, level) {
  await openDocument(app, t, number);
  // the list of the reminders and the story of the invoice each say it; "Reminder 2 due" stands there before it is shared
  const said = [t('reminderHistoryLine', { level, origin: '\n', date: '' }).split('\n')[0].trim(), t('invoicePageStoryReminder', { level })];
  for (let i = 0; i < 10; i++) {
    if ((await app.words()).some((one) => said.some((words) => one.includes(words)))) return true;
    await app.sleep(300);
  }
  return false;
}

/** Shares the reminder of [line] from the queue, once; [asOwner] is for a test. */
export async function remind(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, level = levelOf(line), { number } = book.of(invoicedBy(file, plan, line).id).gave;
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether ' + number + ' was reminded', async (app) => ((await isRecorded(app, t, number, level)) ? { level } : null)),
    act: () => owner.step('shares reminder ' + level + ' for ' + number, async (app) => {
      await openQueue(app, t);
      const words = await app.words(), at = words.findIndex((one) => names(one, number));
      if (at < 0) throw new Error(number + ' is not among the reminders to share');
      const share = 'button: ' + t('reminderQueueShare');
      await app.tap(t('reminderQueueShare'), { exact: true, nth: words.slice(0, at).filter((one) => one === share).length }); // each line has its own
      await app.idle();
      const others = words.filter((one) => one === share).length > 1;
      for (let i = 0; i < 20 && !others && !await app.has(t('reminderQueueDone')); i++) await app.sleep(500); // the result comes late on a busy computer
      if (await app.has(t('reminderQueueDone'))) await app.tap(t('reminderQueueDone'), { exact: true }); // after the last one the result lies over the invoices
      await app.idle();
      if (!await isRecorded(app, t, number, level)) throw new Error('the invoice ' + number + ' does not say that reminder ' + level + ' was shared');
      return { level };
    }),
  });
}

/** Once the invoice of [line] is paid, the queue must not have it any more. */
export async function stopsReminding(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, { number } = book.of(invoicedBy(file, plan, line).id).gave;
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => null, // it only reads
    act: () => owner.step('looks whether ' + number + ' still waits for a reminder', async (app) => {
      if (await openQueue(app, t) && (await app.words()).some((one) => names(one, number))) throw new Difference(line.id + ': ' + number + ' still waits for a reminder after it was paid');
      return { compared: { due: 0 } };
    }),
  });
}
