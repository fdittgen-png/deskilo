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
import { open, SAVE } from '../walk/ways.mjs';
import { ownerOf } from './standing.mjs';
import { table } from './reader.mjs';
import { Difference } from './stops.mjs';
import { euros } from './trade.mjs';

/** The ticket of the scenario that [line], a receipt, names: {number, covers, cents}, or undefined. */
export function ticketOf(file, line) {
  const number = /^F\d+-\d+/.exec(line.detail ?? '')?.[0];
  const ticket = number && (file.Tickets ? table(file, 'Tickets') : []).find((one) => one.Receipt === number && one.Space === line.business);
  return ticket && { number, covers: Number(ticket.Covers), cents: Math.round(Number(ticket.EUR) * 100) };
}

/** Whether the till of [plan] can take the receipt of [line]: it is paid with a card, and is a whole number of the one thing sold there. */
export function sellsAtTill({ file }, { line, plan }) {
  const [till, ticket] = [plan.outfit?.till, ticketOf(file, line)];
  return !!till && !!ticket && line.detail.includes('card') && ticket.covers * Math.round(Number(till.price) * 100) === ticket.cents;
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

/** Sells what the table of [line] had and takes its card; the terminal is the app's hand-keyed one, which asks for its answer. */
export async function sell(context, { line, plan }) {
  const { book, t, file } = context;
  const { item } = plan.outfit.till;
  const { number, covers, cents } = ticketOf(file, line);
  const owner = await ownerOf(context, plan);
  await openTill(context, owner, { line, plan });
  await book.once(line.id, {
    // nobody can tell from a list of receipts which table one of them belongs to, and a second sale would be worse than a stop
    look: async () => { throw new Error(line.id + ': it is not known whether this was sold; look at the receipts by hand'); },
    act: () => owner.step('sells ' + covers + ' x "' + item + '" for ' + number, async (app) => {
      if (!await app.has(t('tillNextCustomer'))) await open(app, [t('uxNavSales')], t('tillTitle'));
      else await app.tap(t('tillNextCustomer'));
      await app.idle();
      await app.tap(item, { nth: 0 });
      if (covers > 1) {
        await app.tap(item, { nth: 0 }); // it is in the basket now, whose lines stand before the keys and ask for their quantity
        await app.see('Cancel');
        // the cursor stands behind the 1; the field cannot be found by its name while its dialog lies over the till
        for (const key of ['Backspace', ...String(covers), 'Enter']) await app.press(key);
      }
      await app.see(t('tillTotalDue', { amount: euros(cents) }));
      await app.tap(t('counterSalePayCard'));
      await app.tap(t('counterSaleCardAccepted'));
      await app.see(t('tillSoldTitle'));
      return { receipt: receiptIn(await app.words(), t) };
    }),
  });
}

/** Counts the drawer, closes the till and the day, and compares what its report says with the sum of [line]. */
export async function closeDay(context, { line, plan }) {
  const { book, t, file } = context;
  const cents = Math.round(Number(line.qty) * 100);
  const { float } = plan.outfit.till;
  const owner = await ownerOf(context, plan);
  await book.once('till/' + plan.id + '/' + line.date + '/close', {
    look: () => owner.step('looks whether the till is closed', async (app) => {
      await open(app, [t('uxNavSales')], t('tillDrawerManage'));
      return await app.has(t('tillDrawerOpenAction')) ? { float } : null;
    }),
    act: async () => {
      await owner.step('counts the drawer and closes the till', async (app) => {
        await open(app, [t('uxNavSales')], t('tillDrawerManage'));
        await app.tap(t('tillDrawerCloseAction'));
        await app.fill(t('tillDrawerCounted'), float); // every table paid with a card: the float is all there is
        await app.tap(t('tillDrawerCloseSubmit'));
        await app.see(t('tillDrawerClosedSame'));
      }).catch((e) => {
        // The till is closed and says so. The app then asks the German signing service, which this server does not run.
        if (!/counter-tse-de answered 503 "name resolution failed"$/.test(e.message)) throw e;
        context.fault(plan.id + ' closes its till and the app asks for a German signature');
      });
      return { counted: float };
    },
  });
  await book.once(line.id, {
    look: async () => null, // a day that is closed is refused, with its words
    act: () => owner.step('closes the day and reads ' + euros(cents), async (app) => {
      await app.press('Escape');
      await open(app, [t('uxNavSales')], t('tillDrawerManage'));
      await app.tap(t('tillDayTitle'));
      await app.tap(t('tillDayOpen'));
      await app.idle();
      const words = (await app.words()).join('\n');
      if (!words.includes(euros(cents))) throw new Difference('the report of the day does not say ' + euros(cents));
      return { compared: { cents } };
    }),
  });
}
