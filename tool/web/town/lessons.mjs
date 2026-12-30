// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Lessons that are booked by name, on the page or by telephone, and paid by the ticket. A class of the plan whose lines
// the scenario writes with another word than its name says so with "called": "Named booking · 2031-01-07", "Latin".
//
// A member cannot book a class with a price for themselves before they hold what pays for it, so the desk books every one
// of them; the app lets it leave the place unpaid. The ticket is an invoice of its own on the day of the scenario.
import { open } from '../walk/ways.mjs';
import { dayWords, letInByTeacher, placesOf, soon, WEEKDAYS } from './classes.mjs';
import { personCalled } from './people.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf } from './trade.mjs';

/** The date in [text], such as "2031-01-07", or undefined. */
const dateIn = (text) => /\d{4}-\d\d-\d\d/.exec(text ?? '')?.[0];

/** The classes of [plan] that the scenario calls by another word. */
const called = (plan) => plan.outfit?.studio?.classes?.filter((one) => one.called) ?? [];

/** The lesson that [line] of the business of [plan] is about, by the day it or its link names: {name, date, day}, or null. */
export function lessonIn(plan, line) {
  const date = dateIn(line.detail) ?? dateIn(line.link);
  if (!date) return null;
  const weekday = WEEKDAYS[new Date(date + 'T00:00:00Z').getUTCDay()];
  const one = called(plan).find((c) => c.on.some((on) => on.weekday === weekday));
  return one ? { name: one.name, date, day: dayWords(date) } : null;
}

/** Whether [line] is a named booking of a lesson; who takes a freed place is booked in the same way. */
export const booksLesson = (_, { line, plan }) => !!lessonIn(plan, line);

/** Whether [line] says that somebody came to a lesson, or that it was held. */
export const holdsLesson = (_, { line, plan }) => !!lessonIn(plan, line) && called(plan).some((one) => line.detail.includes(one.called));

/** Whether the document of [line] is the ticket of a lesson that the business of [plan] sells. */
export function sellsTicket({ file }, { line, plan }) {
  const doc = documentOf(file, line);
  return doc?.Seller === plan.id && called(plan).some((one) => doc.Description.startsWith(one.called + ' ticket'));
}

/** The lines among [rows], records of the scenario, that book [party] into the lesson [one] of [plan]. */
export const bookingsOf = (plan, rows, party, one) => rows.filter((row) => ['Online', 'Phone', 'Promote'].includes(row.Action) && row.Party === party
  && lessonIn(plan, { detail: row.Detail, link: row.Link })?.date === one.date).map((row) => row.ID);

/** Opens the roster of the lesson [one], whatever day it shows; on its first opening that is [today]. */
async function openLesson(app, t, one, today, booked) {
  await open(app, [t('featureSessionsTitle')], t('sessionRosterTitle'));
  await app.idle();
  // the roster stays on the day at which it was left, so the way starts from the day that it shows
  const shown = (await app.words()).map((words) => /^button: \w{3}, (\d+ \w+ \d{4})$/.exec(words)?.[1]).find(Boolean);
  const from = shown ? Date.parse(shown + ' UTC') : Date.parse(today);
  const days = Math.round((Date.parse(one.date) - from) / 86400000);
  for (let i = 0; i < Math.abs(days); i++) {
    await app.tap(t(days > 0 ? 'sessionRosterNextDay' : 'sessionRosterPreviousDay'));
    await app.idle();
  }
  // the list of the day before stays until the new one has come: only the count of the book says that it is the right one
  const there = await soon(app, (words) => placesOf(words, one)?.booked === booked);
  if (!there) throw new Error('the roster of ' + one.date + ' does not show "' + one.name + '" with ' + booked + ' booked');
  await app.tap(one.name, { nth: 0 });
  await app.idle();
}

/** How many places of the lesson [one] of [plan] the desk has booked, as the book of the town knows it. */
const bookedIn = (book, plan, file, one) => table(file, 'Calendar').filter((row) => row.Space === plan.id && ['Online', 'Phone', 'Promote'].includes(row.Action)
  && book.of(row.ID)?.state === 'done' && book.of(row.ID).gave?.on === one.date).length;

/** The desk books the client of the line into their lesson; [by] says who the owner and the client are, for a test. */
export async function bookForClient(context, { line, plan }, by = {}) {
  const { t, book, file } = context, one = lessonIn(plan, line);
  const who = by.nameOf?.() ?? personCalled(file, plan.id, line.party).name;
  const owner = await (by.ownerOf ?? ownerOf)(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether ' + who + ' is on the roster of ' + one.date, async (app) => {
      // a booking that a stopped run made is on the roster, but not in the book
      const many = bookedIn(book, plan, file, one);
      const made = await openLesson(app, t, one, line.date, many).then(() => false, () => openLesson(app, t, one, line.date, many + 1).then(() => true));
      return made && (await app.words()).some((words) => words.includes(who)) ? { class: one.name, on: one.date } : null;
    }),
    act: () => owner.step('books ' + who + ' into "' + one.name + '" of ' + one.date, async (app) => {
      await openLesson(app, t, one, line.date, bookedIn(book, plan, file, one));
      await app.tap(t('sessionAddClientAction'));
      await app.fill(t('sessionClientSearch'), who);
      await app.idle();
      await app.tap(who, { nth: -1 }); // what is found stands below the field, which has the same words now
      await app.idle();
      await app.tap(t('sessionAddClientBook'), { exact: true });
      await app.see(t('sessionAddClientBooked', { name: who }));
      return { class: one.name, on: one.date, by: 'desk' };
    }),
  });
}

/** The teacher ticks the client of the line on the roster of the lesson. */
export async function comeToLesson(context, the) {
  const one = lessonIn(the.plan, the.line);
  await context.book.once(the.line.id, {
    look: async () => null, // who is in already is not offered to be checked in again
    act: () => letInByTeacher(context, the, one, (app) => openLesson(app, context.t, one, the.line.date, bookedIn(context.book, the.plan, context.file, one))),
  });
}
