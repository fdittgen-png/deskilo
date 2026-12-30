// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a business is open, from "rules" of its outfit in the plan:
//
//   {"holidays": true, "evenings": "Free"}
//
// "holidays" closes it on the public holidays of its year, "evenings" says what may happen outside the opening hours. The
// app has one answer to that for all days and none for a single evening.
import { openSetting, switchOn } from '../walk/ways.mjs';
import { chooseDate } from './setup.mjs';

/** Opens the page with the working hours and the closure days. */
async function openHours(app, t) {
  await app.press('Escape');
  await openSetting(app, t, t('availabilityTitle'));
}

/** The first day of the year in which the plan of a business begins. */
export const newYear = (plan) => plan.date.slice(0, 4) + '-01-01';

/** Whether [words] of the page name [day] as a closure day, written "1 January 2031" or "January 1, 2031". */
export const isClosed = (words, day) => {
  const said = ['en-GB', 'en-US'].map((tongue) => new Date(day + 'T00:00:00Z').toLocaleString(tongue, { month: 'long', day: 'numeric', year: 'numeric', timeZone: 'UTC' }));
  return words.some((line) => !line.startsWith('button: ') && said.some((one) => new RegExp('(^|\\D)' + one).test(line)));
};

/** Gives the business of [plan] its closure days and its evenings through [person], who owns it and stands in it. */
export async function setOpenings(context, person, plan) {
  const { book, t } = context;
  const { holidays, evenings } = plan.outfit.rules;
  const once = (what, words, act) => book.once('setup/' + plan.id + '/' + what, { look: async () => null, act: () => person.step(words, act) });
  if (holidays) {
    if (book.of('setup/' + plan.id + '/holidays')?.state !== 'done') await switchOn(person, t, ['featurePublicHolidaysTitle']);
    await once('holidays', 'closes on the public holidays', async (app) => {
      await openHours(app, t);
      await app.tap(t('publicHolidaysAction'));
      await app.idle();
      const create = (await app.words()).map((words) => /^button: (Create \d+ closure days?)$/.exec(words)?.[1]).find(Boolean);
      if (create) await app.tap(create);
      else await app.press('Escape');
      await app.idle();
      return { created: create ?? 'none' };
    });
    await closeNewYear(context, person, plan);
  }
  if (evenings) {
    await once('evenings', 'says that evenings are "' + evenings + '"', async (app) => {
      await openHours(app, t);
      await app.tap(evenings);
      await app.idle();
    });
  }
}

/**
 * Closes the first day of the year by hand where the list of the holidays has left it out: it skips a month that has a
 * bill already. A closure day can be entered only from the day on which the business stands, so its owner goes back to it first.
 */
async function closeNewYear(context, person, plan) {
  const { book, t } = context, day = newYear(plan);
  const id = 'setup/' + plan.id + '/closed/' + day;
  if (book.of(id)?.state === 'done') return;
  const closed = () => person.step('looks whether ' + day + ' is closed', async (app) => {
    await openHours(app, t);
    // the days stand at the end of a long page, which has its lower half only once it is there
    await app.reaches(t('availabilityAddClosure'));
    const words = [];
    await person.page.mouse.move(900, 500);
    for (let turn = 0; turn < 8 && !isClosed(words, day); turn++) {
      words.push(...await app.words());
      await person.page.mouse.wheel(0, 400);
      await app.sleep(500);
    }
    return isClosed(words, day) ? { closed: day } : null;
  });
  if (await closed()) { book.write(id, { state: 'done', gave: { closed: day } }); return; }
  // at noon: just after midnight the calendar of the app proposes the day before
  const before = [...book.entries.keys()].filter((key) => key.startsWith('day/' + plan.id + '/' + day)).length;
  await chooseDate(context, person, plan, { date: day, minute: 720, id: 'day/' + plan.id + '/' + day + '/' + before });
  await book.once(id, {
    look: closed,
    act: async () => {
      await person.step('closes on ' + day, async (app) => {
        await openHours(app, t);
        await app.tap(t('availabilityAddClosure'));
        await app.tap('OK'); // the calendar has the day on which the business stands
        await app.fill(t('reservationDeleteReasonLabel'), t('holidayNewYear'));
        await app.tap(t('commonSave'));
        await app.idle();
      });
      const there = await closed();
      if (!there) throw new Error(day + ' is no closure day');
      return there;
    },
  });
}
