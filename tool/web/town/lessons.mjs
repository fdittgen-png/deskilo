// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Lessons that are booked by name, on the page or by telephone, and paid by the ticket. A class of the plan whose lines
// the scenario writes with another word than its name says so with "called": "Named booking · 2031-01-07", "Latin".
//
// A member cannot book a class with a price for themselves before they hold what pays for it, so the desk books every one
// of them; the app lets it leave the place unpaid. The ticket is an invoice of its own on the day of the scenario.
import { open } from '../walk/ways.mjs';
import { addSingleDay, buttonInView, changeDate, dayWords, isHeld, letInByTeacher, placesOf, sameName, soon } from './classes.mjs';
import { personCalled } from './people.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Difference } from './stops.mjs';
import { documentOf } from './trade.mjs';

/** The date in [text], such as "2031-01-07", or undefined. */
const dateIn = (text) => /\d{4}-\d\d-\d\d/.exec(text ?? '')?.[0];

/** The classes of [plan] that the scenario calls by another word. */
const called = (plan) => plan.outfit?.studio?.classes?.filter((one) => one.called) ?? [];

/** The lesson that [line] of the business of [plan] is about, by the day it or its link names: {name, date, day}, or null. */
export function lessonIn(plan, line) {
  // a lesson that no day is written for is held on the day of its line: "Sketch workshop"
  const date = dateIn(line.detail) ?? dateIn(line.link) ?? (called(plan).some((one) => line.detail?.startsWith(one.called)) ? line.date : undefined);
  if (!date) return null;
  const one = called(plan).find((c) => isHeld(c, date));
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
export async function openLesson(app, t, one, today, booked) {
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

/** The lesson of [plan] that [row], a record of the scenario, is about, or null. */
const lessonOf = (plan, row) => lessonIn(plan, { detail: row.Detail, link: row.Link, date: row.Date });

/** The records of the scenario [file] that the book has as done for the lesson [one] of [plan], of the kinds [actions]; [part] is what of them has to be done. */
const doneFor = (book, plan, file, one, actions, part = '') => table(file, 'Calendar').filter((row) => row.Space === plan.id && actions.includes(row.Action)
  && lessonOf(plan, row)?.date === one.date && book.of(row.ID + part)?.state === 'done');

/** The lines of [file] that give back a place in the lesson [one] of [plan] although no line ever booked it: they say whose the last place was. */
const unbooked = (plan, file, one) => {
  const rows = table(file, 'Calendar').filter((row) => row.Space === plan.id);
  return rows.filter((row) => row.Action === 'Cancel' && lessonIn(plan, { detail: row.Detail, link: row.Link })?.date === one.date && !bookingsOf(plan, rows, row.Party, one).length);
};

/**
 * How many places of the lesson [one] of [plan] are booked, as the book of the town knows it. Who waits has no place, and
 * one that is freed is only held for the first of them: it is theirs once they are booked.
 */
export function bookedIn(book, plan, file, one) {
  const count = (...actions) => doneFor(book, plan, file, one, actions).length;
  const silent = unbooked(plan, file, one).filter((row) => book.of(row.ID + '/place')?.state === 'done').length;
  return count('Online', 'Phone', 'Promote') + silent + doneFor(book, plan, file, one, ['Attendance'], '/place').length - count('Cancel');
}

/** The desk books the client of the line into their lesson; [by] says who the owner and the client are, for a test. */
export async function bookForClient(context, { line, plan }, by = {}) {
  const { t, book, file } = context, one = lessonIn(plan, line);
  const who = by.nameOf?.() ?? personCalled(file, plan.id, line.party).name;
  await addSingleDay(context, plan, one, by.ownerOf);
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
      // whose lesson has begun stands at the desk: the form then books them and checks them in at once
      const begun = (await app.words()).some((words) => words.includes(t('sessionWalkInSubmit')));
      await app.tap(t(begun ? 'sessionWalkInSubmit' : 'sessionAddClientBook'), { exact: true });
      await app.see(t(begun ? 'sessionWalkInDone' : 'sessionAddClientBooked', { name: who }));
      return { class: one.name, on: one.date, by: 'desk' };
    }),
  });
}

/** Whether the client of [line] comes to a lesson of [plan] for which no line of [rows] booked them: the desk does it when they stand there. */
export const comesUnbooked = ({ file }, { line, plan }) => !bookingsOf(plan, table(file, 'Calendar').filter((row) => row.Space === plan.id), line.party, lessonIn(plan, line)).length;

/** The teacher ticks the client of the line on the roster of the lesson. */
export async function comeToLesson(context, the) {
  const one = lessonIn(the.plan, the.line);
  if (comesUnbooked(context, the)) await bookForClient(context, { line: { ...the.line, id: the.line.id + '/place' }, plan: the.plan });
  await context.book.once(the.line.id, {
    look: async () => null, // who is in already is not offered to be checked in again
    act: () => letInByTeacher(context, the, one, (app) => openLesson(app, context.t, one, the.line.date, bookedIn(context.book, the.plan, context.file, one))),
  });
}

/** Who acts for the business of [the], the name of its client and their lesson; [by] says both for a test. */
async function deskOf(context, { line, plan }, by) {
  return { one: lessonIn(plan, line), who: by.nameOf?.() ?? personCalled(context.file, plan.id, line.party).name, owner: await (by.ownerOf ?? ownerOf)(context, plan) };
}

/** The row of the client [who] among [words] of the roster, or undefined. */
const rowOf = (words, who) => words.find((one) => one.startsWith('group: ') && sameName(who, one));

/** Waits for the row of [who] on the open roster, turning the wheel as far as it takes, and answers it. */
async function rowInView(app, { windows }, owner, who) {
  for (let i = 0; i < 8; i++) {
    await app.sleep(500);
    const row = rowOf(await app.words(), who);
    if (row) return row;
    await windows.scroll(owner.who);
  }
  throw new Error('the roster has no "' + who + '" in view');
}

/** The desk puts the client of the line on the waiting list of their lesson, which is full: a place that the scenario only gives back is booked before. */
export async function letWait(context, the, by = {}) {
  const { t, book, file } = context, { one, who, owner } = await deskOf(context, the, by);
  for (const row of unbooked(the.plan, file, one)) {
    await bookForClient(context, { line: { ...the.line, id: row.ID + '/place', party: row.Party }, plan: the.plan }, { ...by, nameOf: by.holderOf });
  }
  const open = (app) => openLesson(app, t, one, the.line.date, bookedIn(book, the.plan, file, one));
  await book.once(the.line.id, {
    look: () => owner.step('looks whether ' + who + ' waits', async (app) => { await open(app); return (await app.words()).some((words) => sameName(who, words)) ? { on: one.date } : null; }),
    act: () => owner.step('puts ' + who + ' on the waiting list of ' + one.date, async (app) => {
      await open(app);
      await app.tap(t('sessionAddClientAction'));
      await app.fill(t('sessionClientSearch'), who);
      await app.idle();
      await app.tap(who, { nth: -1 });
      await app.idle();
      await app.see(t('sessionAddClientWaits', { name: who }));
      await app.tap(t('sessionAddClientWait'), { exact: true });
      await app.see(t('sessionAddClientWaiting', { name: who, position: 1 }));
      return { class: one.name, on: one.date, position: 1 };
    }),
  });
}

/** The desk takes the booking of the client of the line back, who said that they cannot come. */
export async function freePlace(context, the, by = {}) {
  const { t, book, file } = context, { one, who, owner } = await deskOf(context, the, by);
  await book.once(the.line.id, {
    look: () => owner.step('looks whether the place of ' + who + ' on ' + one.date + ' is free', async (app) => {
      const many = bookedIn(book, the.plan, file, one);
      await openLesson(app, t, one, the.line.date, many).catch(() => openLesson(app, t, one, the.line.date, many - 1));
      const row = await rowInView(app, context, owner, who).catch(() => null);
      return row?.includes(t('sessionRosterStateBooked')) ? null : { class: one.name, on: one.date };
    }),
    act: () => owner.step('takes the booking of ' + who + ' for ' + one.date + ' back', async (app) => {
      await openLesson(app, t, one, the.line.date, bookedIn(book, the.plan, file, one));
      await rowInView(app, context, owner, who);
      // a list that was just turned says its new places before it stands there: the button of another would be pressed
      await buttonInView(app, context, owner, t('sessionBusinessCancelAction'), who);
      await app.sleep(1500);
      await app.tap(t('sessionBusinessCancelAction'), { beside: who });
      await app.see(t('sessionBusinessCancelBody', { person: who })); // and not about anybody else
      await app.idle();
      await app.tap(t('sessionBusinessCancelSubmit'), { exact: true });
      await app.see(t('sessionBusinessCancelDone', { person: who }));
      return { class: one.name, on: one.date };
    }),
  });
}

/** Who of the substitutes of [plan] gives the lesson of [line] instead, by the business that the line names; or undefined. */
function substituteIn(file, { line, plan }) {
  const owner = file?.Workspaces && table(file, 'Workspaces').find((one) => one.ID === line.party)?.Owner;
  return plan.outfit?.studio?.substitutes?.find((name) => name === owner);
}

/** Whether [line] gives a lesson of the plan to a substitute whom the business knows. */
export const replacesTeacher = ({ file }, the) => booksLesson(null, the) && !!substituteIn(file, the);

/** The owner has the substitute give the lesson of the line: this date alone has another teacher, and the timetable keeps its own. */
export async function replaceTeacher(context, { line, plan }, by = {}) {
  const { t, book, file } = context, one = lessonIn(plan, line), teacher = substituteIn(file, { line, plan });
  const owner = await (by.ownerOf ?? ownerOf)(context, plan);
  await book.once(line.id, {
    look: async () => null, // who gives the lesson already leaves nothing to publish, and the run stops there
    act: () => owner.step('has ' + teacher + ' give the lesson of ' + one.date, async (app) => {
      await changeDate(app, t, plan, one, line.date, () => app.tap(teacher, { exact: true }));
      return { teacher, on: one.date };
    }),
  });
}

/** The class that the business of [plan] holds on the day of [line] only, where a card of its classes is used; or null. */
function openClassOf(plan, line) {
  const one = plan.outfit?.studio?.classes?.find((c) => !c.on.length && isHeld(c, line.date));
  return one ? { name: one.name, date: line.date, day: dayWords(line.date) } : null;
}

/** Whether [line] takes a class from a card that the business of [plan] sold: "BA10-01 · 10 → 9". */
export const usesCard = (_, { line, plan }) => line.kind === 'Pass' && Number(line.qty) < 0 && / → \d+$/.test(line.detail) && !!openClassOf(plan, line);

/** The desk books the client of [line] into the class of the day, which takes it from their card, and reads how many are left. */
export async function useCard(context, { line, plan }, by = {}) {
  const { t, book, file } = context, one = openClassOf(plan, line), left = Number(/ → (\d+)$/.exec(line.detail)[1]);
  const who = by.nameOf?.() ?? personCalled(file, plan.id, line.party).name.normalize('NFC');
  await addSingleDay(context, plan, one, by.ownerOf);
  const owner = await (by.ownerOf ?? ownerOf)(context, plan);
  await book.once(line.id + '/place', {
    look: async () => null, // who has a place already is not booked a second time by the app
    act: () => owner.step('books ' + who + ' into "' + one.name + '" of ' + one.date, async (app) => {
      await openLesson(app, t, one, line.date, 0);
      await app.tap(t('sessionAddClientAction'));
      await app.fill(t('sessionClientSearch'), who);
      await app.idle();
      await app.tap(who, { nth: -1 });
      await app.idle();
      const begun = (await app.words()).some((words) => words.includes(t('sessionWalkInSubmit')));
      await app.tap(t(begun ? 'sessionWalkInSubmit' : 'sessionAddClientBook'), { exact: true });
      await app.see(t(begun ? 'sessionWalkInDone' : 'sessionAddClientBooked', { name: who }));
      return { class: one.name, on: one.date };
    }),
  });
  await book.once(line.id, {
    look: async () => null, // it only reads
    act: () => owner.step('reads that ' + who + ' has ' + left + ' classes left', async (app) => {
      await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
      await app.idle();
      if (await app.hasField(t('recordsFilter'))) await app.fill(t('recordsFilter'), who);
      const name = plan.outfit.studio.products.find(({ sessions }) => sessions)?.name, due = t('deskCustomersSessionsLeft', { name, left });
      if (!await soon(app, (words) => words.some((one) => one.includes(due)))) throw new Difference(line.id + ': the page of the clients does not say "' + due + '"');
      return { compared: { left } };
    }),
  });
}
