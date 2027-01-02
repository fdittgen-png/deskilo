// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice of a date: the server of the town tells no open window of it, so the robot loads each one again.
import assert from 'node:assert/strict';
import test from 'node:test';
import { chooseDate } from './setup.mjs';
import { Windows } from './windows.mjs';

/**
 * A window of [who] that writes what is done in it into [seen]; its page has a button for the time, the mark of a test business, and
 * what [extra] says: the page says the new date only some time after it was chosen, and a day that waits goes with "Go on".
 */
function windowOf(who, seen, extra = (done) => (done('systemDateApply') ? ['2 Jan 2031, 10:15 · Europe/Paris'] : ['1 Jan 2031, 10:15 · Europe/Paris'])) {
  const page = ['button: 10:15', 'spaceBackToMe', 'Test', 'The town UAT', 'uxTestSpaceHint'];
  const app = new Proxy({
    words: async () => [...page, ...extra((what) => seen.includes(who + ' taps ' + what))], has: async () => true, see: async () => ({ text: '' }), locate: async () => ({}),
    reload: async () => void seen.push(who + ' loads again'),
    tap: async (what) => void seen.push(who + ' taps ' + what),
  }, { get: (own, name) => own[name] ?? (async () => {}) });
  return { who, email: who, inside: 'The town UAT', place: 'business', app, step: async (_, act) => act(app) };
}

test('after each choice of a date every open window is loaded again, and the owner stands in the business as before', async () => {
  const seen = [];
  const windows = Object.assign(Object.create(Windows.prototype), { open_: new Map(), server: async () => 'http://127.0.0.1:1' });
  const owner = windowOf('owner', seen), member = windowOf('member', seen);
  windows.open_.set('owner', { person: owner });
  windows.open_.set('member', { person: member });
  const book = { once: async (_, { act }) => act() };
  await chooseDate({ book, windows, t: (key) => key, fault: () => {} }, owner, { id: 'BA', name: 'The town UAT' }, { date: '2031-01-02', minute: 615 });
  const chosen = seen.indexOf('owner taps systemDateApply');
  assert.ok(chosen >= 0);
  assert.deepEqual(seen.slice(chosen + 1).filter((one) => one.endsWith('loads again')), ['owner loads again', 'member loads again']);
  assert.equal(member.inside, undefined, 'whoever acts next goes into the business anew');
  assert.equal(owner.inside, 'The town UAT');
});

test('days that a stopped run left waiting go first, since the page takes no new date before', async () => {
  const seen = [], windows = { loadAgain: async () => void seen.push('loads again') };
  const owner = windowOf('owner', seen, (done) => [done('systemDateApply') ? '2 Jan 2031, 10:15 · Europe/Paris' : '1 Jan 2031, 10:15 · Europe/Paris', ...(done('systemDateGoOn') ? [] : ['systemDateWaiting'])]);
  const context = { book: { once: async (_, { act }) => act() }, windows: Object.assign(Object.create(Windows.prototype), { open_: new Map([['owner', { person: owner }]]), server: async () => 'http://127.0.0.1:1' }, windows), t: (key) => key, fault: () => {} };
  await chooseDate(context, owner, { id: 'BA', name: 'The town UAT' }, { date: '2031-01-02', minute: 615 });
  assert.ok(seen.indexOf('owner taps systemDateGoOn') >= 0 && seen.indexOf('owner taps systemDateGoOn') < seen.indexOf('owner taps systemDateApply'), seen.join('\n'));
  assert.ok(seen.indexOf('loads again') > seen.indexOf('owner taps systemDateApply'), 'no window is loaded while the days run');
});
