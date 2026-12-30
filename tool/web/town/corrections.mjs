// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Puts documents right that went out with another total than the scenario has, as an owner does it on the pages: the
// invoice is cancelled as issued by mistake, the order is cancelled, and each is made once more on the day on which the
// business stands. Nothing is deleted; the book keeps the wrong ones under "corrected/", and "against" names them.
import { open } from '../walk/ways.mjs';
import { invoiceTotal, totalIn } from './prices.mjs';
import { centsOf, makeOrder, offerOf, quoteFor, sendQuote } from './quotes.mjs';
import { ownerOf } from './standing.mjs';
import { customerOf, documentOf, euros, invoice, numberShown, openInvoices } from './trade.mjs';

/** The kinds of line whose document can be put right, each with where it stands, what it has to come to, and how it is made. */
const KINDS = {
  Document: {
    due: (file, line) => Math.round(Number(documentOf(file, line).EUR) * 100),
    show: async (app, t, { file, line, plan, number }) => {
      await openInvoices(app, t);
      await app.idle();
      const customer = customerOf(file, plan, documentOf(file, line));
      if (await app.has(t('recordsFilter'))) await app.fill(t('recordsFilter'), customer); // a long list holds only the rows in view
      await app.tap(customer);
      await app.idle();
      await app.tap(number);
      await numberShown(app, t);
    },
    total: (app, t) => invoiceTotal(app, t),
    gone: 'invoiceVoidedChip',
    cancel: async (app, t) => {
      await app.tap(MORE, { exact: true });
      await app.tap(t('invoicePageMoreCancel'));
      await app.tap(t('invoiceVoidAction')); // the question's own button
    },
    make: invoice,
  },
  Quote: {
    due: (file, line) => centsOf(offerOf(file, line)),
    show: async (app, t, { number }) => { await open(app, [t('uxNavSales')], t('quotesTitle')); await app.tap(number); await app.idle(); },
    total: async (app) => totalIn(await app.words()),
    gone: 'quoteStatusCancelled',
    /** A quote that the customer accepted has no such entry: it stays as it is, and the new one stands beside it. */
    cancel: async (app, t) => {
      if (await app.has(t('quoteStatusAccepted'))) return { stays: t('quoteStatusAccepted') };
      await app.tap(MORE, { exact: true });
      await app.tap(t('quoteCancelAction'));
    },
    make: sendQuote,
  },
  'Sales order': {
    due: (file, line, lines) => centsOf(offerOf(file, lines.find((one) => one.id === quoteFor(file, line)))),
    show: async (app, t, { number }) => { await open(app, [t('uxNavSales')], t('ordersTitle')); await app.tap(number); await app.idle(); },
    total: async (app) => totalIn(await app.words()),
    gone: 'orderStatusCancelled',
    cancel: async (app, t) => {
      await app.tap(MORE, { exact: true });
      await app.tap(t('orderCancelAction'));
      await app.fill(t('orderCancelReason'), REASON);
      await app.tap(t('orderCancelAction'), { nth: -1 }); // the question's own button says the same
    },
    make: makeOrder,
  },
};

/** The word that the menu of a page has in English; it is Flutter's own and in no file of the app. */
const MORE = 'More';
/** Why an order is cancelled, as its page says it. */
const REASON = 'The VAT was put on top of a price that has it in it';

/** Which of [lines], those of one business, have a document of their own that can be put right, by the book. */
export const madeOf = ({ book, file }, plan, lines) => lines.filter((line) => Object.hasOwn(KINDS, line.kind) && book.of(line.id)?.gave?.number
  && (line.kind !== 'Document' || (documentOf(file, line)?.Seller === plan.id && !book.of(line.id).gave.onMonth && /^[A-Z]+-/.test(book.of(line.id).gave.number))));

/**
 * Reads the total of each document of [lines] in the business of [plan] on its page, cancels those that differ from the
 * scenario, orders before their quotes, and makes them again. Answers a row of words for each. Started again, it goes on where it stopped.
 */
export async function putRight(context, plan, lines, kinds = KINDS, asOwner = ownerOf) {
  const { book, t, file } = context, rows = [], wrong = [];
  for (const line of madeOf(context, plan, lines)) {
    const { due, show, total } = kinds[line.kind], { number } = book.of(line.id).gave;
    const before = book.of('corrected/' + plan.id + '/' + line.id);
    if (before?.gave?.number === number) { wrong.push({ line, number }); continue; } // cancelled by an earlier run, not made again yet
    const owner = await asOwner(context, plan);
    const seen = await owner.step('reads the total of ' + number, async (app) => { await show(app, t, { file, line, plan, number }); return total(app, t); });
    if (seen !== due(file, line, lines)) wrong.push({ line, number, seen });
  }
  const last = Object.keys(kinds);
  for (const { line, number, seen } of wrong.toSorted((a, b) => last.indexOf(b.line.kind) - last.indexOf(a.line.kind))) {
    const kind = kinds[line.kind], owner = await asOwner(context, plan);
    const cancelled = async (app) => { await show(kind, app); return await app.has(t(kind.gone)) || (await app.words()).some((words) => words.includes(t(kind.gone))); };
    const show = (one, app) => one.show(app, t, { file, line, plan, number });
    await book.once('corrected/' + plan.id + '/' + line.id, {
      look: () => owner.step('looks whether ' + number + ' is cancelled', async (app) => (await cancelled(app) ? { number, cents: seen } : null)),
      act: () => owner.step('cancels ' + number, async (app) => {
        await show(kind, app);
        const said = await kind.cancel(app, t);
        await app.idle();
        if (!said && !await cancelled(app)) throw new Error('the page does not say that ' + number + ' is cancelled');
        return { number, cents: seen, ...said };
      }),
    });
  }
  for (const { line, number } of wrong) {
    if (book.of(line.id).gave?.number === number) book.write(line.id, { state: 'undone', gave: null }); // the wrong one is not this line's any more
    await kinds[line.kind].make(context, { line, plan, all: lines }, asOwner);
    const { gave } = book.of(line.id), was = book.of('corrected/' + plan.id + '/' + line.id).gave;
    rows.push(line.id + ' ' + number + ' ' + euros(was.cents) + (was.stays ? ' stays "' + was.stays + '"' : ' cancelled') + ', ' + gave.number + ' ' + euros(kinds[line.kind].due(file, line, lines)));
  }
  return rows;
}

/** What the book has of corrections in the business [id], a row of words each: a comparison names them beside its figures. */
export const correctedIn = (book, id) => [...(book.entries ?? [])].filter(([key, { state }]) => key.startsWith('corrected/' + id + '/') && state === 'done')
  .map(([key, { gave }]) => key.split('/')[2] + ' ' + gave.number + ' ' + euros(gave.cents ?? 0) + (gave.stays ? ' stays' : ' cancelled') + ', now ' + (book.of(key.split('/')[2])?.gave?.number ?? 'not made again'));
