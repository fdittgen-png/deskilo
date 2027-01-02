// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever goes into a business gets there from the page for signing in too, and is not asked without an end.
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { enter } from './setup.mjs';

/** A window that says [pages] one after the other, each time the password went out, and what was done in it. */
function windowOf(pages) {
  const done = [];
  const person = {
    who: 'P1', email: 'ann@example.test', password: 'secret of the test',
    app: {
      words: async () => pages[Math.min(done.filter((one) => one === 'tap authSignInButton').length, pages.length - 1)],
      fill: async (label) => { done.push('fill ' + label); }, tap: async (label) => { done.push('tap ' + label); }, idle: async () => {}, reload: async () => {},
    },
    step: (_, act) => act(person.app),
  };
  return { person, done };
}
const SIGN_IN = ['DesKilo', 'field: authEmailLabel', 'field: authPasswordLabel', 'button: authSignInButton'];
const context = { t: (key) => key, fault: () => {}, windows: { server: async () => 'http://127.0.0.1:54321' } };

test('a sign-in that the server has replaced is made anew, and the way goes on', async () => {
  const { person, done } = windowOf([SIGN_IN, ['spaceBackToMe', 'Lamps UAT', 'uxTestSpaceHint']]);
  await enter(person, context, 'Lamps UAT');
  assert.deepEqual(done, ['fill authEmailLabel', 'fill authPasswordLabel', 'tap authSignInButton']);
  assert.equal(person.inside, 'Lamps UAT');
});

test('a page that goes on asking for the password ends the way', async () => {
  const { person, done } = windowOf([SIGN_IN]);
  await assert.rejects(enter(person, context, 'Lamps UAT'), /still asks for the sign-in/);
  assert.equal(done.filter((one) => one.startsWith('tap')).length, 2);
});

test('the way from the own calendar goes over the list of places: there the business is only a filter', async () => {
  const done = [], pages = { calendar: ['meCalendarAllBusinesses', 'checkbox: Lamps UAT · Test'], places: ['Lamps UAT Owner', 'button: mySpacesOpenTest', 'button: spaceOptions'], inside: ['spaceBackToMe', 'Lamps UAT', 'uxTestSpaceHint'] };
  let now = 'calendar';
  const app = { words: async () => pages[now], idle: async () => {}, tap: async (label) => { done.push(label); now = label === 'meMySpaces' ? 'places' : 'inside'; } };
  await enter({ who: 'P1', app, step: (_, act) => act(app) }, context, 'Lamps UAT');
  assert.deepEqual(done, ['meMySpaces', 'mySpacesOpenTest']);
});
