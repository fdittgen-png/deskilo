// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The wages of a business of the town: their hours are compared, no bill is asked for them, and their money leaves the bank
// with a word for what it is. The page of the bank is a stand-in that writes down each word that is tapped or typed.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { needsOf } from './needs.mjs';
import { readScenario } from './reader.mjs';
import { settle } from './trade.mjs';
import { compareWageHours, setAside } from './wages.mjs';
import { asideOf } from './unbilled.mjs';
import { bring, outfitOf } from './outfit.mjs';

const CALENDAR = ['ID', 'Date', 'Start', 'End', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'];
const row = (id, kind, party, detail, qty) => [id, '2031-01-31', '23:00', '', 'BA', kind, party, detail, '01', qty];
const file = {
  Workspaces: [['ID', 'Business'], [['BA', 'Bakery']]], Tickets: [['Batch'], []], Time: [['Entry', 'Basis'], []],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Link'], [['F1', 'Wage office', 'BA', 'Ada • oven · payroll funding', 2000, 'EUR', '01']]],
  Calendar: [CALENDAR, [
    row('E1', 'Payroll', 'Ada • oven', 'Approve shifts', 147), row('E2', 'Document', 'Wage office', 'F1 · Ada • oven · payroll funding', 2000),
    row('E3', 'Settlement', 'Wage office', 'F1 · payroll', 2000), row('E4', 'Bank match', 'Wage office', 'F1 · payroll', -2000),
  ]],
};
const plan = { id: 'BA', owner: { id: 'P1' }, outfit: { leaveOut: ['Wage office'], projects: [{ name: 'Shifts', basis: ['Payroll'], team: [] }] } };
const lines = readScenario(file);
const line = (id) => lines.find((one) => one.id === id);

test('the hours and the money of a wage have a way, and its document is no bill', () => {
  const book = { of: () => undefined };
  assert.equal(line('E2').as, 'note');
  assert.equal(wayOf({ file, book }, { line: line('E1'), plan }), compareWageHours);
  assert.equal(wayOf({ file, book }, { line: line('E3'), plan }), settle);
  assert.equal(wayOf({ file, book }, { line: line('E4'), plan }), setAside);
});

test('the movement of a wage is set aside with its word, and one that is aside already is left alone', async () => {
  for (const [state, aside] of [['bankLineOpen', true], ['bankLineMoneyOut', true], ['bankLineSetAside', false]]) {
    const did = [], kept = {};
    const app = new Proxy({}, { get: (_, name) => async (...words) => (name === 'words' ? ['31 Jan 2031 F1 Wage office ' + state] : void did.push([name, ...words.filter((one) => typeof one === 'string')].join(' '))) });
    const book = { of: () => undefined, once: async (id, { look, act }) => { kept[id] = await look(true) ?? await act(); } };
    await setAside({ book, file, t: (key) => key, windows: { scroll: async () => {} } }, { line: line('E4'), plan }, { asOwner: async () => ({ who: 'P1', step: (_, act) => act(app) }) });
    assert.deepEqual(kept.E4, { aside: 'bankSetAsideKindOther' });
    assert.equal(did.includes('fill bankSetAsideNoteLabel Ada • oven · payroll funding'), aside);
  }
});

test('what an owner takes, a tax and the rate of a loan have no bill, and the fee of the bank has one', () => {
  const kinds = { 'Owner’s withdrawal May': 'Private', 'VAT April': 'Tax', 'Contributions on April receipts · 25.8%': 'Tax', 'Oven loan · principal 182, interest 18': 'Other', 'Chargeback debited · in dispute': 'Returned', 'Manager’s remuneration May': 'Other' };
  for (const [said, kind] of Object.entries(kinds)) assert.equal(asideOf(said), 'bankSetAsideKind' + kind, said);
  for (const said of ['Account fees May', 'Chargeback returned', 'Business insurance quarter 2', undefined]) assert.equal(asideOf(said), undefined, said);
});

test('a later part of the scenario has its documents read, and its new names come with a second file', async () => {
  const doc = (id, seller, buyer) => [id, seller, buyer, 'Paint', 10, 'EUR', ''];
  const later = { ...file, Workspaces: [['ID', 'Business', 'Opening EUR'], [['BA', 'Bakery', 0]]], Documents: [file.Documents[0], [doc('XF1', 'Cy Paints', 'BA'), doc('F1', 'Mill', 'BA'), doc('XF2', 'Mill', 'BA')]] };
  assert.deepEqual(outfitOf(later, { id: 'BA', outfit: {} }).suppliers, [{ name: 'Mill' }, { name: 'Cy Paints' }], 'who was there before stands first');
  const bought = { id: 'N1', kind: 'Document', business: 'BA', date: '2031-05-03', party: 'Cy Paints', detail: 'XF1 · Paint', link: 'N1', qty: 10 };
  assert.equal(wayOf({ file: later, book: { of: () => undefined } }, { line: bought, plan })?.name, 'bill');
  const did = [], kept = { 'setup/BA/suppliers': { state: 'done', gave: { count: 1 } } };
  const app = new Proxy({}, { get: (_, name) => async (...words) => (name === 'words' ? [] : name === 'has' ? true : void did.push([name, ...words.filter((one) => typeof one === 'string')].join(' '))) });
  const person = { step: (_, act) => act(app) }, book = { of: (id) => kept[id], once: async (id, { act }) => { kept[id] ??= { state: 'done', gave: await act() }; } };
  const all = [{ name: 'Mill' }, { name: 'Cy Paints' }];
  await bring({ book, t: (key) => key }, person, 'setup/BA', 'suppliers', all);
  await bring({ book, t: (key) => key }, person, 'setup/BA', 'suppliers', all);
  await bring({ book, t: (key) => key }, person, 'setup/BA', 'suppliers', [...all, { name: 'Dee Flour' }]);
  const files = did.filter((words) => words.startsWith('upload'));
  assert.equal(files.length, 2);
  assert.match(files[1], /S003,Dee Flour/);
  assert.doesNotMatch(files[1], /Cy Paints/);
  assert.match(files[0], /S002,Cy Paints/);
  assert.doesNotMatch(files[0], /Mill/);
  assert.ok(did.includes('tap deploymentKindMasterData'));
});

test('a payment without a bill waits for none, and its match waits for the payment alone', () => {
  const context = { file, book: { of: () => undefined } };
  assert.deepEqual(['E3', 'E4'].map((id) => needsOf(context, { line: line(id), plan, all: lines })), [[], ['E3']]);
});
