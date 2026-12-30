// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads the figures of a day that is over once more: after new migrations, say, which must not have changed one.
import { compareDay, comparedOn, figuresOf } from './compare.mjs';
import { standsOn } from './moments.mjs';
import { chooseDate, enter, openAccount } from './setup.mjs';
import { firstLine } from './span.mjs';
import { Difference, stopIn } from './stops.mjs';
import { euros } from './trade.mjs';

/** The minute of the day at which its figures are read: late, when all of it is done. */
const LATE = 23 * 60;

/**
 * Reads the figures of [date] on the pages of each business of [plans]. One that went on is brought back to that day for it and
 * then forward again to the first minute of where it stood, also when a figure differs. Answers a row of words for each.
 */
export async function figuresAgain(context, plans, date) {
  const { book, file, windows } = context, rows = [], stamp = new Date().toISOString();
  for (const plan of plans) {
    await windows.only(plan.owner.id);
    const owner = await openAccount(context, plan.owner);
    await enter(owner, context, plan.name);
    const stood = standsOn(book, plan.id), before = comparedOn(book, plan.id, date);
    if (!stood || stood < date) throw new Error(plan.id + ' has not come to ' + date);
    const go = (day, minute) => chooseDate(context, owner, plan, { date: day, minute, id: 'day/' + plan.id + '/' + day + '/again ' + stamp });
    if (stood !== date) await go(date, LATE);
    let wrong;
    try {
      await compareDay({ ...context, again: true }, { plan, date });
    } catch (e) {
      if (!(stopIn(e) instanceof Difference)) throw e;
      wrong = firstLine(e);
      await context.keep?.(e);
    }
    if (stood !== date) await go(stood, 0);
    const due = figuresOf(file, book, plan.id, date);
    rows.push(plan.id + ' ' + date + ': ' + (wrong ?? 'as before') + ' (invoiced ' + euros(due.invoiced) + ', received ' + euros(due.received) + ', owed by customers ' + euros(due.owed)
      + ', owed to suppliers ' + euros(due.toPay) + '; compared before: ' + before + '), stands on ' + standsOn(book, plan.id));
  }
  return rows;
}
