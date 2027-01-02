// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the sales of a day take from the stock. The till and the tab of a member take it themselves with each sale, so the line of the scenario that
// says so is no step but a figure: once the day is sold, the item has to hold what came in less what went out.
import { open } from '../walk/ways.mjs';
import { ownerOf } from './standing.mjs';
import { table } from './reader.mjs';
import { Difference } from './stops.mjs';
import { ticketOf } from './till.mjs';
import { leavesCellar } from './weektill.mjs';

/** Whether [line] is what the sales at the till of [plan] take from the stock of the thing sold there. */
export const takenBySales = (_, { line, plan }) =>
  (line.detail === 'Issue' && !!plan.outfit?.till && line.party === plan.outfit.till.item) || leavesCellar({ line, plan });

/**
 * What of [item] the business [id] has to hold at the end of [date], after all that came and went by the scenario. With
 * the [book], what a tab took that nobody put on a month is left out, and what came in or went on an earlier day without being done.
 * What is done of a later day counts too: a day that is lived again finds it in the stock. What a day sold at the till is gone
 * once all its receipts are there, also where nobody could read on that day what was left.
 */
export function heldAfter(file, id, item, date, book) {
  const rows = table(file, 'Calendar').filter((row) => row.Space === id && (book || row.Date <= date));
  const isDone = (row) => book.of(row.ID)?.state === 'done';
  const isSold = (day) => {
    const sold = rows.filter((row) => row.Action === 'Receipt' && row.Date === day);
    return sold.length > 0 && sold.every(isDone);
  };
  const moved = (row) => {
    if (!book) return true;
    const tab = row.Detail === 'Issue' && rows.find((one) => one.Action === 'Tab' && one.Link === row.Link && one.Start === row.Start && one.Date === row.Date);
    return tab ? isDone(tab) : (/^Issue( · week)?$/.test(row.Detail) && (row.Date === date || (row.Detail === 'Issue' && isSold(row.Date)))) || isDone(row);
  };
  return rows.filter((row) => row.Action === 'Stock' && row.Party === item && moved(row)).reduce((sum, row) => sum + Number(row.Qty), 0);
}

/** Compares what the list of the items holds of the thing in [line] with the scenario. */
export async function checkStock(context, { line, plan, all }) {
  const { book, t, file } = context;
  if (all.filter((l) => ticketOf(file, l)).some((l) => book.of(l.id)?.state !== 'done')) throw new Error(line.id + ': the sales of the day are not all done');
  const held = heldAfter(file, plan.id, line.party, line.date, book);
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: async () => null,
    act: () => owner.step('reads that ' + held + ' "' + line.party + '" are left', async (app) => {
      await app.press('Escape');
      await open(app, [t('permModuleStock')], t('stockItemsTitle'));
      await app.idle();
      const row = (await app.words()).find((words) => words.includes(line.party));
      if (!new RegExp('(^|[^\\d.,-])' + held + '($|[^\\d.,])').test(row ?? '')) throw new Difference('the list says "' + row + '" and not ' + held);
      return { compared: { held } };
    }),
  });
}
/** The sales of a day are later in the scenario than what they take, so this is asked when they are done. */
checkStock.last = true;
