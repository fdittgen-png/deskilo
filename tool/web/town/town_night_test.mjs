// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month of several businesses with nobody looking on: one that stops takes no other with it, and the report says of
// each what came of it. And the memory that goes back between two of them. With a tiny town of its own.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { wayOf } from './acts.mjs';
import { figuresAgain } from './again.mjs';
import { liveNight } from './night.mjs';
import { leaveRoom } from './others.mjs';
import { readScenario } from './reader.mjs';
import { Difference, Refusal, Stop, stopAsked } from './stops.mjs';

const NAMES = { AA: 'The mill UAT', BA: 'The hall UAT', CA: 'The barn UAT' };
const IDS = Object.keys(NAMES);
const PLANS = IDS.map((id, i) => ({ id, name: NAMES[id], owner: { id: 'P' + (i + 1), name: 'Bo ' + id, email: id + '@town.invalid' }, outfit: {} }));
const ROWS = IDS.flatMap((id, i) => [
  [id + 1, '2031-01-06', '09:00', id, 'Order', 'Mill', 'Lunch', 1],
  [id + 2, '2031-01-07', '09:00', id, 'Document', 'Mill', 'F1' + i + ' · Hall', 100],
  [id + 3, '2031-01-31', '09:00', id, 'Close', 'Bo', 'close', 0],
  [id + 4, '2031-01-31', '18:00', id, 'Lock', 'Bo', 'lock', 0],
]);
const FILE = { Workspaces: [['ID', 'Business'], Object.entries(NAMES)],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'CCY', 'EUR', 'Due'], IDS.map((id, i) => ['F1' + i, id, 'Mill', 'Hall', 'EUR', '100', '2031-01-20'])],
  Tickets: [['Space', 'Date', 'Batch', 'Receipt'], []], Time: [['Entry', 'Basis'], []],
  Calendar: [['ID', 'Date', 'Start', 'Space', 'Action', 'Party', 'Detail', 'Qty'], ROWS] };

/** A night over the three businesses; [ways] says for some lines what happens instead of being written down as done. */
function night(ways = {}, file = FILE) {
  const entries = new Map(), taken = [], reports = [], said = [];
  const book = { entries, of: (id) => entries.get(id), write: (id, entry) => entries.set(id, { ...entries.get(id), ...entry }),
    async once(id, { act }) { if (this.of(id)?.state !== 'done') this.write(id, { state: 'done', gave: await act() ?? {} }); return this.of(id).gave; } };
  for (const { id, owner } of PLANS) {
    book.write('setup/' + owner.id + '/account', { state: 'done', gave: {} });
    for (const date of ['2031-01-06', '2031-01-07', '2031-01-31', '2031-02-01']) book.write('day/' + id + '/' + date, { state: 'done' });
  }
  const app = new Proxy({ words: async () => [...Object.values(NAMES), 'uxTestSpaceHint', 'spaceBackToMe'], has: async () => false }, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
  const windows = { only: async () => {}, loadAgain: async () => {}, renew: async () => void taken.push('new windows'), server: async () => 'http://127.0.0.1:1',
    of: async (who) => ({ who, place: 'business', inside: PLANS.find((plan) => plan.owner.id === who).name, app, step: async (words, act) => (/^(chooses|compares|goes) /.test(words) ? {} : act(app)) }) };
  const act = async (context, { line }) => {
    taken.push(line.id);
    await ways[line.id]?.();
    book.write(line.id, { state: 'done', gave: {} });
  };
  const later = Object.assign((context, the) => act(context, the), { nextDay: true });
  const context = { book, windows, file, t: (key) => key, log: (words) => said.push(words), giveWay: async () => {}, picture: async () => { taken.push('picture'); return '/failures/1'; } };
  const run = (more = {}) => liveNight(context, PLANS, readScenario(file), { months: [['2031-01-01', '2031-01-31']], write: (words) => reports.push(words), acts: { Document: act, 'Check-in': act, Close: later, Lock: later }, ...more });
  return { run, taken, reports, context, book };
}
/** The same three businesses with a February behind their January; each has somebody who comes in on its first morning. */
const TWO_MONTHS = { ...FILE, Calendar: [FILE.Calendar[0], [...ROWS, ...IDS.flatMap((id) => [
  [id + 5, '2031-02-01', '08:30', id, 'Check-in', 'Bo', 'Floor 1 · desk 1', 1],
  [id + 6, '2031-02-28', '09:00', id, 'Close', 'Bo', 'close', 0],
  [id + 7, '2031-02-28', '18:00', id, 'Lock', 'Bo', 'lock', 0],
])]] };

/** The part of the report [words] about the business [id]. */
const about = (words, id) => new RegExp('^' + id + ': .*(?:\\n  .*)*', 'm').exec(words)?.[0] ?? '';

test('one of three stops at a figure that differs, with its line and a picture; the other two come to their close', async () => {
  const { run, taken, reports } = night({ BA2: () => { throw new Difference('the page says 99.00'); } });
  const report = await run();
  assert.match(about(report, 'AA'), /^AA: 3 of 3 days, 3 of 4 lines, closed, 0 min\n {2}gaps: 1 Order\n {2}invoiced +file +€100\.00 +lines done +€100\.00\n/);
  assert.match(about(report, 'BA'), /^BA: 1 of 3 days, 0 of 4 lines, not closed, .*\n {2}stopped on 2031-01-07 at BA2 Document: the page says 99\.00\n {2}picture: \/failures\/1\n/);
  assert.match(about(report, 'BA'), /invoiced .*differs by €100\.00/);
  assert.match(about(report, 'BA'), /the pages on 2031-01-31: not reached/);
  assert.match(about(report, 'CA'), /^CA: 3 of 3 days, 3 of 4 lines, closed/);
  assert.ok(report.endsWith('\nended\n'));
  assert.ok(taken.indexOf('picture') < taken.lastIndexOf('new windows') && taken.lastIndexOf('new windows') < taken.indexOf('CA2'), 'the picture is taken before the windows are new');
  assert.match(reports[0], /^AA is being lived since .*; after it: BA, CA\n$/); // whoever looks in between sees where it is
  assert.equal(reports.at(-1), report);
});

test('two months are lived one after the other: each business is closed first, and whoever is not goes no further', async () => {
  const { run, taken, book } = night({ BA2: () => { throw new Difference('the page says 99.00'); } }, TWO_MONTHS);
  const report = await run({ months: [['2031-01-01', '2031-01-31'], ['2031-02-01', '2031-02-28']] });
  const lines = taken.filter((one) => /^[ABC]A\d$/.test(one));
  assert.deepEqual(lines, ['AA2', 'AA3', 'AA4', 'BA2', 'BA2', 'CA2', 'CA3', 'CA4', 'AA5', 'AA6', 'AA7', 'CA5', 'CA6', 'CA7']);
  assert.match(about(report, 'AA 2031-01'), /, closed, /);
  assert.match(about(report, 'AA 2031-02'), /^AA 2031-02: 2 of 2 days, 3 of 3 lines, closed, /);
  assert.match(about(report, 'BA 2031-02'), /^BA 2031-02: not begun, 2031-01 is not closed$/);
  assert.match(about(report, 'CA 2031-02'), /, closed, /);
  assert.ok(report.endsWith('\nended\n'));
  // the close of January stands on the first minute of 1 February, and nobody comes in at that hour
  const mornings = [...book.entries].filter(([key]) => key.startsWith('day/AA/2031-02-01')).map(([, { gave }]) => gave?.minute);
  assert.equal(mornings.at(-1), 510);
});

test('the memory goes back between two businesses only, and a page outside of them ends the night', async () => {
  const asked = [], { run, taken } = night({ BA2: () => { throw new Refusal('no test business'); } });
  const report = await run({ leaveRoom: async () => { asked.push(taken.length); } });
  assert.equal(asked.length, 1); // before the second one, and there is no third
  assert.ok(!taken.includes('CA2'));
  assert.match(report, /ended here: this stop holds for every business\n$/);
});

test('whoever waits gets the memory of the server too, and it is asked for again until there is a place', async () => {
  const seen = [], answers = [[{ name: 'rules' }], []];
  let refused = 2;
  const call = (command) => { seen.push(command); if (command === 'start' && refused--) throw Object.assign(new Error('no room'), { status: 75 }); };
  const tools = { windows: { close: async () => seen.push('closed'), start: async () => seen.push('open') }, log: () => {}, who: () => answers.shift() ?? [], call, sleep: async () => {} };
  assert.equal(await leaveRoom(tools), true);
  assert.deepEqual(seen, ['closed', 'off', 'start', 'start', 'start', 'open', 'settle']);
  assert.equal(await leaveRoom({ ...tools, who: () => [] }), false);
  assert.equal(seen.length, 7);
  await assert.rejects(leaveRoom({ ...tools, who: () => [{ name: 'rules' }].slice(seen.length > 7), call: (c) => { seen.push(c); if (c === 'start') throw new Error('broken'); } }), /broken/);
});

test('the figures of a day that is over are read again there, and the business goes back to where it stood', async () => {
  const { context, book } = night();
  book.write('AA2', { state: 'done', gave: {} });
  const [row] = await figuresAgain(context, [PLANS[0]], '2031-01-31');
  assert.match(row, /^AA 2031-01-31: as before .*stands on 2031-02-01$/);
  assert.deepEqual([...book.entries.keys()].filter((key) => key.includes('/again ')).map((key) => key.split('/').slice(0, 3).join('/')), ['day/AA/2031-01-31', 'compared/AA/2031-01-31', 'day/AA/2031-02-01']);
  await assert.rejects(figuresAgain(context, [PLANS[0]], '2031-03-31'), /AA has not come to 2031-03-31/);
});

test('the bank line of a credit note has no way, and ends no night', () => {
  const line = { id: 'AA9', kind: 'Bank match', detail: 'CN-F10 · card refund', party: 'Mill' };
  assert.equal(wayOf({ file: FILE, book: { of: () => undefined } }, { line, plan: PLANS[0], all: [line] }), null);
});

test('a run that somebody asks to end does so between two lines, and the next one is not asked again', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'town-stop-'));
  try {
    stopAsked(dir);
    fs.writeFileSync(path.join(dir, 'stop'), '');
    assert.throws(() => stopAsked(dir), Stop);
    stopAsked(dir);
  } finally { fs.rmSync(dir, { recursive: true }); }
});
