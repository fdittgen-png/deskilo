// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work of a project beside its hours, each step with the thing of the app that means it: the authorized hours are the
// planned hours of the project, a phase that begins is a milestone with its day and its hours as weight, a piece of work
// that somebody is given is an event with who does it, and what is ready is that event marked as done. What the scenario
// adds up of the hours is read from the entries on the page. Every step is read back after the page was loaded again.
// The project of a line stands in its link: "Barn01" is the project "Barn" of the plan.
import { startOver, typedDate } from '../walk/ways.mjs';
import { wordsThrough } from './before.mjs';
import { openProject, typedLength } from './hours.mjs';
import { personCalled } from './people.mjs';
import { documentNumber, table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Difference } from './stops.mjs';

/** The project of [plan] that the link of [line] names, or undefined. */
export const projectAt = (plan, line) => plan.outfit?.projects?.find((p) => p.name === line.link?.replace(/[0-9]+$/, ''));

/** The time entries of the scenario [file] that the sum of [line] is made of. */
export const summedBy = (file, line) => table(file, 'Time').filter((row) => row.Source === line.id);

/** The project whose hours [line] sums up: that of its link, else the one that takes the kind of hours its entries have; or undefined. */
export const projectSummed = (file, plan, line) => projectAt(plan, line)
  ?? plan.outfit?.projects?.find((p) => summedBy(file, line).some((row) => p.basis?.includes(row.Basis)));

/** Whether [line] sums up hours that a project of the plan holds. */
export const sumsHours = ({ file }, { line, plan }) => summedBy(file, line).length > 0 && !!projectSummed(file, plan, line);

/** Whether the plan has a project for each hour that the person of [line] has in the month of its sheet. */
export function sheetsHours({ file }, { line, plan }) {
  const rows = table(file, 'Time').filter((row) => row.Space === line.business && row.Person === line.party && row.Date.slice(0, 7) === line.date.slice(0, 7));
  return rows.length > 0 && rows.every((row) => plan.outfit?.projects?.some((p) => p.basis?.includes(row.Basis)));
}

/** Whether [line] belongs to a project of the plan. */
export const ofProject = (_, { line, plan }) => !!projectAt(plan, line);

/** Whether [line] gives a piece of work of a project to one person: an event has no place for a second one. */
export const givesToOne = (_, the) => ofProject(_, the) && !the.line.party.includes(' + ');

/** The number of the piece of work that [line] is about: "Barn01-02". */
export const pieceOf = (line) => line.detail.split(' · ')[0];

/** What the event of the assignment [line] is called: its number and what is to be made, without the piece before it. */
const eventName = (line) => line.detail.split(' · after ')[0];

/** [words] with each narrow or fixed space of the page as a plain one. */
const plain = (words) => words.replace(/\s/g, ' ');

/** The day of "4 Jan 2031", as "2031-01-04". */
const isoOf = (day) => new Date(Date.parse(day + ' UTC')).toISOString().slice(0, 10);

/** "4 Jan 2031", as the page writes the day [iso]. */
export const saidDay = (iso) => new Date(iso + 'T00:00:00Z').toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });

/**
 * The times and events among [words] of the work of a project: [{kind, label, day, minutes, rest}], where the rest is
 * what the row says behind its day: the length, the price, who does it, the day it was done and its state.
 */
export function workIn(words) {
  return words.flatMap((one) => {
    const row = /^group: (\S+) · (.+?) (\d{1,2} \p{L}{3,4} \d{4}) · (.*)$/u.exec(plain(one));
    if (!row) return [];
    const [, kind, label, day, rest] = row;
    // the first part that is nothing but a length, perhaps with its price or its state behind it
    const long = rest.split(' · ').map((part) => /^(?:(\d+) h)?(?: ?(\d+) min)?(?= |$)/.exec(part)).find((found) => found?.[0]);
    return [{ kind, label, day: isoOf(day), minutes: Number(long?.[1] ?? 0) * 60 + Number(long?.[2] ?? 0), rest }];
  });
}

/**
 * Opens the work of the project of [line] and answers the rows of the piece of work [line] is about. Only the events are
 * shown for it: the times of a month would hide it far below. The filter stands above the list, behind its button.
 */
const findEvents = ({ t, windows }, owner, { line, plan }) => owner.step('looks for "' + pieceOf(line) + '"', async (app) => {
  await openProject(app, t, projectAt(plan, line).name, 'projectsTabWork');
  const rows = (words) => workIn(words).filter((one) => one.kind === t('projectsKindEvent') && one.label.startsWith(pieceOf(line) + ' '));
  const scroll = (by) => windows.scroll(owner.who, by);
  await scroll(-100000);
  if (!(await app.words()).includes('button: ' + t('projectWorkFilters', { count: 1 }))) { // it may be set from the look before
    await app.tap(t('projectWorkFilters', { count: 0 }), { exact: true, nth: -1 });
    await app.choose(t('myReservationsColumnKind'), t('projectsKindEvent'));
    await app.tap(t('commonClose'), { exact: true, nth: -1 });
    await app.idle();
  }
  return rows(await wordsThrough(app, scroll, (words) => rows(words).length > 0));
});

/** Who is named on the page as the one who does the work of [line]; a business of one person names nobody. */
const nameOn = (file, plan, line) => (plan.members?.length ? personCalled(file, plan.id, line.party).name : '');

/** What is not as [line] says on [rows], the event of an assignment: its day, its length, or who does it; there is one. */
function assignedWrong(file, { line, plan }, [row, ...more]) {
  if (!row) return ['the project does not show "' + pieceOf(line) + '"'];
  if (more.length) return ['the project shows "' + pieceOf(line) + '" ' + (more.length + 1) + ' times'];
  const wrong = [], minutes = Number(line.qty) * 60, who = nameOn(file, plan, line);
  if (row.label !== eventName(line)) wrong.push('is called "' + row.label + '"');
  if (row.day !== line.date) wrong.push('stands on ' + row.day + ', not on ' + line.date);
  if (row.minutes !== minutes) wrong.push('takes ' + row.minutes + ' minutes, not ' + minutes);
  if (!row.rest.includes(who)) wrong.push('does not name ' + who);
  return wrong;
}

/** Gives the piece of work of [line] to its person: an event of the project with its day, its planned hours and who does it. */
export async function assign(context, { line, plan }, { asOwner = ownerOf, again = startOver } = {}) {
  const { book, t, file, windows } = context, the = { line, plan }, owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => {
      const rows = await findEvents(context, owner, the);
      return assignedWrong(file, the, rows).length ? null : { event: rows[0].label };
    },
    act: async () => {
      await owner.step('gives "' + eventName(line) + '" to ' + line.party, async (app) => {
        await openProject(app, t, projectAt(plan, line).name, 'projectsTabWork');
        await windows.scroll(owner.who, -100000); // the buttons stand at the top
        await app.tap(t('projectsAddKind', { kind: t('projectsKindEvent') }));
        await app.fill(t('projectsFieldName'), eventName(line));
        if (plan.members?.length) await app.choose(t('projectsFieldWorker'), nameOn(file, plan, line));
        await app.fill(t('sessionHoursExceptionDate'), typedDate(line.date));
        await app.fill(t('projectsFieldTime'), typedLength(Number(line.qty) * 60));
        await app.tap(t('commonSave'));
        await app.idle();
      });
      await again(owner, t);
      const wrong = assignedWrong(file, the, await findEvents(context, owner, the));
      if (wrong.length) throw new Error(line.id + ': ' + wrong.join('; '));
      return { event: eventName(line) };
    },
  });
}

/** Marks the piece of work of [line] as done: what was to be made is ready. The page has to say the day of the line. */
export async function finish(context, { line, plan }, { asOwner = ownerOf, again = startOver } = {}) {
  const { book, t } = context, the = { line, plan }, owner = await asOwner(context, plan);
  /** The day on which [row] says that the piece was done, or undefined. */
  const doneOn = (row) => {
    const said = /done on (\d{1,2} \p{L}{3,4} \d{4})/u.exec(row?.rest ?? '')?.[1];
    return said && isoOf(said);
  };
  await book.once(line.id, {
    look: async () => { const day = doneOn((await findEvents(context, owner, the))[0]); return day === line.date ? { day } : null; },
    act: async () => {
      const [row] = await findEvents(context, owner, the);
      if (!row || doneOn(row)) throw new Error(line.id + ': "' + pieceOf(line) + '" ' + (row ? 'was done on ' + doneOn(row) : 'is not on the page of the project'));
      await owner.step('marks "' + pieceOf(line) + '" as done', async (app) => {
        await app.tap(t('boardPlanDone'), { beside: t('projectsKindEvent') + ' · ' + pieceOf(line) + ' ' });
        await app.idle();
      });
      await again(owner, t);
      const day = doneOn((await findEvents(context, owner, the))[0]);
      if (day !== line.date) throw new Error(line.id + ': "' + pieceOf(line) + '" ' + (day ? 'was done on ' + day + ', not on ' + line.date : 'is not marked as done'));
      return { day };
    },
  });
}

/** Writes the authorized hours of [line] into the project, as its planned hours. */
export async function planHours(context, { line, plan }, { asOwner = ownerOf, again = startOver } = {}) {
  const { book, t } = context, owner = await asOwner(context, plan), { name } = projectAt(plan, line);
  const said = t('projectsOfPlanned', { planned: line.qty + ' h' });
  /** Whether the page of the project says the hours. */
  const stands = () => owner.step('reads the planned hours of "' + name + '"', async (app) => {
    await openProject(app, t, name, 'stockItemSectionOverview');
    return (await app.words()).some((one) => plain(one).includes(said));
  });
  await book.once(line.id, {
    look: async () => (await stands() ? { hours: line.qty } : null),
    act: async () => {
      await owner.step('plans ' + line.qty + ' hours for "' + name + '"', async (app) => {
        await openProject(app, t, name, 'stockItemSectionOverview');
        await app.tap(t('projectsEditProject'));
        await app.fill(t('projectsFieldHours'), String(line.qty));
        await app.tap(t('commonSave'));
        await app.idle();
      });
      await again(owner, t);
      if (!await stands()) throw new Error(line.id + ': "' + name + '" does not say "' + said + '"');
      return { hours: line.qty };
    },
  });
}

/** Opens the milestones of the project called [name] and answers their words, in one line of text. */
const milestonesOf = ({ t }, owner, name) => owner.step('reads the milestones of "' + name + '"', async (app) => {
  await openProject(app, t, name, 'projectMilestonesTab');
  await app.sleep(1500); // the milestones come after the page
  return plain((await app.words()).join(' | '));
});

/** Begins the phase of [line]: a milestone with its name, the day it is due, and its hours as weight, which the customer accepts. */
export async function beginPhase(context, { line, plan }, { asOwner = ownerOf, again = startOver } = {}) {
  const { book, t } = context, owner = await asOwner(context, plan), { name } = projectAt(plan, line);
  const phase = pieceOf(line), due = /due ([0-9-]{10})/.exec(line.detail)[1];
  /** Whether the page shows the phase with its day. */
  const stands = async () => { const said = await milestonesOf(context, owner, name); return said.includes(phase) && said.includes(saidDay(due)); };
  await book.once(line.id, {
    look: async () => (await stands() ? { phase, due } : null),
    act: async () => {
      await milestonesOf(context, owner, name);
      await owner.step('begins "' + phase + '" of "' + name + '"', async (app) => {
        await app.tap(t(await app.has(t('projectMilestoneAddFirst')) ? 'projectMilestoneAddFirst' : 'projectMilestoneAdd'));
        await app.fill(t('projectMilestoneFieldTitle'), phase);
        await app.fill(t('projectMilestoneFieldDue'), typedDate(due));
        await app.fill(t('repartitionWizardWeight'), String(line.qty));
        await app.set(t('projectMilestoneAccepts'), true);
        await app.tap(t('commonSave'));
        await app.idle();
      });
      await again(owner, t);
      if (!await stands()) throw new Error(line.id + ': "' + name + '" does not show "' + phase + '" due on ' + due);
      return { phase, due };
    },
  });
}

/** The line of the scenario [file] that began the phase which the customer of [line] accepts, or undefined. */
export const phaseOf = (file, { line, plan }) => table(file, 'Calendar')
  .filter((row) => row.Action === 'Kickoff' && row.Space === plan.id && row.Link === line.link && row.Date <= line.date).at(-1);

/** Marks the phase of [line] as achieved, and records that its customer accepted it, both on the day of the line. */
export async function acceptPhase(context, { line, plan }, { asOwner = ownerOf, again = startOver } = {}) {
  const { book, t, file } = context, owner = await asOwner(context, plan), { name } = projectAt(plan, line);
  const phase = phaseOf(file, { line, plan }).Detail.split(' · ')[0], said = saidDay(line.date) + ' · ' + line.party;
  /** Whether the page says that the customer accepted on the day of the line. */
  const stands = async () => (await milestonesOf(context, owner, name)).includes(said);
  /** Taps what is next to do with the milestone, by the key of its words, and saves its form with [fields]. */
  const reach = (key, fields) => owner.step(t(key) + ' "' + phase + '"', async (app) => {
    if (!await app.has(t(key))) return; // a run that was stopped has taken this part already
    await app.tap(t(key));
    for (const [label, value] of fields) await app.fill(t(label), value);
    await app.tap(t('commonSave'));
    await app.idle();
  });
  await book.once(line.id, {
    look: async () => (await stands() ? { phase } : null),
    act: async () => {
      await milestonesOf(context, owner, name);
      await reach('projectMilestoneAchieve', [['projectMilestoneAchievedOn', typedDate(line.date)]]);
      await reach('projectMilestoneAccept', [['projectMilestoneAcceptedOn', typedDate(line.date)], ['projectMilestoneAcceptedBy', line.party]]);
      await again(owner, t);
      if (!await stands()) throw new Error(line.id + ': "' + phase + '" of "' + name + '" does not say "' + said + '"');
      return { phase };
    },
  });
}

/**
 * [times] without the second of two entries of the same hours: it was taken off the invoices when it was found, and the
 * page keeps it with the words [off] (hoursOnce in hours.mjs).
 */
export const onceEach = (times, off) => times.filter((one) => !one.rest.endsWith(off)
  || !times.some((other) => other !== one && other.label === one.label && other.day === one.day && !other.rest.endsWith(off)));

/**
 * The times of the project called [name] from the day [since] on, kept for the next sum. The page has the newest day first, so it is
 * read from the top until an older day comes: after some months the whole of it takes minutes.
 */
async function timesOf(context, owner, plan, name, since) {
  const kept = (context.times ??= new Map()), key = plan.id + '/' + name, { t } = context;
  if (!kept.has(key) || kept.get(key).since > since) {
    kept.set(key, { since, times: await owner.step('reads the hours of "' + name + '"', async (app) => {
      await openProject(app, t, name, 'projectsTabWork');
      const scroll = (by) => context.windows.scroll(owner.who, by);
      await scroll(-100000);
      const older = (words) => workIn(words).some((one) => one.day < since);
      return onceEach(workIn(await wordsThrough(app, scroll, older)).filter((one) => one.kind === t('projectsKindTime') && one.day >= since), t('projectsNotBillable'));
    }) });
  }
  return kept.get(key).times;
}

/**
 * Whether [holds] says yes to the hours of the project called [name] from the day [since] on. Hours may have been recorded since the page was read for another sum, so
 * what does not hold is read once more from the page before anybody calls it a difference.
 */
async function holdsOn(context, owner, plan, name, since, holds) {
  const kept = context.times?.has(plan.id + '/' + name);
  if (holds(await timesOf(context, owner, plan, name, since))) return true;
  context.times.delete(plan.id + '/' + name);
  return kept ? holds(await timesOf(context, owner, plan, name, since)) : false;
}

/** Compares the sum of [line] with its entries on the page of the project: each stands there once, on its day, with its person. */
export async function compareSum(context, { line, plan }, { asOwner = ownerOf } = {}) {
  const { book, file } = context, owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => null, // it only reads
    act: async () => {
      const who = nameOn(file, plan, line), due = Number(line.qty) * 60;
      let found, minutes;
      const holds = await holdsOn(context, owner, plan, projectSummed(file, plan, line).name, line.date, (times) => {
        found = summedBy(file, line).map(({ Entry }) => times.filter((one) => one.label.startsWith(Entry + ' ') && one.day === line.date && one.rest.includes(who)));
        minutes = found.flat().reduce((sum, one) => sum + one.minutes, 0);
        return found.every((rows) => rows.length === 1) && minutes === due;
      });
      if (!holds) {
        throw new Difference(line.id + ': the page has ' + minutes + ' minutes in ' + found.flat().length + ' entries, the scenario ' + due + ' in ' + found.length);
      }
      return { compared: { minutes } };
    },
  });
}

/** Compares the minutes of [line] with those of its person in that month, on all projects of the business. */
export async function compareSheet(context, { line, plan }, { asOwner = ownerOf } = {}) {
  const { book, file } = context, owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => null, // it only reads
    act: async () => {
      const who = nameOn(file, plan, line);
      let minutes = 0;
      /** The minutes of the person in that month on all projects, from what was read of each. */
      const sum = async () => {
        minutes = 0;
        for (const { name } of plan.outfit.projects) {
          for (const one of await timesOf(context, owner, plan, name, line.date.slice(0, 7) + '-01')) if (one.day.slice(0, 7) === line.date.slice(0, 7) && one.rest.includes(who)) minutes += one.minutes;
        }
      };
      await sum();
      if (minutes !== Number(line.qty)) { // hours recorded since the pages were read for another sum: read them all anew
        context.times.clear();
        await sum();
      }
      if (minutes !== Number(line.qty)) throw new Difference(line.id + ': the projects have ' + minutes + ' minutes of ' + line.party + ', the scenario ' + line.qty);
      return { compared: { minutes } };
    },
  });
}

/**
 * The minutes another business worked on what [doc] bills and invoices to this one: they stand on its bill and in no
 * hours of the project here.
 */
const fromOutside = (file, line, doc) => table(file, 'Documents')
  .filter((one) => one.Buyer === line.business && one.Link && one.Link === doc.Link)
  .reduce((sum, one) => sum + Number(/ · outside invoice · (\d+) h$/.exec(one.Description)?.[1] ?? 0) * 60, 0);

/** The hours that the document of [line] bills for the project of its link and that were worked here, in minutes, or undefined. */
const billedIn = (file, line) => {
  const number = documentNumber(line.detail), doc = table(file, 'Documents').find((one) => one.ID === number);
  const hours = / · (\d+) h × /.exec(doc?.Description ?? '')?.[1];
  return hours && Number(hours) * 60 - fromOutside(file, line, doc);
};

/** Whether [line] looks before a bill whether its hours are there. */
export const reviewsBilling = ({ file }, { line, plan }) => !!projectAt(plan, line) && !!billedIn(file, line);

/** Compares the hours that are to be billed with those of the month on the page of the project: those of the months before are billed already. */
export async function reviewBilling(context, { line, plan }, { asOwner = ownerOf } = {}) {
  const { book, file } = context, owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => null, // it only reads
    act: async () => {
      const who = nameOn(file, plan, line), due = billedIn(file, line), month = line.date.slice(0, 7);
      let minutes;
      const holds = await holdsOn(context, owner, plan, projectAt(plan, line).name, month + '-01', (times) => {
        minutes = times.filter((one) => one.day.startsWith(month) && one.rest.includes(who)).reduce((sum, one) => sum + one.minutes, 0);
        return minutes === due;
      });
      if (!holds) throw new Difference(line.id + ': the project has ' + minutes + ' minutes in ' + month + ', the bill ' + due);
      return { compared: { minutes } };
    },
  });
}

// what only reads needs no day of its own: the entries say theirs
compareSum.anyDay = compareSheet.anyDay = reviewBilling.anyDay = true;
