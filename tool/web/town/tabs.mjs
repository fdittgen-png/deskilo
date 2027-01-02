// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What members take now and pay with their month: a drink from the fridge, a cake. The owner puts it on the month of the
// member as a service and accepts it; the app takes it from the stock by itself, so that line of the scenario is a figure.
import { personCalled } from './people.mjs';
import { manageMember } from './passes.mjs';
import { ownerOf } from './standing.mjs';
import { euros } from './trade.mjs';

/** Whether [tab] and [stock] are one thing taken: the same person at the same minute. */
const together = (tab, stock) => tab.kind === 'Tab' && stock.kind === 'Stock' && stock.detail === 'Issue'
  && tab.link === stock.link && tab.start === stock.start;

/** The thing that the tab of [line] takes from the stock, by the line of [all] that says so, or undefined. */
export const takenOn = (all, line) => all?.find((l) => together(line, l))?.party;

/** Whether [line] is a tab for a thing that the plan sells. */
export const putsOnTab = (_, { line, plan, all }) => !!plan.outfit?.items?.some(({ name }) => name === takenOn(all, line));

/** Whether [line] is what a tab takes from the stock. */
export const takenByTab = (_, { line, plan, all }) => {
  const tab = all?.find((l) => together(l, line));
  return !!tab && putsOnTab(_, { line: tab, plan, all });
};

/** Puts [times] × [service] on the month of the member called [name] and accepts it; the button has to say [cents], where given. */
export async function chargeService(app, t, { name, service, times = 1, cents }) {
  await manageMember(app, t, name);
  await app.tap(t('memberPageAddService'));
  await app.choose('Service', service);
  for (let i = 1; i < times; i++) await app.tap(t('a11yIncrease'));
  await app.tap(t('consumptionAddFor', { price: cents === undefined ? '' : euros(cents) }).trim());
  await app.see(t('consumptionRecorded'));
  await app.tap(t('tabEvents'));
  await app.tap(t('eventAccept'), { nth: 0 });
  await app.idle();
}

/** Puts the thing of [line] on the month of its member, for the amount that the line says. */
export async function putOnTab(context, { line, plan, all }) {
  const { book, t, file } = context;
  const who = personCalled(file, plan.id, line.party), service = takenOn(all, line);
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: async () => { throw new Error(line.id + ': it is not known whether this is on the month; look by hand'); },
    act: () => owner.step('puts "' + service + '" on the month of "' + who.name + '"', async (app) => {
      await chargeService(app, t, { name: who.name, service, cents: Math.round(Number(line.qty) * 100) });
      return { service };
    }),
  });
}
