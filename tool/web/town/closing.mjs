// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The end of a month: its figures, read by the person who closes it on the page where they stand; then the month-close
// wizard to its end, and the lock. The scenario closes on the last day of the month itself. The app lets nobody close a
// period that has not begun its last day, so the lock is the last thing of that day: nothing of the month can come after it.
import { MORE, open, typedDate } from '../walk/ways.mjs';
import { statementsIn, throughStatements } from './before.mjs';
import { customersWrong, figuresOf, suppliersWrong, tillDays } from './compare.mjs';
import { saidDay } from './projects.mjs';
import { documentNumber, table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Difference, Doubt } from './stops.mjs';
import { euros } from './trade.mjs';

/** The first and the last day of the month of [date], "2031-02-14": ["2031-02-01", "2031-02-28"]. */
export function monthOf(date) {
  const [year, month] = date.split('-').map(Number);
  return [date.slice(0, 8) + '01', new Date(Date.UTC(year, month, 0)).toISOString().slice(0, 10)];
}

/** What customers of the business [id] owe at the end of [date] although it was due before, in cents, from the lines that [book] has done. */
export function overdueOf(file, book, id, date) {
  const rows = table(file, 'Calendar').filter((row) => row.Space === id && row.Date <= date && book.of(row.ID)?.state === 'done');
  const atTill = tillDays(file);
  const has = (doc, action) => rows.some((row) => row.Action === action && documentNumber(row.Detail) === doc.ID);
  return table(file, 'Documents').filter((doc) => doc.Seller === id && doc.CCY === 'EUR' && !atTill.has(doc.ID) && doc.Due < date && has(doc, 'Document') && !has(doc, 'Bank match'))
    .reduce((sum, doc) => sum + Math.round(Number(doc.EUR) * 100), 0);
}

/** The amount that [words] of a page give beside or right below the heading [label], in cents, or undefined. */
export function centsBeside(words, label) {
  for (const [i, line] of words.entries()) {
    if (!line.replace(/^\w+: /, '').startsWith(label)) continue;
    const amount = /€([\d,]+\.\d\d)/.exec(line)?.[1] ?? /^€([\d,]+\.\d\d)$/.exec(words[i + 1] ?? '')?.[1];
    if (amount) return Math.round(Number(amount.replaceAll(',', '')) * 100);
  }
  return undefined;
}

/** An act that only reads: [read] gets the page and the figures due, and answers {wrong, ...what the book keeps}. */
const reads = (words, read) => {
  const act = async (context, { line, plan }) => {
    const owner = await ownerOf(context, plan);
    await context.book.once(line.id, {
      look: async () => null, // it only reads
      act: () => owner.step(words, async (app) => {
        await app.press('Escape');
        const { wrong, ...compared } = await read(app, context, { line, plan, due: figuresOf(context.file, context.book, plan.id, line.date) });
        await app.press('Escape');
        if (wrong.length) throw new Difference(wrong.join('; '));
        return { compared };
      }),
    });
  };
  act.last = true;
  return act;
};

/**
 * Sets the first balance of the bank account aside, once: it came in as a movement, since the books have no opening entry,
 * and would wait for an invoice for ever. The app wants it said what such a movement is.
 */
async function settleOpening(context, plan) {
  const { book, t } = context, words = 'Opening balance';
  if (book.of('setup/' + plan.id + '/opening')?.state !== 'done') return;
  const owner = await ownerOf(context, plan);
  await book.once('setup/' + plan.id + '/opening set aside', {
    look: async () => null, // the act itself looks whether it still waits
    act: () => owner.step('sets the opening balance aside', async (app) => {
      if (!await throughStatements(app, t, (all) => all.some((one) => one.includes(words)))) throw new Error('the bank has no movement "' + words + '"');
      if (!(await app.words()).some((one) => one.includes(words) && one.includes(t('bankLineOpen')))) return { was: 'aside' };
      await app.tap(words);
      await app.tap(t('bankNotInvoice'));
      await app.tap(t('bankSetAsideAction'));
      await app.choose(t('bankSetAsideKindLabel'), t('bankSetAsideKindOther'));
      await app.fill(t('bankSetAsideNoteLabel'), words);
      await app.tap(t('bankSetAsideAction'), { nth: -1 }); // the button of the form says the same as the one that opened it
      await app.idle();
      return { aside: words };
    }),
  });
}

/** The wizard for the end of the month, walked to its end by whoever closes: nothing may be left to bill, and nothing is changed. */
async function closeMonth(context, { line, plan }) {
  const { book, t } = context, owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: async () => null, // walked twice, it changes nothing twice
    act: () => owner.step('walks the wizard for the end of the month', async (app) => {
      await app.press('Escape');
      await open(app, [t('uxNavSales')], t('featureInvoicing'));
      await app.idle();
      await app.tap(MORE, { exact: true });
      await app.tap(t('invoiceWizardAction'));
      await app.idle();
      await app.tap(t('wizardRunEnd'));
      await app.idle();
      const first = await app.words();
      let steps = 1;
      for (; await app.has(t('wizardNext')); steps++) {
        if (steps > 12) throw new Error('the wizard does not come to its end');
        await app.tap(t('wizardNext'));
        await app.idle();
      }
      const last = await app.words();
      await app.tap(t('wizardFinish'));
      await app.idle();
      return { steps, first: first.slice(-14), last: last.slice(-14) };
    }),
  });
}
closeMonth.nextDay = true;

/** The page of the accounting with the sheet of the closed periods open on it. */
async function openPeriods(app, t) {
  await app.press('Escape');
  await open(app, [t('uxNavFinance')], t('hubAccountingTitle'));
  await app.idle();
  await app.tap(t('accountingStatusClosedUpTo'));
  await app.see(t('bookPeriodsTitle'));
  await app.idle();
}

/** Types [date] into the calendar that the button [label] opens. */
async function pickDay(app, label, date) {
  await app.tap(label);
  await app.tap('Switch to input');
  await app.fill('Enter Date', typedDate(date));
  await app.tap('OK');
  await app.idle();
}

/** Whether [words], the sheet of the closed periods, have that from [from] to [to] among them: each stands there under its days. */
const closedIn = (words, t, from, to) => words.some((one, i) => one.includes(saidDay(from) + ' – ' + saidDay(to)) && !one.startsWith('button: ') // the page below the sheet has a button with the days it looks at
  && [one, / – /.test(words[i + 1] ?? ' – ') ? '' : words[i + 1]].some((each) => each.includes(t('bookPeriodsClosedOwner'))));

/** Closes the month in the books: from now on nothing can be dated inside it, and only an owner opens it again, with a reason. */
async function lockMonth(context, { line, plan }) {
  const { book, t } = context, owner = await ownerOf(context, plan);
  const [from, to] = monthOf(line.date);
  const isClosed = async (app) => closedIn(await app.words(), t, from, to);
  await book.once(line.id, {
    first: true,
    look: (known) => owner.step('looks whether the month is closed in the books', async (app) => {
      await openPeriods(app, t);
      const there = await isClosed(app);
      await app.press('Escape');
      if (!known && there) throw new Doubt(line.id + ': a period is closed that the book does not know; look by hand');
      return there ? { from, to } : null;
    }),
    act: () => owner.step('closes ' + from + ' to ' + to + ' in the books', async (app) => {
      await openPeriods(app, t);
      await app.tap(t('bookPeriodsClose'));
      await pickDay(app, t('bookPeriodsFrom'), from);
      await pickDay(app, t('bookPeriodsTo'), to);
      await app.tap(t('bookPeriodsClose'), { nth: -1 }); // the button of the question says the same as the one that opened it
      await app.see(t('bookPeriodsClosedOwner'));
      for (let i = 0; !await isClosed(app); i++) {
        if (i === 20) throw new Error('the sheet does not say that ' + from + ' to ' + to + ' is closed');
        await app.sleep(500);
      }
      await app.press('Escape');
      return { from, to };
    }),
  });
}
lockMonth.nextDay = true;

/**
 * Opens the month of [line], its lock, again on the page, with [reason]. The book forgets the lock, so that the next run
 * closes the month again. Answers what the sheet of the periods says then.
 */
export async function openMonth(context, { line, plan }, reason) {
  const { book, t } = context, owner = await ownerOf(context, plan), reopened = t('bookPeriodsReopened', { reason });
  const of = (words) => words.filter((one) => /bookPeriods|\d{4}|: /.test(one) && !one.startsWith('button')).slice(0, 12);
  if (book.of(line.id)?.state !== 'done') throw new Error(line.id + ': the month is not closed in the book');
  return owner.step('opens the month again: ' + reason, async (app) => {
    await openPeriods(app, t);
    if (!(await app.words()).some((one) => one.includes(reopened))) {
      await app.tap(t('bookPeriodsReopen'));
      await app.fill(t('bookPeriodsReason'), reason);
      await app.tap(t('bookPeriodsReopen'), { nth: -1 }); // the button of the question says the same as the one that opened it
      await app.see(reopened);
    }
    const said = of(await app.words());
    await app.press('Escape');
    book.write(line.id, { state: 'undone', reason });
    return said;
  });
}

/** Reads on the page of the accounting that no movement of the bank waits for a person. */
const noneWaits = reads('reads that no line of the bank waits', async (app, { t }) => {
  await open(app, [t('uxNavFinance')], t('hubAccountingTitle'));
  await app.idle();
  const label = t('accountingStatusBankToMatch');
  const waits = (await app.words()).filter((line) => line.includes(label)).map((line) => /^ (\d+)/.exec(line.split(label)[1])?.[1]).find(Boolean); // "To match Bank lines to match 1"
  return { wrong: waits === '0' ? [] : ['the bank has ' + waits + ' lines to match'], waits: 0 };
});

/** What is done for each kind of line at the end of a month. */
export const CLOSING = {
  'Cut-off': reads('reads what was invoiced in the month', async (app, { t }, { line, due }) => (
    { wrong: await customersWrong(app, t, due, line.date, ['invoiced']), invoiced: due.invoiced, open: due.open })),
  Receivables: reads('reads what customers owe', async (app, { t }, { line, due }) => (
    { wrong: await customersWrong(app, t, due, line.date, ['owed by customers']), owed: due.owed })),
  Payables: reads('reads what suppliers are owed', async (app, { t }, { due }) => ({ wrong: await suppliersWrong(app, t, due), toPay: due.toPay })),
  Ageing: reads('reads what is overdue', async (app, { t, file, book }, { line, plan }) => {
    const overdue = overdueOf(file, book, plan.id, line.date);
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.idle();
    const words = await app.words(), label = t('invoicingOwedOverdue');
    // the page gives no amount where nothing is overdue, only the box of the filter with a 0
    const said = centsBeside(words, label) ?? (words.some((one) => one === 'checkbox: ' + label + ' 0') || !overdue && !words.some((one) => one.includes(label)) ? 0 : undefined);
    return { wrong: said === overdue ? [] : ['overdue is not ' + euros(overdue) + ' but ' + said], overdue };
  }),
  Reconcile: Object.assign(async (context, the) => {
    await settleOpening(context, the.plan);
    await noneWaits(context, the);
  }, { last: true }),
  'Review close': reads('looks through the statements of the bank', async (app, { t, file, book }, { line, plan }) => {
    const seen = [];
    await throughStatements(app, t, (words) => { seen.push(...words); return false; }); // through all of them, to the end of the list
    const statements = [...new Set(seen.filter((words) => statementsIn([words]).length))];
    const open_ = statements.filter((words) => / [1-9]\d* to do$/.test(words));
    const matched = table(file, 'Calendar').filter((row) => row.Space === plan.id && row.Action === 'Bank match' && row.Date.slice(0, 7) === line.date.slice(0, 7) && book.of(row.ID)?.state === 'done').length;
    return { wrong: open_, statements: statements.length, matched };
  }),
  Quarter: Object.assign(reads('reads that the months of the quarter are closed', async (app, { t }, { line }) => {
    await openPeriods(app, t);
    const words = await app.words(), year = line.date.slice(0, 4), last = Number(line.date.slice(5, 7));
    const open_ = [last - 2, last - 1, last].map((month) => monthOf(year + '-' + String(month).padStart(2, '0') + '-01')).filter(([from, to]) => !closedIn(words, t, from, to));
    return { wrong: open_.map(([from, to]) => from + ' to ' + to + ' is not closed'), months: 3 };
  }), { nextDay: true }),
  Close: closeMonth,
  Lock: lockMonth,
};

/** What a line of the end of a month builds on among the lines [all] of its day: the close on its figures, the lock on the close and every bill. */
export const closingNeeds = {
  Close: (all) => all.filter((l) => Object.hasOwn(CLOSING, l.kind) && !['Close', 'Lock', 'Quarter'].includes(l.kind)).map((l) => l.id),
  Quarter: (all) => all.filter((l) => l.kind === 'Lock').map((l) => l.id),
  Lock: (all) => all.filter((l) => ['Close', 'Document', 'Supplier bill', 'Settlement', 'Bank match'].includes(l.kind)).map((l) => l.id),
};
