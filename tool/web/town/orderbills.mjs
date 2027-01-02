// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice of an order is made on the page of the order, "Invoice this order": the order then says "Invoiced" and names it. An invoice that
// is written beside its order leaves the order saying "not invoiced" for good.
import { open } from '../walk/ways.mjs';
import { invoiceTotal, sameTotal } from './prices.mjs';
import { centsOf, offerOf } from './quotes.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf, euros, numberShown } from './trade.mjs';

/**
 * The line of the scenario [file] that made the order which the document of [line] bills whole, or undefined. A quote with a cap sells hours,
 * which are billed from their project; a document over another amount than its order is not the invoice of that order.
 */
export function orderBilledBy(file, { line, plan }) {
  const doc = documentOf(file, line);
  if (doc?.Seller !== plan.id || !file.Calendar) return undefined;
  const rows = table(file, 'Calendar').filter((row) => row.Space === plan.id && row.Link === line.link && row.Party === line.party);
  const quote = rows.find((row) => row.Action === 'Quote'), order = rows.find((row) => row.Action === 'Sales order');
  if (!quote || !order || /cap \d+ h/.test(quote.Detail)) return undefined;
  const offer = offerOf(file, { business: plan.id, link: line.link, detail: quote.Detail, qty: quote.Qty });
  return centsOf(offer) === Math.round(Number(doc.EUR) * 100) ? order : undefined;
}

/**
 * Whether [line] is the invoice of an order, made on the page of that order: from the day that the rules of the plan name ("invoicesOrdersFrom"),
 * since a town that has lived for longer has invoices beside its orders, and nobody makes them a second time.
 */
export const invoicesOrder = ({ file }, { line, plan }) => {
  const from = plan.outfit?.rules?.invoicesOrdersFrom;
  return !!from && line.date >= from && !!orderBilledBy(file, { line, plan });
};

/** Invoices the order that [line] bills on the page of that order; [asOwner] stands in for the owner's window in a test. */
export async function invoiceOrder(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, order = book.of(orderBilledBy(file, { line, plan }).ID).gave.number;
  const due = Math.round(Number(documentOf(file, line).EUR) * 100);
  const owner = await asOwner(context, plan);
  /** Opens the order, and answers whether it has its invoice already; the page has one of two buttons for it. */
  const invoiced = async (app) => {
    await open(app, [t('uxNavSales')], t('ordersTitle'));
    await app.tap(order);
    for (let i = 0; i < 20; i++) {
      const words = await app.words(), has = (word) => words.includes('button: ' + word);
      if (has(t('quoteConvertOpenInvoice'))) return true;
      if (has(t('orderInvoice'))) return false;
      await app.sleep(500);
    }
    throw new Error(order + ' offers no invoice');
  };
  /** Goes from the order, or from the sheet that made it, to the invoice, and reads its number and its total there. */
  const read = async (app) => {
    await app.tap(t('quoteConvertOpenInvoice'), { exact: true });
    const number = await numberShown(app, t);
    sameTotal(line, number, await invoiceTotal(app, t), due);
    return { number, order };
  };
  await book.once(line.id, {
    look: () => owner.step('looks whether ' + order + ' is invoiced', async (app) => (await invoiced(app) ? read(app) : null)),
    act: () => owner.step('invoices the order ' + order, async (app) => {
      if (await invoiced(app)) throw new Error(order + ' is invoiced already');
      await app.tap(t('orderInvoice'), { exact: true });
      await app.tap(t('quoteConvertCheck'));
      await app.see(t('orderInvoiceConfirmed', { amount: euros(due) }));
      await app.tap(t('quoteConvertIssue'));
      await app.see(t('quoteConvertOpenInvoice'));
      return read(app);
    }),
  });
}
