// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods that a customer brings back: they return on the movement by which they left, to the place where they are looked at,
// with their condition. The money is another matter, with a credit note of its own (returns.mjs).
import { typedDate } from '../walk/ways.mjs';
import { dayOnPage } from './cards.mjs';
import { soon } from './classes.mjs';
import { soldFor } from './deliveries.mjs';
import { table } from './reader.mjs';
import { openStock, routeOf } from './shelves.mjs';
import { ownerOf } from './standing.mjs';
import { Explained } from './stops.mjs';

/** The lines of the scenario [file] with the link of [line], in its business; none for a line without a link. */
const linked = (file, line) => (!line.link ? [] : table(file, 'Calendar').filter((row) => row.Space === line.business && row.Link === line.link));

/** The line that handed over what [line] brings back, with its ID and its day, or undefined. */
export const leftWith = (file, { line, plan }) => linked(file, line)
  .find((row) => ['Pickup', 'Delivery'].includes(row.Action) && row.Date <= line.date && soldFor(file, { line: { ...line, qty: row.Qty }, plan }));

/** The line that brings back what [line] looks at or moves on, or undefined. */
export const broughtBy = (file, line) => linked(file, line).find((row) => row.Action === 'Stock' && BACK.test(row.Detail) && row.Date === line.date);

/** How the scenario says that goods come back into the stock, and to which place. */
const BACK = /^Return to ([a-z ]+?) ·/;

/** The address of the place that [line] brings its goods back to, or undefined when the plan has none of that name. */
export function backTo(plan, line) {
  const word = BACK.exec(line.detail ?? '')?.[1];
  return word && Object.keys(plan.outfit?.shelves ?? {}).includes(word) ? routeOf(plan, { detail: 'Store → ' + word }).to : undefined;
}

/** Whether [line] brings goods back that the business of [plan] handed over from its stock. */
export const comesBack = ({ file }, { line, plan }) => !!backTo(plan, line) && !!leftWith(file, { line, plan });

/** Whether [line] says in which condition goods are that came back on its day; what never was here is not looked at here. */
export const looksAt = ({ file }, { line, plan }) => {
  const row = broughtBy(file, line);
  return !!row && !!backTo(plan, { detail: row.Detail });
};

/** Opens the movement of [day] whose way has [words], from the list of the movements. */
async function openMovement(app, t, item, { day, words }) {
  await openStock(app, t, 'stockItemsTitle'); // so that the group is unfolded, whose page has its name
  await app.tap(t('permModuleStock'), { exact: true, nth: 1 });
  await app.tap(t('stockTabMovements'));
  await app.idle();
  const rows = (await app.words()).filter((one) => one.startsWith('button: ' + item + ' ') && one.includes(words) && one.includes(dayOnPage(day)));
  if (rows.length !== 1) throw new Error(rows.length + ' movements of "' + item + '" are "' + words + '" on ' + day);
  await app.tap(dayOnPage(day), { beside: words });
  await app.see(t('stockReversalSection'));
}

/** Takes back the goods of [line] on the movement by which they left; [asOwner] stands in for the owner's window in a test. */
export async function bringBack(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, sold = leftWith(file, { line, plan }), quantity = String(Math.abs(Number(line.qty)));
  const condition = linked(file, line).find((row) => row.Action === 'Inspection' && row.Date === line.date)?.Detail ?? line.detail;
  const left = { day: sold.Date, words: ' → Customer' }, to = backTo(plan, line);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the "' + line.party + '" is back', async (app) => {
      await openMovement(app, t, line.party, left);
      return (await app.words()).some((one) => one.includes(t('stockReversalFully'))) ? { to, quantity, condition } : null;
    }),
    act: () => owner.step('takes ' + quantity + ' "' + line.party + '" back to ' + to, async (app) => {
      await openMovement(app, t, line.party, left);
      await app.tap(t('stockReversalCustomerOpen'));
      await app.choose(t('stockReversalBackTo'), to.split('-').at(-1)); // this list has the code of the place alone, before its name
      await app.fill(t('stockReversalDay'), typedDate(line.date));
      await app.fill(t('purchasesQuantity'), quantity);
      // the customer keeps no lamp: a credit note closes the matter, and nothing is sent again
      if (await app.reaches(t('stockReversalAgainNo'), { timeout: 3000 })) await app.tap(t('stockReversalAgainNo'));
      await app.fill(t('stockReversalCondition'), condition);
      await app.tap(t('stockReversalSubmit'), { exact: true, nth: -1 });
      await app.see(t('stockReversalFully'));
      return { to, quantity, condition };
    }),
  });
}

/** Reads on the movement by which the goods of [line] came back that it has their condition. */
export async function readCondition(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, row = broughtBy(file, line);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => null, // it only reads
    act: () => owner.step('reads in which condition the "' + row.Party + '" came back', async (app) => {
      await openMovement(app, t, row.Party, { day: row.Date, words: 'Customer → ' });
      // the page reads the words of the return after the movement itself
      if (!await soon(app, (words) => words.some((one) => one.includes(line.detail)))) throw new Explained('the condition "' + line.detail + '" was recorded with the return, and no page of the app shows it');
      return { condition: line.detail };
    }),
  });
}
