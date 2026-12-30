// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice of a date: the server of the town tells no open window of it, so the robot loads each one again.
import assert from 'node:assert/strict';
import test from 'node:test';
import { chooseDate } from './setup.mjs';
import { Windows } from './windows.mjs';

/** A window of [who] that writes what is done in it into [seen]; its page has a button for the time and the mark of a test business. */
function windowOf(who, seen) {
  const words = ['button: 10:15', 'spaceBackToMe', 'Test', 'The town UAT', 'uxTestSpaceHint'];
  const app = new Proxy({
    words: async () => words, has: async () => true, see: async () => ({ text: '' }), locate: async () => ({}),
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
