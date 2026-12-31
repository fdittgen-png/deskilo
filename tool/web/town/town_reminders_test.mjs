// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reminders of invoices that nobody paid in time: the second one is shared from the queue and read on the invoice again.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { isDone, wayOf } from './acts.mjs';
import { needsOf } from './needs.mjs';
import { levelOf, remind, stopsReminding } from './reminders.mjs';

/** The house sent Bo two invoices; one was reminded twice before he paid it. */
const file = {
  Workspaces: [['ID', 'Business'], [['HO', 'House']]],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Due', 'Link'], [['F1', 'HO', 'Bo', 'Desk', 140, 'EUR', '2031-02-07', 'B1'], ['F2', 'XX', 'HO', 'Light', 9, 'EUR', '2031-02-07', 'X1']]],
  Calendar: [['ID', 'Date', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'], [
    ['A1', '2031-01-31', 'HO', 'Document', 'Bo', 'F1 · Desk', 'B1', 140],
    ['R1', '2031-02-09', 'HO', 'Reminder', 'Bo', 'F1 · due 2031-02-07 · inbox only', 'B1', 140],
    ['R2', '2031-02-15', 'HO', 'Follow-up', 'Bo', 'F1 · due 2031-02-07 · inbox only', 'B1', 140],
    ['R3', '2031-02-22', 'HO', 'Escalation', 'Bo', 'F1 · due 2031-02-07 · inbox only', 'B1', 140],
    ['M1', '2031-02-23', 'HO', 'Bank match', 'Bo', 'F1 · SEPA', 'B1', 140],
    ['S1', '2031-02-23', 'HO', 'Stop reminders', 'Bo', 'F1 · matched in full', 'B1', 0],
    ['R9', '2031-02-09', 'HO', 'Reminder', 'Light', 'F2 · due 2031-02-07 · inbox only', 'X1', 9]]],
};
const plan = { id: 'HO', name: 'House UAT', functions: ['featurePaymentRemindersTitle'] };
const lines = file.Calendar[1].map(([id, date, business, kind, party, detail, link, qty]) => ({ id, date, business, kind, party, detail, link, qty }));
const the = (id) => ({ line: lines.find((one) => one.id === id), plan, all: lines });

/** Does [step] of [act] for the line [id] in a window whose page says [says] of what was done in it so far. */
async function doneBy(act, id, says, step = 'act') {
  const seen = [], kept = {};
  const app = new Proxy({ words: async () => says(seen), has: async (what) => says(seen).includes('button: ' + what), sleep: async () => {} }, {
    get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async (...what) => { seen.push([name, ...what.map((w) => (typeof w === 'string' ? w : JSON.stringify(w)))].join(' ')); })),
  });
  const context = {
    file, t: (key, { level, origin, date } = {}) => (key === 'reminderHistoryLine' ? 'Reminder ' + level + ' · ' + origin + ' · ' + date : key === 'invoicePageStoryReminder' ? 'Reminder ' + level + ' sent' : key),
    book: { of: () => ({ state: 'done', gave: { number: 'INV-1' } }), once: async (one, all) => { if (one === id) kept.gave = await all[step](); } },
  };
  await act(context, the(id), async () => ({ who: 'P1', step: (_, does) => does(app) }));
  return { seen, gave: kept.gave };
}

const queue = ['button: invoicingTodoShareReminders', 'Ann', '€9.00', 'INV-10 · 1 day late', 'button: Preview', 'button: reminderQueueShare', 'Bo', '€140.00', 'INV-1 · 8 days late', 'button: Preview', 'button: reminderQueueShare'];

test('a reminder has the level of its kind, and waits for the invoice and for the reminder before it', () => {
  const context = { file, book: { of: () => undefined } };
  assert.deepEqual(['R1', 'R2', 'R3'].map((id) => levelOf(the(id).line)), [1, 2, 3]);
  assert.deepEqual(['R1', 'R2', 'R3', 'S1', 'R9'].map((id) => wayOf(context, the(id))), [remind, remind, remind, stopsReminding, null], 'an invoice of somebody else is reminded by them');
  assert.deepEqual(['R1', 'R2', 'R3', 'S1'].map((id) => needsOf(context, the(id))), [['A1'], ['A1', 'R1'], ['A1', 'R2'], ['A1', 'M1']]);
  assert.equal(isDone({ book: { of: () => undefined }, file }, the('R1')), false);
});

test('the line of the invoice itself is shared, not one with a longer number, and the invoice says the level', async () => {
  const { seen, gave } = await doneBy(remind, 'R2', (s) => (s.some((one) => one.startsWith('tap reminderQueueShare')) ? ['Reminder 2 · Shared by hand · 15 Feb 2031'] : queue));
  assert.ok(seen.includes('tap reminderQueueShare {"exact":true,"nth":1}'), seen.join('\n'));
  assert.deepEqual(gave, { level: 2 });
});

test('after the last reminder of the queue its result is closed, and the story of the invoice says the level', async () => {
  const told = 'WHAT HAPPENED Due date 7 Feb Reminder 1 sent 9 Feb Waiting for payment Today';
  const { seen, gave } = await doneBy(remind, 'R1', (s) => (s.some((one) => one.startsWith('tap reminderQueueDone')) ? [told] : s.some((one) => one.startsWith('tap reminderQueueShare')) ? ['1 reminder shared', 'button: reminderQueueDone'] : queue));
  assert.ok(seen.includes('tap reminderQueueDone {"exact":true}'), seen.join('\n'));
  assert.deepEqual(gave, { level: 1 });
  assert.deepEqual((await doneBy(remind, 'R1', () => [told], 'look')).gave, { level: 1 });
  assert.equal((await doneBy(remind, 'R2', () => [told], 'look')).gave, null);
});

test('a reminder that the page does not record is refused, and one that is not due yet too', async () => {
  await assert.rejects(doneBy(remind, 'R1', () => [...queue, 'Reminder 1 due']), /does not say that reminder 1 was shared/);
  await assert.rejects(doneBy(remind, 'R1', () => ['reminderQueueDoneEmpty', 'Reminder 1 due']), /INV-1 is not among the reminders to share/);
});

test('after a stop the invoice is asked first, so nobody is reminded twice', async () => {
  assert.deepEqual((await doneBy(remind, 'R1', () => ['Reminder 1 · Shared by hand · 9 Feb 2031'], 'look')).gave, { level: 1 });
  assert.equal((await doneBy(remind, 'R2', () => ['Reminder 1 · Shared by hand · 9 Feb 2031', 'Reminder 2 due'], 'look')).gave, null);
});

test('reminders stop when the queue no longer has the invoice', async () => {
  assert.deepEqual((await doneBy(stopsReminding, 'S1', () => ['button: invoicingTodoShareReminders', 'INV-10 · 1 day late'])).gave, { compared: { due: 0 } });
  await assert.rejects(doneBy(stopsReminding, 'S1', () => queue), /INV-1 still waits for a reminder/);
});
