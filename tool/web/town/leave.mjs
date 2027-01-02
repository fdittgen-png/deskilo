// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Time away: whoever it belongs to asks for it on their own page, and the owner answers in the alerts. An owner who works
// alone answers the own request, and the app records it as decided alone.
import { typedDate } from '../walk/ways.mjs';
import { personCalled } from './people.mjs';
import { enter, openAccount } from './setup.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt } from './stops.mjs';

const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
/** Days as the scenario writes them: "2–15 August", "23 and 24 May", "new dates 16–28 August". */
const DAYS = /^(?:new dates )?(\d{1,2})(?:–| and )(\d{1,2}) ([A-Z][a-z]+)$/;

/** The times away that [line] says, in its order: from the first day to the last, as days, of what [kind], and whether it was [refused]. */
export function leavesOf(line) {
  const parts = line.detail.split(' · ');
  return parts.flatMap((part, i) => {
    const [, from, to, name] = DAYS.exec(part) ?? [], month = MONTHS.indexOf(name) + 1;
    if (!month) return [];
    const day = (one) => [line.date.slice(0, 4), String(month).padStart(2, '0'), one.padStart(2, '0')].join('-');
    return [{ from: day(from), to: day(to), kind: /^Sick/.test(line.detail) ? 'absenceKindSick' : 'absenceKindLeave', refused: !!parts[i + 1]?.startsWith('refused') }];
  });
}

/** Whether [line] asks for time away in a business that has the function; what is over already cannot be asked for. */
export const asksLeave = (_, { line, plan }) => !!plan.functions?.includes('featureMemberAbsencesTitle')
  && leavesOf(line).length > 0 && leavesOf(line).every((one) => one.from >= line.date);

/** The day [date] as the own page writes it: "Sun, 1 Aug 2027". */
const dayWords = (date) => {
  const [weekday, month, day, year] = new Date(date + 'T12:00:00Z').toUTCString().replace(',', '').split(' ').map((_, i, all) => all[[0, 2, 1, 3][i]]);
  return weekday + ', ' + Number(day) + ' ' + month + ' ' + year;
};

/** Opens the page of the own time away of whoever is in the business: it hangs on the own calendar. */
async function openMine(app, t) {
  await app.tap(t('spaceBackToMe'), { nth: 0 });
  await app.idle();
  await app.tap(t('meCalendarTitle'), { exact: true });
  await app.see(t('meCalendarAllBusinesses'));
  await app.idle();
  await app.tap('More', { nth: 0 });
  await app.tap(t('absenceMine'));
  await app.see(t('absenceAsk'));
  await app.idle();
}

/** Where the time [one] stands on the open page of the own time away: the word behind its days, or null where it is not. */
async function standOf(app, one) {
  const begin = 'button: ' + dayWords(one.from) + ' – ' + dayWords(one.to) + ' ';
  for (let i = 0; i < 6; i++) {
    const row = (await app.words()).find((words) => words.startsWith(begin));
    if (row) return row.slice(begin.length).trim();
    await app.sleep(500);
  }
  return null;
}

/** Asks for each time away of [line] through the window of its person, and has the owner of [plan] answer as the scenario does. */
export async function askLeave(context, { line, plan }, { asOwner = ownerOf, asPerson = openAccount, goIn = enter } = {}) {
  const { book, t, file } = context, who = personCalled(file, plan.id, line.party);
  /** The window of the person on the own page, read anew: what somebody else answered comes only with the page. */
  const mine = async (words, act) => {
    const person = await asPerson(context, who);
    if (person.inside !== plan.name) await goIn(person, context, plan.name);
    return person.step(words, async (app) => { await openMine(app, t); return act(app); });
  };
  for (const [i, one] of leavesOf(line).entries()) {
    const id = line.id + '/away ' + (i + 1), answer = t(one.refused ? 'absenceStateDeclined' : 'absenceStateApproved');
    await book.once(id + '/asked', {
      first: true, // never ask for the same days twice
      look: () => mine('looks whether ' + one.from + ' is asked for', async (app) => (await standOf(app, one) ? { from: one.from, to: one.to } : null)),
      act: () => mine('asks for ' + one.from + ' to ' + one.to, async (app) => {
        await app.tap(t('absenceAsk'));
        await app.fill(t('bookPeriodsFrom'), typedDate(one.from));
        await app.press('Tab');
        await app.fill(t('bookPeriodsTo'), typedDate(one.to));
        await app.press('Tab');
        await app.tap(t(one.kind), { exact: true });
        await app.tap(t('absenceSend'));
        await app.see(t('absenceAsked'));
        return { from: one.from, to: one.to };
      }),
    });
    const stands = () => mine('reads the answer for ' + one.from, async (app) => {
      const said = await standOf(app, one);
      if (said === answer) return { answer: one.refused ? 'declined' : 'approved' };
      if (said !== t('absenceStateRequested')) throw new Doubt(line.id + ': the time away from ' + one.from + ' says "' + said + '" and not "' + answer + '"; look by hand');
      return null;
    });
    await book.once(id + '/answered', {
      first: true,
      look: stands,
      act: async () => {
        const owner = await asOwner(context, plan), asked = t('eventMemberAbsenceLine', { person: who.name });
        await owner.step('loads the page again', (app) => app.reload()); // there are no live updates here
        await goIn(owner, context, plan.name);
        await owner.step((one.refused ? 'declines ' : 'accepts ') + one.from + ' of ' + who.name, async (app) => {
          await app.tap(t('titleDashDetail', { first: t('tabEvents'), second: '' }).trim());
          await app.see(t('inboxMessengerDoor'));
          await app.see(asked);
          await app.tap(t(one.refused ? 'eventReject' : 'eventAccept'), { beside: asked });
          if (one.refused) {
            await app.see(t('declineReasonHelp'));
            await app.tap(t('eventReject'), { nth: -1 });
          }
          await app.idle();
          await app.sleep(1000);
        });
        const person = await asPerson(context, who);
        await person.step('loads the page again', (app) => app.reload());
        await goIn(person, context, plan.name);
        return await stands() ?? (() => { throw new Error('the time away from ' + one.from + ' still waits for its answer'); })();
      },
    });
  }
  await book.once(line.id, { look: async () => null, act: async () => ({ leaves: leavesOf(line).length }) });
}
