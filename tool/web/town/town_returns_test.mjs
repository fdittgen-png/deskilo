// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What comes back: the credit note for an invoice, the money that goes back to the customer, and the credit note of a supplier.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { figuresOf } from './compare.mjs';
import { needsOf } from './needs.mjs';
import { bringRefund } from './moneyback.mjs';
import { credit, creditOf, payBack, takeSupplierCredit } from './returns.mjs';
import { bill } from './trade.mjs';

/** The shop sold a lamp that came back, and its supplier takes back the bill for it. */
const file = {
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Due', 'Link'], [
    ['F1', 'LA', 'Bo', 'Lamp', 65, 'EUR', '', 'O1'], ['F2', 'Light South', 'LA', 'Lamp', 36, 'EUR', '', 'O1'],
    ['CN-F1', 'LA', 'Bo', 'Return against F1', -65, 'EUR', '', 'O1'], ['CN-F2', 'Light South', 'LA', 'Refund against F2', -36, 'EUR', '', 'O1']]],
  Calendar: [['ID', 'Date', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'], [
    ['A1', '2031-01-02', 'LA', 'Document', 'Bo', 'F1 · Lamp', 'O1', 65], ['A2', '2031-01-02', 'LA', 'Document', 'Light South', 'F2 · Lamp', 'O1', 36],
    ['A3', '2031-01-03', 'LA', 'Return request', 'Bo', 'RMA-F1 · wrong colour', 'O1', 1], ['A4', '2031-01-04', 'LA', 'Credit note', 'Bo', 'CN-F1 · reverse F1', 'O1', -65],
    ['A5', '2031-01-04', 'LA', 'Credit note', 'Light South', 'CN-F2 · F2', 'O1', -36], ['A6', '2031-01-05', 'LA', 'Refund', 'Bo', 'CN-F1 · card refund', 'O1', 65],
    ['A7', '2031-01-06', 'LA', 'Refund', 'Light South', 'CN-F2 · SEPA refund', 'O1', 36]]],
};
const plan = { id: 'LA', name: 'Lamps UAT', outfit: {} };
const lines = file.Calendar[1].map(([id, date, business, kind, party, detail, link, qty]) => ({ id, date, business, kind, party, detail, link, qty }));
const the = (id) => ({ line: lines.find((one) => one.id === id), plan, all: lines });

/** Does [act] for the line [id] in a window that shows [words], and answers what was done in it and what the book got. */
async function doneBy(act, id, words, step = 'act') {
  const seen = [];
  let gave;
  const app = new Proxy({ words: async () => words, has: async (what) => words.includes(what) }, {
    get: (known, name) => (name === 'then' ? undefined : known[name] ?? (async (...what) => { seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' ')); })),
  });
  const context = {
    file, t: (key, values) => (key === 'invoiceCreditNoteIssued' ? 'Credit note ' + values.number + ' issued.' : key),
    book: { of: (one) => ({ state: 'done', gave: { number: { A1: 'INV-2031-0001', A4: 'CN-2031-0001' }[one] } }), once: async (_, all) => { gave = await all[step](); } },
  };
  await act(context, the(id), async () => ({ step: (_, step) => step(app) }));
  return { seen, gave };
}

test('a credit note belongs to the document that it corrects, and waits for it', () => {
  assert.deepEqual([creditOf(file, the('A4').line).corrects, creditOf(file, the('A4').line).cents, creditOf(file, the('A1').line)], ['F1', 6500, undefined]);
  const context = { file, book: { of: () => undefined } };
  assert.deepEqual(['A4', 'A5', 'A6', 'A7'].map((id) => wayOf(context, the(id))), [credit, takeSupplierCredit, payBack, bringRefund]);
  assert.deepEqual(['A4', 'A5', 'A6'].map((id) => needsOf(context, the(id))), [['A1'], ['A2'], ['A4']]);
  assert.deepEqual(needsOf(context, the('A7')), ['A5'], 'a supplier pays back what his credit note says');
});

test('the customer is credited the whole invoice only for the amount of the scenario, with what they said as the reason', async () => {
  const { seen, gave } = await doneBy(credit, 'A4', ['Credit note CN-2031-0001 issued.']);
  assert.deepEqual(gave, { number: 'CN-2031-0001', corrects: 'INV-2031-0001' });
  assert.ok(seen.includes('fill creditReasonNote wrong colour'), seen.join('\n'));
  assert.ok(seen.indexOf('see €65.00') < seen.indexOf('tap invoiceCreditNoteSubmit') && seen.includes('see €65.00'), 'the amounts are read before it is issued');
});

test('the money goes back by card where the scenario says so, and a stopped run pays only while the whole of it is still offered', async () => {
  assert.ok((await doneBy(payBack, 'A6', [])).seen.includes('tap paymentMethodCard'), 'the ways are taps, no list');
  assert.equal((await doneBy(payBack, 'A6', ['payBackAction', 'payBackIntro'], 'look')).gave, null);
  await assert.rejects(doneBy(payBack, 'A6', ['payBackAction', 'less'], 'look'), /not known whether/);
  await assert.rejects(doneBy(payBack, 'A6', [], 'look'), /not known whether/);
});

test('a credit note whose number the page does not say ends the run, so that nobody issues a second one', async () => {
  await assert.rejects(doneBy(credit, 'A4', ['Lines']), /does not say the number/);
});

test('the money goes back by card on the credit note, and what a supplier takes back is applied to his bill', async () => {
  const back = (await doneBy(payBack, 'A6', [])).seen;
  assert.ok(back.indexOf('tap CN-2031-0001') < back.indexOf('fill payBackAmount 65.00') && back.includes('tap paymentMethodCard'), back.join('\n'));
  assert.ok(back.indexOf('see payBackNothingLeft') < back.lastIndexOf('tap payBackAction'));
  const { seen } = await doneBy(takeSupplierCredit, 'A5', []);
  assert.ok(seen.includes('fill supplierCreditNoteNumber CN-F2') && seen.includes('fill supplierCreditNoteAmount 36.00') && seen.indexOf('tap F2') > 0, seen.join('\n'));
});

test('a credit note lowers what was invoiced in its month, once it is done', () => {
  const done = new Set(['A1', 'A2']), book = { of: (id) => (done.has(id) ? { state: 'done' } : undefined) };
  assert.equal(figuresOf(file, book, 'LA', '2031-01-04').invoiced, 6500);
  done.add('A4');
  assert.equal(figuresOf(file, book, 'LA', '2031-01-04').invoiced, 0);
  assert.equal(figuresOf(file, book, 'LA', '2031-01-03').invoiced, 6500, 'not before its day');
});

test('a bill comes from a supplier of the business: money for wages that the plan leaves out has no way', () => {
  const context = { file, book: { of: () => undefined } }, left = { ...plan, outfit: { leaveOut: ['Light South'] } };
  assert.equal(wayOf(context, the('A2')), bill);
  assert.equal(wayOf(context, { ...the('A2'), plan: left }), null, 'nobody has a record for it that a bill could name');
  const lock = { id: 'A9', kind: 'Lock', business: 'LA', date: '2031-01-31', detail: '' }, all = [the('A1').line, the('A2').line, lock];
  assert.deepEqual(needsOf(context, { line: lock, plan, all }), ['A1', 'A2']);
  assert.deepEqual(needsOf(context, { line: lock, plan: left, all }), ['A1'], 'the month closes without the wages');
});
