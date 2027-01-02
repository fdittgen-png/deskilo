// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours of the people of a business: its owner keeps them on a project, one entry for each line of the scenario, with
// the person who did the work. A project stands in "projects" of the outfit in the plan:
//
//   {"name": "Bakery", "basis": ["Payroll"], "about": "Oven", "customer": "Mill", "starts": "2031-01-01", "ends": "2031-06-30", "rate": "65", "team": ["P002"]}
//
// "basis" says which hours it takes: the first word behind the number of a time entry of the scenario, "T1 · Payroll · Oven",
// and "about", where it stands, a word that has to be in the rest. The owner needs no place in the team;
// without a customer it is work for the business itself, and without a "rate" its hours are written down as not billable.
import { addCustomer, open, typedDate } from '../walk/ways.mjs';
import { wordsThrough } from './before.mjs';
import { soon } from './classes.mjs';
import { missed } from './corrections.mjs';
import { personCalled, personIn } from './people.mjs';
import { standsOn } from './moments.mjs';
import { workIn } from './projects.mjs';
import { vatInPrice } from './prices.mjs';
import { ownerOf } from './standing.mjs';
import { Doubt } from './stops.mjs';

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

/** Whether the hours of [line] have a project, and their person is in its team. */
export function recordsHours({ file }, { line, plan }) {
  const project = projectOf(plan, line);
  const who = project && personIn(file, plan.id, line.party)?.id;
  return !!project && !!who && [plan.owner.id, ...project.team].includes(who);
}

/** Opens the project called [name] on the tab with the key [tab]. */
export async function openProject(app, t, name, tab) {
  await open(app, [t('uxNavSales')], t('projectsMenu'));
  await app.tap(name);
  await app.tap(t(tab));
  await app.idle();
}

/** Opens the list of the work of the project called [name]. */
const openWork = (app, t, name) => openProject(app, t, name, 'projectsTabWork');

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
      const who = plan.members.find((one) => one.id === member) ?? plan.known.get(member); // who joined on a day of the scenario is no member of the setup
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

/**
 * Whether the work of the project called [name] shows what [there] looks for among the entries of [date]. The page holds
 * only the entries in view, the newest day first and those of one day in no order, so it is read downwards until an older
 * day comes. Right after it was opened the page may still have the entries of a moment ago: what is not there is looked
 * for [times] times from the top before anybody says so, for an hour that is thought missing is entered twice.
 */
async function showsWork(app, t, name, scroll, { there, date, times }) {
  const read = (words) => there(words) || workIn(words).some((one) => one.day < date);
  await openWork(app, t, name);
  for (let i = 0; i < times; i++) {
    if (i) {
      await app.idle();
      await app.sleep(1500);
    }
    await scroll(-100000);
    if (there(await wordsThrough(app, scroll, read))) return true;
  }
  return false;
}

/** Whether [words] have the entry [number]. */
const hasEntry = (number) => (words) => words.some((one) => one.includes(number + ' '));

/**
 * Records the hours of [line] for the person who worked them; the number of the scenario stands in the kind of the work.
 * Those of a project without a rate are not billable: the app asks for no price then.
 */
export async function recordHours(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file, windows } = context;
  const { number, work, minutes } = hoursOf(line);
  const { name, rate } = projectOf(plan, line);
  const who = personCalled(file, plan.id, line.party);
  const owner = await asOwner(context, plan);
  const there = hasEntry(number), scroll = (by) => windows.scroll(owner.who, by);
  await book.once(line.id, {
    look: () => owner.step('looks whether ' + number + ' is there', async (app) => (await showsWork(app, t, name, scroll, { there, date: line.date, times: 3 }) ? { number } : null)),
    act: () => owner.step('records ' + typedLength(minutes) + ' of ' + who.name + ' (' + number + ')', async (app) => {
      // the button is the same on every project: without its name the hours would go to the one that was open before
      if (!(await app.words()).includes(name) || !await app.has(t('projectsAddKind', { kind: t('projectsKindTime') }))) await openWork(app, t, name);
      // the buttons stand at the top, and the list where it was read last; a long one that is still being put anew keeps its place
      const add = t('projectsAddKind', { kind: t('projectsKindTime') });
      for (let i = 0; i < 6; i++) {
        await scroll(-100000);
        if (await app.has(add)) break;
        await app.sleep(800);
      }
      await app.tap(add);
      await app.fill(t('projectsFieldWorkType'), number + ' ' + work);
      await app.fill(t('sessionHoursExceptionDate'), typedDate(line.date)); // hours that were missed are recorded later
      await app.fill(t('projectsFieldTime'), typedLength(minutes));
      if (plan.members?.length) await app.choose(t('projectsFieldWorker'), who.name); // who works alone is not asked
      if (rate && vatInPrice(plan)) { // the switch gives the field its other name
        await app.set(t('standaloneInvoiceLineGross'), true);
        await app.fill(t('projectsFieldSellHourlyGross'), rate);
      } else if (rate) await app.fill(t('projectsFieldSellHourly'), rate);
      else await app.set(t('projectsNotBillable'), true);
      await app.tap(t('commonSave'));
      await app.idle();
      // the page after the saving names the project the hours went to; another one is not to be found out weeks later
      await scroll(-100000);
      if (!await soon(app, (words) => words.includes(name))) throw new Doubt(line.id + ': after ' + number + ' was saved the page is not the project "' + name + '"; look by hand where it went');
      if (!there(await app.words()) && !await showsWork(app, t, name, scroll, { there, date: line.date, times: 6 })) throw new Error('the project "' + name + '" does not show ' + number);
      return { number };
    }),
  });
}

/** Whether [line] is a day the business of [plan] has behind it, and its hours are not in the [book]: what had no way on its day. */
export const notYet = (book, line, plan) => book.of(line.id)?.state !== 'done' && line.date <= (standsOn(book, plan.id) ?? '');

/** Records those of [lines] that failed on their day, or all that [which] names, each for its own day. Answers a row of words for each. */
export async function hoursMissed(context, plan, lines, asOwner = ownerOf, which = missed) {
  const { book, file } = context, rows = [];
  for (const line of lines.filter((one) => one.kind === 'Time entry' && which(book, one, plan) && recordsHours({ file }, { line: one, plan }))) {
    await recordHours(context, { line, plan }, asOwner);
    rows.push(line.id + ' ' + hoursOf(line).number + ' of ' + line.date + ' recorded later');
  }
  return rows;
}

/** The minutes that [words] of the work of a project give as billable: "Billable hours 33 h 30 min". */
export function billableIn(words) {
  const said = words.map((one) => /^Billable hours(?: (\d+) h)?(?: (\d+) min)?$/.exec(one)).find((one) => one?.[1] || one?.[2]);
  if (!said) throw new Error('the project does not say its billable hours');
  return Number(said[1] ?? 0) * 60 + Number(said[2] ?? 0);
}

/**
 * Takes one of two entries of the same hours off every invoice, for each of [lines] that an earlier run recorded again
 * because it did not see the first below the edge of the window. An entry is only taken for twice there when the project
 * has more billable hours than the book. Nothing is removed: the page keeps the entry as not billable. Answers a row of words for each.
 */
export async function hoursOnce(context, plan, lines, asOwner = ownerOf) {
  const { book, t, windows } = context, rows = [];
  const known = lines.filter((line) => line.kind === 'Time entry' && book.of(line.id)?.state === 'done');
  const again = known.filter((line) => { const { reason, found } = book.of(line.id); return /does not (say|show)/.test(reason ?? '') && !found; });
  for (const line of again) {
    const { number, minutes } = hoursOf(line), project = projectOf(plan, line), key = 'corrected/' + plan.id + '/' + line.id;
    if (book.of(key)?.state === 'done') continue;
    const owner = await asOwner(context, plan), scroll = (by) => windows.scroll(owner.who, by);
    const due = known.filter((one) => projectOf(plan, one) === project).reduce((sum, one) => sum + hoursOf(one).minutes, 0);
    /** How many minutes the page has more than the book. */
    const over = async (app) => { await openWork(app, t, project.name); await scroll(-100000); return billableIn(await app.words()) - due; };
    const left = again.filter((one) => projectOf(plan, one) === project && book.of('corrected/' + plan.id + '/' + one.id)?.state !== 'done')
      .reduce((sum, one) => sum + hoursOf(one).minutes, 0);
    await book.once(key, {
      look: () => owner.step('looks whether ' + number + ' counts once', async (app) => (await over(app) === left - minutes ? { number, twice: true } : null)),
      act: () => owner.step('takes the second ' + number + ' off the invoices', async (app) => {
        const more = await over(app);
        if (more !== left) throw new Doubt(line.id + ': "' + project.name + '" has ' + more + ' minutes more than the book, not ' + left + '; look by hand');
        const beside = t('projectsKindTime') + ' · ' + number + ' ', button = t('projectsNotBillable');
        // while the entry is out of view, the driver takes the whole list for its row and the button of another entry for its own
        const shown = async () => (await app.words()).some((one) => one.startsWith('group: ' + beside));
        for (let i = 0; i < 80 && !await shown(); i++) await scroll(200);
        if (!await shown()) throw new Error('"' + project.name + '" does not show ' + number);
        await scroll(150); // its buttons stand at its lower edge
        await app.tap(button, { beside });
        await app.idle();
        if (await over(app) !== left - minutes) throw new Error('"' + project.name + '" still counts ' + number + ' twice');
        return { number, twice: true };
      }),
    });
    rows.push(line.id + ' ' + number + ' was recorded twice, one of them is not billable now');
  }
  return rows;
}
