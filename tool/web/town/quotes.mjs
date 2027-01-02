// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an office of the town sells by quote: the quote is written and sent, the answer of the customer is recorded, the
// order is made from it, and the hours of a project are billed from its page. The amounts are those of the scenario, tax included.
import { open } from '../walk/ways.mjs';
import { doubtful, numbersOf } from './before.mjs';
import { soon } from './classes.mjs';
import { giveCountry } from './customers.mjs';
import { invoiceTotal, sameTotal, totalIn, vatInPrice } from './prices.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt } from './stops.mjs';
import { documentOf, euros, invoice, noVatOnTop, numberShown, priceWithVat } from './trade.mjs';

/** The number of a quote or of an order in the words of a page. */
const NUMBER = /\b[A-Z]{2,}-\d{4}-\d+\b/;

/** The lines of the scenario [file] with the link of [line], in its business. */
const linked = (file, line) => table(file, 'Calendar').filter((row) => row.Space === line.business && row.Link === line.link);

/**
 * What the quote of [line] offers: {text, quantity, price, unit}. One with a cap offers that many hours at its price for the
 * hour; one for goods offers the pieces that its order names, whose price together is that of the scenario.
 */
export function offerOf(file, line) {
  const text = line.detail.split(' · ')[0], price = Number(line.qty);
  const cap = /cap (\d+) h/.exec(line.detail)?.[1];
  if (cap) return { text, quantity: cap, price: price.toFixed(2), unit: 'standaloneUnitHour' };
  const pieces = Number(linked(file, line).find((row) => row.Action === 'Sales order')?.Qty) || 1;
  if (Math.abs(price * 100 / pieces - Math.round(price * 100 / pieces)) > 1e-6) throw new Error('a price of ' + price / pieces + ' has more than two decimals');
  return { text, quantity: String(pieces), price: (price / pieces).toFixed(2), unit: 'standaloneUnitPiece' };
}

/**
 * The item of the stock that the quote of [line] offers, or undefined. The plan says under "fromStock" what stands behind the words; and the
 * scenario has to take it out of the stock with the same link: what a supplier sends to the customer himself never lies in it.
 */
export function goodsOffered(file, line, plan) {
  const { text } = offerOf(file, line), known = plan.outfit?.fromStock ?? {};
  return Object.hasOwn(known, text) && linked(file, line).some((row) => row.Action === 'Stock' && row.Detail === 'Issue' && row.Party === known[text]) ? known[text] : undefined;
}

/** What an offer of offerOf comes to with VAT, in cents. */
export const centsOf = ({ price, quantity }) => Math.round(Number(price) * 100 * Number(quantity));

/** Whether the business of [plan] writes quotes, and makes orders from them. */
export const quotes = (_, { plan }) => !!plan.functions?.includes('featureCustomerQuotesTitle');
export const ordersFromQuotes = (context, the) => quotes(context, the) && the.plan.functions.includes('featureSalesOrdersTitle') && !!quoteFor(context.file, the.line);

/** The ID of the quote that the order of [line] comes from, or undefined. */
export const quoteFor = (file, line) => linked(file, line).find((row) => row.Action === 'Quote' && row.Party === line.party)?.ID;

/** The number that the page says, which [known] does not have yet. */
async function newNumber(app, known = new Set()) {
  const number = (await app.words()).map((words) => NUMBER.exec(words)?.[0]).find((one) => one && !known.has(one));
  if (!number) throw new Error('the page shows no number');
  return number;
}

/**
 * The number of the quote or order that a run made for [line] and did not write down, from the list [title]: the only one of
 * its customer that the book does not know, over [cents]. One of another amount ends the run; null where there is none.
 */
async function madeBefore(app, t, title, line, cents, known) {
  await open(app, [t('uxNavSales')], t(title));
  await app.idle();
  const row = (await app.words()).find((words) => words.startsWith('button: ') && words.includes(line.party) && NUMBER.test(words) && !known.has(NUMBER.exec(words)[0]));
  if (!row) return null;
  if (!row.includes(euros(cents))) doubtful(line, '"' + row.slice('button: '.length) + '" is there');
  return { number: NUMBER.exec(row)[0] };
}

/** Fills the one line of a quote or an order with [offer]; [goods] is the item of the stock that it sells, or undefined. */
async function fillOffer(app, t, { offer, goods, plan }) {
  if (goods && await app.reaches(t('handoverField'), { timeout: 3000 })) await app.choose(t('handoverField'), t('handoverModePickup')); // else the delivery asks for an address
  if (goods) await app.choose(t('standaloneInvoiceLineGoods'), goods, { nth: -1 }); // first: the item brings its own name, unit and price
  await app.fill(t('standaloneInvoiceLineDescription'), offer.text, { nth: -1 });
  await app.fill(t('standaloneInvoiceLineQuantity'), offer.quantity, { nth: -1 });
  if (!goods) await app.choose(t('standaloneInvoiceLineUnit'), t(offer.unit), { nth: -1 });
  await app.fill(t('standaloneInvoiceLinePrice'), offer.price, { nth: -1 });
  await priceWithVat(app, t, plan);
}

/**
 * Gives the confirmed order of the line with the ID [order] its item of the stock, when it was written in words alone: a
 * confirmed order never changes, so this is its next revision, over the same amount. One that names its goods is left alone.
 */
export async function nameGoods(context, { line, plan, order }, asOwner = ownerOf) {
  const { book, t, file } = context, { number } = book.of(order).gave;
  const row = table(file, 'Calendar').find((one) => one.ID === quoteFor(file, line));
  if (!row || book.of(row.ID)?.gave?.goods) return;
  const asked = { business: plan.id, link: row.Link, detail: row.Detail, qty: row.Qty }, offer = offerOf(file, asked), goods = goodsOffered(file, asked, plan);
  const owner = await asOwner(context, plan);
  await giveCountry(context, owner, plan, { id: line.party, name: line.party });
  /** Opens the order in the list. */
  const show = async (app) => {
    await open(app, [t('uxNavSales')], t('ordersTitle'));
    await app.tap(number);
    await app.see(t('orderStatusConfirmed'));
  };
  /** Whether the page has goods, delivered or not; it says so a moment after it says the rest. */
  const hasGoods = async (app) => {
    const names = ['button: ' + t('goodsDeliverAction'), t('goodsDeliveredTitle')];
    for (let i = 0; i < 8; i++) {
      if ((await app.words()).some((one) => names.some((name) => one === name || one.startsWith(name + ' · ')))) return true;
      await app.sleep(500);
    }
    return false;
  };
  await book.once(order + '/goods', {
    first: true,
    look: () => owner.step('looks whether ' + number + ' names its goods', async (app) => {
      await show(app);
      return await hasGoods(app) ? { goods } : null;
    }),
    act: () => owner.step('names "' + goods + '" on ' + number, async (app) => {
      await show(app);
      if (await app.reaches(t('salesGoOnEditing'), { timeout: 3000 })) await app.tap(t('salesGoOnEditing')); // a revision that was begun
      else {
        await app.tap('More', { exact: true });
        await app.tap(t('quoteAmend'), { exact: true });
      }
      await app.see(t('standaloneInvoiceLineDescription'));
      if (!await app.reaches(t('standaloneInvoiceLineGoods'), { timeout: 3000 })) await app.tap(t('lineMore')); // a line that is filled folds it
      await fillOffer(app, t, { offer, goods, plan });
      await app.tap(t('orderConfirm'));
      if (!await hasGoods(app)) throw new Error(number + ' has no goods after its revision');
      sameTotal(line, number, totalIn(await app.words()), centsOf(offer));
      return { goods };
    }),
  });
}

/** Writes the quote of [line] to its customer and sends it; [asOwner] stands in for the owner's window in a test. */
export async function sendQuote(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, offer = offerOf(file, line), goods = goodsOffered(file, line, plan);
  const owner = await asOwner(context, plan);
  // whoever fetches the goods at the counter takes them in the country of the shop; the app confirms no order of goods without one
  if (goods) await giveCountry(context, owner, plan, { id: line.party, name: line.party });
  await book.once(line.id, {
    look: () => owner.step('looks whether the quote to "' + line.party + '" is there', (app) => madeBefore(app, t, 'quotesTitle', line, centsOf(offer), numbersOf(context, plan))),
    act: () => owner.step('offers "' + offer.text + '" to "' + line.party + '"', async (app) => {
      await open(app, [t('uxNavSales')], t('quotesTitle'));
      await app.tap(t('quotesNew'));
      await app.choose(t('invoicingColCustomer'), line.party);
      await fillOffer(app, t, { offer, goods, plan });
      await app.tap(t('quoteSend'));
      await app.see(t('quoteRecordAnswer'));
      noVatOnTop(await app.words(), centsOf(offer));
      const number = await newNumber(app, numbersOf(context, plan)); // the list beside it has those of before
      sameTotal(line, number, totalIn(await app.words()), centsOf(offer));
      return { number, ...(goods ? { goods } : {}) };
    }),
  });
}

/** Records that the customer of [line] accepted the quote, and makes the order from it; [asOwner] is for a test. */
export async function makeOrder(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context, quote = book.of(quoteFor(file, line)).gave.number;
  const offered = table(file, 'Calendar').find((row) => row.ID === quoteFor(file, line));
  const due = centsOf(offerOf(file, { business: plan.id, link: offered.Link, detail: offered.Detail, qty: offered.Qty }));
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the order of ' + quote + ' is there', async (app) => {
      const there = await madeBefore(app, t, 'ordersTitle', line, due, numbersOf(context, plan));
      return there && { ...there, quote };
    }),
    act: () => owner.step('makes the order of the quote ' + quote, async (app) => {
      await open(app, [t('uxNavSales')], t('quotesTitle'));
      await app.tap(quote);
      await app.tap(t('quoteRecordAnswer'));
      await app.see(t('quoteAnswerAccepted'));
      await app.tap(t('quoteRecordAnswer')); // the sheet's own button says the same
      await app.see(t('quoteStatusAccepted'));
      await app.tap(t('quoteMakeOrder'));
      await app.idle();
      // the page of the order may come late: it is a draft until somebody confirms it, and nothing can be delivered or invoiced before
      if (await app.reaches(t('orderConfirm'), { timeout: 15000 })) {
        await app.tap(t('orderConfirm'));
        await app.idle();
        if (!await soon(app, (words) => !words.includes('button: ' + t('orderConfirm')))) throw new Error('the order of ' + quote + ' is still a draft');
      }
      await soon(app, (words) => !words.includes(t('orderAmountsOnConfirm'))); // until then the only amounts on the page are those of other orders
      const number = await newNumber(app, new Set([quote, ...numbersOf(context, plan)]));
      sameTotal(line, number, totalIn(await app.words()), due);
      return { number, quote };
    }),
  });
}

/** The project of [plan] whose hours the document of [line] bills, or undefined. */
const billedProject = ({ file }, { line, plan }) => {
  const doc = documentOf(file, line);
  return doc?.Seller === plan.id && / · \d+ h × /.test(doc.Description) ? plan.outfit?.projects?.find((p) => p.about && doc.Description.startsWith(p.about)) : undefined;
};

/** Whether the document of [line] bills the hours of a project of the plan. */
export const billsProject = (context, the) => !!billedProject(context, the);

/**
 * Bills what is ready on the project of [line] and issues the invoice. An amount that is not the one of the scenario is not
 * issued. A business whose prices have the VAT in them writes an invoice of its own instead: a project knows only a price
 * before VAT in whole cents (50.00 would be 41.6666...), and an invoice from it takes at most 100 entries, a line each.
 */
export async function billProject(context, the) {
  const { line, plan } = the, { book, t, file } = context;
  if (vatInPrice(plan)) return invoice(context, the);
  const doc = documentOf(file, line), { name } = billedProject(context, the);
  const owner = await ownerOf(context, plan), known = numbersOf(context, plan);
  await book.once(line.id, {
    look: () => { throw new Doubt(line.id + ': it is not known whether ' + doc.ID + ' was issued; look at the invoices by hand'); },
    act: () => owner.step('bills the hours of "' + name + '" (' + doc.ID + ')', async (app) => {
      await open(app, [t('uxNavSales')], t('projectsMenu'));
      await app.tap(name);
      await app.tap(t('projectsInvoice'));
      await app.idle();
      if (await app.has(t('projectsChoiceAll'))) await app.tap(t('projectsChoiceAll'));
      await app.tap(t('projectsCreateDraft'));
      await app.idle();
      await app.tap(t('standaloneInvoicePreview'));
      await app.see(euros(Math.round(Number(doc.EUR) * 100)));
      noVatOnTop(await app.words(), Math.round(Number(doc.EUR) * 100));
      await app.tap(t('standaloneInvoiceIssue'));
      await app.idle();
      const number = await numberShown(app, t);
      if (known.has(number)) throw new Doubt(line.id + ': the page shows ' + number + ', which the book has for another line');
      sameTotal(line, number, await invoiceTotal(app, t), Math.round(Number(doc.EUR) * 100));
      return { number };
    }),
  });
}
