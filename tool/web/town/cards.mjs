// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card takings of the till: the bank pays them as one sum for the day, and the owner says on the movement which day that
// was. It is no income of its own: the receipts of the day are that already.
import { readStatement, startOver } from '../walk/ways.mjs';
import { broughtBefore, throughStatements } from './before.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt } from './stops.mjs';
import { closesTill } from './till.mjs';
import { documentOf, euros, invoicedBy, payment } from './trade.mjs';
import { inCash, weekDocOf, weekDocs } from './weektill.mjs';

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/** The day "2031-02-08" as the pages of the app write it: "8 Feb 2031". */
export const dayOnPage = (date) => Number(date.slice(8)) + ' ' + MONTHS[Number(date.slice(5, 7)) - 1] + ' ' + date.slice(0, 4);

/** Whether [line] is the money, or its match, for the card sales of a day whose till is closed in the book. */
export function paysCards(context, { line, plan }) {
  const doc = documentOf(context.file, line), closed = doc && invoicedBy(context.file, plan, line)?.id;
  if (weekDocOf(context.file, { line, plan })) return context.book.of(closed)?.state === 'done';
  return doc?.Seller === plan.id && doc.Channel === 'card batch' && context.book.of(closed)?.state === 'done'
    && closesTill(context, { line: { ...line, date: doc.Issued, as: 'figure' }, plan });
}

/**
 * Reads the payment of the card sales of one day in as a statement of its own: it comes from the terminal and not with the
 * payments of the customers, and a day that was lived before has its statement already.
 */
export async function bringCards(context, { line, plan }) {
  const { book, t, file } = context, doc = documentOf(file, line), owner = await ownerOf(context, plan);
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the bank has the card sales of ' + doc.Issued, async (app) => (await broughtBefore(app, t, line, [doc.ID]) ? { by: doc.ID } : null)),
    act: async () => {
      await startOver(owner, t); // the page of the bank does not know yet which days of the till are closed
      await readStatement(owner, t, [{ date: line.date, amount: Number(doc.EUR).toFixed(2), text: payment(doc, line.party) }]);
      return { by: doc.ID };
    },
  });
}

/** Says on the movement of the bank which day of card sales it pays, or which day's cash it is, and reads on it that it is this day and no other. */
export async function matchCards(context, { line, plan }) {
  const { book, t, file } = context, doc = documentOf(file, line), text = payment(doc, line.party);
  const cash = weekDocOf(file, { line, plan }) && inCash(doc);
  const day = dayOnPage(doc.Issued), sum = euros(Math.round(Number(doc.EUR) * 100)), owner = await ownerOf(context, plan);
  /** The movement as the open page of the bank shows it. */
  const row = async (app) => {
    const has = (words) => words.find((one) => one.includes(text));
    if (!has(await app.words())) await throughStatements(app, t, (words) => !!has(words));
    const there = has(await app.words());
    if (!there) throw new Error(line.id + ': the bank has no movement "' + text + '"');
    return there;
  };
  /** Has the movement be the cash that the closing of its day sent to the bank. */
  const matchCash = async (app) => {
    const from = t('bankTillDeposit', { till: plan.outfit.till.name, day });
    if (!await app.reaches(from, { timeout: 8000 })) await app.tap(t('bankTillDepositTitle')); // the movement opens the question by itself, which reads the closings first
    await app.tap(from);
    await app.idle();
    let after = await row(app);
    for (let tries = 0; tries < 20 && after.includes(t('bankLineOpen')); tries++) {
      await app.sleep(1000);
      after = await row(app);
    }
    if (after.includes(t('bankLineOpen'))) throw new Doubt(line.id + ': the movement is not the cash of ' + day + ' but "' + after + '"');
    return { day: doc.Issued };
  };
  const isPaid = (words) => words.includes(', ' + day) && !words.includes(t('bankLineOpen'));
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether "' + text + '" has its day', async (app) => (isPaid(await row(app)) ? { day: doc.Issued } : null)),
    act: () => owner.step('says that "' + text + '" ' + (cash ? 'is the cash of ' : 'pays the card sales of ') + day, async (app) => {
      await row(app);
      await app.tap(text);
      await app.idle();
      if (cash) return matchCash(app);
      const cards = t('bankTillCardsTitle'), mark = t('bankTillCardsMatch');
      if (!await app.has(mark)) { // no single choice of days fits: it waits among what is no invoice
        if (!await app.has(cards)) await app.tap(t('bankNotInvoice'));
        await app.tap(cards);
        await app.see(mark);
      }
      const chosen = async (cents) => (await app.words()).some((one) => one.includes(t('bankTillCardsSum', { chosen: euros(cents), paid: sum })));
      if (await chosen(0)) await app.tap(', ' + day);
      if (!await chosen(Math.round(Number(doc.EUR) * 100))) {
        // the bank pays the cards of a day in parts when a meal voucher was among them, or what was sold beside the dish
        const [before, after] = t('bankTillCardsRest', { amount: '|' }).split('|');
        const rest = (await app.words()).find((one) => one.includes(before) && one.endsWith(after));
        if (!rest || !weekDocs(file, plan, doc.Issued).length) throw new Error(line.id + ': the chosen days are not ' + sum);
        await app.tap(rest.slice(rest.indexOf(before)));
      }
      await app.tap(mark);
      await app.idle();
      let after = await row(app); // it says its day once the page has read its movements again
      for (let tries = 0; tries < 20 && !isPaid(after); tries++) {
        await app.sleep(1000);
        after = await row(app);
      }
      if (!isPaid(after)) throw new Doubt(line.id + ': the movement does not say the card sales of ' + day + ' but "' + after + '"');
      return { day: doc.Issued };
    }),
  });
}
// The owner brings and matches the money of an earlier day on whatever day it is; only an open month is asked for.
bringCards.anyDay = true;
matchCards.anyDay = true;
