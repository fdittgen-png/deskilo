// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that gives classes ("studio" of its outfit, outfit.mjs): its members book a place and come in to the class in
// windows of their own, the teacher reads on the roster who came, and the owner sells a membership at the desk.
import { open } from '../walk/ways.mjs';
import { memberOf } from './bookings.mjs';
import { personCalled } from './people.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf } from './trade.mjs';

const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/** A day as the app names a class by it: "Tue, 7 Jan 2031". */
const dayWords = (date) => new Date(date + 'T00:00:00Z').toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });

/**
 * The class that [line] is about: {name, date, day}, the day as the app says it; null when the timetable of [plan] has none
 * of that name on that day. A reservation names the day of the class, any other line happens on it and names the room.
 */
export function classIn(plan, { date: today, detail, kind }) {
  const [name, then] = (detail ?? '').split(' · ');
  const one = plan.outfit?.studio?.classes?.find((c) => c.name === name);
  if (!one) return null;
  const date = kind === 'Reservation' ? then : today;
  const weekday = WEEKDAYS[new Date(date + 'T00:00:00Z').getUTCDay()];
  return one.on.some((on) => on.weekday === weekday) ? { name, date, day: dayWords(date) } : null;
}

/** Whether [line] is a class of the timetable of [plan], or a place in one, in the room where the timetable has it. */
export const isOfClass = (_, { line, plan }) => !!classIn(plan, line)
  && (line.kind === 'Reservation' || line.detail.split(' · ')[1] === plan.outfit.studio.room);

/** What a button does with the class [one], in the words that a screen reader says: "Book: Stretch, Tue, 7 Jan 2031". */
const act = (t, key, one) => t('sessionActOn', { action: t(key), target: one.name + ', ' + one.day });

/** Opens the page on which a member books the classes, and waits until it has [one]; in the menu of a member it stands by itself. */
async function openClasses(app, t, one) {
  await app.press('Escape');
  await app.idle();
  if (!await app.has(t('sessionNoticesTitle'))) await app.tap(t('sessionBookingTitle'), { exact: true, nth: 0 });
  await app.see(one.name + ', ' + one.day);
  await app.idle();
}

/** The member of [the] books a place in the class of its line. */
export async function bookPlace(context, the) {
  const { t } = context, one = classIn(the.plan, the.line);
  const member = await memberOf(context, the);
  await context.book.once(the.line.id, {
    look: () => member.step('looks whether they have a place in "' + one.name + '"', async (app) => {
      await openClasses(app, t, one);
      return await app.has(act(t, 'sessionBookingCancel', one)) ? { class: one.name, on: one.date } : null;
    }),
    act: () => member.step('books a place in "' + one.name + '" of ' + one.date, async (app) => {
      await openClasses(app, t, one);
      await app.tap(act(t, 'sessionBookingBook', one));
      await app.see(t('sessionBookingBooked'));
      return { class: one.name, on: one.date };
    }),
  });
}

/** How many places the roster of [words] names as booked and as there at all in the class [one]: {booked, places}, or null. */
export function placesOf(words, one) {
  const said = words.filter((line) => line.includes(one.name)).map((line) => /(\d+)(?: booked)? of (\d+) place/.exec(line)).find(Boolean);
  return said ? { booked: Number(said[1]), places: Number(said[2]) } : null;
}

/** What [find] makes of the words of the page as soon as it finds something in them, or undefined after ten seconds. */
async function soon(app, find) {
  for (let i = 0; i < 20; i++) {
    const found = find(await app.words());
    if (found) return found;
    await app.sleep(500);
  }
  return undefined;
}

/** Whether [words] hold the name [who], in capitals or not, and with an accent written as one letter or as two. */
export const sameName = (who, words) => words.normalize('NFC').toLowerCase().includes(who.normalize('NFC').toLowerCase());

/** Whether [line] sells a membership or a pass that the desk of the business of [plan] has on sale for its classes. */
export function sellsProduct({ file }, { line, plan }) {
  const doc = documentOf(file, line);
  return doc?.Seller === plan.id && !!plan.outfit?.studio?.products?.some(({ name }) => name === doc.Description);
}

/** The owner sells the client of [the] what its line names, on the page of the clients; the app issues the invoice with it. */
export async function sellProduct(context, { line, plan }) {
  const { book, t, file } = context;
  const doc = documentOf(file, line), who = personCalled(file, plan.id, doc.Buyer).name.normalize('NFC');
  const owner = await ownerOf(context, plan);
  // each business counts its invoices from 1, so a number is taken only by the lines of this one
  const mine = new Set(table(file, 'Calendar').filter((row) => row.Space === plan.id).map((row) => row.ID));
  const known = () => [...book.entries].filter(([id]) => mine.has(id) || id.startsWith('mistake/' + plan.id + '/')).map(([, { gave }]) => gave?.number);
  const theirBill = async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.idle();
    if (await app.has(t('recordsFilter'))) await app.fill(t('recordsFilter'), who); // a long list holds only the rows in view
    // the list writes some family names in capitals, whatever the person typed
    const row = await soon(app, (words) => words.find((one) => one.startsWith('button: ') && sameName(who, one)));
    if (!row) return null;
    await app.tap(row.slice('button: '.length, 'button: '.length + who.length));
    await app.idle();
    const number = await soon(app, (all) => all.flatMap((words) => words.match(/\b[A-Z]{2,}-\d{4}-\d+\b/g) ?? []).find((one) => !known().includes(one)));
    return number ? { number } : null;
  };
  await book.once(line.id, {
    look: () => owner.step('looks whether ' + who + ' has the invoice', theirBill),
    act: async () => {
      await owner.step('sells "' + doc.Description + '" to ' + who, async (app) => {
        await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
        await app.idle();
        if (await app.has(t('recordsFilter'))) await app.fill(t('recordsFilter'), who);
        await app.sleep(1500);
        const waits = t('deskCustomersPending', { name: doc.Description });
        if ((await app.words()).some((words) => sameName(who, words) && words.includes(waits))) throw new Error(who + ' has it already and has not paid: "' + waits + '"');
        await app.tap(t('deskTaskSell'), { nth: 0 });
        await app.fill(t('sessionClientSearch'), who);
        await app.tap(who, { nth: -1 });
        await app.choose(t('deskTaskProduct'), doc.Description);
        await app.tap(t('deskTaskSell'), { nth: -1 }); // the sheet's own button says the same
        await app.see(t('deskTaskSold').split('{name}')[1].replace(/^\.\s*/, '')); // "The invoice has been issued."
      });
      // the list of the invoices knows the sale of the desk only once the page is loaded again
      await owner.step('loads the page again', (app) => app.reload());
      owner.inside = undefined;
      const bill = await (await ownerOf(context, plan)).step('reads the number of the invoice of ' + who, theirBill);
      if (!bill) throw new Error('the sale to ' + who + ' has no invoice in the list');
      return bill;
    },
  });
}

/** The member of [the] comes in to the class they booked. */
export async function comeToClass(context, the) {
  throw new Error('no way yet');
}

/** The teacher reads on the roster who came to the class of [the], and compares it with the lines of the day. */
export async function readRoster(context, { line, plan, all }) {
  throw new Error('no way yet');
}
