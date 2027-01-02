// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods that leave on a delivery of their own: the business sells them on an invoice or on an order, and they go out of the stock when they are
// handed over. The scenario says so with a line of its own, by a courier or at a counter.
import { open } from '../walk/ways.mjs';
import { goodsOffered, nameGoods, offerOf } from './quotes.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf, fromStock, openInvoices } from './trade.mjs';

/**
 * The line of the scenario [file] whose document sells the goods that [line] hands over, as {id, on, item, quantity} with on "invoice" or "order",
 * or undefined where the business of [plan] sells nothing from its stock with the link of the line, or another quantity of it.
 */
export function soldFor(file, { line, plan }) {
  const rows = table(file, 'Calendar').filter((one) => one.Space === plan.id && one.Link === line.link);
  for (const row of rows.filter((one) => one.Action === 'Document')) {
    const goods = fromStock(file, { line: { ...line, detail: row.Detail }, plan });
    if (goods && Number(goods.quantity) === Number(line.qty)) return { id: row.ID, on: 'invoice', item: goods.item, quantity: goods.quantity };
  }
  const quote = rows.find((one) => one.Action === 'Quote'), order = rows.find((one) => one.Action === 'Sales order');
  if (!quote || !order) return undefined;
  const offer = { business: plan.id, link: line.link, detail: quote.Detail, qty: quote.Qty };
  const item = goodsOffered(file, offer, plan), { quantity } = offerOf(file, offer);
  return item && Number(quantity) === Number(line.qty) ? { id: order.ID, on: 'order', item, quantity } : undefined;
}

/** Whether [line] hands over goods of the stock that a document of the business sells. */
export const delivers = ({ file }, the) => !!soldFor(file, the);

/**
 * Whether [line] is the invoice for the pieces that an order of the business sells from its stock, as "2 lamps" for an order of two. The
 * goods leave on the order, so the invoice is one in words and takes nothing out a second time.
 */
export const billsOrder = ({ file }, { line, plan }) => {
  const doc = documentOf(file, line), pieces = /^(\d+) /.exec(doc?.Description ?? '')?.[1];
  return doc?.Seller === plan.id && !!pieces && soldFor(file, { line: { ...line, qty: pieces }, plan })?.on === 'order';
};

/** Whether [line] says what the goods handed over on an order took from the stock, so that it is a figure and no step. */
export const takenByOrder = ({ file }, { line, plan }) => line.detail === 'Issue' && !!file?.Calendar
  && table(file, 'Calendar').some((row) => row.Space === plan.id && row.Link === line.link && ['Pickup', 'Delivery'].includes(row.Action)
    && soldFor(file, { line: { ...line, qty: row.Qty }, plan })?.item === line.party);

/** How the document that sells goods is opened, by what it is; each page has the goods with what is still to be delivered. */
const SHOW = {
  /** The register shows an invoice with its goods; the page that the list of the invoices opens does not say what is still to be delivered. */
  invoice: async (app, t, number) => {
    await openInvoices(app, t);
    await app.idle();
    await app.tap('More', { exact: true });
    await app.tap(t('invoicingMoreRegister'));
    await app.idle();
    await app.fill(t('recordsFilter'), number); // a long list holds only the rows in view
    await app.tap(number);
  },
  order: async (app, t, number) => {
    await open(app, [t('uxNavSales')], t('ordersTitle'));
    await app.tap(number);
  },
};

/** What the driver says behind the words of a button that cannot be pressed. */
const OFF = ' (switched off)';

/** Hands over the goods of [line] on the page of the invoice or the order that sells them; [asOwner] stands in for the owner's window in a test. */
export async function deliver(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, goods = soldFor(file, { line, plan });
  const { number } = book.of(goods.id).gave;
  if (goods.on === 'order') await nameGoods(context, { line, plan, order: goods.id }, asOwner);
  const owner = await asOwner(context, plan);
  /** Opens the document, and answers its button for what is still to be delivered, or null when all is gone; an order has "Deliver · 1 of 1 left" there. */
  const waits = async (app) => {
    await SHOW[goods.on](app, t, number);
    for (let i = 0; i < 20; i++) {
      const words = await app.words();
      if (goods.on === 'order' && words.includes('button: ' + t('orderConfirm'))) { // a slow page left it a draft
        await app.tap(t('orderConfirm'), { exact: true });
        await app.idle();
        continue;
      }
      const own = (word) => words.find((one) => one === word || one.startsWith(word + ' · '));
      const still = own('button: ' + t('goodsDeliverAction'));
      // the page shows the button before it knows whether the person may press it, and says so behind its words
      if (still && !still.endsWith(OFF)) return still.slice('button: '.length);
      if (own(t('goodsDeliveredTitle'))) return null;
      await app.sleep(500);
    }
    throw new Error(number + ' says nothing of goods to deliver');
  };
  await book.once(line.id, {
    look: () => owner.step('looks whether the goods of ' + number + ' are gone', async (app) => {
      const still = await waits(app);
      await app.press('Escape');
      return still ? null : { number, quantity: goods.quantity };
    }),
    act: () => owner.step('hands over ' + goods.quantity + ' "' + goods.item + '" of ' + number, async (app) => {
      const still = await waits(app);
      if (!still) throw new Error('the goods of ' + number + ' are gone already');
      await app.idle();
      await app.sleep(700); // a part of the page that comes late moves the buttons, and another one would be pressed
      await app.tap(still, { exact: true });
      await app.see(t('goodsDeliverSheetTitle'));
      await app.fill(t('goodsDeliverQuantity'), goods.quantity);
      await app.tap(t('goodsDeliverAction'), { exact: true });
      await app.see(t('goodsDeliverDone')); // the word at the bottom: the page says "Delivered" only when it has read again
      await app.press('Escape'); // the invoice stands in a sheet, which would hide the menu from the next step
      return { number, quantity: goods.quantity };
    }),
  });
}
