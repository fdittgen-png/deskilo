// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods that leave on a delivery of their own: the business sells them on an invoice or on an order, and they go out of the stock when they are
// handed over. The scenario says so with a line of its own, by a courier or at a counter.
import { ownerOf } from './standing.mjs';
import { table } from './reader.mjs';
import { fromStock, openInvoices } from './trade.mjs';

/**
 * The line of the scenario [file] whose document sells the goods that [line] hands over, as {id, item, quantity}, or undefined where the business of
 * [plan] sells nothing from its stock with the link of the line, or another quantity of it.
 */
export function soldFor(file, { line, plan }) {
  for (const row of table(file, 'Calendar').filter((one) => one.Space === plan.id && one.Action === 'Document' && one.Link === line.link)) {
    const goods = fromStock(file, { line: { ...line, detail: row.Detail }, plan });
    if (goods && Number(goods.quantity) === Number(line.qty)) return { id: row.ID, ...goods };
  }
  return undefined;
}

/** Whether [line] hands over goods of the stock that a document of the business sells. */
export const delivers = ({ file }, the) => !!soldFor(file, the);

/** Hands over the goods of [line] on the page of the invoice that sells them; [asOwner] stands in for the owner's window in a test. */
export async function deliver(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, goods = soldFor(file, { line, plan });
  const { number } = book.of(goods.id).gave;
  const owner = await asOwner(context, plan);
  /**
   * Opens the invoice, and says whether something of it is still to be delivered. The register shows it with its goods; the page that the list
   * of the invoices opens does not say what is still to be delivered.
   */
  const waits = async (app) => {
    await app.press('Escape'); // the sheet of the look before is still in front
    await openInvoices(app, t);
    await app.idle();
    await app.tap('More', { exact: true });
    await app.tap(t('invoicingMoreRegister'));
    await app.idle();
    await app.fill(t('recordsFilter'), number); // a long list holds only the rows in view
    await app.tap(number);
    for (let i = 0; i < 20; i++) {
      const words = await app.words();
      if (words.includes(t('goodsDeliveredTitle'))) return false;
      if (words.includes('button: ' + t('goodsDeliverAction'))) return true;
      await app.sleep(500);
    }
    throw new Error(number + ' says nothing of goods to deliver');
  };
  await book.once(line.id, {
    look: () => owner.step('looks whether the goods of ' + number + ' are gone', async (app) => {
      return await waits(app) ? null : { number, quantity: goods.quantity };
    }),
    act: () => owner.step('hands over ' + goods.quantity + ' "' + goods.item + '" of ' + number, async (app) => {
      if (!await waits(app)) throw new Error('the goods of ' + number + ' are gone already');
      await app.tap(t('goodsDeliverAction'), { exact: true });
      await app.see(t('goodsDeliverSheetTitle'));
      await app.fill(t('goodsDeliverQuantity'), goods.quantity);
      await app.tap(t('goodsDeliverAction'), { exact: true });
      await app.see(t('goodsDeliverDone')); // the word at the bottom: the page says "Delivered" only when it has read again
      return { number, quantity: goods.quantity };
    }),
  });
}
