// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests of the town for the end of a month, with a tiny town of their own.
import assert from 'node:assert/strict';
import test from 'node:test';
import { ACTS, wayOf } from './acts.mjs';
import { centsBeside, monthOf, overdueOf } from './closing.mjs';
import { needsOf } from './needs.mjs';
import { Difference, Doubt, stopIn } from './stops.mjs';

const line = (id, kind, more = {}) => ({ id, kind, business: 'BA', date: '2031-02-28', party: 'Ada', detail: '', ...more });

/** Runs the act of [kind] on a page whose words are [words]; answers what it did there, and what the book kept. */
async function onPage(kind, words, { date, known = false, opening = false, file = { Documents: [['ID'], []], Calendar: [['ID'], []] } } = {}) {
  const did = [], kept = {};
  const app = { layout: async () => ({ panes: [] }), choose: async (field, value) => void did.push(field + ' ' + value), press: async () => {}, idle: async () => {}, sleep: async () => {}, words: async () => words(did), has: async (what) => words(did).includes(what), see: async () => {},
    tap: async (what, { nth } = {}) => void did.push(what + (nth === undefined ? '' : ' ' + nth)), fill: async (field, value) => void did.push(field + ' ' + value) };
  const person = { who: 'P9', place: 'business', inside: 'The hall UAT', app, step: (_, act) => act(app) };
  const book = { of: (id) => (opening && id === 'setup/BA/opening' ? { state: 'done' } : undefined), once: async (id, { look, act, first }) => { kept[id] = (first || known ? await look(known) : null) ?? await act(); return kept[id]; } };
  const context = { book, file, t: (key) => key, windows: { of: async () => person, server: async () => 'http://127.0.0.1:1' } };
  const the = { ...line('E1', kind), ...(date ? { date } : {}) };
  await wayOf(context, { line: the, plan: { id: 'BA', name: 'The hall UAT', owner: { id: 'P9', name: 'Ada' } } })(context, { line: the, plan: { id: 'BA', name: 'The hall UAT', owner: { id: 'P9', name: 'Ada' } } });
  return { did, kept: kept.E1 };
}

test('a month ends on its own last day', () => {
  assert.deepEqual(monthOf('2031-02-14'), ['2031-02-01', '2031-02-28']);
  assert.deepEqual(monthOf('2032-02-29'), ['2032-02-01', '2032-02-29']);
  assert.deepEqual(monthOf('2031-12-31'), ['2031-12-01', '2031-12-31']);
});

test('overdue is what was due before the day and is not matched, and only what the app knows of', () => {
  const file = {
    Documents: [['ID', 'Seller', 'EUR', 'CCY', 'Due'], [['F1', 'BA', 10, 'EUR', '2031-02-07'], ['F2', 'BA', 20, 'EUR', '2031-02-07'], ['F3', 'BA', 40, 'EUR', '2031-02-28'], ['F4', 'BA', 80, 'EUR', '2031-02-07'], ['F5', 'MI', 160, 'EUR', '2031-02-07']]],
    Calendar: [['ID', 'Space', 'Date', 'Action', 'Detail'], [['E1', 'BA', '2031-02-01', 'Document', 'F1 · Dues'], ['E2', 'BA', '2031-02-01', 'Document', 'F2 · Dues'], ['E3', 'BA', '2031-02-08', 'Bank match', 'F2 · SEPA'],
      ['E4', 'BA', '2031-02-01', 'Document', 'F3 · Dues'], ['E5', 'BA', '2031-02-01', 'Document', 'F4 · Dues'], ['E6', 'BA', '2031-02-01', 'Document', 'F5 · Flour']]],
  };
  assert.equal(overdueOf(file, { of: (id) => ({ state: id === 'E5' ? 'gap' : 'done' }) }, 'BA', '2031-02-28'), 1000);
  const till = { ...file, Tickets: [['ID', 'Batch'], [['R1', 'F1'], ['R2', 'F2'], ['R3', 'F3']]] };
  assert.equal(overdueOf(till, { of: () => ({ state: 'done' }) }, 'BA', '2031-02-28'), overdueOf(file, { of: () => ({ state: 'done' }) }, 'BA', '2031-02-28') - 1000, 'the sum of a day at the till is paid at the counter');
});

test('an amount is read beside its heading or right below it, and a heading without one says nothing', () => {
  assert.equal(centsBeside(['button: Overdue €1,020.50'], 'Overdue'), 102050);
  assert.equal(centsBeside(['Overdue', '€0.00', '€9.00'], 'Overdue'), 0);
  assert.equal(centsBeside(['Overdue', 'Ada', '€9.00'], 'Overdue'), undefined);
});

test('the close waits for the figures of the month, and the lock for the close and every bill of the day', () => {
  const all = [line('E1', 'Document'), line('E2', 'Reconcile'), line('E3', 'Receivables'), line('E4', 'Close'), line('E5', 'Lock'), line('E6', 'Timesheet')];
  const of = (one) => needsOf({ file: undefined, book: { of: () => undefined } }, { line: one, plan: { id: 'BA' }, all });
  assert.deepEqual(of(all[3]), ['E2', 'E3']);
  assert.deepEqual(of(all[4]), ['E1', 'E4']);
  assert.ok(ACTS.Lock.nextDay && ACTS.Close.nextDay && ACTS['Cut-off'].last && !ACTS['Cut-off'].nextDay, 'a month is closed on the day after its last, its figures are read on that day itself');
});

test('a line of the bank that still waits ends the run, and none is kept as compared', async () => {
  assert.deepEqual((await onPage('Reconcile', () => ['button: accountingStatusBankToMatch 0'])).kept, { compared: { waits: 0 } });
  await assert.rejects(onPage('Reconcile', () => ['button: accountingStatusToMatch accountingStatusBankToMatch 3']), (e) => stopIn(e) instanceof Difference);
  await assert.rejects(onPage('Review close', () => ['button: 1 Feb 2031 – 3 Feb 2031, 2 to do']), (e) => stopIn(e) instanceof Difference);
});

test('the first balance of the bank is set aside with its reason before the lines that wait are counted', async () => {
  const words = (did) => ['button: €9.00 · Opening balance bankLineOpen', 'button: accountingStatusBankToMatch ' + (did.includes('bankSetAsideAction -1') ? 0 : 1)];
  const { did } = await onPage('Reconcile', words, { opening: true });
  assert.deepEqual(did.slice(did.indexOf('Opening balance'), did.indexOf('bankSetAsideAction -1')), ['Opening balance', 'bankNotInvoice', 'bankSetAsideAction', 'bankSetAsideKindLabel bankSetAsideKindOther', 'bankSetAsideNoteLabel Opening balance']);
});

test('nothing is overdue where the page says so by the box of its filter alone', async () => {
  assert.deepEqual((await onPage('Ageing', () => ['checkbox: invoicingOwedOverdue 0'])).kept, { compared: { overdue: 0 } });
  await assert.rejects(onPage('Ageing', () => ['checkbox: invoicingOwedOverdue 2']), (e) => stopIn(e) instanceof Difference);
});

test('the lock closes the whole month once, and stops at a closed period that nobody knows of', async () => {
  const JANUARY = ['1 Jan 2031 – 31 Jan 2031', 'bookPeriodsClosedOwner'], FEBRUARY = ['1 Feb 2031 – 28 Feb 2031', 'bookPeriodsClosedOwner'];
  const { did, kept } = await onPage('Lock', (did) => [...(did.includes('bookPeriodsClose -1') ? FEBRUARY : []), 'button: 1 Feb 2031 – 28 Feb 2031', 'group: 1 Jan 2031 – 31 Jan 2031 bookPeriodsClosedOwner', ...JANUARY]);
  assert.deepEqual(did.slice(-9), ['bookPeriodsClose', 'bookPeriodsFrom', 'Switch to input', 'Enter Date 01/02/2031', 'OK', 'bookPeriodsTo', 'Switch to input', 'Enter Date 28/02/2031', 'OK'].concat('bookPeriodsClose -1').slice(-9));
  assert.deepEqual(kept, { from: '2031-02-01', to: '2031-02-28' });
  const again = await onPage('Lock', () => FEBRUARY, { known: true });
  assert.ok(!again.did.includes('bookPeriodsClose'), 'a run that was stopped finds it');
  await assert.rejects(onPage('Lock', () => FEBRUARY), (e) => stopIn(e) instanceof Doubt);
});

test('the wizard is walked to its last step, and one without an end is given up', async () => {
  const steps = (many) => (did) => (did.filter((one) => one === 'wizardNext').length < many ? ['wizardNext'] : ['wizardTallyNothing']);
  const { did, kept } = await onPage('Close', steps(7));
  assert.equal(did.at(-1), 'wizardFinish');
  assert.deepEqual([kept.steps, kept.last], [8, ['wizardTallyNothing']]);
  await assert.rejects(onPage('Close', steps(99)), /does not come to its end/);
});

test('a check-in builds on the desk that was booked for its day on a day before', () => {
  const rows = [['E1', 'BA', '2031-02-01', 'Reservation', 'Ada', 'Prepaid desk · 2031-02-28', 'L1'], ['E2', 'BA', '2031-02-01', 'Reservation', 'Ada', 'Prepaid desk · 2031-02-27', 'L1'], ['E3', 'BA', '2031-02-01', 'Reservation', 'Ben', 'Prepaid desk · 2031-02-28', 'L1']];
  const come = line('E4', 'Check-in', { detail: 'Floor 2 · desk 8', link: 'L1' });
  assert.deepEqual(needsOf({ file: { Calendar: [['ID', 'Space', 'Date', 'Action', 'Party', 'Detail', 'Link'], rows] }, book: { of: () => undefined } }, { line: come, plan: { id: 'BA' }, all: [come] }), ['E1']);
});

test('a quarter is over when each of its three months stands closed on the sheet', async () => {
  const month = (days) => [days, 'bookPeriodsClosedOwner'];
  const two = [...month('1 Jan 2031 – 31 Jan 2031'), ...month('1 Feb 2031 – 28 Feb 2031')];
  const { kept } = await onPage('Quarter', () => [...two, ...month('1 Mar 2031 – 31 Mar 2031')], { date: '2031-03-31' });
  assert.deepEqual(kept.compared, { months: 3 });
  await assert.rejects(onPage('Quarter', () => two, { date: '2031-03-31' }), /2031-03-01 to 2031-03-31 is not closed/);
});
