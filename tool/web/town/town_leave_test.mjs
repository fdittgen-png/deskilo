// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Time away is asked for once by whoever it belongs to, and answered as the scenario answers it.
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { askLeave, asksLeave, leavesOf } from './leave.mjs';

const PLAN = { id: 'BA', name: 'Lamps UAT', functions: ['featureMemberAbsencesTitle'] };
const FILE = { People: [['ID', 'Name', 'Test email'], [['P1', 'Ann Reed', 'ann@example.test'], ['P2', 'Bo Lind', 'bo@example.test']]], Roles: [['Person', 'Space'], [['Ann Reed', 'BA'], ['Bo Lind', 'BA']]] };
const lineOf = (detail, date = '2031-05-12') => ({ id: 'E1', date, party: 'Bo', detail });

test('the days of a request are read, the refused ones too, and a day that is only named is none', () => {
  assert.deepEqual(leavesOf(lineOf('Leave request · 9–14 August · refused, overlaps Ann · new dates 16–28 August')), [
    { from: '2031-08-09', to: '2031-08-14', kind: 'absenceKindLeave', refused: true }, { from: '2031-08-16', to: '2031-08-28', kind: 'absenceKindLeave', refused: false }]);
  assert.deepEqual(leavesOf(lineOf('Sick note · 23 and 24 May · sent by phone')), [{ from: '2031-05-23', to: '2031-05-24', kind: 'absenceKindSick', refused: false }]);
  assert.deepEqual(leavesOf(lineOf('Leave plan · 16–27 August · notice on site from 1 August')).length, 1);
  assert.deepEqual(leavesOf(lineOf('Sick note · Saturday · no working day lost')), []);
  assert.equal(asksLeave(null, { line: lineOf('Leave plan · 2–20 August'), plan: PLAN }), true);
  assert.equal(asksLeave(null, { line: lineOf('Leave plan · 2–20 April'), plan: PLAN }), false); // it is over
  assert.equal(asksLeave(null, { line: lineOf('Leave plan · 2–20 August'), plan: { ...PLAN, functions: [] } }), false);
});

/** A business in which [asked] holds the requests with their answers; what was done goes into [done]. */
function town(asked = []) {
  const done = [], typed = {}, kept = {}, rows = () => asked.map((one) => 'button: ' + one.days + ' ' + one.state);
  const book = {
    once: async (id, { look, act, first }) => { kept[id] ??= (first ? await look() : null) ?? await act(); return kept[id]; },
  };
  const app = {
    idle: async () => {}, see: async () => {}, sleep: async () => {}, press: async () => {}, reload: async () => { done.push('reload'); },
    words: async () => rows(), fill: async (label, value) => { typed[label] = value; },
    tap: async (label, { beside } = {}) => {
      if (label === 'absenceSend') {
        done.push('ask ' + typed.bookPeriodsFrom + ' ' + typed.bookPeriodsTo);
        asked.push({ days: typed.bookPeriodsFrom === '09/08/2031' ? 'Sat, 9 Aug 2031 – Thu, 14 Aug 2031' : 'Sat, 16 Aug 2031 – Thu, 28 Aug 2031', state: 'absenceStateRequested' });
      }
      const open = asked.find((one) => one.state === 'absenceStateRequested');
      if (beside && label === 'eventAccept') { done.push(label + ' beside ' + beside); open.state = 'absenceStateApproved'; }
      if (!beside && label === 'eventReject') { done.push(label); open.state = 'absenceStateDeclined'; }
    },
  };
  const person = (who) => ({ who, inside: PLAN.name, step: (_, act) => act(app) });
  const t = (key, words) => (key === 'eventMemberAbsenceLine' ? words.person + ' will be away' : key);
  const ways = { asOwner: async () => person('P1'), asPerson: async (_, who) => person(who.id), goIn: async () => {} };
  return { done, kept, run: (detail) => askLeave({ book, t, file: FILE }, { line: lineOf(detail), plan: PLAN }, ways) };
}

test('a request that is refused is asked for with new days, and each gets its own answer', async () => {
  const { done, kept, run } = town();
  await run('Leave request · 9–14 August · refused, overlaps Ann · new dates 16–28 August');
  assert.deepEqual(done, ['ask 09/08/2031 14/08/2031', 'reload', 'eventReject', 'reload', 'ask 16/08/2031 28/08/2031', 'reload', 'eventAccept beside Bo Lind will be away', 'reload']);
  assert.deepEqual([kept['E1/away 1/answered'], kept['E1/away 2/answered'], kept.E1], [{ answer: 'declined' }, { answer: 'approved' }, { leaves: 2 }]);
});

test('what was asked and answered by an earlier run is not asked again, and another answer ends the run', async () => {
  const known = town([{ days: 'Sat, 16 Aug 2031 – Thu, 28 Aug 2031', state: 'absenceStateApproved' }]);
  await known.run('Leave plan · 16–28 August');
  assert.deepEqual([known.done, known.kept.E1], [[], { leaves: 1 }]);
  const other = town([{ days: 'Sat, 16 Aug 2031 – Thu, 28 Aug 2031', state: 'absenceStateWithdrawn' }]);
  await assert.rejects(other.run('Leave plan · 16–28 August'), /says "absenceStateWithdrawn"/);
});
