// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desks that members reserve for a day, and their coming in. A desk has a way once "places" of the plan draw it
// (places.mjs). The hours of the day stand in the line of the check-in; the reservation names none.
import { pickTime } from '../walk/ways.mjs';
import { minuteOf } from './moments.mjs';
import { dayIsClosed, turnWeekday, weekdayOf } from './openings.mjs';
import { personCalled } from './people.mjs';
import { ownerOf } from './standing.mjs';
import { enter, openAccount } from './setup.mjs';

/** The floor and the desk that the detail of a line names, as the drawing calls them: {floor, desk}, or null. */
export function deskIn(detail) {
  const found = /^(Floor \d+) · desk (\d+)/.exec(detail);
  return found && { floor: found[1], desk: 'Desk ' + found[2] };
}

/** Whether the drawing of [plan] has the desk of [at]. */
const isDrawn = (plan, at) => !!plan.outfit?.places?.some(({ floor, rooms }) => floor === at.floor && rooms.some(({ desks = [] }) => desks.includes(at.desk)));

/** The check-in of the day among [all] that belongs to [line]; it says from when to when the desk is used. */
const dayOf = (all, line) => all.find((l) => l.kind === 'Check-in' && l.link === line.link && deskIn(l.detail)?.desk === deskIn(line.detail)?.desk);

/** Whether [line] is a desk for the same day that the app can book or take in. */
export function booksDesk(_, { line, plan, all }) {
  const at = deskIn(line.detail);
  return !!at && isDrawn(plan, at) && !!dayOf(all, line);
}

/** Opens the list of the places for [person], on the floor called [floor]. */
async function listPlaces(app, t, floor) {
  await app.press('Escape'); // what the line before left open
  await app.idle();
  await app.tap(t('shellReserveButton'), { exact: true });
  await app.idle();
  if (await app.has(t('planListViewTooltip'))) await app.tap(t('planListViewTooltip'));
  await app.idle();
  if (!(await app.words()).some((words) => words.startsWith('button: ' + floor))) {
    // the button above the list says the floor it shows, once for its name and once for what it opens
    await app.tap((await app.words()).map((words) => /^button: (.+) \1$/.exec(words)?.[1]).find(Boolean) ?? floor);
    await app.idle();
    await app.tap(floor, { nth: -1 });
  }
  await app.idle();
  await app.sleep(800);
}

/** The member of [line], in a window of their own and in the business of [plan]. */
export async function memberOf(context, { line, plan }) {
  const person = await openAccount(context, personCalled(context.file, plan.id, line.party));
  if (person.inside !== plan.name) await enter(person, context, plan.name);
  return person;
}

/** Opens the place of [at] for [app] and says whether it is a booking of their own. */
export async function openDesk(app, t, at) {
  await listPlaces(app, t, at.floor);
  await app.tap(t('editorSeatNameNumbered', { number: 1 }), { under: at.desk });
  await app.idle();
  await app.sleep(800);
  // no form opens on a day on which nobody can book, and the place is not theirs for it
  if ((await app.words()).some((words) => words.includes(t('planClosedDay')))) throw new Error('"' + at.desk + '" cannot be reserved: ' + t('planClosedDay'));
  return !(await app.words()).some((words) => words.startsWith('button: ' + t('planUntilLabel'))); // the form of a new booking asks for its end
}

/** Fills in the form of a desk from [start] to [end] and reserves it. */
async function reserveFrom(app, t, start, end) {
  for (const [label, time] of [['planFromLabel', start], ['planUntilLabel', end]]) {
    if ((await app.words()).some((words) => words.startsWith('button: ' + t(label)) && words.endsWith(time))) continue;
    await app.tap(t(label));
    await app.idle();
    await pickTime(app, minuteOf(time));
    await app.idle();
  }
  await app.tap(t('planReserveButton'), { exact: true, nth: -1 });
}

/** The member reserves the desk of [line] for the hours of their day. */
export async function reserveDesk(context, the) {
  const { line, all } = the, { t } = context;
  const at = deskIn(line.detail), { start, end } = dayOf(all, line);
  const member = await memberOf(context, the);
  await context.book.once(line.id, {
    look: () => member.step('looks whether "' + at.desk + '" is theirs', async (app) => (await openDesk(app, t, at) ? { desk: at.desk } : null)),
    act: () => member.step('reserves "' + at.desk + '"', async (app) => {
      await openDesk(app, t, at);
      await reserveFrom(app, t, start, end);
      await app.see(at.desk);
      await app.idle();
      return { desk: at.desk, from: start, to: end };
    }),
  });
}

/** The member comes in at the desk they reserved; the app lets them out by itself at the end of the booking. */
export async function comeIn(context, the) {
  const { line } = the, { t } = context;
  const at = deskIn(line.detail);
  const member = await memberOf(context, the);
  await context.book.once(line.id, {
    look: async () => null, // who is in already is not offered it again
    act: () => member.step('comes in at "' + at.desk + '"', async (app) => {
      if (!await openDesk(app, t, at)) throw new Error('"' + at.desk + '" is not reserved by them');
      await app.tap(t('myReservationsCheckIn'), { exact: true });
      await app.idle();
      return { desk: at.desk };
    }),
  });
}

/** The floor with the room of [line] in the drawing of [plan]: a room that is booked as one, or undefined. */
export const roomIn = (plan, line) => plan.outfit?.places?.find(({ rooms }) => rooms.some(({ name, whole }) => whole && name === line.resources))?.floor;

/** Whether [line] is a room of the drawing that is booked as one. */
export const booksRoom = (_, { line, plan }) => !!roomIn(plan, line);

/**
 * The owner reserves the room of [line] in their own name: a booking is for a member, and who hires the room is a
 * customer. An evening needs a business that allows bookings outside its hours ("evenings" of its rules, openings.mjs).
 */
export async function reserveRoom(context, { line, plan }) {
  const { t } = context, room = line.resources, floor = roomIn(plan, line);
  const owner = await ownerOf(context, plan);
  await context.book.once(line.id, {
    look: async () => null, // the app refuses the same room twice at one time, and the run stops there
    act: () => owner.step('reserves "' + room + '" from ' + line.start + ' to ' + line.end, async (app) => {
      await listPlaces(app, t, floor);
      const shut = dayIsClosed(await app.words(), t);
      if (shut) {
        await turnWeekday(app, t, line.date);
        await listPlaces(app, t, floor);
      }
      // the form behind the sheet of a room begins with the time that stands over the list; the sheet itself names the present
      for (const [nth, time] of [line.start, line.end].entries()) {
        const shown = (await app.words()).map((words) => /^button: (\d\d:\d\d)$/.exec(words)?.[1]).filter(Boolean)[nth];
        if (shown === time) continue;
        await app.tap(shown, { exact: true });
        await app.idle();
        await pickTime(app, minuteOf(time));
        await app.idle();
      }
      // the only room of a floor is called like the floor on every page that offers it
      const called = (await app.words()).some((words) => words.startsWith('button: ' + room)) ? room : floor;
      if (called === room) await app.tap(room);
      else await app.tap(t('listWholeReservable'));
      await app.tap(t('shellReserveButton'), { exact: true, nth: -1 });
      await app.idle();
      const said = (await app.words()).filter((words) => /^button: .*\d\d:\d\d$/.test(words));
      for (const time of [line.start, line.end]) if (!said.some((words) => words.endsWith(time))) throw new Error('the form does not say ' + time + ' but ' + said.join(', '));
      await app.tap(t('shellReserveButton'), { exact: true, nth: -1 });
      await app.idle();
      await app.see(called);
      await app.idle();
      if (shut) await turnWeekday(app, t, line.date);
      return { room, from: line.start, to: line.end, ...(shut ? { opened: weekdayOf(line.date) } : {}) };
    }),
  });
}
