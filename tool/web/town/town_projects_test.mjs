// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work of a project: a step is done when the page says so after it was loaded again, a stopped run finds what it
// did, and the sums of the hours are read from the entries. The page is a stand-in that keeps what is saved.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { needsOf } from './needs.mjs';
import { acceptPhase, assign, beginPhase, compareSheet, compareSum, finish, onceEach, planHours, reviewBilling, sheetsHours, sumsHours, workIn } from './projects.mjs';
import { Difference, stopIn } from './stops.mjs';

const CALENDAR = ['ID', 'Date', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'];
const file = {
  People: [['ID', 'Name'], [['P4', 'Ada Low'], ['P5', 'Bo High']]],
  Roles: [['Space', 'Person', 'Role'], [['AT', 'Ada Low', 'Owner'], ['AT', 'Bo High', 'Member']]],
  Time: [['Date', 'Space', 'Person', 'Minutes', 'Source', 'Entry'], [['2031-01-06', 'AT', 'Ada', 30, 'S1', 'T1'], ['2031-01-06', 'AT', 'Ada', 150, 'S1', 'T2']]],
  Calendar: [CALENDAR, [
    ['K1', '2031-01-06', 'AT', 'Kickoff', 'Ada', 'survey · customer Mill · due 2031-01-31', 'Barn01', 117],
    ['A1', '2031-01-06', 'AT', 'Assign', 'Ada', 'Barn01-01 · walls · draft · after Kickoff', 'Barn01', 6],
    ['A2', '2031-01-07', 'AT', 'Assign', 'Ada', 'Barn01-02 · walls · check · after Barn01-01', 'Barn01', 6],
    ['H1', '2031-01-06', 'AT', 'Time entry', 'Ada', 'T1 · Billable · Brief', 'Barn01', 30],
    ['H2', '2031-01-06', 'AT', 'Time entry', 'Ada', 'T2 · Billable · Walls', 'Barn01', 150],
  ]],
};
const plan = { id: 'AT', owner: { id: 'P4', name: 'Ada Low' }, members: [{ id: 'P5', name: 'Bo High' }], outfit: { projects: [{ name: 'Barn', basis: ['Billable'], customer: 'Mill', team: ['P5'] }] } };
const line = (id, kind, detail, more = {}) => ({ id, kind, business: 'AT', date: '2031-01-06', party: 'Ada', detail, link: 'Barn01', qty: 6, ...more });
const piece = line('A1', 'Assign', 'Barn01-01 · walls · draft · after Kickoff');
const ready = line('D1', 'Deliverable', 'Barn01-01 · walls · draft · revision ready', { qty: 0 });

/** The page of the project "Barn" on [today] with the rows [work]; [loses] is a page that saves nothing and says nothing of it. */
function barn({ work = [], loses = false, today = '6 Jan 2031' } = {}) {
  const known = new Map(), taps = [], phases = [], page = { hours: 'no planned hours' };
  let typed = {}, form, loaded = 0;
  const book = {
    entries: known, of: (id) => known.get(id), write: (id, entry) => known.set(id, { ...known.get(id), ...entry }),
    async once(id, { act, look }) {
      if (this.of(id)?.state === 'done') return this.of(id).gave;
      const found = this.of(id) ? await look() : null, gave = found ?? await act();
      this.write(id, { state: 'done', gave, ...(found ? { found: true } : {}) });
      return gave;
    },
  };
  /** What a tap on "Save" does with the form that is open. */
  const save = () => {
    if (loses) return;
    if (form === 'event') work.push('group: projectsKindEvent · ' + typed.projectsFieldName + ' ' + today + ' · ' + typed.projectsFieldTime.replace(':00', '') + ' h · ' + typed.projectsFieldWorker + ' Planned');
    if (form === 'project') page.hours = 'of ' + typed.projectsFieldHours + ' h planned';
    if (form === 'phase') phases.push(typed.projectMilestoneFieldTitle, '31 Jan 2031 · 100% of the project');
    if (form === 'achieved') phases.push('projectMilestoneAccept');
    if (form === 'accepted') phases.push('31 Jan 2031 · ' + typed.projectMilestoneAcceptedBy);
  };
  const FORMS = { projectsAddKind: 'event', projectsEditProject: 'project', projectMilestoneAddFirst: 'phase', projectMilestoneAchieve: 'achieved', projectMilestoneAccept: 'accepted' };
  const app = {
    tap: async (words, { beside } = {}) => {
      taps.push(words);
      if (FORMS[words]) [form, typed] = [FORMS[words], {}];
      if (words === 'commonSave') save();
      if (words === 'boardPlanDone' && !loses) {
        const at = work.findIndex((one) => one.includes(beside));
        work[at] = work[at].replace(' Planned', ' · done on ' + today + ' Done');
      }
    },
    has: async (words) => words !== 'projectMilestoneAdd', set: async () => {}, fill: async (label, value) => { typed[label] = value; },
    choose: async (label, value) => { typed[label] = value; }, idle: async () => {}, sleep: async () => {}, press: async () => {}, see: async () => {},
    words: async () => ['Barn', page.hours, ...phases, ...work],
  };
  const owner = { who: 'P4', step: (_, act) => act(app) };
  const t = (key, values) => (key === 'projectsOfPlanned' ? 'of ' + values.planned + ' planned' : key);
  return { taps, work, book, context: { book, t, file, windows: { scroll: async () => {} } }, ways: { asOwner: async () => owner, again: async () => { loaded++; } }, loads: () => loaded };
}

test('private hours are summed up on the project that takes their kind, also where the link names no project', async () => {
  const rows = [['2031-01-06', 'AT', 'Bo', 180, 'S2', 'T3', 'Private']];
  const own = { ...file, Time: [['Date', 'Space', 'Person', 'Minutes', 'Source', 'Entry', 'Basis'], rows], Calendar: [CALENDAR, [['H3', '2031-01-06', 'AT', 'Time entry', 'Bo', 'T3 · Private · North', 'Bo01', 180]]] };
  const house = { ...plan, outfit: { projects: [{ name: 'Barn', basis: ['Private'], team: ['P5'] }] } };
  const sum = line('S2', 'Private time summary', 'North · remote', { party: 'Bo', link: 'Bo01', qty: 3 });
  const sheet = line('S9', 'Timesheet', 'Approved minutes · Private', { party: 'Bo', link: 'AT01', qty: 180, date: '2031-01-31' });
  assert.ok(sumsHours({ file: own }, { line: sum, plan: house }) && sheetsHours({ file: own }, { line: sheet, plan: house }));
  assert.equal(wayOf({ file: own }, { line: sum, plan: house }), compareSum);
  assert.equal(wayOf({ file: own }, { line: sheet, plan }), null, 'the plan has no project for private hours');
  assert.deepEqual(needsOf({ file: own, book: { of: () => undefined } }, { line: sum, plan: house, all: [] }), ['H3']);
  const { context, ways } = barn({ work: ['group: projectsKindTime · T3 North 6 Jan 2031 · 3 h · Bo High projectsNotBillable'] });
  await compareSum({ ...context, file: own }, { line: sum, plan: house }, ways);
  await compareSheet({ ...context, file: own }, { line: sheet, plan: house }, ways);
  assert.deepEqual([context.book.of('S2').gave, context.book.of('S9').gave], [{ compared: { minutes: 180 } }, { compared: { minutes: 180 } }]);
});

test('a row says what was done, on which day, for how long and by whom', () => {
  const [time, event] = workIn(['group: Time · T7 Brief · Barn01-01 · walls 27 Jan 2031 · 2 h 30 min × €65.00 = €162.50 · Ada Low To invoice', 'button: Time',
    'group: Event · Barn01-01 · walls · draft 4 Jan 2031 · 09:00 · 6 h · Ada Low · done on 5 Jan 2031 Done']);
  assert.deepEqual([time.kind, time.label, time.day, time.minutes], ['Time', 'T7 Brief · Barn01-01 · walls', '2031-01-27', 150]);
  assert.deepEqual([event.label, event.day, event.minutes], ['Barn01-01 · walls · draft', '2031-01-04', 360]);
  assert.ok(event.rest.includes('Ada Low'));
});

test('a piece of work is given to its person and is read back after the page was loaded again', async () => {
  const { context, ways, work, book, loads } = barn();
  await assign(context, { line: piece, plan }, ways);
  assert.equal(work.length, 1);
  assert.match(work[0], /Barn01-01 · walls · draft 6 Jan 2031 · 6 h · Ada Low/);
  assert.equal(loads(), 1);
  assert.equal(book.of('A1').state, 'done');
});

test('a tap is no proof: what the page does not show afterwards is not done', async () => {
  const lost = barn({ loses: true });
  await assert.rejects(assign(lost.context, { line: piece, plan }, lost.ways), /does not show "Barn01-01"/);
  await assert.rejects(planHours(lost.context, { line: line('B1', 'Baseline', 'Q1', { qty: 410 }), plan }, lost.ways), /does not say "of 410 h planned"/);
  assert.equal(lost.book.of('A1'), undefined);
  const other = barn({ work: ['group: projectsKindEvent · Barn01-01 · walls · draft 6 Jan 2031 · 6 h · Bo High Planned'] });
  await assert.rejects(assign(other.context, { line: piece, plan }, other.ways), /shows "Barn01-01" 2 times/);
});

test('a stopped run finds the piece that it gave and marks it as done once, on its own day', async () => {
  const { context, ways, work, book, taps } = barn({ work: ['group: projectsKindEvent · Barn01-01 · walls · draft 6 Jan 2031 · 6 h · Ada Low Planned'] });
  book.write('A1', { state: 'started' });
  await assign(context, { line: piece, plan }, ways);
  assert.equal(book.of('A1').found, true);
  assert.equal(work.length, 1);
  await finish(context, { line: ready, plan }, ways);
  assert.match(work[0], /done on 6 Jan 2031/);
  book.write('D1', { state: 'started' });
  await finish(context, { line: ready, plan }, ways);
  assert.equal(taps.filter((one) => one === 'boardPlanDone').length, 1);
});

test('a piece that was done on another day than its line is refused', async () => {
  const { context, ways } = barn({ work: ['group: projectsKindEvent · Barn01-01 · walls · draft 6 Jan 2031 · 6 h · Ada Low Planned'], today: '1 Feb 2031' });
  await assert.rejects(finish(context, { line: ready, plan }, ways), /was done on 2031-02-01, not on 2031-01-06/);
});

test('the hours are planned, the phase begins with its day, and its customer accepts it by name', async () => {
  const { context, ways, book, taps } = barn();
  await planHours(context, { line: line('B1', 'Baseline', 'Q1 · authorized hours', { qty: 410 }), plan }, ways);
  await beginPhase(context, { line: line('K1', 'Kickoff', 'survey · customer Mill · due 2031-01-31', { qty: 117 }), plan }, ways);
  await acceptPhase(context, { line: line('M1', 'Milestone', 'Barn · brief accepted on deadline', { date: '2031-01-31', party: 'Mill', qty: 117 }), plan }, ways);
  assert.deepEqual(['B1', 'K1', 'M1'].map((id) => book.of(id).state), ['done', 'done', 'done']);
  assert.ok(taps.indexOf('projectMilestoneAchieve') < taps.indexOf('projectMilestoneAccept'));
});

test('hours that were recorded after the page was read for another sum are read anew before a sum differs', async () => {
  const early = line('S1', 'Time summary', 'Barn01-01 · walls', { qty: 3 }), sheet = line('X1', 'Timesheet', 'Approved minutes', { date: '2031-01-31', qty: 180, link: 'AT01' });
  const rows = ['group: projectsKindTime · T1 Brief 6 Jan 2031 · 30 min · Ada Low To invoice', 'group: projectsKindTime · T2 Walls 6 Jan 2031 · 2 h 30 min · Ada Low To invoice'];
  for (const [compare, one] of [[compareSum, early], [compareSheet, sheet]]) {
    const { context, ways, work, book } = barn({ work: rows.slice(1) });
    await assert.rejects(compare(context, { line: one, plan }, ways), (e) => stopIn(e) instanceof Difference);
    work.push(rows[0]);
    await compare(context, { line: one, plan }, ways);
    assert.deepEqual(book.of(one.id).gave, { compared: { minutes: 180 } });
  }
});

test('a sum has each of its entries on the page once; a missing one is a difference', async () => {
  const rows = ['group: projectsKindTime · T1 Brief 6 Jan 2031 · 30 min · Ada Low To invoice', 'group: projectsKindTime · T2 Walls 6 Jan 2031 · 2 h 30 min · Ada Low To invoice'];
  const sum = line('S1', 'Time summary', 'Barn01-01 · walls', { qty: 3 }), sheet = line('X1', 'Timesheet', 'Approved minutes', { date: '2031-01-31', qty: 180, link: 'AT01' });
  const whole = barn({ work: rows });
  await compareSum(whole.context, { line: sum, plan }, whole.ways);
  await compareSheet(whole.context, { line: sheet, plan }, whole.ways);
  assert.deepEqual(whole.book.of('X1').gave, { compared: { minutes: 180 } });
  const short = barn({ work: rows.slice(1) });
  await assert.rejects(compareSum(short.context, { line: sum, plan }, short.ways), (e) => stopIn(e) instanceof Difference);
  await assert.rejects(compareSheet(short.context, { line: sheet, plan }, short.ways), (e) => stopIn(e) instanceof Difference);
});

test('a piece is ready after it was given, a phase accepted after it began, a sum compared after its entries', () => {
  const of = (one) => needsOf({ file, book: { of: () => undefined } }, { line: one, plan, all: [] });
  assert.deepEqual(of(ready), ['A1']);
  assert.deepEqual(of(line('M1', 'Milestone', 'Barn · brief accepted', { date: '2031-01-31', party: 'Mill' })), ['K1']);
  assert.deepEqual(of(line('S1', 'Time summary', 'Barn01-01 · walls', { qty: 3 })), ['H1', 'H2']);
  assert.deepEqual(of(line('X1', 'Timesheet', 'Approved minutes', { date: '2031-01-31', qty: 180 })), ['H1', 'H2']);
});

test('hours that stand twice since a run recorded them again count once, those of the house as they are', () => {
  const row = (label, state) => ({ kind: 'Time', label, day: '2031-01-06', minutes: 30, rest: '30 min · Ada Low ' + state });
  const [kept, second, house] = [row('T1 Brief', 'To invoice'), row('T1 Brief', 'Not billable'), row('T3 Accounts', 'Not billable')];
  assert.deepEqual(onceEach([kept, second, house], 'Not billable'), [kept, house]);
});

test('a line of no project of the plan has no way, nor has one for two people', () => {
  const book = { of: () => undefined };
  assert.equal(wayOf({ file, book }, { line: { ...piece, party: 'Ada + Bo' }, plan }), null);
  assert.equal(wayOf({ file, book }, { line: { ...piece, link: 'Shed01' }, plan }), null);
  assert.equal(wayOf({ file, book }, { line: piece, plan }), assign);
});

test('before a bill the hours of its month are on the project, and another number of them stops the run', async () => {
  const documents = (hours, ...more) => ({ ...file, Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Link'], [['F1', 'AT', 'Mill', 'Barn · ' + hours + ' h × 65', 65 * hours, 'EUR', 'Barn01'], ...more]] });
  const before = line('B1', 'Billing review', 'F1 · approved time only · exclude previously invoiced hours', { date: '2031-01-31' });
  const work = ['group: projectsKindTime · T1 6 Jan 2031 · 2 h · Ada Low', 'group: projectsKindTime · T2 7 Jan 2031 · 1 h · Ada Low', 'group: projectsKindTime · T0 30 Dec 2030 · 5 h · Ada Low', 'group: projectsKindTime · T3 7 Jan 2031 · 4 h · Bo High'];
  const good = barn({ work }), wrong = barn({ work });
  assert.equal(wayOf({ file: documents(3) }, { line: before, plan }), reviewBilling);
  assert.equal(wayOf({ file: documents(3) }, { line: { ...before, link: 'Mill01' }, plan }), null);
  await reviewBilling({ ...good.context, file: documents(3) }, { line: before, plan }, good.ways);
  await assert.rejects(reviewBilling({ ...wrong.context, file: documents(4) }, { line: before, plan }, wrong.ways), (e) => stopIn(e) instanceof Difference);
  // what a partner from outside worked on it stands on the partner's bill, and in no hours of the project
  const both = barn({ work }), outside = ['F2', 'BE', 'AT', 'Cy · outside invoice · 2 h', 110, 'EUR', 'Barn01'], other = ['F3', 'BE', 'AT', 'Cy · outside invoice · 9 h', 495, 'EUR', 'Barn02'];
  await reviewBilling({ ...both.context, file: documents(5, outside, other) }, { line: before, plan }, both.ways);
});
