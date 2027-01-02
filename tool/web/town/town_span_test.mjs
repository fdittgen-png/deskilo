// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A span of days that the robot lives by itself: what fails becomes a gap and the days go on, what builds on it becomes one
// too, a run that begins again does nothing twice, and only a few things end it. With a tiny town of its own.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { StepFailure } from '../walk/person.mjs';
import { Book } from './book.mjs';
import { choiceOf, daysOf, live } from './days.mjs';
import { standsOn } from './moments.mjs';
import { needsOf } from './needs.mjs';
import { enough } from './others.mjs';
import { readScenario } from './reader.mjs';
import { heldAfter } from './stock.mjs';
import { Difference, Doubt, Explained, Refusal, stopIn } from './stops.mjs';

const PLAN = { id: 'BA', name: 'The hall UAT', owner: { id: 'P9', name: 'Bo Reed', email: 'bo@town.invalid' }, outfit: {
  items: [{ name: 'Juice', price: '2.00' }], places: [{ floor: 'Floor 1', rooms: [{ name: 'Hall', desks: ['Desk 1', 'Desk 2'] }] }],
  studio: { room: 'Hall', classes: [{ name: 'Stretch', on: [{ weekday: 'Tuesday', minute: 1110 }] }] } } };
const COLUMNS = ['ID', 'Date', 'Start', 'End', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'];
const ROWS = [
  ['E1', '2031-01-06', '07:30', '', 'BA', 'Reservation', 'Ada', 'Floor 1 · desk 1 · A1', 'Ada1', 0],
  ['E2', '2031-01-06', '07:30', '', 'BA', 'Reservation', 'Ben', 'Floor 1 · desk 2 · A2', 'Ben1', 0],
  ['E3', '2031-01-06', '08:30', '17:30', 'BA', 'Check-in', 'Ada', 'Floor 1 · desk 1', 'Ada1', 1],
  ['E4', '2031-01-06', '08:30', '17:30', 'BA', 'Check-in', 'Ben', 'Floor 1 · desk 2', 'Ben1', 1],
  ['E5', '2031-01-06', '10:15', '', 'BA', 'Reservation', 'Ada', 'Stretch · 2031-01-07', 'BA7', 0],
  ['E6', '2031-01-06', '17:15', '', 'BA', 'Stock', 'Juice', 'Issue', 'Ada1', -1],
  ['E7', '2031-01-06', '17:15', '', 'BA', 'Tab', 'Ada', 'Juice · deferred', 'Ada1', 2],
  ['E8', '2031-01-07', '18:30', '19:30', 'BA', 'Attendance', 'Ada', 'Stretch · Hall', 'BA7', 1],
  ['E9', '2031-01-07', '18:30', '19:30', 'BA', 'Yoga', 'Bo', 'Stretch · Hall', 'BA7', 1],
  ['E10', '2031-01-08', '09:00', '', 'BA', 'Order', 'Mill', 'Lunch', 'Mill1', 1],
  ['E11', '2031-01-08', '10:00', '', 'BA', 'Room', 'Cy', 'Choir', 'Cy1', 1],
];
/** The tiny town with [rows] in its calendar. */
const town = (rows = ROWS) => ({ Workspaces: [['ID', 'Business'], [['BA', 'The hall UAT']]], Documents: [['ID', 'Seller', 'Buyer', 'Description', 'CCY', 'EUR'], []],
  Tickets: [['Space', 'Date', 'Batch', 'Receipt'], []], Time: [['Entry', 'Basis'], []], Calendar: [COLUMNS, rows] });

/**
 * A town whose ways only write down which line they take: [ways] says for some of the lines what happens instead. "run"
 * lives the days anew with the same book, as a run that begins again does.
 */
function scene(t, { rows = ROWS, ways = {}, more = {} } = {}) {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'span-'));
  const book = new Book(path.join(folder, 'book.jsonl'), 'here');
  t.after(() => { book.close(); fs.rmSync(folder, { recursive: true }); });
  book.write('setup/P9/account', { state: 'done', gave: {} });
  for (const date of ['2031-01-06', '2031-01-07', '2031-01-08']) book.write('day/BA/' + date, { state: 'done' });
  const [file, taken, said, on] = [town(rows), [], [], []];
  const app = new Proxy({ words: async () => ['The hall UAT', 'uxTestSpaceHint', 'spaceBackToMe'], has: async () => true }, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
  const person = { who: 'P9', place: 'business', inside: PLAN.name, app, step: async (words, act) => (words.startsWith('chooses ') ? {} : act(app)) };
  const act = async (context, { line }) => {
    taken.push(line.id);
    await ways[line.id]?.();
    book.write(line.id, { state: 'done', gave: {} });
  };
  const context = { book, file: undefined, t: (key) => key, log: (words) => said.push(words), giveWay: async () => {},
    windows: { only: async () => {}, loadAgain: async () => {}, of: async () => person, server: async () => 'http://127.0.0.1:1', renew: async () => void taken.push('new windows') }, ...more };
  // the lines need the file, the comparison of figures has tests of its own
  const acts = Object.fromEntries(['Reservation', 'Check-in', 'Stock', 'Tab', 'Attendance', 'Yoga', 'Room'].map((kind) => [kind, act]));
  acts.Close = Object.assign(async (own, the) => { on.push(standsOn(book, 'BA')); await act(own, the); }, { nextDay: true });
  const run = (again = {}) => live({ ...context, file, ...again }, [PLAN], daysOf(readScenario(file), { from: '2031-01-06', to: '2031-01-08' }), acts);
  return { book, taken, said, on, run };
}
const fails = (words) => () => { throw new StepFailure('P9', 'taps', words); };

test('a line that fails becomes a gap with its reason, so does what builds on it, and the days go on', async (t) => {
  const { taken, run } = scene(t, { ways: { E1: fails('no desk 1') } });
  const report = await run();
  assert.deepEqual(taken.slice(0, 5), ['E1', 'new windows', 'E1', 'new windows', 'E2']);
  assert.ok(!taken.includes('E3'), 'nobody comes in at a desk that is not reserved');
  assert.ok(taken.includes('E11'), 'the days after it are lived');
  const [first, , last] = report.rows;
  assert.deepEqual([first.done, first.due], [5, 7]);
  assert.deepEqual(first.gaps.map(({ line, why }) => [line.id, why]), [['E1', 'failed'], ['E3', 'needs']]);
  assert.match(String(first), /^2031-01-06  BA +5 of 7 .*E1 Reservation failed: P9 taps: no desk 1; build on a gap: 1 Check-in$/);
  assert.match(String(last), /1 of 2 .*without a way: 1 Order$/);
  assert.match(String(report), /in all: 8 of 11 lines done/);
});

test('a month is closed on the day after its last, after all lines of that day, and a second run closes nothing again', async (t) => {
  const rows = ROWS.map((row) => [...row]);
  rows.splice(-1, 0, ['E12', '2031-01-08', '09:30', '', 'BA', 'Close', 'Bo', 'the month', 'BA01', 0]);
  const { taken, on, run } = scene(t, { rows });
  assert.equal((await run()).rows.at(-1).gaps.length, 1); // only the order, which has no way here
  assert.deepEqual(on, ['2031-01-09']);
  assert.deepEqual(taken.slice(-2), ['E11', 'E12']);
  await run();
  assert.equal(on.length, 1);
});

test('a line that goes through the second time is no gap', async (t) => {
  let first = true;
  const { taken, run } = scene(t, { ways: { E1: () => { if (first) { first = false; fails('the window hangs')(); } } } });
  const report = await run();
  assert.equal(report.rows[0].gaps.length, 0);
  assert.deepEqual(taken.slice(0, 3), ['E1', 'new windows', 'E1']);
});

test('a run that begins again takes nothing twice, and tries a gap again only when it is asked to', async (t) => {
  const ways = { E1: fails('no desk 1') };
  const { taken, run } = scene(t, { ways });
  await run();
  taken.length = 0;
  const again = await run();
  assert.deepEqual(taken, []);
  assert.match(again.rows[0].reasons[0], /E1 Reservation failed: P9 taps: no desk 1/);
  delete ways.E1;
  await run({ retry: true });
  assert.deepEqual(taken, ['E1', 'E3']);
});

test('a doubtful payment and a page outside the test business end the run at once, and nothing is taken after it', async (t) => {
  for (const Kind of [Doubt, Refusal]) {
    const { taken, run } = scene(t, { ways: { E2: () => { throw new StepFailure('P9', 'looks', 'whose is it', new Kind('whose is it')); } } });
    const e = await run().then(() => null, (one) => one);
    assert.ok(stopIn(e) instanceof Kind);
    assert.deepEqual(taken, ['E1', 'E2']);
    assert.match(String(e.report), /1 of 7 .*figures stopped .*not reached: /);
  }
});

test('a figure that differs is read twice and then ends the run', async (t) => {
  const { taken, run } = scene(t, { ways: { E6: () => { throw new StepFailure('P9', 'reads', '3', new Difference('3 and not 4')); } } });
  const e = await run().then(() => null, (one) => one);
  assert.ok(stopIn(e) instanceof Difference);
  assert.deepEqual(taken.slice(taken.indexOf('E6')), ['E6', 'new windows', 'E6']);
});

test('the third failure of one kind ends the run', async (t) => {
  const rows = [1, 2, 3, 4].map((nth) => ['R' + nth, '2031-01-08', '1' + nth + ':00', '', 'BA', 'Room', 'Cy', 'Choir', 'Cy' + nth, 1]);
  const { taken, run } = scene(t, { rows, ways: { R1: fails('no'), R2: fails('no'), R3: fails('no room') } });
  await assert.rejects(run(), /3 failures of the kind "Room", the last: P9 taps: no room/);
  assert.ok(!taken.includes('R4'));
});

test('a reading that the plan explains is a gap at once, however many there are of its kind', async (t) => {
  const rows = [1, 2, 3, 4].map((nth) => ['R' + nth, '2031-01-08', '1' + nth + ':00', '', 'BA', 'Room', 'Cy', 'Choir', 'Cy' + nth, 1]);
  const known = () => { throw new StepFailure('P9', 'reads', '9', new Explained('9 are left and 8 by the file')); };
  const { taken, run } = scene(t, { rows, ways: { R1: known, R2: known, R3: known, R4: known } });
  const { rows: [day] } = await run();
  assert.deepEqual(taken.filter((one) => !/^E/.test(one)), ['R1', 'R2', 'R3', 'R4'], 'and no new windows');
  assert.match(day.reasons.join('; '), /R4 Room failed: 9 are left and 8 by the file/);
});

test('a day begins only when the disk and the memory have room for it', async (t) => {
  const { taken, run } = scene(t, { more: { enough: () => enough('/', { free: () => 9.4, pressure: () => 1 }) } });
  await assert.rejects(run(), /only 9.4 GB are free on the disk/);
  assert.deepEqual(taken, []);
  assert.throws(() => enough('/', { free: () => 50, pressure: () => 4 }), /memory of this computer is short/);
  enough('/', { free: () => 50, pressure: () => 2 });
});

test('figures that could not be read are not called equal, and the run goes on', async (t) => {
  const rows = [['B4', '2031-01-08', '22:00', '', 'BA', 'Supplier bill', 'MI', 'F4 · mirror once', 'H', 55]];
  const file = { ...town(rows), Documents: [['ID', 'Seller', 'Buyer', 'Description', 'CCY', 'EUR'], [['F4', 'MI', 'BA', 'Lunch', 'EUR', 55]]] };
  const { book, run } = scene(t, { rows, more: { windows: { renew: async () => {}, of: async () => { throw new Error('no window opens'); } } } });
  book.write('B4', { state: 'done', gave: {} });
  const [row] = (await run({ file })).rows;
  assert.deepEqual([row.done, row.figures], [1, 'not read']);
  await run({ file });
  assert.equal(book.of('compared/BA/2031-01-08'), undefined);
});

test('a line names what it builds on: its desk, its place in the class, its tab, its document and its payment', () => {
  const Documents = [['ID', 'Seller', 'Buyer', 'Description', 'CCY', 'EUR'], [['F1', 'BA', 'Ada', 'Lease 1', 'EUR', 90], ['F2', 'BA', 'Ada', 'Desk 0 + parking 1 × 2 + kiosk 2', 'EUR', 4], ['F3', 'Mill', 'BA', 'Flour × 10', 'EUR', 30], ['F4', 'MI', 'BA', 'Lunch', 'EUR', 55]]];
  const rows = [...ROWS, ['J1', '2031-01-01', '08:00', '', 'BA', 'Join', 'Ada', 'Member', 'Ada0', 1],
    ['D1', '2031-01-09', '09:00', '', 'BA', 'Document', 'Ada', 'F1 · Lease 1', 'L', 90], ['S1', '2031-01-09', '23:00', '', 'BA', 'Settlement', 'Ada', 'F1 · SEPA', 'L', 90], ['M1', '2031-01-09', '23:02', '', 'BA', 'Bank match', 'Ada', 'F1 · SEPA', 'L', 90],
    ['D2', '2031-01-31', '09:00', '', 'BA', 'Document', 'Ada', 'F2 · Desk 0', 'M', 4],
    ['O3', '2031-01-09', '07:00', '', 'BA', 'PO', 'Mill', 'Flour', 'G', 10], ['R3', '2031-01-09', '07:10', '', 'BA', 'Stock', 'Flour', 'Receipt', 'G', 10], ['D3', '2031-01-09', '07:20', '', 'BA', 'Document', 'Mill', 'F3 · Flour × 10', 'G', 30],
    ['B4', '2031-01-09', '22:00', '', 'BA', 'Supplier bill', 'MI', 'F4 · mirror once', 'H', 55], ['M4', '2031-01-09', '23:02', '', 'BA', 'Bank match', 'MI', 'F4 · SEPA', 'H', -55]];
  const file = { ...town(rows), Documents }, lines = rows.map(([id, date, start, end, business, kind, party, detail, link, qty]) => ({ id, date, start, end, business, kind, party, detail, link, qty }));
  const needs = (id) => { const line = lines.find((l) => l.id === id); return needsOf({ file, book: { of: () => undefined } }, { line, plan: PLAN, all: lines.filter((l) => l.date === line.date) }); };
  assert.deepEqual(needs('E3'), ['J1', 'E1']);
  assert.deepEqual(needs('E8'), ['J1', 'E5']);
  assert.deepEqual(needs('E9'), ['E8']);
  assert.deepEqual(needs('E6'), ['E7']);
  assert.deepEqual(needs('S1'), ['D1']);
  assert.deepEqual(needs('M1'), ['D1', 'S1']);
  assert.deepEqual(needs('D2'), ['E7'], 'what was taken in the month is on its bill');
  assert.deepEqual(needs('D3'), ['O3', 'R3']);
  assert.deepEqual(needs('M4'), ['B4'], 'the seller alone has a line for that payment');
  assert.deepEqual(needs('E10'), []);
});

test('the stock is compared without what a tab took that is on no month', () => {
  const rows = [['A1', '2031-01-05', '07:00', '', 'BA', 'Stock', 'Juice', 'Receipt', 'G', 12], ...ROWS.filter(([id]) => id === 'E6' || id === 'E7')];
  const held = (done) => heldAfter(town(rows), 'BA', 'Juice', '2031-01-06', { of: (id) => (done.includes(id) ? { state: 'done' } : undefined) });
  assert.equal(held(['A1', 'E7']), 11);
  assert.equal(held(['A1']), 12);
  assert.equal(held([]), 0);
  const later = [...rows, ['A2', '2031-01-07', '17:15', '', 'BA', 'Stock', 'Juice', 'Issue', 'Ada2', -1], ['A3', '2031-01-07', '17:15', '', 'BA', 'Tab', 'Ada', 'Juice', 'Ada2', 2]];
  const again = (done) => heldAfter(town(later), 'BA', 'Juice', '2031-01-06', { of: (id) => (done.includes(id) ? { state: 'done' } : undefined) });
  assert.deepEqual([again(['A1', 'E7']), again(['A1', 'E7', 'A3'])], [11, 10], 'a day that is lived again finds what a later one took');
});

test('what the till sold on a day is gone, also where nobody read on that day what was left', () => {
  const rows = [['A1', '2031-01-05', '07:00', '', 'BA', 'Stock', 'Bread', 'Receipt', 'G', 12], ['A2', '2031-01-05', '12:10', '', 'BA', 'Stock', 'Bread', 'Issue', 'S', -9],
    ['A3', '2031-01-05', '12:13', '', 'BA', 'Receipt', 'Table 1', 'F1-01', 'S', 9], ['A4', '2031-01-06', '07:00', '', 'BA', 'Stock', 'Bread', 'Receipt', 'G', 5]];
  const held = (done) => heldAfter(town(rows), 'BA', 'Bread', '2031-01-06', { of: (id) => (done.includes(id) ? { state: 'done' } : undefined) });
  assert.deepEqual([held(['A1', 'A3', 'A4']), held(['A1', 'A4'])], [8, 17]);
});

test('a stop is found behind the step in which it came, and nothing else is one', () => {
  assert.equal(stopIn(new StepFailure('P1', 'taps', 'a window closed', new Error('a window closed'))), null);
  assert.ok(stopIn(new StepFailure('P1', 'reads', 'x', new Difference('x'))) instanceof Difference);
});

test('a day that was chosen before is chosen anew, the morning on which a month is closed a second time too', () => {
  const book = { entries: new Map() };
  assert.equal(choiceOf(book, 'BA', '2031-03-01'), 'day/BA/2031-03-01');
  book.entries.set('day/BA/2031-03-01', { state: 'done' });
  assert.equal(choiceOf(book, 'BA', '2031-03-01'), 'day/BA/2031-03-01/1');
  assert.equal(choiceOf(book, 'BA', '2031-03-02'), 'day/BA/2031-03-02');
  // a number was left out: the count of the entries would name one that is done, and the day would not be chosen at all
  book.entries.set('day/BA/2031-03-01/1', {})
    .set('day/BA/2031-03-01/3', {});
  assert.equal(choiceOf(book, 'BA', '2031-03-01'), 'day/BA/2031-03-01/4');
  book.entries.set('day/BA/2031-03-01/again 2031', {});
  assert.equal(choiceOf(book, 'BA', '2031-03-01'), 'day/BA/2031-03-01/4');
});
