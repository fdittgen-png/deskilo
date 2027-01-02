// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The end of a run: whatever hangs, its windows and its browser are closed and it ends. "node --test tool/web/town".
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import test from 'node:test';
import { Stop, untilTold } from './stops.mjs';
import { Windows, trueWheel, within } from './windows.mjs';

/** What never answers, as a page or a browser that hangs. */
const never = () => new Promise(() => {});

/** Windows without a browser, that wait a moment only. */
const windowsOf = () => new Windows({ stack: { api: 'http://127.0.0.1:1' }, web: '', dir: '', patience: 20 });

test('a browser that does not close is ended, and the run goes on to its end', { timeout: 2000 }, async () => {
  const windows = windowsOf(), said = [];
  windows.open_.set('P001', { person: {}, context: { storageState: never } });
  windows.browser = { close: never };
  windows.program = { close: never, kill: async () => said.push('ended') };
  windows.host = { close: () => said.push('server closed') };
  await windows.close();
  assert.deepEqual(said, ['server closed', 'ended']);
  assert.equal(windows.open_.size, 0);
});

test('a browser that closes is not ended', { timeout: 2000 }, async () => {
  const windows = windowsOf();
  windows.program = { close: async () => {}, kill: () => assert.fail('it was closed already') };
  await windows.close();
});

test('what fails or takes too long answers nothing', { timeout: 2000 }, async () => {
  assert.equal(await within(1000, async () => 'words'), 'words');
  assert.equal(await within(1000, async () => { throw new Error('closed'); }), undefined);
  assert.equal(await within(20, never), undefined);
});

test('a run that is told to end stops, and listens no longer', { timeout: 2000 }, async () => {
  const program = new EventEmitter();
  setTimeout(() => program.emit('SIGTERM', 'SIGTERM'), 5);
  await assert.rejects(untilTold(never, program), (e) => e instanceof Stop && /ended by hand \(SIGTERM\)/.test(e.message));
  assert.equal(await untilTold(async () => 'done', program), 'done');
  assert.equal(program.listenerCount('SIGTERM'), 0);
});

test('the wheel goes as far on a page that is drawn at half its size', () => {
  const turned = [], page = () => ({ mouse: { wheel: (x, y) => turned.push([x, y]) } });
  trueWheel(page(), 0.5).mouse.wheel(0, 400);
  trueWheel(page(), 1).mouse.wheel(0, 400);
  assert.deepEqual(turned, [[0, 100], [0, 400]]);
});
