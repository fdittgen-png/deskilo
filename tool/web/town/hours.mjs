// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours of the people of a business: its owner keeps them on a project, one entry for each line of the scenario, with
// the person who did the work. A project stands in "projects" of the outfit in the plan:
//
//   {"name": "Bakery", "basis": ["Payroll"], "about": "Oven", "customer": "Mill", "starts": "2031-01-01", "ends": "2031-06-30", "rate": "65", "team": ["P002"]}
//
// "basis" says which hours it takes: the first word behind the number of a time entry of the scenario, "T1 · Payroll · Oven",
// and "about", where it stands, a word that has to be in the rest. The owner needs no place in the team;
// without a customer it is work for the business itself.
import { addCustomer, open, typedDate } from '../walk/ways.mjs';
import { personCalled, personIn } from './people.mjs';
import { ownerOf } from './standing.mjs';

/** What [line], a time entry, says: {number, basis, work, minutes}. */
export function hoursOf(line) {
  const [number, basis, ...work] = line.detail.split(' · ');
  return { number, basis, work: work.join(' · '), minutes: Number(line.qty) };
}

/** [minutes] as a person types them: "2:30". */
export const typedLength = (minutes) => Math.floor(minutes / 60) + ':' + String(minutes % 60).padStart(2, '0');

/** The project of [plan] that takes the hours of [line], or undefined. */
export const projectOf = (plan, line) => plan.outfit?.projects?.find((p) =>
  p.basis.includes(hoursOf(line).basis) && (!p.about || line.detail.includes(p.about)));

/**
 * Whether the hours of [line] have a project with a price for the hour, and their person is in its team. The page of the
 * project takes no hours without a price above zero, so work for the business itself has no way through it.
 */
export function recordsHours({ file }, { line, plan }) {
  const project = projectOf(plan, line);
  const who = project && personIn(file, plan.id, line.party)?.id;
  return !!project?.rate && !!who && [plan.owner.id, ...project.team].includes(who);
}

/** Opens the list of the work of the project called [name]. */
async function openWork(app, t, name) {
  await open(app, [t('uxNavSales')], t('projectsMenu'));
  await app.tap(name);
  await app.tap(t('projectsTabWork'));
  await app.idle();
}

/** Makes the projects of the business of [plan] through [person], who owns it, each with its team; who works alone has none. */
export async function startProjects({ book, t }, person, plan) {
  const id = 'setup/' + plan.id;
  if (plan.outfit.projects.some((p) => !p.customer)) {
    await book.once(id + '/own customer', { // a project cannot be without a customer: who works for the house itself, works for this one
      look: async () => { throw new Error('it is not known whether "' + plan.name + '" is a customer of its own; look by hand'); },
      act: () => addCustomer(person, t, { name: plan.name, ...plan.outfit.identity, vatId: undefined }),
    });
  }
  for (const { name, starts, ends, team, customer = plan.name } of plan.outfit.projects) {
    await book.once(id + '/project/' + customer + '/' + name, {
      look: () => person.step('looks whether "' + name + '" is there', async (app) => {
        await open(app, [t('uxNavSales')], t('projectsMenu'));
        return await app.has(name) ? { name } : null;
      }),
      act: () => person.step('makes the project "' + name + '"', async (app) => {
        await open(app, [t('uxNavSales')], t('projectsMenu'));
        await app.tap(t('projectsNew'));
        await app.fill(t('projectsFieldName'), name);
        await app.choose(t('invoicingColCustomer'), customer);
        await app.fill(t('projectsFieldStart'), typedDate(starts));
        await app.fill(t('projectsFieldEnd'), typedDate(ends));
        await app.tap(t('commonSave'));
        await openWork(app, t, name);
        await app.see(t('projectsAddKind', { kind: t('projectsKindTime') }));
        return { name };
      }),
    });
    for (const member of team) {
      const who = plan.members.find((one) => one.id === member);
      await book.once(id + '/project/' + customer + '/' + name + '/' + member, {
        look: () => person.step('looks whether "' + who.name + '" is in the team', async (app) => {
          await open(app, [t('uxNavSales')], t('projectsMenu'));
          await app.tap(name);
          await app.tap(t('projectsTabTeam'));
          await app.idle();
          return (await app.words()).some((words) => words.includes(who.name)) ? {} : null;
        }),
        act: () => person.step('takes "' + who.name + '" into the team', async (app) => {
          await open(app, [t('uxNavSales')], t('projectsMenu'));
          await app.tap(name);
          await app.tap(t('projectsTabTeam'));
          await app.tap(t('projectsAddToTeam'));
          await app.fill(t('projectsFieldRole'), who.name.split(' ')[0]);
          await app.choose(t('invoiceMemberLabel'), who.name, { nth: -1 }); // the choice between member and supplier says the word too
          await app.tap(t('commonSave'));
          await app.see(who.name);
        }),
      });
    }
  }
}

/** Records the hours of [line] for the person who worked them; the number of the scenario stands in the kind of the work. */
export async function recordHours(context, { line, plan }) {
  const { book, t, file } = context;
  const { number, work, minutes } = hoursOf(line);
  const { name, rate } = projectOf(plan, line);
  const who = personCalled(file, plan.id, line.party);
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether ' + number + ' is there', async (app) => {
      await openWork(app, t, name);
      return (await app.words()).some((words) => words.includes(number + ' ')) ? { number } : null;
    }),
    act: () => owner.step('records ' + typedLength(minutes) + ' of ' + who.name + ' (' + number + ')', async (app) => {
      if (!await app.has(t('projectsAddKind', { kind: t('projectsKindTime') }))) await openWork(app, t, name);
      await app.tap(t('projectsAddKind', { kind: t('projectsKindTime') }));
      await app.fill(t('projectsFieldWorkType'), number + ' ' + work);
      await app.fill(t('projectsFieldTime'), typedLength(minutes));
      if (plan.members?.length) await app.choose(t('projectsFieldWorker'), who.name); // who works alone is not asked
      await app.fill(t('projectsFieldSellHourly'), rate);
      await app.tap(t('commonSave'));
      await app.see(number + ' ');
      return { number };
    }),
  });
}
