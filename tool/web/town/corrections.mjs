// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Puts documents right that went out with another total than the scenario has, as an owner does it on the pages: the
// invoice is cancelled as issued by mistake, the order is cancelled, and each is made once more on the day on which the
// business stands. Nothing is deleted; the book keeps the wrong ones under "corrected/", and "against" names them.
import { open } from '../walk/ways.mjs';
import { invoiceTotal, ownWords, totalIn } from './prices.mjs';
import { centsOf, makeOrder, offerOf, quoteFor, sendQuote } from './quotes.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt } from './stops.mjs';
import { customerOf, documentOf, euros, invoice, numberShown, openInvoices } from './trade.mjs';

/** The kinds of line whose document can be put right, each with where it stands, what it has to come to, and how it is made. */
const KINDS = {
  Document: {
    due: (file, line) => Math.round(Number(documentOf(file, line).EUR) * 100),
    show: async (app, t, { file, line, plan, number }) => {
      await openInvoices(app, t);
      await app.idle();
      const customer = customerOf(file, plan, documentOf(file, line));
      if (await app.hasField(t('recordsFilter'))) await app.fill(t('recordsFilter'), customer); // a long list holds only the rows in view
      await app.tap(customer);
      await app.idle();
      await app.tap(number);
      await numberShown(app, t);
    },
    total: (app, t) => invoiceTotal(app, t),
    /** The list keeps the open invoices only, and these are not paid: one that shows every row, and none of the customer with it, has it cancelled. */
    isGone: async (app, t, { file, line, plan, number }) => {
      await openInvoices(app, t);
      await app.sleep(3000);
      await app.idle();
      const customer = customerOf(file, plan, documentOf(file, line)), words = await app.words();
      if (words.some((one) => one.startsWith('button: ' + customer))) {
        await app.tap(customer);
        await app.idle();
        return !(await app.words()).some((one) => one.includes(number));
      }
      const all = Number(/^group: (\d+) shown /.exec(words.find((one) => /^group: \d+ shown /.test(one)) ?? '')?.[1]);
      const rows = words.filter((one) => /^button: .* \d+ (Due|Overdue).* €[\d,.]+$/.test(one)).length;
      if (rows !== all) throw new Doubt(line.id + ': the list of the invoices does not show all its rows; look by hand whether ' + number + ' is cancelled');
      return true;
    },
    cancel: async (app, t) => {
      await app.tap(MORE, { exact: true, nth: -1 }); // the list beside it has a menu of its own
      await app.tap(t('invoicePageMoreCancel'));
      await app.tap(t('invoiceVoidAction')); // the question's own button
      await app.see(t('invoiceVoided'));
      return { cancelled: true };
    },
    make: invoice,
  },
  Quote: {
    due: (file, line) => centsOf(offerOf(file, line)),
    show: (app, t, { number }) => showRecord(app, t, t('quotesTitle'), number),
    total: async (app) => totalIn(await app.words()),
    gone: 'quoteStatusCancelled',
    /** A quote that the customer accepted has no such entry: it stays as it is, and the new one stands beside it. */
    cancel: async (app, t) => {
      // the list beside it has a filter with the same word
      if (ownWords(await app.words()).some((words) => words.includes(t('quoteStatusAccepted')))) return { stays: t('quoteStatusAccepted') };
      await app.tap(MORE, { exact: true, nth: -1 }); // the list beside it has a menu of its own
      await app.tap(t('quoteCancelAction'));
    },
    make: sendQuote,
  },
  'Sales order': {
    due: (file, line, lines) => centsOf(offerOf(file, lines.find((one) => one.id === quoteFor(file, line)))),
    show: (app, t, { number }) => showRecord(app, t, t('ordersTitle'), number),
    total: async (app) => totalIn(await app.words()),
    gone: 'orderStatusCancelled',
    cancel: async (app, t) => {
      await app.tap(MORE, { exact: true, nth: -1 }); // the list beside it has a menu of its own
      await app.tap(t('orderCancelAction'));
      await app.fill(t('orderCancelReason'), REASON);
      await app.tap(t('orderCancelAction'), { nth: -1 }); // the question's own button says the same
    },
    make: makeOrder,
  },
};

/**
 * Opens the record [number] in the list [title] and waits until its own page stands there, with the number as its heading.
 * Until then only the list is there, whose sums would be taken for the total of the record.
 */
export async function showRecord(app, t, title, number) {
  await open(app, [t('uxNavSales')], title);
  await app.tap(number);
  for (let i = 0; i < 40; i++) {
    await app.idle();
    if (ownWords(await app.words()).some((words) => words.endsWith(' ' + number) && !words.includes('€'))) return;
    await app.sleep(500);
  }
  throw new Error('the page of ' + number + ' does not open');
}

/** The word that the menu of a page has in English; it is Flutter's own and in no file of the app. */
const MORE = 'More';
/** The keys of what the app answers when something made from a quote stands in the way of setting it aside. */
const REFUSALS = ['quoteKeptByOrder', 'quoteKeptByInvoice', 'quoteKeptByDeposit', 'quoteKeptByDelivery', 'quoteKeptByService', 'quoteKeptByPartnerOrder', 'quoteKeptByDraft'];
/** Why an order is cancelled, as its page says it. */
const REASON = 'The VAT was put on top of a price that has it in it';

/**
 * What hangs on the wrong order whose page says [words], or null: it is not invoiced, and no delivery, deposit or project
 * belongs to it. A page that does not say "Not invoiced" may have an invoice, in whole or in part.
 */
export function hangsOn(words, t) {
  const own = ownWords(words), begins = [t('goodsDeliveredTitle'), t('orderDepositsTitle'), t('quoteDepositTitle'), t('orderProjectLine', { title: '' }).trim()];
  if (!own.includes(t('orderStandNotInvoicedAlone'))) return 'its page does not say "' + t('orderStandNotInvoicedAlone') + '"';
  const found = own.find((one) => begins.some((begin) => one.startsWith(begin)));
  return found ? 'hangs on it: ' + found : null;
}

/** Whether a payment was matched with the document of [line]: of its amount to the cent, and the list of the open invoices has it no more. */
const isPaid = ({ book, file }, line, lines) => lines.some((one) => one.kind === 'Bank match' && book.of(one.id)?.state === 'done' && documentOf(file, one) === documentOf(file, line));

/** Which of [lines], those of one business, have a document of their own that can be put right, by the book. */
export const madeOf = ({ book, file }, plan, lines) => lines.filter((line) => Object.hasOwn(KINDS, line.kind) && book.of(line.id)?.gave?.number
  && (line.kind !== 'Document' || (documentOf(file, line)?.Seller === plan.id && !isPaid({ book, file }, line, lines)
    && !book.of(line.id).gave.onMonth && /^[A-Z]+-/.test(book.of(line.id).gave.number))));

/**
 * Reads the total of each document of [lines] in the business of [plan] on its page, cancels those that differ from the
 * scenario, orders before their quotes, and makes them again. Answers a row of words for each. Started again, it goes on where it stopped.
 */
export async function putRight(context, plan, lines, kinds = KINDS, asOwner = ownerOf) {
  const { book, t, file } = context, rows = [], wrong = [];
  /** What an earlier run found wrong with [line], and whether it stopped before the new one was there. */
  const found = (line) => book.of('corrected/' + plan.id + '/' + line.id);
  const waits = (line) => !!found(line)?.wrong && !book.of(line.id)?.gave;
  const made = new Set(madeOf(context, plan, lines));
  for (const line of lines.filter((one) => made.has(one) || waits(one))) {
    const before = found(line);
    if (waits(line)) { wrong.push({ line, number: before.wrong, seen: before.cents }); continue; }
    const { due, show, total } = kinds[line.kind], { number } = book.of(line.id).gave;
    if (before?.wrong === number) { wrong.push({ line, number, seen: before.cents }); continue; } // an earlier run has read it, and may have cancelled it
    const owner = await asOwner(context, plan);
    const seen = await owner.step('reads the total of ' + number, async (app) => { await show(app, t, { file, line, plan, number }); return total(app, t); });
    if (!seen) throw new Error(line.id + ': the page of ' + number + ' says no total'); // not read is not wrong
    if (seen === due(file, line, lines)) continue;
    if (before) throw new Doubt(line.id + ': ' + number + ' was made to put ' + before.wrong + ' right, and is wrong again; look by hand');
    book.write('corrected/' + plan.id + '/' + line.id, { state: 'read', wrong: number, cents: seen });
    wrong.push({ line, number, seen });
  }
  const last = Object.keys(kinds);
  for (const { line, number, seen } of wrong.toSorted((a, b) => last.indexOf(b.line.kind) - last.indexOf(a.line.kind))) {
    const kind = kinds[line.kind], owner = await asOwner(context, plan);
    const the = { file, line, plan, number };
    /** Whether the pages say that it is cancelled. */
    const cancelled = async (app) => {
      if (kind.isGone) return kind.isGone(app, t, the);
      await kind.show(app, t, the);
      return ownWords(await app.words()).some((words) => words.includes(t(kind.gone))); // the list beside it counts the cancelled ones
    };
    await book.once('corrected/' + plan.id + '/' + line.id, {
      look: () => owner.step('looks whether ' + number + ' is cancelled', async (app) => (await cancelled(app) ? { number, cents: seen } : null)),
      act: () => owner.step('cancels ' + number, async (app) => {
        await kind.show(app, t, the);
        const said = await kind.cancel(app, t);
        await app.idle();
        // what the page itself said is enough; else the list is asked
        if (!said && !await cancelled(app)) throw new Error('the page does not say that ' + number + ' is cancelled');
        return { number, cents: seen, ...said };
      }),
    });
  }
  for (const { line, number, seen } of wrong) {
    if (book.of(line.id).gave?.number === number) book.write(line.id, { state: 'undone', gave: null }); // the wrong one is not this line's any more
    await kinds[line.kind].make(context, { line, plan, all: lines }, asOwner);
    const { gave } = book.of(line.id), was = { cents: seen, ...found(line).gave };
    rows.push(line.id + ' ' + number + ' ' + euros(was.cents) + (was.stays ? ' stays "' + was.stays + '"' : ' cancelled') + ', ' + gave.number + ' ' + euros(kinds[line.kind].due(file, line, lines)));
  }
  return rows;
}

/** Whether [line] failed on its day: one that could not even look on the page has only its gap in the [book]. */
export const missed = (book, line) => book.of(line.id)?.state === 'failed' || (book.of(line.id)?.state !== 'done' && !!book.of('gap/' + line.id));

/**
 * Cancels the wrong order that was made from the wrong quote of the line [quote], one of [lines], where nothing hangs on it: the app
 * sets no quote aside whose order stands. Answers null where there is none, else its number, with why it was "kept". The order that the
 * scenario has is never touched: the book has another number for its line by now, or nothing was corrected.
 */
export async function cancelWrongOrder(context, plan, quote, lines, asOwner = ownerOf, kind = KINDS['Sales order']) {
  const { book, t, file } = context;
  const line = lines.find((one) => one.kind === 'Sales order' && quoteFor(file, one) === quote.id);
  const number = line && book.of('corrected/' + plan.id + '/' + line.id)?.gave?.number, id = line && 'aside/' + plan.id + '/' + line.id;
  if (!number || number === book.of(line.id)?.gave?.number) return null;
  const owner = await asOwner(context, plan);
  /** Whether the page of the order itself says that it is cancelled. */
  const isGone = async (app) => {
    await kind.show(app, t, { number });
    return ownWords(await app.words()).some((words) => words.includes(t(kind.gone)));
  };
  await book.once(id, {
    first: true, // an earlier run may have taken it for cancelled, or a person may have done it by hand
    look: () => owner.step('looks whether ' + number + ' is cancelled', async (app) => (await isGone(app) ? { number } : null)),
    act: () => owner.step('cancels ' + number, async (app) => {
      await kind.show(app, t, { number });
      const hangs = hangsOn(await app.words(), t);
      if (hangs) return { number, kept: hangs };
      await kind.cancel(app, t);
      await app.idle();
      if (!await isGone(app)) throw new Error('the page does not say that ' + number + ' is cancelled');
      return { number };
    }),
  });
  return book.of(id).gave;
}

/** What the sheet for setting a quote aside answers while it still lies over the page, or null once it is closed. */
async function refusalOf(app, t) {
  const words = await app.words();
  if (!words.includes(t('quoteSetAsideIntro'))) return null;
  return REFUSALS.map((key) => t(key)).find((one) => words.includes(one)) ?? 'the sheet for it is still open, and says no reason';
}

/**
 * Sets the accepted quotes of the business of [plan] aside that putRight had to leave where they were, each beside its new one. That
 * cannot be undone, so the page has to show another total than the scenario first. The wrong order of the quote goes before it
 * (cancelWrongOrder). Answers a row of words for each.
 */
export async function setAsideWrong(context, plan, lines, asOwner = ownerOf, kind = KINDS.Quote) {
  const { book, t, file } = context, rows = [];
  for (const line of lines.filter((one) => one.kind === 'Quote')) {
    const was = book.of('corrected/' + plan.id + '/' + line.id)?.gave, id = 'aside/' + plan.id + '/' + line.id;
    if (!was?.stays || book.of(id)?.state === 'done' || was.number === book.of(line.id)?.gave?.number) continue;
    const order = await cancelWrongOrder(context, plan, line, lines, asOwner);
    if (order) rows.push(line.id + ' ' + order.number + (order.kept ? ' stays, and ' + was.number + ' with it: ' + order.kept : ' cancelled'));
    if (order?.kept) continue;
    const owner = await asOwner(context, plan), due = kind.due(file, line);
    /** Opens the wrong quote and answers whether it says that it is set aside; the list beside it has a filter with the same word. */
    const isAside = async (app) => {
      await kind.show(app, t, { number: was.number });
      return ownWords(await app.words()).some((words) => words.includes(t('quoteStatusSetAside')));
    };
    const once = book.once(id, {
      look: () => owner.step('looks whether ' + was.number + ' is set aside', async (app) => (await isAside(app) ? { number: was.number } : null)),
      act: () => owner.step('sets ' + was.number + ' aside', async (app) => {
        await kind.show(app, t, { number: was.number });
        const seen = await kind.total(app);
        if (!seen || seen === due) return { number: was.number, kept: 'its total is ' + (seen ? 'right' : 'not there') };
        await app.tap(MORE, { exact: true, nth: -1 });
        await app.tap(t('quoteSetAsideAction'));
        await app.fill(t('quoteSetAsideReason'), REASON);
        await app.tap(t('quoteSetAsideAction'), { exact: true, nth: -1 }); // the title of the sheet says it too
        await app.idle();
        const refused = await refusalOf(app, t); // the list lies under the sheet: looking there would only say that it cannot be used
        if (refused) throw new Error(refused);
        if (!await isAside(app)) throw new Error('the page does not say that ' + was.number + ' is set aside');
        return { number: was.number, cents: seen };
      }),
    });
    try {
      await once;
    } catch (e) { // the app refuses while an order made from it stands: the next quote is no matter of that
      rows.push(line.id + ' ' + was.number + ' stays: ' + e.message.split('\n')[0]);
      await context.windows.renew();
      continue;
    }
    const { kept } = book.of(id).gave;
    rows.push(line.id + ' ' + was.number + (kept === undefined ? ' set aside' : ' stays: ' + kept));
  }
  return rows;
}

/** Matches the payments of [lines] that failed on their day, by their [way] (acts.mjs). Answers a row of words for each. */
export async function matchesMissed(context, plan, lines, way) {
  const { book } = context, rows = [];
  for (const line of lines.filter((one) => one.kind === 'Bank match' && missed(book, one))) {
    const the = { line, plan, all: lines.filter((one) => one.date === line.date) }, act = way(context, the);
    if (!act) continue; // what it pays is not there
    await act(context, the);
    rows.push(line.id + ' ' + documentOf(context.file, line).ID + ' of ' + line.date + ' matched later');
  }
  return rows;
}

/** Whether the accepted quote that the correction [key] of the [book] had to leave was set aside later. */
const isSetAside = (book, key) => { const later = book.of(key.replace('corrected/', 'aside/')); return later?.state === 'done' && later.gave.kept === undefined; };

/** What the book has of corrections in the business [id], a row of words each: a comparison names them beside its figures. */
export const correctedIn = (book, id) => [...(book.entries ?? [])].filter(([key, { state }]) => key.startsWith('corrected/' + id + '/') && state === 'done')
  .map(([key, { gave }]) => key.split('/')[2] + ' ' + gave.number + (gave.twice ? ' was recorded twice, one of them is not billable' : ' ' + euros(gave.cents ?? 0) + (isSetAside(book, key) ? ' set aside' : gave.stays ? ' stays' : ' cancelled') + ', now ' + (book.of(key.split('/')[2])?.gave?.number ?? 'not made again')));
