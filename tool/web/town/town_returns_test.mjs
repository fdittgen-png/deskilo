// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What comes back: the credit note for an invoice, the money that goes back to the customer, and the credit note of a supplier.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { figuresOf } from './compare.mjs';
import { needsOf } from './needs.mjs';
import { bringRefund } from './moneyback.mjs';
import { credit, fillCredit, creditedBeforePaid, creditOf, payBack, payCredited, takeSupplierCredit } from './returns.mjs';
import { explainedIn } from './stops.mjs';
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
  await assert.rejects(doneBy(payBack, 'A6', ['Ada -€65.00 invoicingStatusTakenOff'], 'look'), (e) => !!explainedIn(e), 'a note that only lowered an unpaid invoice has nothing to pay back');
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

test('a bill that the supplier took back asks for nothing, and paid all the same it is still not below nothing', () => {
  const paid = { ...file, Calendar: [file.Calendar[0], [...file.Calendar[1], ['A8', '2031-01-05', 'LA', 'Bank match', 'Light South', 'F2 · SEPA', 'O1', -36]]] };
  const done = new Set(['A2']), book = { of: (id) => (done.has(id) ? { state: 'done' } : undefined) };
  const toPay = () => figuresOf(paid, book, 'LA', '2031-01-06').toPay;
  assert.equal(toPay(), 3600);
  done.add('A5');
  assert.equal(toPay(), 0, 'the credit note is applied to the bill');
  done.add('A8');
  assert.equal(toPay(), 0, 'the supplier owes the money, and no bill is less than nothing');
});

test('a payment that crossed the credit note of its bill is matched between taking the note back and recording it again', async () => {
  const line = { id: 'A8', kind: 'Bank match', business: 'LA', date: '2031-01-05', party: 'Light South', detail: 'F2 · SEPA' }, all = [line], seen = []; // a day knows its own lines only
  const book = { of: (id) => (id === 'A5' ? { state: 'done', gave: {} } : undefined), once: async (id, { act }) => { seen.push('book ' + id); await act(); } };
  const app = new Proxy({}, { get: (_, name) => (name === 'then' ? undefined : async (...what) => { seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' ')); }) });
  const context = { file, book, t: (key) => key };
  assert.equal(creditedBeforePaid(context, { line, plan, all }).id, 'A5');
  assert.equal(creditedBeforePaid({ file, book: { of: () => undefined } }, { line, plan, all }), undefined, 'a note that is not recorded changes nothing');
  await payCredited(context, { line, plan, all }, async () => { seen.push('pays'); }, async () => ({ step: (_, step) => step(app) }));
  const at = (what) => seen.indexOf(what);
  assert.ok(at('see supplierCreditNoteTakenBack') >= 0 && at('see supplierCreditNoteTakenBack') < at('pays') && at('pays') < at('tap supplierCreditNoteSaveApply'), seen.join('\n'));
  assert.ok(seen.includes('fill supplierCreditNoteDate 04/01/2031'), seen.join('\n'));
});

test('a bill comes from a supplier of the business: money for wages that the plan leaves out has no way', () => {
  const context = { file, book: { of: () => undefined } }, left = { ...plan, outfit: { leaveOut: ['Light South'] } };
  assert.equal(wayOf(context, the('A2')), bill);
  assert.equal(wayOf(context, { ...the('A2'), plan: left }), null, 'nobody has a record for it that a bill could name');
  const lock = { id: 'A9', kind: 'Lock', business: 'LA', date: '2031-01-31', detail: '' }, all = [the('A1').line, the('A2').line, lock];
  assert.deepEqual(needsOf(context, { line: lock, plan, all }), ['A1', 'A2']);
  assert.deepEqual(needsOf(context, { line: lock, plan: left, all }), ['A1'], 'the month closes without the wages');
});

test('a credit note that names no document takes back the one of its link and its amount, and a part of one the last bill between the two', () => {
  const town = (note, invoice = 86) => ({
    Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Due', 'Link', 'Issued'], [
      ['XF0', 'LA', 'Bo', 'Lesson before', 90, 'EUR', '', 'O0', '2030-12-01'], ['XF1', 'LA', 'Bo', 'Lesson billed too early', invoice, 'EUR', '', 'O1', '2031-01-01'],
      ['XF2', 'LA', 'Bo', 'Credit note', note, 'EUR', '', 'O1', '2031-01-02'], ['XF3', 'Bank', 'LA', 'Money back', -86, 'EUR', '', 'O1', '2031-01-02'], ['XF4', 'LA', 'Bo', 'Lesson after', 90, 'EUR', '', 'O4', '2031-01-03']]],
    Calendar: [['ID', 'Date', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'], [['A1', '2031-01-02', 'LA', 'Credit note', 'Bo', 'XF2 · Credit note', 'O1', note]]],
  });
  const of = (file, detail) => creditOf(file, { detail });
  assert.deepEqual([of(town(-86), 'XF2 · Credit note').corrects, of(town(-86), 'XF2 · SEPA refund').cents], ['XF1', 8600]);
  const part = of(town(-10), 'XF2 · Credit note');
  assert.deepEqual([part.corrects, part.part, part.cents, of(town(-86), 'XF2 · Credit note').part], ['XF1', true, 1000, false]);
  assert.equal(of(town(-95), 'XF2 · Credit note'), undefined, 'more than any bill');
  assert.equal(of(town(-86), 'XF1 · Lesson'), undefined, 'an invoice is no credit note');
  assert.equal(of(town(-86), 'XF3 · Money back'), undefined, 'money that no credit note stands for');
});

test('a part of a bill is credited as a share of its one line, for the form takes quantities', async () => {
  const seen = [], t = (key, v = {}) => (key === 'invoiceCreditNoteLineLabel' ? v.line + ': up to ' + v.left : key);
  const form = (...words) => new Proxy({}, { get: (_, name) => (name === 'then' ? undefined : async (...what) => {
    if (name === 'words') return words;
    seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' '));
  }) });
  await fillCredit(form('field: Rent May: up to 1 month', 'Rent May: up to 1 month'), t, { number: 'INV-1', cents: 1000, reason: 'closed', part: 1000 / 108000 });
  assert.ok(seen.includes('fill Rent May: up to 1 month 0.009259') && !seen.includes('tap invoiceCreditNoteAll') && seen.at(-1).startsWith('see '), seen.join('\n'));
  await assert.rejects(fillCredit(form('Rent: up to 1 month', 'Heating: up to 1 month'), t, { number: 'INV-1', cents: 1000, reason: 'closed', part: 0.1 }), /has 2/);
});
