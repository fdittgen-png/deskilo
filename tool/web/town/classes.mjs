// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that gives classes ("studio" of its outfit, outfit.mjs): its members book a place and come in to the class in
// windows of their own, the teacher reads on the roster who came, and the owner sells a membership at the desk.
import { open } from '../walk/ways.mjs';
import { doubtful, numbersOf } from './before.mjs';
import { memberOf } from './bookings.mjs';
import { personCalled } from './people.mjs';
import { table } from './reader.mjs';
import { openAccount } from './setup.mjs';
import { ownerOf } from './standing.mjs';
import { Difference, WrongDocument } from './stops.mjs';
import { documentOf, euros } from './trade.mjs';

export const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/** A day as the app names a class by it: "Tue, 7 Jan 2031". */
export const dayWords = (date) => new Date(date + 'T00:00:00Z').toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });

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

/** Whether [line] is a class of the timetable of [plan], or a place in one, in a room that the business has. */
export const isOfClass = (_, { line, plan }) => !!classIn(plan, line)
  && (line.kind === 'Reservation' || [plan.outfit.studio.room, ...plan.outfit.studio.otherRooms ?? []].includes(line.detail.split(' · ')[1]));

/** The room in which the scenario [file] has the class [one] of the business of [plan] on its day, or undefined. */
export const roomOf = (file, plan, one) => table(file, 'Calendar')
  .find((row) => row.Space === plan.id && row.Action === 'Yoga' && row.Date === one.date && row.Detail.startsWith(one.name + ' · '))?.Detail.split(' · ')[1];

/**
 * The owner gives the class [one] the room of the scenario on its day, before anybody books it: only this date changes,
 * and the timetable keeps its own room. A class in the room of the timetable needs nothing.
 */
async function moveToItsRoom(context, plan, one) {
  const { book, t, file } = context, room = roomOf(file, plan, one);
  if (!room || room === plan.outfit.studio.room) return;
  const id = 'class-room/' + plan.id + '/' + one.name + '/' + one.date;
  if (book.of(id)?.state === 'done') return;
  const owner = await ownerOf(context, plan);
  await book.once(id, {
    look: async () => null, // a class that is in the room already leaves nothing to publish, and the run stops there
    act: () => owner.step('gives "' + one.name + '" of ' + one.date + ' the room "' + room + '"', async (app) => {
      await app.press('Escape');
      await app.tap(t('tabCalendar'), { exact: true, nth: 0 });
      await app.idle();
      await app.tap(t('calendarBoardSessions'), { exact: true });
      await app.idle();
      await app.tap(one.name, { nth: -1 }); // the week of today has the class of the timetable twice, and this is the later one
      await app.see(t('sessionPlannerAddToDraft'));
      await app.idle();
      await app.tap(room, { exact: true });
      await app.tap(t('sessionPlannerAddToDraft'));
      await app.see(t('sessionPlannerDraftCount', { count: 1 }));
      await app.tap(t('sessionPlannerPublish'));
      await app.see(t('sessionPlannerPublished', { count: 1 }));
      return { room };
    }),
  });
}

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
  await moveToItsRoom(context, the.plan, one);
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
export async function soon(app, find) {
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
  const theirBill = async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.idle();
    if (await app.has(t('recordsFilter'))) await app.fill(t('recordsFilter'), who); // a long list holds only the rows in view
    // the list writes some family names in capitals, whatever the person typed
    const row = await soon(app, (words) => words.find((one) => one.startsWith('button: ') && sameName(who, one)));
    if (!row) return null;
    await app.tap(row.slice('button: '.length, 'button: '.length + who.length));
    await app.idle();
    const number = await soon(app, (all) => all.flatMap((words) => words.match(/\b[A-Z]{2,}-\d{4}-\d+\b/g) ?? []).find((one) => !numbersOf(context, plan).has(one)));
    if (number && !(await app.words()).some((words) => words.includes(euros(Math.round(Number(doc.EUR) * 100))))) {
      throw new WrongDocument(line.id + ': no amount beside ' + number + ' is ' + euros(Math.round(Number(doc.EUR) * 100)));
    }
    return number ? { number } : null;
  };
  await book.once(line.id, {
    first: true,
    look: async (known) => {
      const bill = await owner.step('looks whether ' + who + ' has the invoice', theirBill);
      // a sale at the desk takes no word of ours, so only a sale that the book saw begin can be this one
      return bill && !known ? doubtful(line, who + ' has the invoice ' + bill.number) : bill;
    },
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

/** The member of [the] comes in to the class they booked, on their own page of today, which names it with its business. */
export async function comeToClass(context, the) {
  const { t, book } = context, one = classIn(the.plan, the.line);
  const member = await openAccount(context, personCalled(context.file, the.plan.id, the.line.party));
  const byThemselves = () => member.step('comes in to "' + one.name + '" of ' + one.date, async (app) => {
      // a window opened just now shows neither the business one was in last time nor one's own page
      const at = await soon(app, (words) => [t('spaceBackToMe'), t('mySpacesDiscover')].find((one) => words.some((line) => line.includes(one))));
      if (at === t('spaceBackToMe')) await app.tap(at);
      member.place = 'me';
      member.inside = undefined;
      await app.idle();
      await app.tap(t('meTabToday'), { exact: true, nth: 0 });
      const card = await soon(app, (words) => words.find((line) => line.startsWith('group: ' + one.name) && line.includes(the.plan.name)));
      if (!card) return null; // it names only the next booking of all businesses, and theirs is another one
      await app.tap(t('myReservationsCheckIn'), { exact: true });
      await app.idle();
      const gone = await soon(app, (words) => !words.some((line) => line === 'button: ' + t('myReservationsCheckIn')));
      if (!gone) throw new Error('the page still offers to check in');
      return { class: one.name, on: one.date };
    });
  await book.once(the.line.id, {
    look: async () => null, // who is in already is not offered it again
    act: async () => await byThemselves() ?? letInByTeacher(context, the, one),
  });
}

/** The teacher checks the member of [the] in to the class [one] on the roster, for whom the own page offers no way. */
export async function letInByTeacher(context, { line, plan }, one, turnTo, by = {}) {
  const { t } = context, who = by.nameOf?.() ?? personCalled(context.file, plan.id, line.party).name;
  const owner = await (by.ownerOf ?? ownerOf)(context, plan);
  return owner.step('checks ' + who + ' in to "' + one.name + '"', async (app) => {
    if (turnTo) await turnTo(app);
    else {
      await open(app, [t('featureSessionsTitle')], t('sessionRosterTitle'));
      await soon(app, (words) => placesOf(words, one));
      await app.tap(one.name, { nth: 0 });
      await app.idle();
    }
    await app.sleep(1500);
    // a full class is longer than the window: who stands below its edge comes into view first, or the button of another would be nearest
    const row = () => app.words().then((words) => words.find((line) => line.startsWith('group: ') && sameName(who, line)));
    for (let i = 0; i < 6 && !await row(); i++) {
      await context.windows.scroll(owner.who);
      await app.sleep(500);
    }
    const said = await row();
    if (!said) throw new Error('the roster has no "' + who + '" in view');
    if (said.includes(t('sessionRosterStateAttended'))) return { class: one.name, on: one.date, by: 'teacher', found: true };
    await app.tap(t('sessionRosterCheckIn'), { beside: who });
    await app.see(t('sessionRosterCheckedIn', { person: who }));
    return { class: one.name, on: one.date, by: 'teacher' };
  });
}

/** The room that [line] names behind its class, or the room of the plan where it says how many may come instead. */
export const roomIn = (plan, { detail }) => { const said = detail.split(' · ')[1]; return /^limit /.test(said) ? plan.outfit.studio.room : said; };

/** The teacher reads on the roster who came to the class of [the], and compares it with the lines of the day. */
export async function readRoster(context, { line, plan, all }) {
  const { t } = context, one = classIn(plan, line);
  const due = all.filter((l) => l.kind === 'Attendance' && l.link === line.link).map((l) => personCalled(context.file, plan.id, l.party).name);
  const owner = await ownerOf(context, plan);
  await context.book.once(line.id, {
    look: async () => null, // it only reads
    act: () => owner.step('reads who came to "' + one.name + '" of ' + one.date, async (app) => {
      await open(app, [t('featureSessionsTitle')], t('sessionRosterTitle'));
      await app.idle();
      const places = await soon(app, (words) => placesOf(words, one));
      if (!places) throw new Error('the roster has no "' + one.name + '"');
      await app.tap(one.name, { nth: 0 });
      await app.idle();
      await app.sleep(1500);
      const room = roomIn(plan, line), shown = await app.words();
      if (!shown.some((words) => words.includes(room))) throw new Difference('the page of "' + one.name + '" does not name "' + room + '": ' + shown.join('; '));
      const rows = new Set();
      let came = [];
      for (let i = 0; i < 6 && came.length < due.length; i++) {
        if (i) await context.windows.scroll(owner.who);
        for (const words of await app.words()) if (words.includes(t('sessionRosterStateAttended'))) rows.add(words);
        came = due.filter((who) => [...rows].some((words) => sameName(who, words)));
      }
      if (came.length !== due.length) throw new Difference(due.length + ' of the file came, and the roster says so of ' + came.length + ': ' + [...rows].join('; '));
      if (places.booked !== due.length) throw new Difference(due.length + ' booked by the file, ' + places.booked + ' by the roster');
      return { compared: { came: came.length, room, ...places } };
    }),
  });
}
readRoster.last = true;

/** Which of the [names] hold [product] as paid in [rows], the words of the page of the clients; one that waits for its payment does not count. */
export const holding = (names, product, rows, waits) => names.filter((who) => rows.some((words) => sameName(who, words) && words.replaceAll(waits, '').includes(product)));

/** Compares on the page of the clients that each membership whose payment was matched on [date] is valid now. */
export async function compareMemberships(context, { plan, date }) {
  const { book, t, file } = context;
  const paid = table(file, 'Calendar').filter((row) => row.Space === plan.id && row.Date === date && row.Action === 'Bank match' && book.of(row.ID)?.state === 'done')
    .map((row) => documentOf(file, { detail: row.Detail })).filter((doc) => plan.outfit?.studio?.products?.some(({ name }) => name === doc.Description) && doc.Seller === plan.id);
  if (!paid.length || book.of('memberships/' + plan.id + '/' + date)?.state === 'done') return;
  const owner = await ownerOf(context, plan);
  await book.once('memberships/' + plan.id + '/' + date, {
    look: async () => null, // it only reads
    act: () => owner.step('reads which memberships are valid', async (app) => {
      await app.press('Escape');
      await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
      await app.idle();
      const missing = [];
      for (const doc of paid) {
        const who = personCalled(file, plan.id, doc.Buyer).name.normalize('NFC');
        if (await app.has(t('recordsFilter'))) await app.fill(t('recordsFilter'), who); // a long list holds only the rows in view
        const valid = await soon(app, (words) => holding([who], doc.Description, words, t('deskCustomersPending', { name: doc.Description })).length);
        if (!valid) missing.push(who);
      }
      if (missing.length) throw new Difference('paid and not valid: ' + missing.join(', '));
      return { compared: { valid: paid.length } };
    }),
  });
}

/**
 * How many classes each member has taken from a membership with a number a month, by the lines that are done up to [date]:
 * [{who, product, used, aMonth}]. A place that was booked before the membership was paid, or in a class without a price, takes nothing from it.
 */
export function usesOf({ file, book }, { plan, date }) {
  const studio = plan.outfit?.studio, counted = (studio?.products ?? []).filter(({ aMonth }) => aMonth);
  const rows = counted.length ? table(file, 'Calendar').filter((row) => row.Space === plan.id && row.Date <= date && book.of(row.ID)?.state === 'done') : [];
  return rows.filter((row) => row.Action === 'Bank match').flatMap((paid) => {
    const doc = documentOf(file, { detail: paid.Detail }), product = doc?.Seller === plan.id && counted.find(({ name }) => name === doc.Description);
    if (!product) return [];
    const taken = rows.filter((row) => row.Action === 'Reservation' && row.Party === doc.Buyer && row.Date > paid.Date).map((row) => row.Detail.split(' · '))
      .filter(([name, on]) => on?.slice(0, 7) === date.slice(0, 7) && Number(studio.classes.find((one) => one.name === name)?.price) > 0);
    return [{ who: doc.Buyer, product: product.name, used: taken.length, aMonth: Number(product.aMonth) }];
  });
}

/** Compares on the page "What I hold" of each member of usesOf how many classes of the month came out of their membership. */
export async function compareUses(context, { plan, date }) {
  const { book, t } = context;
  for (const { who, product, used, aMonth } of usesOf(context, { plan, date })) {
    const id = 'uses/' + plan.id + '/' + date + '/' + who;
    if (book.of(id)?.state === 'done') continue;
    const member = await memberOf(context, { line: { party: who }, plan });
    await book.once(id, {
      look: async () => null, // it only reads
      act: () => member.step('reads that ' + used + ' of ' + aMonth + ' classes came out of "' + product + '"', async (app) => {
        await app.press('Escape');
        await app.idle();
        if (!await app.has(t('sessionHoldingsTitle'))) await app.tap(t('sessionBookingTitle'), { exact: true, nth: 0 });
        await app.idle();
        await app.tap(t('sessionHoldingsTitle'));
        const says = t('sessionHeldUsedThisMonth', { used, quota: aMonth });
        if (!await soon(app, (words) => words.some((one) => one.includes(says)))) throw new Difference('the page does not say "' + says + '" but ' + (await app.words()).join('; '));
        return { compared: { used, aMonth } };
      }),
    });
  }
}
