// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bottles of a restaurant: one order for several things, a delivery of which something may be refused, and the bill over what was
// kept. What the order holds and what each costs stands in weektill.mjs.
import { open } from '../walk/ways.mjs';
import { documentNumber, table } from './reader.mjs';
import { MAIN } from './shelves.mjs';
import { ownerOf } from './standing.mjs';
import { soon } from './classes.mjs';
import { openOrder, orderThere, recordBill } from './trade.mjs';
import { bottlesOf } from './weektill.mjs';

/** The lines that [line] belongs to: its order, and each delivery of it. */
export const ordersBottles = ({ file }, the) => the.line.kind === 'PO' && bottlesOf(file, the)?.order === the.line.id;
export const bringsBottles = ({ file }, the) => the.line.kind === 'Stock' && the.line.detail === 'Receipt' && !!bottlesOf(file, the)?.goods.some(({ item }) => item === the.line.party);
export const billsBottles = ({ file }, the) => the.line.kind === 'Document' && / · \d+ bottles/.test(the.line.detail) && !!bottlesOf(file, the)
  && table(file, 'Documents').find((doc) => doc.ID === documentNumber(the.line.detail))?.Buyer === the.plan.id;

/** The lines on which the goods of the order of [the] arrive. */
export const deliveriesOf = (file, the) => {
  const bottles = bottlesOf(file, the);
  return !bottles ? [] : table(file, 'Calendar').filter((row) => row.Space === the.plan.id && row.Action === 'Stock' && row.Detail === 'Receipt' && row.Link === the.line.link
    && row.Date <= the.line.date && bottlesOf(file, { ...the, line: { ...the.line, date: row.Date } })?.order === bottles.order);
};

/** Orders everything that [line] names, each on a line of its own, and marks the order as sent. */
export async function orderBottles(context, { line, plan, all }, asOwner = ownerOf) {
  const { book, t, file } = context, { supplier, goods } = bottlesOf(file, { line, plan }), owner = await asOwner(context, plan);
  const { rate, goods: known } = plan.outfit.week;
  await book.once(line.id, {
    look: () => owner.step('looks whether the order is there', (app) => orderThere(app, t, context, plan, supplier)),
    act: () => owner.step('orders ' + goods.map(({ item, quantity }) => quantity + ' ' + item).join(', ') + ' at "' + supplier + '"', async (app) => {
      await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
      await app.tap(t('purchaseOrderNew'));
      await app.choose(t('purchaseOrderSupplier'), supplier);
      for (const [at, { item, quantity, price }] of goods.entries()) {
        if (at) await app.tap(t('purchaseOrderAddLine'));
        await app.choose(t('purchaseOrderItem'), item, { nth: -1 });
        await app.fill(t('purchasesQuantity'), quantity, { nth: -1 });
        await app.choose(t('purchaseOrderSummaryVat'), known.find(({ name }) => name === item).alcohol ? 'Taux normal 20 %' : rate, { nth: -1 });
        await app.set(t('standaloneInvoiceLineGross'), true, { nth: -1 });
        await app.fill(t('purchaseOrderColumnPriceWithTax'), price, { nth: -1 });
      }
      await app.tap(t('purchaseOrderSaveSent'));
      await app.see(t('purchaseOrderReceive'));
      const number = /\b[A-Z]{2,}-\d{4}-\d+\b/.exec((await app.words()).join('\n'))?.[0];
      if (!number) throw new Error('the page of the order shows no number');
      return { number };
    }),
  });
}

/** Records the delivery of the whole order with the first of its lines; what the scenario brings less of is refused. */
export async function receiveBottles(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, { order, goods } = bottlesOf(file, { line, plan }), { number } = book.of(order).gave;
  const rows = deliveriesOf(file, { line, plan }), owner = await asOwner(context, plan);
  const refused = goods.map(({ item, quantity }) => Number(quantity) - rows.filter((row) => row.Party === item).reduce((sum, row) => sum + Number(row.Qty), 0));
  const isHere = async (app) => {
    await openOrder(app, t, number);
    const states = [t('purchaseOrderStateReceived'), t('purchaseOrderStatePartlyReceived')].map((state) => number + ' ' + state);
    return soon(app, (seen) => seen.some((words) => states.some((state) => words.includes(state))), 5);
  };
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the goods of ' + number + ' are here', async (app) => (await isHere(app) ? { number } : null)),
    act: () => owner.step('records the delivery of ' + number, async (app) => {
      await openOrder(app, t, number);
      await app.tap(t('purchaseOrderReceive'));
      if (plan.outfit?.shelves && await app.reaches(t('stockPutAwayWholePlace'), { timeout: 15000 })) await app.choose(t('stockPutAwayWholePlace'), MAIN);
      if (refused.some(Boolean)) {
        await app.tap(t('purchaseOrderReceiveDifferent'));
        for (const [at, count] of refused.entries()) {
          await app.fill(t('purchaseOrderReceiveArrived'), goods[at].quantity, { nth: at });
          if (!count) continue;
          await app.fill(t('purchaseOrderReceiveRejected'), String(count), { nth: at });
          await app.fill(t('purchaseOrderReceiveRejectionReason'), 'Broken');
        }
      }
      await app.tap(t('purchaseOrderReceiveSubmit'));
      await app.see(t('bankOutRecordBill'));
      return { number };
    }),
  });
}

/** Records the bill over what was kept, from the page of its order. */
export const billBottles = (context, { line, plan }) => recordBill(context, { line, plan, order: context.book.of(bottlesOf(context.file, { line, plan }).order).gave.number });
