// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till of a business of the town: it is opened with its float before the first sale of a day, each table pays its
// receipt with a card, and at the end of the day the drawer is counted, the day closed and its report compared with the
// scenario. What a business sells at its till stands in "till" of its outfit in the plan:
//
//   {"name": "Till 1", "float": "100.00", "item": "Bread", "price": "2.50", "vat": {"from": "2031-01-03", "rate": "Reduced 10 %"}}
//
// "vat" is there when the rate of the item changes on a day: what was sold before keeps the rate it was sold with.
//
// The commissioning of a till only warns in a new business: the till sells without the certificate and the installation
// number that a real operator has, says on each receipt that they are missing, and the robot makes none up.
import { open, SAVE, shownDay } from '../walk/ways.mjs';
import { soon } from './classes.mjs';
import { countOne, inAll, MAIN } from './shelves.mjs';
import { ownerOf } from './standing.mjs';
import { table } from './reader.mjs';
import { Difference } from './stops.mjs';
import { euros } from './trade.mjs';
import { basketOf, fillUp, inCash, tablesOf, weekDocOf, weekTakings } from './weektill.mjs';

/** The ticket of the scenario that [line], a receipt, names: {number, covers, cents}, or undefined. */
export function ticketOf(file, line) {
  const number = /^X?F\d+-\d+/.exec(line.detail ?? '')?.[0];
  const ticket = number && (file.Tickets ? table(file, 'Tickets') : []).find((one) => one.Receipt === number && one.Space === line.business);
  return ticket && { number, covers: Number(ticket.Covers), cents: Math.round(Number(ticket.EUR) * 100) };
}

/** Whether the till of [plan] can take the receipt of [line]: it is paid with a card, and is a whole number of the one thing sold there, with something from the "rest" of its week on an evening that costs more. */
export function sellsAtTill({ file }, { line, plan }) {
  const [till, ticket] = [plan.outfit?.till, ticketOf(file, line)];
  return !!till && !!ticket && line.detail.includes('card') && !!fillUp(plan, ticket.cents - ticket.covers * Math.round(Number(till.price) * 100));
}

/** Whether [line] is the sum of the receipts of a day at the till of [plan]. */
export const closesTill = ({ file }, { line, plan }) => !!plan.outfit?.till && line.as === 'figure'
  && table(file, 'Tickets').some((one) => one.Space === plan.id && one.Date === line.date);

/** The number of the receipt that [words], the page after a sale, names, or undefined. */
export const receiptIn = (words, t) => words.map((line) => line.split(t('tillReceiptNumber', { number: '' }).trim() + ' ')[1]?.split(' ')[0]).find((number) => /\d$/.test(number ?? ''));

/** Gives the business [id] its till through [person], who owns it and stands in it. */
export async function addTill({ book, t }, person, id, { name }) {
  await book.once(id + '/till', {
    look: () => person.step('looks whether the till is there', async (app) => {
      await open(app, [t('uxNavSales')], t('tillDrawerManage'));
      return await app.has(name) ? { name } : null;
    }),
    act: () => person.step('adds the till "' + name + '"', async (app) => {
      await open(app, [t('uxNavSales')], t('tillDrawerManage'));
      await app.tap(t('tillDrawerAddTill'));
      await app.fill(t('tillDrawerTillName'), name);
      await app.tap(t('tillDrawerTillSave'));
      await app.see(t('tillDrawerOpenAction'));
      return { name };
    }),
  });
}

/** The rate of VAT that the thing sold at [till] gets from its day on, or undefined while the one it has stays. */
export const rateOn = ({ vat }, date) => (vat && date >= vat.from ? vat.rate : undefined);

/** Has [owner] choose the rate of VAT on the page of the item; its price with VAT stays as it is. */
async function changeRate({ book, t }, owner, { item, price }, rate, id) {
  await book.once(id, {
    look: async () => null, // the same rate chosen twice changes nothing
    act: () => owner.step('sells "' + item + '" with ' + rate, async (app) => {
      await open(app, [t('permModuleStock')], t('stockItemsTitle'));
      await app.tap(item, { nth: 0 });
      await app.idle();
      await app.tap(t('stockItemEditDetails'));
      await app.choose(t('vatServiceRate'), rate);
      await app.tap(SAVE);
      await app.idle();
      if (!(await app.words()).some((words) => words.includes(euros(Math.round(Number(price) * 100))))) throw new Error('the price with VAT is not ' + price + ' any more');
      return { rate };
    }),
  });
}

/** Gives what has no alcohol in it, of the goods and the rest of the week in [plan], its rate of VAT; the others keep the usual one. */
async function rateTheWeek(context, owner, plan) {
  const { goods, rest, rate } = plan.outfit.week, { book, t } = context, idOf = (name) => 'till/' + plan.id + '/' + name + '/rate ' + rate;
  for (const { name, price, alcohol } of goods) if (!alcohol) await changeRate(context, owner, { item: name, price }, rate, idOf(name));
  for (const { name, price } of rest) await changeRate(context, owner, { item: name, price }, rate, idOf(name));
}

/** Says that the kitchen made what the [basket] has of the "rest" of [plan]: the till sells only what lies there, and less lies there before. */
async function cook({ t }, owner, { plan, basket }) {
  for (const { name, quantity } of basket.filter((one) => plan.outfit.week.rest.some(({ name }) => name === one.name))) {
    await owner.step('counts ' + quantity + ' "' + name + '" from the kitchen', async (app) => {
      if (await inAll(app, t, name) !== quantity) await countOne(app, t, { item: name, place: MAIN, quantity, differs: true });
    });
  }
}

/** Opens the till of [plan] with its float for the day of [line], once. */
async function openTill(context, owner, { line, plan }) {
  const { book, t } = context;
  const rate = rateOn(plan.outfit.till, line.date);
  if (rate) await changeRate(context, owner, plan.outfit.till, rate, 'till/' + plan.id + '/rate ' + rate);
  const { float } = plan.outfit.till;
  await book.once('till/' + plan.id + '/' + line.date + '/open', {
    look: () => owner.step('looks whether the till is open', async (app) => {
      await open(app, [t('uxNavSales')], t('tillDrawerManage'));
      return await app.has(t('tillDrawerCloseAction')) ? { float } : null;
    }),
    act: () => owner.step('opens the till with ' + float, async (app) => {
      await open(app, [t('uxNavSales')], t('tillDrawerManage'));
      await app.tap(t('tillDrawerOpenAction'));
      await app.fill(t('tillDrawerFloat'), float);
      await app.tap(t('tillDrawerOpenAction'), { nth: -1 }); // the sheet's own button says the same
      await app.see(t('tillDrawerCloseAction'));
      return { float };
    }),
  });
}

/** Sells what the table of [line] had and takes its card. */
export async function sell(context, { line, plan }, who = ownerOf) {
  const { number, covers, cents } = ticketOf(context.file, line);
  const { item, price } = plan.outfit.till, more = fillUp(plan, cents - covers * Math.round(Number(price) * 100));
  await ringUp(context, { line, plan, number, cents, basket: [{ name: item, quantity: covers }, ...more] }, who);
}

/** Whether [line] is the week's sales beside the dish, by card or in cash. */
export const sellsWeek = ({ file }, the) => the.line.kind === 'Document' && !!the.plan.outfit?.till && !!weekDocOf(file, the);

/** Sells in one go what [line] says for the week, with the bottles that went. */
export async function sellWeek(context, { line, plan }, who = ownerOf) {
  const doc = weekDocOf(context.file, { line, plan });
  const owner = await who(context, plan), basket = basketOf(context.file, plan, doc);
  await rateTheWeek(context, owner, plan);
  if (context.book.of(line.id)?.state !== 'done') await cook(context, owner, { line, plan, basket });
  await ringUp(context, { line, plan, number: doc.ID, cents: Math.round(Number(doc.EUR) * 100), basket, cash: inCash(doc) }, who);
}

/** Rings up the [basket] of [line] for [cents], and takes them in [cash] or from a card; the terminal is the app's hand-keyed one, which asks for its answer. */
async function ringUp(context, { line, plan, number, cents, basket, cash }, who) {
  const { book, t } = context;
  const owner = await who(context, plan);
  await openTill(context, owner, { line, plan });
  await book.once(line.id, {
    // Before the card is asked for nothing is sold. After that nobody can tell from a list of receipts which table one of
    // them belongs to, and a second sale would be worse than a stop.
    look: async (known) => {
      if (known?.paying === false) return null;
      throw new Error(line.id + ': it is not known whether this was sold; look at the receipts by hand');
    },
    act: async () => {
      const ring = () => owner.step('sells ' + basket.map(({ name, quantity }) => quantity + ' x "' + name + '"').join(', ') + ' for ' + number, async (app) => {
        book.write(line.id, { state: 'started', paying: false });
        if (!await app.has(t('tillNextCustomer'))) await open(app, [t('uxNavSales')], t('tillTitle'));
        else await app.tap(t('tillNextCustomer'));
        await app.idle();
        for (const { name, quantity } of basket) {
          await app.tap(name, { nth: 0 });
          if (quantity === 1) continue;
          await app.tap(name + '\n1 ', { nth: 0 }); // its line in the basket says "1 piece" under the name, and asks for the quantity
          await app.see('Cancel');
          // the cursor stands behind the 1; the field cannot be found by its name while its dialog lies over the till
          for (const key of ['Backspace', ...String(quantity), 'Enter']) await app.press(key);
          await app.idle();
        }
        await app.see(t('tillTotalDue', { amount: euros(cents) }));
        const [asks, taken] = cash ? ['tillPayCash', t('tillCashExactAmount', { amount: euros(cents) })] : ['counterSalePayCard', t('counterSaleCardAccepted')];
        await app.tap(t(asks));
        await app.see(taken); // until somebody says that the money is here, nothing is sold
        book.write(line.id, { state: 'started', paying: true });
        await app.tap(taken);
        await app.see(t('tillSoldTitle'));
        return { receipt: receiptIn(await app.words(), t) };
      });
      try {
        return await ring();
      } catch (e) {
        if (book.of(line.id)?.paying !== false) throw e;
        await owner.step('loads the page again', (app) => app.reload()); // the table still waits: its sale begins anew
        return ring();
      }
    },
  });
}

/** Counts the drawer, closes the till and the day, and compares what its report says with the sum of [line]. */
export async function closeDay(context, { line, plan }, who = ownerOf) {
  const { book, t, file } = context;
  const { float } = plan.outfit.till, week = weekTakings(file, plan, line.date);
  // a line that counts the drawer says the sales of the week alone, or nothing, and the day has those of the tables too
  const cents = (line.kind === 'Cash count' ? tablesOf(file, plan, line.date) : Math.round(Number(line.qty) * 100)) + week.all;
  const inDrawer = ((Math.round(Number(float) * 100) + week.cash) / 100).toFixed(2);
  const owner = await who(context, plan);
  await book.once('till/' + plan.id + '/' + line.date + '/close', {
    look: () => owner.step('looks whether the till is closed', async (app) => {
      await open(app, [t('uxNavSales')], t('tillDrawerManage'));
      return await app.has(t('tillDrawerOpenAction')) ? { float } : null;
    }),
    act: async () => {
      await owner.step('counts the drawer and closes the till', async (app) => {
        await open(app, [t('uxNavSales')], t('tillDrawerManage'));
        await app.tap(t('tillDrawerCloseAction'));
        await app.fill(t('tillDrawerCounted'), inDrawer); // every table paid with a card: the float is there, and the cash of the week
        if (week.cash) await app.fill(t('tillDrawerBanked'), (week.cash / 100).toFixed(2));
        await app.tap(t('tillDrawerCloseSubmit'));
        await app.see(t('tillDrawerClosedSame'));
      }).catch((e) => {
        // The till is closed and says so. The app then asks the German signing service, which this server does not run.
        if (!/counter-tse-de answered 503 "name resolution failed"$/.test(e.message)) throw e;
        context.fault(plan.id + ' closes its till and the app asks for a German signature');
      });
      return { counted: inDrawer };
    },
  });
  // the report is read after its page stands
  const says = async (app) => {
    if (!await soon(app, (seen) => seen.some((words) => words.includes(euros(cents))))) throw new Difference('the report of the day does not say ' + euros(cents));
    return { compared: { cents } };
  };
  const closing = async (app) => {
    await app.press('Escape');
    await open(app, [t('uxNavSales')], t('tillDrawerManage'));
    await app.tap(t('tillDayTitle'));
  };
  await book.once(line.id, {
    first: true,
    look: () => owner.step('looks whether the day is closed', async (app) => {
      await closing(app);
      const report = await closedReport(app, line.date);
      if (!report) return null;
      await app.tap(report);
      return says(app);
    }),
    act: () => owner.step('closes the day and reads ' + euros(cents), async (app) => {
      await closing(app);
      await app.tap(t('tillDayOpen'));
      return says(app);
    }),
  });
}

/** The number of the report of [date], as the page that closes a day lists it, or undefined. */
export async function closedReport(app, date) {
  await app.idle();
  const day = ' ' + shownDay(date);
  return (await app.words()).find((words) => words.startsWith('button: ') && words.endsWith(day))?.slice('button: '.length, -day.length);
}
