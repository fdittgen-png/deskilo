// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A try of something that the app must refuse is passed only by the words of the refusal, and never by a page that says nothing.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { finds, tryRefusals, TRIES } from './refusals.mjs';

const t = (key, values = {}) => key + Object.values(values).map((value) => ' ' + value).join('');
const searching = (answer) => ({ press: async () => {}, fill: async () => {}, idle: async () => {}, sleep: async () => {}, hasField: async () => true, words: async () => answer });

test('a search finds somebody, finds nobody, or says nothing and ends the try', async () => {
  assert.equal(await finds(searching(['button: Ada Low Member']), t, 'Ada Low'), true);
  assert.equal(await finds(searching(['searchNothing Ada Low']), t, 'Ada Low'), false);
  await assert.rejects(finds(searching(['field: Search']), t, 'Ada Low'), /says nothing about "Ada Low"/);
});

/** Somebody who stands in [inside] and finds there only [known]. */
const person = (inside, known) => {
  let asked = '';
  const app = { ...searching(), fill: async (_, words) => { asked = words; }, words: async () => [known.includes(asked) ? 'button: ' + asked : 'searchNothing ' + asked] };
  return { who: 'P001', inside, app, step: async (_, act) => act(app) };
};

test('a project that the business itself does not find proves nothing about who may not see it', async () => {
  const plan = { id: 'AR', name: 'Atelier UAT', owner: { id: 'P001' } };
  const people = { ID: 'P005', Name: 'Ada Low' };
  const windows = { P001: person(plan.name, ['Mill']), P005: person(plan.name, []) };
  const book = { once: async () => {} };
  const context = { t, book, file: { People: [Object.keys(people), [Object.values(people)]] }, log: () => {}, windows: { of: async (id) => windows[id] } };
  const line = { in: 'AR', try: 'project', who: 'P005', project: 'Mill' };
  assert.deepEqual(await tryRefusals(context, [plan], [line]), ['AR  project  refused: searchNothing Mill']);
  await assert.rejects(tryRefusals(context, [plan], [{ ...line, project: 'Barn' }]), /proves nothing/);
  windows.P005 = person(plan.name, ['Mill']);
  await assert.rejects(tryRefusals(context, [plan], [line]), /P005 finds "Mill"/);
});

test('a try that nobody wrote is named, and nothing is done', async () => {
  await assert.rejects(tryRefusals({ log: () => {} }, [], [{ in: 'AR', try: 'theft' }]), new RegExp('"theft" is no try: ' + Object.keys(TRIES).join(', ')));
});
