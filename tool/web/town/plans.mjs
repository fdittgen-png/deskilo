// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The half-days that the plan of a member has for the month. The app works them out from the open days and the share of
// the member; the scenario says them in days, and the form of a new booking is where a member reads them.
import { memberOf, openDesk } from './bookings.mjs';

/** The half-days of the plan that [words] of the form name: 40 in "Within the plan: 2 of 40 half-days used", or undefined. */
export const includedIn = (words) => words.map((line) => /Within the plan: \S+ of (\d+) half-day/.exec(line)?.[1]).filter(Boolean).map(Number)[0];

/** A desk of [plan] that nobody reserves among [all] on this day: {floor, desk}, or undefined. */
export const freeDesk = (plan, all) => (plan.outfit?.places ?? [])
  .flatMap(({ floor, rooms }) => rooms.flatMap(({ desks = [] }) => desks.map((desk) => ({ floor, desk }))))
  .find(({ desk }) => !all.some((l) => l.detail.toLowerCase().includes('· ' + desk.toLowerCase())));

/** Whether [line] says what a member of [plan] may use, and there is a free desk whose form says it. */
export const readsPlan = (_, { line, plan, all }) => line.unit === 'days' && !!freeDesk(plan, all);

/** Compares the half-days of the month in the form of a new booking with the days of [line]. */
export async function comparePlan(context, the) {
  const { line, plan, all } = the, { t } = context;
  const at = freeDesk(plan, all), due = Number(line.qty) * 2;
  const member = await memberOf(context, the);
  await context.book.once(line.id, {
    look: async () => null,
    act: () => member.step('reads that ' + due + ' half-days are in the plan', async (app) => {
      await openDesk(app, t, at);
      const included = includedIn(await app.words());
      if (included !== due) throw new Error('the plan of "' + line.party + '" has ' + included + ' half-days and not ' + due);
      await app.press('Escape');
      return { compared: { halfDays: included } };
    }),
  });
}
