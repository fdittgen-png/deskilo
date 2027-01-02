// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a business of the town buys, bills and is paid: orders with their goods and bills, bills without goods, invoices,
// and the payments on the statement of the bank. The amounts are those of the scenario, tax included.
import { open, readStatement, startOver, typedDate } from '../walk/ways.mjs';
import { broughtBefore, doubtful, numbersOf, throughStatements, walked, wordsThrough } from './before.mjs';
import { personIn } from './people.mjs';
import { invoiceTotal, ownWords, sameTotal, vatInPrice } from './prices.mjs';
import { documentNumber, table } from './reader.mjs';
import { giveCountry } from './customers.mjs';
import { MAIN } from './shelves.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt } from './stops.mjs';
import { asideOf } from './unbilled.mjs';

/** The number of an order or of an invoice in the words of a page. */
const NUMBER = /\b[A-Z]{2,}-\d{4}-\d+\b/;

/** Says in the details of the last line that its price has the VAT in it, as every price of the scenario; who charges none is not asked. */
export async function priceWithVat(app, t, plan) {
  if (!vatInPrice(plan)) return;
  if (!await app.has(t('standaloneInvoiceLineGross'))) await app.tap(t('lineMore'), { nth: -1 }); // an item of the stock has opened them already
  await app.set(t('standaloneInvoiceLineGross'), true, { nth: -1 });
}

/** Refuses a page whose [words] have the amount [cents] of the scenario with VAT on top of it: the net amount beside it looks right. */
export function noVatOnTop(words, cents) {
  const more = euros(Math.round(cents * USUAL_RATE));
  if (ownWords(words).some((one) => one.includes(more))) throw new Error('the page says ' + more + ': the VAT was put on top of ' + euros(cents));
}

/** The usual rate, which the prices of a business that charges VAT have in them. */
const USUAL_RATE = 1.2;

/** The document that [line] of the scenario [file] names, such as "F00001 · Dues", or undefined. */
export function documentOf(file, line) {
  const number = documentNumber(line.detail);
  return number && table(file, 'Documents').find((d) => d.ID === number);
}

/** Whether [line] asks money without a bill, such as wages, or for somebody whom the plan leaves out of the suppliers. */
export const ofNoSupplier = (file, { line, plan }) => {
  const doc = documentOf(file, line);
  return doc?.Buyer === plan.id && (!!plan.outfit?.leaveOut?.includes(doc.Seller) || !!asideOf(doc.Description));
};

/** The name that [who], a buyer or a seller of a document, has in the lists: a business of the town is written there by its whole name. */
const listedAs = (file, who) => table(file, 'Workspaces').find((w) => w.ID === who)?.Business ?? who;

/** The bill for the goods that [line], an order or its delivery, moves: {supplier, item, quantity, gross, number}, or undefined. */
export function goodsOf(file, line) {
  const quantity = String(Math.abs(Number(line.qty)));
  const bill = table(file, 'Documents').find((d) =>
    d.Link === line.link && d.Buyer === line.business && d.Description.endsWith(' × ' + quantity));
  return bill && { supplier: bill.Seller, item: bill.Description.split(' × ')[0], quantity, gross: Number(bill.EUR), number: bill.ID };
}

/**
 * What the invoice of [line] takes from the stock: {item, quantity, price} with the price of one piece, or undefined. The plan
 * says under "fromStock" which item stands behind a word of the scenario, as {"Lunch": "Meal kit"}: the app takes the goods
 * out with the invoice, so nobody has to take them out once more.
 */
export function fromStock(file, { line, plan }) {
  const doc = documentOf(file, line), [, word, quantity] = /^(.+) × (\d+)$/.exec(doc?.Description ?? '') ?? [];
  if (doc?.Seller !== plan.id || !Object.hasOwn(plan.outfit?.fromStock ?? {}, word)) return undefined;
  const cents = Number(doc.EUR) * 100 / Number(quantity);
  return Math.abs(cents - Math.round(cents)) > 1e-6 ? undefined : { item: plan.outfit.fromStock[word], quantity, price: (Math.round(cents) / 100).toFixed(2) };
}

/** The price of one piece as the scenario has it, with any VAT in it. */
export function priceOf({ gross, quantity }) {
  const price = gross / Number(quantity);
  if (Math.abs(price * 100 - Math.round(price * 100)) > 1e-6) throw new Error('a price of ' + price + ' has more than two decimals');
  return price.toFixed(2);
}

/** Chooses the usual rate for a purchase; who charges no VAT deducts none and is not asked. */
async function chooseRate(app, field, plan) {
  if (plan.outfit.identity?.vatId) await app.choose(field, 'Taux normal 20 %', { nth: -1 });
}

/** States the day on which the bill [doc] of the scenario is due; without one the app works it out from its terms. */
async function fillDue(app, t, doc) {
  if (doc.Due) await app.fill(t('purchaseBillOptional', { label: t('purchasesDueDate') }), typedDate(doc.Due));
}

/** The order for goods that belongs to [line], from the lines [all] of the same day and business. */
const orderOf = (all, line) => all.find((l) => l.kind === 'PO' && l.link === line.link);

/** What a step asks when nobody knows whether it was done: a second bill or invoice would be worse than a stop. */
const byHand = (line) => async () => { throw new Doubt(line.id + ': it is not known whether this was done; look at the pages by hand'); };

/** Opens the page of the order [number] from the list of the orders. */
export async function openOrder(app, t, number) {
  await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
  await app.tap(number);
}

/**
 * The order at [supplier] in the list of the orders that no line of the business of [plan] has, of whatever day, or null:
 * the order of the day before at the same supplier is not the one of today.
 */
export async function orderThere(app, t, { book, file }, plan, supplier) {
  await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
  await app.idle();
  const known = table(file, 'Calendar').filter((row) => row.Space === plan.id).map((row) => book.of(row.ID)?.gave?.number).filter(Boolean);
  const row = (await app.words()).find((line) => line.includes(supplier) && !known.some((number) => line.includes(number)));
  return row ? { number: NUMBER.exec(row)?.[0] } : null;
}

/** Orders the goods of [line] at their supplier and marks the order as sent. */
export async function order(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context;
  const goods = goodsOf(file, line), supplier = listedAs(file, goods.supplier);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the order is there', (app) => orderThere(app, t, context, plan, supplier)),
    act: () => owner.step('orders ' + goods.quantity + ' of "' + goods.item + '" at "' + supplier + '"', async (app) => {
      await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
      await app.tap(t('purchaseOrderNew'));
      await app.choose(t('purchaseOrderSupplier'), supplier);
      // what the business does not sell itself is no item of its list: a meal for its people is ordered in words
      if (plan.outfit.items?.some(({ name }) => name === goods.item)) await app.choose(t('purchaseOrderItem'), goods.item, { nth: -1 });
      else await app.fill(t('purchaseOrderDescription'), line.detail, { nth: -1 });
      await app.fill(t('purchasesQuantity'), goods.quantity, { nth: -1 });
      // the switch comes with the rate, and the field of the price takes its other name from the switch
      await chooseRate(app, t('purchaseOrderSummaryVat'), plan);
      if (vatInPrice(plan)) await app.set(t('standaloneInvoiceLineGross'), true, { nth: -1 });
      await app.fill(t('purchaseOrderColumnPriceWithTax'), priceOf(goods), { nth: -1 });
      await app.tap(t('purchaseOrderSaveSent'));
      await app.see(t('purchaseOrderReceive'));
      const number = NUMBER.exec((await app.words()).join('\n'))?.[0];
      if (!number) throw new Error('the page of the order shows no number');
      return { number };
    }),
  });
}

/** Records that the goods of [line] arrived, on the page of their order. */
export async function receive(context, { line, plan, all }, asOwner = ownerOf) {
  const { book, t } = context;
  const { number } = book.of(orderOf(all, line).id).gave;
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the goods of ' + number + ' are here', async (app) => {
      await openOrder(app, t, number);
      await app.idle();
      return await app.has(t('purchaseOrderStateReceived')) ? { number } : null;
    }),
    act: () => owner.step('records the delivery of ' + number, async (app) => {
      await openOrder(app, t, number);
      await app.tap(t('purchaseOrderReceive'));
      // with several places the app proposes none, and the question comes once they are read; goods in words go to no place, so the sheet does not ask
      if (plan.outfit?.shelves && await app.reaches(t('stockPutAwayWholePlace'), { timeout: line.kind === 'Stock' ? 15000 : 3000 })) await app.choose(t('stockPutAwayWholePlace'), MAIN);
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
  const ordered = / × \d+$/.test(documentOf(context.file, line).Description) && orderOf(all, line);
  return recordBill(context, { line, plan, order: ordered && context.book.of(ordered.id).gave.number });
}

/** Records the bill of [line] and approves it: that of the order with the number [order], from its page, or one without an order. */
export async function recordBill(context, { line, plan, order }) {
  const { book, t, file } = context;
  const doc = documentOf(file, line);
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the bill ' + doc.ID + ' is there', async (app) => {
      await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
      await app.idle();
      const row = (await app.words()).find((words) => words.startsWith('button: ') && words.includes(' ' + doc.ID + ' '));
      if (!row) return null;
      if (!row.includes(t('purchasesStateApproved')) && !row.includes(t('cashHubToPay'))) throw new Doubt('the bill ' + doc.ID + ' is there and not approved yet; look by hand');
      return { bill: doc.ID };
    }),
    act: async () => {
      if (order) {
        await owner.step('records the bill ' + doc.ID + ' of the order ' + order, async (app) => {
          await openOrder(app, t, order);
          await app.tap(t('bankOutRecordBill'));
          await app.fill(t('purchasesReference'), doc.ID);
          await fillDue(app, t, doc);
          await app.tap(t('purchasesSave'));
          // the open form hides the order under it; one of which a bottle was refused is received in part
          if (!await app.reaches(t('purchaseOrderStatePartlyReceived'), { timeout: 1000 })) await app.see(t('purchaseOrderStateReceived'));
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

/** Opens the list of the invoices of the business. */
export const openInvoices = (app, t) => open(app, [t('uxNavSales')], t('featureInvoicing'));

/** The name that the customer of the document [doc] has in the lists of the business of [plan]. */
export const customerOf = (file, plan, doc) => personIn(file, plan.id, doc.Buyer)?.name ?? listedAs(file, doc.Buyer);

/** How [words] write the name [who], such as "Ada EXAMPLE" for Ada Example: the lists set the surname of a person in capitals. */
export function shownAs(words, who) {
  for (const one of words.map((each) => each.normalize('NFC'))) {
    const at = one.toLowerCase().indexOf(who.normalize('NFC').toLowerCase());
    if (at >= 0) return one.slice(at, at + who.normalize('NFC').length);
  }
  return undefined;
}

/** Issues the invoice that [line] names to its customer; the number of the scenario stands in its text. */
export async function invoice(context, { line, plan }) {
  const { book, t, file } = context;
  const doc = documentOf(file, line);
  const customer = customerOf(file, plan, doc);
  const owner = await ownerOf(context, plan);
  const listed = (app) => openInvoices(app, t);
  const known = numbersOf(context, plan), due = Math.round(Number(doc.EUR) * 100), goods = fromStock(file, { line, plan });
  const place = goods && table(file, 'Workspaces').find((w) => w.ID === doc.Buyer)?.Area?.split(' · ');
  if (goods && !place?.[1]) throw new Error('the scenario does not say in which country "' + doc.Buyer + '" is');
  if (goods) await giveCountry(context, owner, plan, { id: doc.Buyer, name: customer, city: place[0], postalCode: place[1] });
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the invoice ' + doc.ID + ' is there', async (app) => {
      await listed(app);
      await app.idle();
      if (await app.hasField(t('recordsFilter'))) await app.fill(t('recordsFilter'), customer); // a long list holds only the rows in view
      await app.idle();
      const row = shownAs((await app.words()).filter((words) => !/^field: | of \d+ shown · /.test(words)), customer); // what was typed stands in the field and below the list
      if (!row) return null;
      await app.tap(row);
      await app.idle();
      const theirs = new Set((await app.words()).filter((words) => words.startsWith('button: ')).map((words) => NUMBER.exec(words)?.[0]).filter((number) => number && !known.has(number)));
      for (const number of theirs) {
        await app.tap(number);
        await numberShown(app, t);
        if ((await app.words()).some((words) => words.includes(doc.ID))) {
          sameTotal(line, number, await invoiceTotal(app, t), due); // a wrong one is there, but it is not this line's yet
          return { number };
        }
        doubtful(line, '"' + customer + '" has the invoice ' + number + ' without ' + doc.ID);
      }
      return null; // the lines of the book made whatever is there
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
      if (goods) await app.choose(t('standaloneInvoiceLineGoods'), goods.item, { nth: -1 }); // first: the item brings its own name, unit and price
      await app.fill(t('standaloneInvoiceLineDescription'), doc.ID + ' ' + doc.Description, { nth: -1 });
      await app.fill(t('standaloneInvoiceLineQuantity'), goods?.quantity ?? '1', { nth: -1 });
      if (!goods) await app.choose(t('standaloneInvoiceLineUnit'), t('standaloneUnitPiece'), { nth: -1 });
      await app.fill(t('standaloneInvoiceLinePrice'), goods?.price ?? Number(doc.EUR).toFixed(2), { nth: -1 });
      await priceWithVat(app, t, plan);
      if (doc.Due) await app.fill(t('standaloneInvoiceDueDate'), typedDate(doc.Due)); // the scenario has days of its own for some
      await app.tap(t('standaloneInvoicePreview'));
      await app.see(euros(due));
      noVatOnTop(await app.words(), due);
      await app.tap(t('standaloneInvoiceIssue'));
      await app.idle();
      const number = await numberShown(app, t);
      sameTotal(line, number, await invoiceTotal(app, t), due);
      return { number };
    }),
  });
}

/** [cents] as the app writes them. */
export const euros = (cents) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'EUR' }).format(cents / 100);

/** The line that made the invoice, or brought the bill, which [line] pays, or undefined: money given back pays none. */
export const invoicedBy = (file, plan, line) => {
  const doc = documentOf(file, line);
  return doc && table(file, 'Calendar').map((row) => ({ id: row.ID, business: row.Space, kind: row.Action, detail: row.Detail }))
    .find((l) => ['Document', 'Supplier bill'].includes(l.kind) && l.business === plan.id && l.detail.startsWith(doc.ID));
};

/** Whether [line] pays an invoice or a pass that the book knows, in the money of the business. */
export function pays({ book, file }, { line, plan }) {
  const doc = documentOf(file, line);
  const gave = book.of(invoicedBy(file, plan, line)?.id)?.gave;
  return !!doc && doc.Seller === plan.id && doc.CCY === 'EUR' && !!(gave?.number || gave?.onMonth);
}

/** Whether what [line] matches is invoiced already: the payment of a pass waits for the bill of its month (months.mjs). */
export const matches = (context, the) => pays(context, the)
  && !context.book.of(invoicedBy(context.file, the.plan, the.line).id).gave.onMonth;

/** Whether [line] pays, or matches the payment of, a supplier's bill that the book knows, in the money of the business. */
export function paysSupplier({ book, file }, { line, plan }) {
  const doc = documentOf(file, line);
  return doc?.Buyer === plan.id && doc.CCY === 'EUR' && book.of(invoicedBy(file, plan, line)?.id)?.state === 'done';
}

/** Whether the match of [line] stands for the payment too: between two businesses of the town only the seller has a line for that. */
const isBuyersOnly = (file, { line, plan }) => line.kind === 'Bank match' && documentOf(file, line)?.Buyer === plan.id
  && !table(file, 'Calendar').some((row) => row.Space === plan.id && row.Action === 'Settlement' && row.Detail.startsWith(documentOf(file, line).ID));

/** Whether [line] is money that leaves the bank: for a bill, or for somebody who sends none, such as wages. */
const leaves = (context, the) => paysSupplier(context, the) || ofNoSupplier(context.file, the);

/** Whether the bank has [line] on the statement of its day: the payment of a customer, or one to a supplier. */
export const onStatement = (context, the) => (the.line.kind === 'Bank match' ? isBuyersOnly(context.file, the) && paysSupplier(context, the) : pays(context, the) || leaves(context, the));

/** What the bank says of a payment by or to [party] for [doc], by the ID of the scenario; a bill has it as its number too. */
export const payment = (doc, party) => doc.ID + ' ' + party;

/** Reads the payments of the day of [line] in as one statement, once, and answers its ID in the book; [line] has to be on it. */
async function bringStatement(context, { line, plan, all }) {
  const { book, file } = context, id = 'bank/' + plan.id + '/' + line.date;
  const payments = all.filter((l) => ['Settlement', 'Bank match'].includes(l.kind) && onStatement(context, { line: l, plan }));
  await readPayments(context, { id, plan, line, payments, first: true });
  const had = book.of(id).gave.lines;
  if (had.includes(line.id)) return id;
  // the invoice was written only after the bank had told of its day: what was missing comes as a second statement
  const late = payments.filter((l) => !had.includes(l.id));
  if (!late.some((l) => l.id === line.id)) throw new Error(line.id + ': its payment is not on the statement of the day');
  await readPayments(context, { id: id + '/late/' + line.id, plan, line, payments: late });
  book.write(id, { state: 'done', gave: { lines: [...had, ...late.map((l) => l.id)] } });
  return id;
}

/** Reads the [payments] of the day of [line] in as the statement [id], once. */
async function readPayments(context, { id, plan, line, payments, first = false }) {
  const { book, t, file } = context, gave = { lines: payments.map((l) => l.id) };
  await book.once(id, {
    first,
    look: async () => (await ownerOf(context, plan)).step('looks whether the bank has the payments of ' + line.date, async (app) =>
      (await broughtBefore(app, t, line, payments.map((l) => documentOf(file, l).ID)) ? gave : null)),
    act: async () => {
      const owner = await ownerOf(context, plan);
      await startOver(owner, t); // the page of the bank does not know the new invoices yet
      await readStatement(owner, t, payments.map((l) => ({
        date: l.date, amount: (leaves(context, { line: l, plan }) ? '-' : '') + Number(documentOf(file, l).EUR).toFixed(2),
        text: (matches(context, { line: l, plan }) ? book.of(invoicedBy(file, plan, l).id).gave.number + ' ' : '') + payment(documentOf(file, l), l.party),
      })));
      return gave;
    },
  });
}

/** The payments of the day come as one statement: the first line of them brings it, the others are on it. */
export async function settle(context, the) {
  const id = await bringStatement(context, the);
  await context.book.once(the.line.id, { look: async () => null, act: async () => ({ by: id }) });
}

/** Whether the customer of [line] named an invoice that was cancelled since (corrections.mjs): the bank is not sure of its match. */
const namesCancelled = ({ book, file }, plan, line) => !!book.of('corrected/' + plan.id + '/' + invoicedBy(file, plan, line)?.id)?.gave
  && !!book.of('bank/' + plan.id + '/' + line.date)?.gave?.lines.some((id) => documentIn(file, id) === documentOf(file, line)?.ID);

/** The document that the line [id] of the scenario [file] names. */
const documentIn = (file, id) => documentNumber(table(file, 'Calendar').find((row) => row.ID === id)?.Detail);

/**
 * Brings the movement that says [text] onto the open page of the bank and answers its row: the statement of the day of
 * [line] first, then down to it, since a statement holds only the movements in view.
 */
export async function movementRow({ book, t, file, windows }, { line, plan }, who, app, text) {
  const row = (words) => words.find((one) => one.includes(text)), there = row(await app.words());
  if (there) return there;
  const ofDay = book.of('bank/' + plan.id + '/' + line.date)?.gave?.lines?.map((id) => documentIn(file, id)).filter(Boolean) ?? [];
  const isIt = (words) => words.some((one) => one.includes(text) || ofDay.some((id) => one.includes(id + ' ')));
  await throughStatements(app, t, isIt, { day: line.date }) || await throughStatements(app, t, isIt);
  const found = row(await wordsThrough(app, () => windows.scroll(who), (words) => !!row(words)));
  if (!found) throw new Error(line.id + ': the bank has no movement "' + text + '" in ' + walked.slice(0, 4).join('; '));
  return found;
}

/** Chooses the invoice of [line] for its payment by hand, the way an owner does when the payment names another one. */
async function matchAlone(context, { line, plan }) {
  const { book, t, file } = context, doc = documentOf(file, line);
  const { number } = book.of(invoicedBy(file, plan, line).id).gave, text = payment(doc, line.party);
  const amount = euros(Math.round(Number(doc.EUR) * 100)), done = t('bankLineMatched', { number });
  const owner = await ownerOf(context, plan);
  const show = (app) => movementRow(context, { line, plan }, owner.who, app, text);
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the payment "' + text + '" is matched', async (app) => ((await show(app)).includes(done) ? { by: number } : null)),
    act: () => owner.step('matches the payment "' + text + '" with ' + number, async (app) => {
      await show(app);
      await app.tap(text);
      await app.idle();
      // where the bank is sure, the page has the right invoice with its amount already, and only waits to be confirmed
      if (!await app.hasField(t('bankReviewAmount', { number }))) {
        await app.fill(t('bankReviewSearch'), number); // the list of all open invoices holds only the rows in view
        await app.tap(number);
      }
      await app.see(t('bankSplitReviewTitle'));
      await app.tap(t('bankReviewConfirm', { count: 1, amount }));
      await app.see(done);
      return { by: number };
    }),
  });
}

/** Confirms that the payments of the day settle their invoices, all of them at once; one that names a cancelled invoice alone. */
export async function match(context, { line, plan, all }) {
  const { book, t, file } = context;
  if (namesCancelled(context, plan, line)) return matchAlone(context, { line, plan });
  const sure = all.filter((l) => l.kind === 'Bank match' && matches(context, { line: l, plan }) && !namesCancelled(context, plan, l));
  const cents = sure.reduce((sum, l) => sum + Math.round(Number(documentOf(file, l).EUR) * 100), 0);
  const id = 'match/' + plan.id + '/' + line.date;
  const confirm = t('bankSureConfirm', { count: sure.length, total: euros(cents) });
  /** The words of the statement down to its button, which stands below the payments. */
  const toButton = (app, owner) => wordsThrough(app, () => context.windows.scroll(owner.who), (words) => words.some((one) => one.includes(confirm)));
  const settled = (l) => t('bankLineMatched', { number: book.of(invoicedBy(file, plan, l).id).gave.number });
  await book.once(id, {
    first: true,
    look: async (known) => {
      const owner = await ownerOf(context, plan);
      const words = await owner.step('looks whether a payment is matched already', async (app) => {
        // a run that was stopped, or a window that is new, does not stand on the statement any more
        const isIt = (all) => all.some((one) => one.includes(payment(documentOf(file, sure[0]), sure[0].party)));
        await throughStatements(app, t, isIt, { day: line.date }) || await throughStatements(app, t, isIt);
        return known ? toButton(app, owner) : app.words();
      });
      const there = sure.filter((l) => words.some((said) => said.includes(settled(l))));
      if (known && there.length === sure.length) return { lines: sure.map((l) => l.id) };
      if (known && !words.some((said) => said.includes(confirm))) return byHand(line)();
      return there.length ? doubtful(there[0], 'its payment is matched already') : null;
    },
    act: async () => {
      const owner = await ownerOf(context, plan);
      await owner.step('confirms ' + sure.length + ' sure matches', async (app) => {
        await toButton(app, owner);
        await app.tap(confirm);
        await app.see(t('bankBatchTitle'));
        await app.tap(confirm); // the question's own button says the same
        await app.see(settled(sure.at(-1)));
      });
      return { lines: sure.map((l) => l.id) };
    },
  });
  if (!book.of(id).gave.lines.includes(line.id)) return matchAlone(context, { line, plan }); // it came onto the statement after the others were matched
  await book.once(line.id, { look: async () => null, act: async () => ({ by: id }) });
}

/** Confirms that the payment on the bank account pays the supplier's bill of [line], the whole of it. */
export async function matchSupplier(context, the) {
  const { line, plan } = the, { book, t, file } = context;
  if (isBuyersOnly(file, the)) await bringStatement(context, the);
  const doc = documentOf(file, line), text = payment(doc, line.party);
  const settles = t('bankReviewSettles', { numbers: doc.ID });
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the bill ' + doc.ID + ' is paid', async (app) => {
      await movementRow(context, { line, plan }, owner.who, app, text);
      return (await app.words()).some((one) => one.includes(settles)) ? { bill: doc.ID } : null;
    }),
    act: () => owner.step('pays the bill ' + doc.ID + ' of "' + line.party + '" with its movement', async (app) => {
      await app.tap(text);
      await app.see(t('bankSplitReviewTitle')); // the bank's text names the bill, so it is chosen
      await app.tap(t('bankOutConfirmBill', { amount: euros(Math.round(Number(doc.EUR) * 100)), number: doc.ID }));
      await app.see(settles);
      return { bill: doc.ID };
    }),
  });
}
