// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The half-days that the plan of a member has for the month. The app works them out from the open days and the share of
// the member; the scenario says them in days, and the member reads them on the page of their own finances.
import { memberOf } from './bookings.mjs';
import { Difference } from './stops.mjs';

/** The half-days of the plan that [words] of the page name: 40 in "2 of 40 half-days", or undefined. */
export const includedIn = (words) => words.map((line) => /\d of (\d+) half-days?/.exec(line)?.[1]).filter(Boolean).map(Number)[0];

/** Whether [line] says what a member may use in the month, in days. */
export const readsPlan = (_, { line }) => line.unit === 'days';

/** Whether [included] half-days are the [days] of the scenario, which writes whole days only: half of 19 open days is 9 there and 9 and a half here. */
export const isPlan = (included, days) => Math.floor(included / 2) === Number(days);

/** Compares the half-days of the month on the page of the member with the days of [line]. */
export async function comparePlan(context, the) {
  const { line } = the, { t } = context;
  const member = await memberOf(context, the);
  await context.book.once(line.id, {
    look: async () => null,
    act: () => member.step('reads that ' + line.qty + ' days are in the plan', async (app) => {
      await app.press('Escape');
      await app.tap(t('tabMoney'));
      await app.idle();
      await app.sleep(800);
      const included = includedIn(await app.words());
      if (!isPlan(included, line.qty)) throw new Difference('the plan of "' + line.party + '" has ' + included + ' half-days and not ' + line.qty + ' days');
      return { compared: { halfDays: included } };
    }),
  });
}
