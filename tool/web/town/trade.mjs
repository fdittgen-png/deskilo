// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a business of the town buys, bills and is paid: orders with their goods and bills, bills without goods, invoices,
// and the payments on the statement of the bank. The amounts are those of the scenario, tax included.
import { open, readStatement, startOver, typedDate } from '../walk/ways.mjs';
import { personIn } from './people.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';

/** The number of an order or of an invoice in the words of a page. */
const NUMBER = /\b[A-Z]{2,}-\d{4}-\d+\b/;

/** The usual rate, which the prices of a business that charges VAT have in them. */
const USUAL_RATE = 1.2;

/** The document that [line] of the scenario [file] names, such as "F00001 · Dues", or undefined. */
export function documentOf(file, line) {
  const number = /^F\d+/.exec(line.detail ?? '')?.[0];
  return number && table(file, 'Documents').find((d) => d.ID === number);
}

/** The name that [who], a buyer or a seller of a document, has in the lists: a business of the town is written there by its whole name. */
const listedAs = (file, who) => table(file, 'Workspaces').find((w) => w.ID === who)?.Business ?? who;

/** The bill for the goods that [line], an order or its delivery, moves: {supplier, item, quantity, gross, number}, or undefined. */
export function goodsOf(file, line) {
  const quantity = String(Math.abs(Number(line.qty)));
  const bill = table(file, 'Documents').find((d) =>
    d.Link === line.link && d.Buyer === line.business && d.Description.endsWith(' × ' + quantity));
  return bill && { supplier: bill.Seller, item: bill.Description.split(' × ')[0], quantity, gross: Number(bill.EUR), number: bill.ID };
}

/** The price of one piece without VAT, as an order asks for it; who charges no VAT orders at the whole price. */
export function priceOf({ gross, quantity }, plan) {
  const net = gross / Number(quantity) / (plan.outfit.identity?.vatId ? USUAL_RATE : 1);
  if (Math.abs(net * 100 - Math.round(net * 100)) > 1e-6) throw new Error('a price of ' + net + ' has more than two decimals');
  return net.toFixed(2);
}

/** Chooses the usual rate for a purchase; who charges no VAT deducts none and is not asked. */
async function chooseRate(app, field, plan) {
  if (plan.outfit.identity?.vatId) await app.choose(field, 'Standard 20 %', { nth: -1 });
}

/** States the day on which the bill [doc] of the scenario is due; without one the app works it out from its terms. */
async function fillDue(app, t, doc) {
  if (doc.Due) await app.fill(t('purchaseBillOptional', { label: t('purchasesDueDate') }), typedDate(doc.Due));
}

/** The order for goods that belongs to [line], from the lines [all] of the same day and business. */
const orderOf = (all, line) => all.find((l) => l.kind === 'PO' && l.link === line.link);

/** What a step asks when nobody knows whether it was done: a second bill or invoice would be worse than a stop. */
const byHand = (line) => async () => { throw new Error(line.id + ': it is not known whether this was done; look at the pages by hand'); };

/** Opens the page of the order [number] from the list of the orders. */
async function openOrder(app, t, number) {
  await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
  await app.tap(number);
}

/** The order at [supplier] in the list of the orders that no line of [all] has, or null: this day's is the only new one. */
async function orderThere(app, t, book, all, supplier) {
  await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
  await app.idle();
  const known = all.map((l) => book.of(l.id)?.gave?.number).filter(Boolean);
  const row = (await app.words()).find((line) => line.includes(supplier) && !known.some((number) => line.includes(number)));
  return row ? { number: NUMBER.exec(row)?.[0] } : null;
}

/** Orders the goods of [line] at their supplier and marks the order as sent. */
export async function order(context, { line, plan, all }) {
  const { book, t, file } = context;
  const goods = goodsOf(file, line);
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the order is there', (app) => orderThere(app, t, book, all, goods.supplier)),
    act: () => owner.step('orders ' + goods.quantity + ' of "' + goods.item + '" at "' + goods.supplier + '"', async (app) => {
      await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
      await app.tap(t('purchaseOrderNew'));
      await app.choose(t('purchaseOrderSupplier'), goods.supplier);
      await app.choose(t('purchaseOrderItem'), goods.item, { nth: -1 });
      await app.fill(t('purchasesQuantity'), goods.quantity, { nth: -1 });
      // the field says which price it asks for: who charges no VAT is asked for the one with tax in it
      await app.fill(t(plan.outfit.identity?.vatId ? 'purchaseOrderColumnPrice' : 'purchaseOrderColumnPriceWithTax'), priceOf(goods, plan), { nth: -1 });
      await chooseRate(app, t('purchaseOrderSummaryVat'), plan);
      await app.tap(t('purchaseOrderSaveSent'));
      await app.see(t('purchaseOrderReceive'));
      const number = NUMBER.exec((await app.words()).join('\n'))?.[0];
      if (!number) throw new Error('the page of the order shows no number');
      return { number };
    }),
  });
}

/** Records that the goods of [line] arrived, on the page of their order. */
export async function receive(context, { line, plan, all }) {
  const { book, t } = context;
  const { number } = book.of(orderOf(all, line).id).gave;
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the goods of ' + number + ' are here', async (app) => {
      await openOrder(app, t, number);
      await app.idle();
      return await app.has(t('purchaseOrderStateReceived')) ? { number } : null;
    }),
    act: () => owner.step('records the delivery of ' + number, async (app) => {
      await openOrder(app, t, number);
      await app.tap(t('purchaseOrderReceive'));
      await app.tap(t('purchaseOrderReceiveSubmit'));
      await app.see(t('bankOutRecordBill'));
      return { number };
    }),
  });
}

/** Sends the open bill for approval; nobody else can decide here, so the owner approves it alone. */
async function approve(owner, t) {
  await owner.step('sends the bill for approval and approves it alone', async (app) => {
    await app.tap(t('purchasesSubmitAction'));
    await app.see(t('purchasesStatePending'));
    await app.tap(t('decideAloneAction', { action: t('purchasesApproveAction') }));
    await app.see(t('purchasesStateApproved'));
  });
}

/** Records the supplier's bill that [line] names, from the order of its goods when there is one, and approves it. */
export async function bill(context, { line, plan, all }) {
  const { book, t, file } = context;
  const doc = documentOf(file, line);
  const ordered = / × \d+$/.test(doc.Description) && orderOf(all, line);
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the bill ' + doc.ID + ' is there', async (app) => {
      await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
      await app.idle();
      const row = (await app.words()).find((words) => words.startsWith('button: ') && words.includes(' ' + doc.ID + ' '));
      if (!row) return null;
      if (!row.includes(t('purchasesStateApproved')) && !row.includes(t('cashHubToPay'))) throw new Error('the bill ' + doc.ID + ' is there and not approved yet; look by hand');
      return { bill: doc.ID };
    }),
    act: async () => {
      if (ordered) {
        const { number } = book.of(ordered.id).gave;
        await owner.step('records the bill ' + doc.ID + ' of the order ' + number, async (app) => {
          await openOrder(app, t, number);
          await app.tap(t('bankOutRecordBill'));
          await app.fill(t('purchasesReference'), doc.ID);
          await fillDue(app, t, doc);
          await app.tap(t('purchasesSave'));
          await app.see(t('purchaseOrderStateReceived')); // the open form hides the order under it
          await app.tap(doc.ID);
          await app.see(t('purchasesSubmitAction'));
        });
      } else {
        await owner.step('records the bill ' + doc.ID + ' of "' + doc.Seller + '"', async (app) => {
          await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
          await app.tap(t('purchaseEntryAdd'));
          await app.tap(t('purchaseEntryUnpaid'));
          await app.choose(t('purchaseBillOptional', { label: t('purchasesSupplier') }), listedAs(file, doc.Seller));
          await app.fill(t('purchasesReference'), doc.ID);
          await fillDue(app, t, doc);
          await app.fill(t('purchasesGross'), Number(doc.EUR).toFixed(2));
          await chooseRate(app, t('expenseVatRate'), plan);
          await app.tap(t('purchaseBillMore'));
          await app.fill(t('purchasesDescription'), doc.Description);
          await app.tap(t('purchasesSave'));
          await app.see(t('purchaseEntryAdd'));
          await app.tap(doc.ID);
          await app.see(t('purchasesSubmitAction'));
        });
      }
      await owner.expectAmount(t('purchasesTotal') + ':', Math.round(Number(doc.EUR) * 100));
      await approve(owner, t);
      return { bill: doc.ID };
    },
  });
}

/** The number of the invoice whose page is open, once it is there. */
export async function numberShown(app, t) {
  const words = new RegExp(t('billInvoiceCard', { number: '' }).trim() + ' (' + NUMBER.source.replaceAll('\\b', '') + ')');
  for (let i = 0; i < 40; i++) {
    const number = words.exec((await app.words()).join('\n'))?.[1];
    if (number) return number;
    await app.sleep(500);
  }
  throw new Error('the page shows no number of the invoice');
}

/** Issues the invoice that [line] names to its customer; the number of the scenario stands in its text. */
export async function invoice(context, { line, plan }) {
  const { book, t, file } = context;
  const doc = documentOf(file, line);
  const customer = personIn(file, plan.id, doc.Buyer)?.name ?? listedAs(file, doc.Buyer);
  const owner = await ownerOf(context, plan);
  const listed = (app) => open(app, [t('uxNavSales')], t('featureInvoicing'));
  await book.once(line.id, {
    look: () => owner.step('looks whether the invoice ' + doc.ID + ' is there', async (app) => {
      await listed(app);
      await app.idle();
      if (!(await app.words()).some((words) => words.includes(customer))) return null;
      await app.tap(customer);
      await app.idle();
      const theirs = new Set((await app.words()).filter((words) => words.startsWith('button: ')).map((words) => NUMBER.exec(words)?.[0]).filter(Boolean));
      for (const number of theirs) {
        await app.tap(number);
        await numberShown(app, t);
        if ((await app.words()).some((words) => words.includes(doc.ID))) return { number };
        await listed(app);
        await app.tap(customer);
        await app.idle();
      }
      return null; // whatever is there names other documents of the scenario
    }),
    act: () => owner.step('issues the invoice ' + doc.ID + ' to "' + customer + '"', async (app) => {
      await listed(app);
      await app.idle();
      // the empty list says "New invoice", one with invoices in it only "New"
      if (await app.has(t('invoiceCreate'))) await app.tap(t('invoiceCreate'));
      else await app.tap(t('customerFiguresNew'), { exact: true });
      await app.idle();
      if (await app.has(t('invoiceNewGoodsOrServices'))) await app.tap(t('invoiceNewGoodsOrServices')); // asked only when a month can be billed too
      await app.choose(t('invoicingColCustomer'), customer);
      await app.fill(t('standaloneInvoiceLineDescription'), doc.ID + ' ' + doc.Description, { nth: -1 });
      await app.fill(t('standaloneInvoiceLineQuantity'), '1', { nth: -1 });
      await app.choose(t('standaloneInvoiceLineUnit'), t('standaloneUnitPiece'), { nth: -1 });
      await app.fill(t('standaloneInvoiceLinePrice'), Number(doc.EUR).toFixed(2), { nth: -1 });
      if (doc.Due) await app.fill(t('standaloneInvoiceDueDate'), typedDate(doc.Due)); // the scenario has days of its own for some
      await app.tap(t('standaloneInvoicePreview'));
      await app.see(euros(Math.round(Number(doc.EUR) * 100)));
      await app.tap(t('standaloneInvoiceIssue'));
      await app.idle();
      return { number: await numberShown(app, t) };
    }),
  });
}

/** [cents] as the app writes them. */
export const euros = (cents) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'EUR' }).format(cents / 100);

/** The line that made the invoice which [line] pays. */
const invoicedBy = (file, plan, line) => table(file, 'Calendar')
  .map((row) => ({ id: row.ID, business: row.Space, kind: row.Action, detail: row.Detail }))
  .find((l) => l.kind === 'Document' && l.business === plan.id && l.detail.startsWith(documentOf(file, line).ID));

/** Whether [line] pays an invoice or a pass that the book knows, in the money of the business. */
export function pays({ book, file }, { line, plan }) {
  const doc = documentOf(file, line);
  const gave = book.of(invoicedBy(file, plan, line)?.id)?.gave;
  return !!doc && doc.Seller === plan.id && doc.CCY === 'EUR' && !!(gave?.number || gave?.onMonth);
}

/** Whether what [line] matches is invoiced already: the payment of a pass waits for the bill of its month (months.mjs). */
export const matches = (context, the) => pays(context, the)
  && !context.book.of(invoicedBy(context.file, the.plan, the.line).id).gave.onMonth;

/** What the bank says of a payment by [party] for [doc], which has no number of the app yet. */
export const payment = (doc, party) => doc.ID + ' ' + party;

/** The payments of the day come as one statement: the first line of them brings it, the others are on it. */
export async function settle(context, { line, plan, all }) {
  const { book, t, file } = context;
  const payments = all.filter((l) => l.kind === 'Settlement' && pays(context, { line: l, plan }));
  const id = 'bank/' + plan.id + '/' + line.date;
  await book.once(id, {
    look: async () => null, // the app says of a statement it knows that it was imported before
    act: async () => {
      const owner = await ownerOf(context, plan);
      await startOver(owner, t); // the page of the bank does not know the new invoices yet
      await readStatement(owner, t, payments.map((l) => ({
        date: l.date, amount: Number(documentOf(file, l).EUR).toFixed(2),
        text: matches(context, { line: l, plan }) ? book.of(invoicedBy(file, plan, l).id).gave.number + ' ' + l.party : payment(documentOf(file, l), l.party),
      })));
      return { lines: payments.map((l) => l.id) };
    },
  });
  if (!book.of(id).gave.lines.includes(line.id)) throw new Error(line.id + ': its payment is not on the statement of the day');
  await book.once(line.id, { look: async () => null, act: async () => ({ by: id }) });
}

/** Confirms that the payments of the day settle their invoices, all of them at once. */
export async function match(context, { line, plan, all }) {
  const { book, t, file } = context;
  const sure = all.filter((l) => l.kind === 'Bank match' && matches(context, { line: l, plan }));
  const cents = sure.reduce((sum, l) => sum + Math.round(Number(documentOf(file, l).EUR) * 100), 0);
  const id = 'match/' + plan.id + '/' + line.date;
  await book.once(id, {
    look: byHand(line),
    act: async () => {
      const owner = await ownerOf(context, plan);
      await owner.step('confirms ' + sure.length + ' sure matches', async (app) => {
        const confirm = t('bankSureConfirm', { count: sure.length, total: euros(cents) });
        await app.tap(confirm);
        await app.see(t('bankBatchTitle'));
        await app.tap(confirm); // the question's own button says the same
        await app.see(t('bankLineMatched', { number: book.of(invoicedBy(file, plan, sure.at(-1)).id).gave.number }));
      });
      return { lines: sure.map((l) => l.id) };
    },
  });
  if (!book.of(id).gave.lines.includes(line.id)) throw new Error(line.id + ': it was not among the matches of the day');
  await book.once(line.id, { look: async () => null, act: async () => ({ by: id }) });
}
