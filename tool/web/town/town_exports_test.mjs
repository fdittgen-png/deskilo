// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests of the town for the accounting file that goes to the accountant, with a tiny town of their own.
import assert from 'node:assert/strict';
import test from 'node:test';
import { FEC_COLUMNS } from '../walk/french/fec.mjs';
import { ACTS, wayOf } from './acts.mjs';
import { makeFile, wrongIn } from './exports.mjs';
import { Difference, stopIn } from './stops.mjs';

const row = (entry, account, ref, debit, credit) => FEC_COLUMNS.map((name) => ({ JournalCode: entry.split(' ')[0], EcritureNum: entry.split(' ')[1], EcritureDate: '20310110', CompteNum: account, PieceRef: ref, Debit: debit, Credit: credit })[name] ?? '').join('\t');
const fileOf = (...rows) => '\uFEFF' + [FEC_COLUMNS.join('\t'), ...rows].join('\r\n') + '\r\n';
const sold = (number, amount) => [row('VE ' + number, '411000', number, amount, '0,00'), row('VE ' + number, '706000', number, '0,00', amount)];
const paid = (number, amount) => [row('BQ ' + number, '512000', number, amount, '0,00'), row('BQ ' + number, '411000', number, '0,00', amount)];

test('the accounting file holds every invoice once, balances, and says what the customers owe', () => {
  const good = fileOf(...sold('INV-2031-0001', '100,00'), ...sold('INV-2031-0002', '20,50'), ...paid('INV-2031-0001', '100,00'));
  assert.deepEqual(wrongIn(good, { numbers: ['INV-2031-0001', 'INV-2031-0002'], owed: 2050 }), []);
  assert.match(wrongIn(good, { numbers: ['INV-2031-0003'], owed: 2050 })[0], /INV-2031-0003 stands .* 0 times/);
  assert.match(wrongIn(good, { numbers: [], owed: 0 })[0], /owe €20\.50 .* not €0\.00/);
  const twice = fileOf(...sold('INV-2031-0001', '100,00'), ...sold('INV-2031-0001', '100,00').map((one) => one.replace('VE\t', 'VX\t')));
  assert.match(wrongIn(twice, { numbers: ['INV-2031-0001'], owed: 20000 })[0], /2 times/);
  assert.match(wrongIn(fileOf(row('VE 1', '411000', '1', '5,00', '0,00')), { numbers: [], owed: 500 })[0], /do not balance: VE 1/);
});

test('the owner names the file after the business, has it made twice, and another file the second time ends the run', async () => {
  const good = fileOf(...sold('INV-2031-0001', '100,00')), did = [], kept = {};
  const plan = { id: 'BA', name: 'The hall UAT', owner: { id: 'P9', name: 'Ada' }, outfit: { identity: { vatId: 'FR53999999915' } } };
  const file = { Documents: [['ID', 'Seller', 'Buyer', 'EUR', 'CCY'], [['F1', 'BA', 'Bo', 100, 'EUR']]], Calendar: [['ID', 'Space', 'Date', 'Action', 'Detail'], [['E1', 'BA', '2031-01-10', 'Document', 'F1 · Dues']]] };
  const run = async (texts) => {
    const app = { press: async () => {}, idle: async () => {}, see: async () => {}, words: async () => [], layout: async () => ({ panes: [] }), has: async () => false,
      tap: async (what) => void did.push(what), fill: async (field, value) => void did.push(field + ' ' + value), download: async () => ({ name: 'x.txt', text: texts.shift() }) };
    const person = { who: 'P9', place: 'business', inside: plan.name, app, step: (_, act) => act(app) };
    const book = { of: (id) => (id === 'E1' ? { state: 'done', gave: { number: 'INV-2031-0001' } } : undefined), once: async (id, { act }) => { kept[id] = await act(); } };
    await makeFile({ book, file, t: (key) => key, windows: { of: async () => person, server: async () => 'http://127.0.0.1:1' } }, { line: { id: 'X1', kind: 'Export', business: 'BA', date: '2031-01-31' }, plan });
  };
  await run([good, good]);
  assert.ok(did.includes('legalIdentityLegalIdNamed 999999915'), did.join(', '));
  assert.deepEqual(kept.X1, { name: 'x.txt', rows: 2, compared: { invoices: 1, owed: 10000 } });
  await assert.rejects(run([good, good.replaceAll('20310110', '20310111')]), (e) => stopIn(e) instanceof Difference);
  assert.equal(wayOf({}, { line: { kind: 'Export' }, plan }), makeFile);
  assert.equal(wayOf({}, { line: { kind: 'Export' }, plan: { ...plan, outfit: {} } }), null, 'a business without a number has no such file');
  assert.ok(ACTS.Export[0].act.last, 'it is made once the day is over');
});
