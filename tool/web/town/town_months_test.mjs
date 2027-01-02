// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests of the town for the month of a member: a pass that is paid on its day and billed with the rest of the month, and
// a month that was billed too early. With a tiny town of their own.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { ACTS, wayOf } from './acts.mjs';
import { Book } from './book.mjs';
import { figuresOf } from './compare.mjs';
import { earlyBill } from './months.mjs';
import { readScenario } from './reader.mjs';
import { Doubt, stopIn } from './stops.mjs';

/** The name of the bill that the app of these tests gives. */
const BILL = 'INV-2031-0007';

/** Ada buys a pass on the 1st, pays it the same day, and has parked three times by the end of the month. */
const TOWN = {
  People: [['ID', 'Name', 'Test email'], [['P1', 'Bea Baker', 'b@example.test'], ['P2', 'Ada Moss', 'a@example.test']]],
  Roles: [['Person', 'Space'], [['Bea Baker', 'BA'], ['Ada Moss', 'BA']]],
  Workspaces: [['ID', 'Business', 'Owner'], [['BA', 'Baker', 'Bea Baker']]],
  Documents: [['ID', 'Seller', 'Buyer', 'Issued', 'EUR', 'CCY', 'Description', 'Due'], [
    ['F1', 'BA', 'Ada', '2031-01-01', 120, 'EUR', 'Pass · 10 half-days', '2031-01-01'],
    ['F2', 'BA', 'Ada', '2031-01-31', 7, 'EUR', 'Desk 0 + parking 3 × 2 + kiosk 1', '2031-02-07']]],
  Calendar: [['ID', 'Date', 'Start', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'], [
    ['E1', '2031-01-01', '06:59', 'BA', 'Document', 'Ada', 'F1 · Pass · 10 half-days', 'Ada1', 120],
    ['E2', '2031-01-01', '07:00', 'BA', 'Pass', 'Ada', 'Activate', 'Ada1', 10],
    ['E3', '2031-01-01', '23:00', 'BA', 'Settlement', 'Ada', 'F1 · SEPA', 'Ada1', 120],
    ['E4', '2031-01-01', '23:02', 'BA', 'Bank match', 'Ada', 'F1 · SEPA', 'Ada1', 120],
    ['E5', '2031-01-31', '20:30', 'BA', 'Document', 'Ada', 'F2 · Desk 0 + parking 3 × 2 + kiosk 1', 'Ada01', 7]]],
};
Object.assign(TOWN, { Tickets: [['Space', 'Date', 'Batch', 'Receipt'], []], Time: [['Entry', 'Basis'], []] }); // the reader asks for both
const PLAN = { id: 'BA', name: 'Baker UAT', owner: { id: 'P1' }, outfit: { rules: { parking: 'Parking', passes: [{ name: '10 half-days', halfDays: '10', price: '120' }] } } };

/** The town with a book and one window, whose page knows the bill and the payment; what is typed and pressed is in [seen]. */
function scene(t, { there = [], pass = false } = {}) {
  const seen = [];
  const words = ['Invoice ' + BILL, 'Ada Moss €127.00', 'Ada Moss €7.00', '€7.00', 'button: Account · 1 movement, 1 to do'];
  const app = new Proxy({ amount: async () => 700, layout: async () => ({ panes: [] }), words: async () => words.filter((one) => !one.startsWith('Ada Moss') || seen.some((did) => did.includes('Issue'))).concat(there), // no bill before one is issued
    has: async (what) => pass && what.startsWith('carnetsTitle\ncarnetBalance') }, {
    get: (known, name) => (name === 'then' ? undefined : known[name] ?? (async (...what) => { seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' ')); })),
  });
  const person = { place: 'business', inside: 'Baker UAT', who: 'P1', step: (_, act) => act(app) };
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'town-months-'));
  const book = new Book(path.join(folder, 'book.jsonl'), 'here');
  t.after(() => { book.close(); fs.rmSync(folder, { recursive: true }); });
  const said = (key, values) => (key === 'billInvoiceCard' ? 'Invoice ' + values.number : [key, ...Object.values(values ?? {})].join(' '));
  book.write('setup/P1/account', { state: 'done', gave: {} });
  const context = { file: TOWN, book, t: said, log: () => {}, giveWay: async () => {}, windows: { of: async () => person, server: async () => 'http://127.0.0.1:1' } };
  const all = readScenario(TOWN);
  /** Takes the line [id] by the way there is for it, and says whether there is one. */
  const live = async (id) => {
    const line = all.find((one) => one.id === id);
    const the = { line, plan: PLAN, all: all.filter((one) => one.date === line.date) };
    const act = wayOf(context, the, ACTS);
    await act?.(context, the);
    return !!act;
  };
  return { seen, book, live };
}

test('a pass that is paid on its day is billed at the end of the month, and its payment is matched then', async (t) => {
  const { seen, book, live } = scene(t);
  assert.ok(await live('E1'));
  assert.ok(seen.includes('tap 10 half-days'));
  assert.ok(!seen.some((one) => one.includes('invoiceIssueAmount'))); // the month stays open for what comes later
  assert.ok(await live('E3'));
  assert.ok(seen.some((one) => one.includes('F1 Ada')), 'the payment is read in');
  assert.ok(!await live('E4')); // nothing to match it with yet
  assert.deepEqual(figuresOf(TOWN, book, 'BA', '2031-01-01'), { invoiced: 0, received: 0, owed: 0, toPay: 0, open: ['E1', 'E3'] });

  assert.ok(await live('E5'));
  assert.equal(seen.filter((one) => one === 'tap a11yIncrease').length, 2); // three times parked
  assert.ok(seen.includes('tap invoiceIssueAmount €127.00'), 'the bill has the pass and the rest of the month');
  assert.ok(seen.includes('tap bankReviewConfirmPartial €120.00'));
  assert.equal(book.of('E4').state, 'done');
  assert.equal(book.of('E1').gave.number, BILL);
  assert.deepEqual(figuresOf(TOWN, book, 'BA', '2031-01-31'), { invoiced: 12700, received: 12000, owed: 700, toPay: 0, open: [] });
});

test('where the month was billed early, its end goes onto an invoice of its own and nothing onto the month', async (t) => {
  const { seen, book, live } = scene(t);
  book.write(earlyBill(PLAN, { id: 'P2' }, '2031-01-01'), { state: 'done', gave: { number: 'INV-2031-0001' } });
  assert.ok(await live('E5'));
  assert.ok(seen.includes('fill standaloneInvoiceLinePrice 7.00'));
  assert.ok(seen.some((one) => one.startsWith('fill standaloneInvoiceLineDescription F2 ')));
  assert.ok(!seen.some((one) => /invoiceIssueAmount|memberPageAddService/.test(one)));
  assert.deepEqual(book.of('E5').gave, { number: BILL });
});

test('before a pass is sold: one that is still whole, and that no line of the book sold, ends the run', async (t) => {
  const strange = scene(t, { pass: true });
  await assert.rejects(strange.live('E1'), (e) => stopIn(e) instanceof Doubt && /E2: "Ada Moss" has a pass that is still whole, and it is not known who made it/.test(e.message));
  assert.ok(!strange.seen.some((one) => one.startsWith('tap carnetSell')), 'nothing is sold');
  const own = scene(t, { pass: true });
  own.book.write('E2', { state: 'started' }); // a run was stopped while it sold this one
  await own.live('E1');
  assert.ok(own.book.of('E2').found);
  assert.ok(!own.seen.some((one) => one.startsWith('tap carnetSell')));
});

test('before a month is billed: a bill of the member that the book does not know ends the run, and nothing is issued', async (t) => {
  const strange = scene(t, { there: ['Ada Moss €7.00 paid'] });
  await assert.rejects(strange.live('E5'), (e) => stopIn(e) instanceof Doubt && /E5: "Ada Moss" has the bill INV-2031-0007, and it is not known who made it/.test(e.message));
  assert.ok(!strange.seen.some((one) => one.includes('invoiceIssueAmount')), 'no second bill');
  const own = scene(t, { there: ['Ada Moss €7.00 paid'] });
  own.book.write('E5', { state: 'started' }); // a run was stopped while it billed this month
  await own.live('E5');
  assert.deepEqual([own.book.of('E5').gave, own.book.of('E5').found], [{ number: BILL }, true]);
  assert.ok(!own.seen.some((one) => one.includes('invoiceIssueAmount')));
});
