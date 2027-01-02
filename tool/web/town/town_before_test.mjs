// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a step that sells, bills or pays looks for before it is taken, and what stops it; how a supplier is paid; the
// room of one class; which memberships count as valid. With a tiny town of its own.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { ACTS, wayOf } from './acts.mjs';
import { mayHave, numbersOf, statementsIn, throughStatements } from './before.mjs';
import { Book } from './book.mjs';
import { holding, roomOf } from './classes.mjs';
import { figuresOf } from './compare.mjs';
import { live } from './days.mjs';
import { matchesMissed } from './corrections.mjs';

const PLAN = { id: 'BA', name: 'The hall UAT', owner: { id: 'P9', name: 'Bo Reed', email: 'bo@town.invalid' }, outfit: { studio: {
  room: 'Hall', otherRooms: ['Annexe'], places: '8', classes: [{ name: 'Stretch', on: [{ weekday: 'Tuesday', minute: 1110 }] }], products: [{ name: 'All month' }],
} } };
const FILE = {
  People: [['ID', 'Name', 'Test email'], [['P1', 'Ada Moss', 'ada@town.invalid'], ['P9', 'Bo Reed', 'bo@town.invalid']]],
  Roles: [['ID', 'Space', 'Person'], [['P1', 'BA', 'Ada Moss'], ['P9', 'BA', 'Bo Reed']]],
  Workspaces: [['ID', 'Business'], [['BA', 'The hall UAT']]],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'CCY', 'EUR', 'Link'], [['F1', 'BA', 'Ada', 'All month', 'EUR', 40, 'F1'], ['F2', 'BA', 'Ada', 'Lease 1', 'EUR', 90, 'F2'], ['F3', 'Mill', 'BA', 'Rent', 'EUR', 620, 'F3']]],
  Calendar: [['ID', 'Date', 'Space', 'Action', 'Party', 'Detail'], [
    ['E1', '2031-01-04', 'BA', 'Document', 'Ada', 'F1 · All month'], ['E2', '2031-01-04', 'BA', 'Document', 'Ada', 'F2 · Lease 1'], ['E3', '2031-01-04', 'BA', 'Supplier bill', 'Mill', 'F3 · Rent'],
    ['E4', '2031-01-09', 'BA', 'Settlement', 'Ada', 'F1 · SEPA'], ['E5', '2031-01-09', 'BA', 'Settlement', 'Mill', 'F3 · SEPA'], ['E6', '2031-01-09', 'BA', 'Bank match', 'Mill', 'F3 · SEPA'],
    ['E7', '2031-01-07', 'BA', 'Yoga', 'Bo', 'Stretch · Annexe'], ['E8', '2031-01-04', 'CO', 'Document', 'Ada', 'F9 · Other']]],
};
/** The line [id] of the tiny town as the reader of the scenario gives it. */
const lineOf = (id) => { const [, date, business, kind, party, detail] = FILE.Calendar[1].find((row) => row[0] === id); return { id, date, business, kind, party, detail, start: '10:00' }; };
const PAYMENTS = [lineOf('E4'), lineOf('E5')];

/** A town in which each window shows [words]; what is tapped and uploaded in them stands in "seen". */
function scene(t, words, done = {}) {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'before-'));
  const book = new Book(path.join(folder, 'book.jsonl'), 'here');
  t.after(() => { book.close(); fs.rmSync(folder, { recursive: true }); });
  for (const [id, gave] of Object.entries({ 'setup/P9/account': {}, ...done })) book.write(id, { state: 'done', gave });
  const seen = [];
  const app = new Proxy({
    layout: async () => ({ panes: [] }), words: async () => words, has: async (what) => words.some((one) => one.includes(what)), see: async (what) => ({ text: String(what) }),
    tap: async (what) => void seen.push('taps ' + what), amount: async () => 9000, upload: async (_, name, text) => void seen.push('uploads ' + text),
  }, { get: (own, name) => own[name] ?? (async () => {}) });
  const window = { who: 'P9', place: 'business', inside: PLAN.name, app, expectAmount: async () => {}, step: async (_, act) => act(app) };
  const said = (key, values) => [key, ...Object.values(values ?? {})].join(' ');
  const context = { file: FILE, book, t: said, log: () => {}, giveWay: async () => {}, windows: { server: async () => 'http://127.0.0.1:1', of: async () => window, only: async () => {}, loadAgain: async () => void seen.push('chooses a date') } };
  const run = (id, all = [lineOf(id)]) => { const the = { line: lineOf(id), plan: PLAN, all }; return wayOf(context, the, ACTS)(context, the); };
  return { seen, book, context, run };
}

test('the numbers of a business are those of its own lines, and what was cancelled by hand counts too', (t) => {
  const { context } = scene(t, [], { E1: { number: 'INV-1' }, E8: { number: 'INV-2' }, 'mistake/BA/INV-3': { number: 'INV-3' }, 'mistake/CO/INV-4': { number: 'INV-4' } });
  assert.deepEqual([...numbersOf(context, PLAN)], ['INV-1', 'INV-3']);
});

test('before a sale: an invoice of the client that nobody can explain stops the run, and nothing is sold', async (t) => {
  const { seen, run } = scene(t, ['button: Ada MOSS Due today €40.00', 'button: INV-2031-0001 due 7 Jan €40.00']);
  await assert.rejects(run('E1'), /E1: Ada Moss has the invoice INV-2031-0001, and it is not known who made it/);
  assert.ok(!seen.some((one) => one.includes('deskTaskSell')));
});

test('before a bill: an invoice without the ID of its line stops the run, and the bill of a supplier that is there is not recorded again', async (t) => {
  const words = ['button: Ada Moss €90.00', 'button: INV-2031-0002 €90.00', 'billInvoiceCard INV-2031-0002'];
  const strange = scene(t, words);
  await assert.rejects(strange.run('E2'), /E2: "Ada Moss" has the invoice INV-2031-0002 without F2/);
  assert.ok(!strange.seen.some((one) => one.includes('standaloneInvoiceIssue')));
  const own = scene(t, [...words, 'F2 Lease 1']);
  await own.run('E2');
  assert.deepEqual(own.book.of('E2').gave, { number: 'INV-2031-0002' });
  const bought = scene(t, ['button: Mill F3 4 Jan purchasesStateApproved €620.00']);
  await bought.run('E3');
  assert.ok(bought.book.of('E3').found);
  assert.ok(!bought.seen.some((one) => one.includes('purchaseEntryAdd')));
});

test('before a payment: a statement that the bank has in part stops the run, and one it has whole is not read in again', async (t) => {
  const done = { E1: { number: 'INV-2031-0001' }, E3: { bill: 'F3' } };
  const half = scene(t, ['button: INV-2031-0001 F1 Ada €40.00'], done);
  await assert.rejects(half.run('E4', PAYMENTS), /the bank has only F1 of F1, F3, and it is not known/);
  const whole = scene(t, ['button: INV-2031-0001 F1 Ada €40.00', 'button: F3 Mill -€620.00'], done);
  await whole.run('E4', PAYMENTS);
  assert.deepEqual(whole.book.of('bank/BA/2031-01-09').gave, { lines: ['E4', 'E5'] });
  assert.ok(![...half.seen, ...whole.seen].some((one) => one.startsWith('uploads')));
});

test('a payment to a supplier is money out on the statement, has a way once its bill is there, and pays that bill once', async (t) => {
  const none = scene(t, []);
  assert.equal(wayOf(none.context, { line: lineOf('E5'), plan: PLAN, all: PAYMENTS }, ACTS), null);
  const done = { E1: { number: 'INV-2031-0001' }, E3: { bill: 'F3' } };
  const { seen, run } = scene(t, [], done);
  await run('E5', PAYMENTS);
  assert.ok(seen.includes('uploads Date,Amount,Text\n2031-01-09,40.00,INV-2031-0001 F1 Ada\n2031-01-09,-620.00,F3 Mill\n'), seen.join('; '));
  const open = scene(t, ['button: €620.00 · F3 Mill'], done);
  await open.run('E6');
  assert.ok(open.seen.includes('taps bankOutConfirmBill €620.00 F3'));
  const paid = scene(t, ['button: €620.00 · F3 Mill bankReviewSettles F3'], done);
  await paid.run('E6');
  assert.ok(!paid.seen.some((one) => one.includes('bankOutConfirmBill')) && paid.book.of('E6').found);
});

test('a payment whose invoice was written only after the statement of its day comes with a second one, which has nothing twice', async (t) => {
  const done = { E1: { number: 'INV-2031-0001' }, E3: { bill: 'F3' }, 'bank/BA/2031-01-09': { lines: ['E4'] } };
  const { seen, book, run } = scene(t, [], done);
  await run('E5', PAYMENTS);
  assert.deepEqual(seen.filter((one) => one.startsWith('uploads')), ['uploads Date,Amount,Text\n2031-01-09,-620.00,F3 Mill\n']);
  assert.deepEqual(book.of('bank/BA/2031-01-09').gave, { lines: ['E4', 'E5'] });
  await run('E4', PAYMENTS);
  assert.equal(seen.filter((one) => one.startsWith('uploads')).length, 1);
});

test('a payment between two businesses of the town, for which the buyer has no line, comes with the match and pays the bill', async (t) => {
  const file = { ...FILE, Calendar: [FILE.Calendar[0], [...FILE.Calendar[1].filter(([id]) => id !== 'E5')]] };
  const { seen, context } = scene(t, ['button: €620.00 · F3 Mill'], { E3: { bill: 'F3' } });
  context.file = file;
  const the = { line: lineOf('E6'), plan: PLAN, all: [lineOf('E6')] };
  await wayOf(context, the, ACTS)(context, the);
  assert.deepEqual(context.book.of('bank/BA/2031-01-09').gave, { lines: ['E6'] });
  assert.ok(seen.includes('taps bankOutConfirmBill €620.00 F3'), seen.join('; '));
  const figures = (done) => figuresOf(file, { of: (id) => (done.includes(id) ? { state: 'done' } : undefined) }, 'BA', '2031-01-09');
  assert.deepEqual([figures(['E3']).toPay, figures(['E3', 'E6']).toPay], [62000, 0]);
  assert.ok(figures(['E3']).open.includes('E6'));
});

test('the hire of a room is an invoice with a line of text, like a lease', () => {
  const Documents = [FILE.Documents[0], [['F7', 'BA', 'Shop', 'Workshop room', 'EUR', 70, 'F7'], ['F8', 'BA', 'Shop', 'Salon · 8 classes × 32', 'EUR', 256, 'F8'], ['F9', 'BA', 'Shop', 'Lamp × 2', 'EUR', 9, 'F9']]];
  const way = (detail) => wayOf({ file: { ...FILE, Documents }, book: { of: () => undefined } }, { line: { ...lineOf('E1'), detail }, plan: PLAN, all: [] }, ACTS);
  assert.ok(way('F7 · Workshop room') && way('F8 · Salon · 8 classes × 32'));
  assert.equal(way('F9 · Lamp × 2'), null);
});

test('the scenario says in which room a class of one day is, and a membership that waits for its payment is not valid', () => {
  assert.equal(roomOf(FILE, PLAN, { name: 'Stretch', date: '2031-01-07' }), 'Annexe');
  assert.equal(roomOf(FILE, PLAN, { name: 'Stretch', date: '2031-01-14' }), undefined);
  const rows = ['Ada MOSS All month\nAll month: waits', 'Bo Reed All month: waits'];
  assert.deepEqual(holding(['Ada Moss', 'Bo Reed'], 'All month', rows, 'All month: waits'), ['Ada Moss']);
});

test('two statements of the same days are told apart by their place', () => {
  const day = 'Account · 1 Jan 2031 – 1 Jan 2031';
  assert.deepEqual(statementsIn(['button: ' + day + ' CSV · 1 movement, 1 to do', 'button: Sales', 'button: ' + day + ' CSV · 3 movements, 0 to do']), [{ title: day, nth: 0 }, { title: day, nth: 1 }]);
});

test('the opening balance is ticked by its amount on the page, without going back to the first day', async (t) => {
  const opening = { id: 'E0', date: '2031-01-01', start: '00:10', business: 'BA', kind: 'Opening', qty: 3400, party: 'Bo', detail: '' };
  const days = [{ date: opening.date, id: 'BA', lines: [opening] }];
  const inside = ['spaceBackToMe', PLAN.name, 'uxTestSpaceHint'];
  const right = scene(t, [...inside, 'button: Opening balance €3,400.00'], { 'setup/BA/opening': {} });
  await live(right.context, [PLAN], days);
  assert.deepEqual([right.book.of('E0').state, right.seen.includes('chooses a date')], ['done', false]);
  const wrong = scene(t, [...inside, 'button: Opening balance €340.00'], { 'setup/BA/opening': {} });
  await assert.rejects(live(wrong.context, [PLAN], days), /no movement "Opening balance" has €3,400.00/);
});

test('a statement that the page has only further down is looked at too, and each one once', async () => {
  const days = Array.from({ length: 9 }, (_, i) => 'Account · ' + (9 - i) + ' Feb 2031'), buttons = days.map((day) => 'button: ' + day + ' CSV · 1 movement, 0 to do');
  let top = 0, chosen;
  const tapped = [];
  const app = { press: async () => {}, idle: async () => {}, sleep: async () => {}, see: async () => {}, has: async () => true, tap: async (what) => { if (days.includes(what)) { tapped.push(what); chosen = what; } },
    words: async () => [...buttons.slice(top, top + 4), ...(chosen === days[8] ? ['Opening balance'] : [])], layout: async () => ({ panes: [{ id: 'list' }] }), scroll: async (_, step) => { const old = top; top = step < 0 ? 0 : Math.min(5, top + 2); return top !== old; } };
  assert.ok(await throughStatements(app, (key) => key, (words) => words.includes('Opening balance')));
  assert.deepEqual(tapped, days);
  assert.ok(!await throughStatements(app, (key) => key, (words) => words.includes('nowhere')), 'the end of the list is the end');
});

test('a payment below the edge of the statement is found, and one that failed on its day is matched later', async (t) => {
  const words = ['F1 Ada €40.00'];
  const { seen, book, context } = scene(t, words, { 'bank/BA/2031-01-09': { lines: ['E4', 'E5', 'E6'] }, E3: {}, E5: {} });
  context.windows.scroll = async (who) => { seen.push(who + ' scrolls'); if (!words.includes('F3 Mill bankReviewSettles F3')) words.push('F3 Mill bankReviewSettles F3'); };
  book.write('gap/E6', { state: 'gap' });
  assert.deepEqual(await matchesMissed(context, PLAN, [lineOf('E4'), lineOf('E5'), lineOf('E6')], wayOf), ['E6 F3 of 2031-01-09 matched later']);
  assert.deepEqual([book.of('E6').state, seen.filter((one) => one === 'P9 scrolls').length], ['done', 1]);
});

test('for a payment of one day only the statements that can have it are opened', async () => {
  const days = ['9 Feb 2031 – 9 Feb 2031', '8 Feb 2031 – 8 Feb 2031', '1 Jan 2031 – 31 Jan 2031'].map((one) => 'Account · ' + one), tapped = [];
  const app = { press: async () => {}, idle: async () => {}, sleep: async () => {}, see: async () => {}, has: async () => true, layout: async () => ({ panes: [] }),
    tap: async (what) => { if (what.startsWith('Account')) tapped.push(what); }, words: async () => days.map((day) => 'button: ' + day + ' CSV · 1 movement, 1 to do') };
  assert.ok(!await throughStatements(app, (key) => key, () => false, { day: '2031-02-08' }));
  assert.deepEqual(tapped, days.slice(1), 'one of several days always can have it');
  assert.ok(mayHave('a title without days', '2031-02-08'));
});

test('two statements of one day that say the same word for word are two', async () => {
  const row = 'button: Account · 9 Feb 2031 CSV · 1 movement, 1 to do', tapped = [];
  const app = { press: async () => {}, idle: async () => {}, sleep: async () => {}, see: async () => {}, has: async () => true, layout: async () => ({ panes: [] }),
    tap: async (what, { nth } = {}) => { if (what.startsWith('Account')) tapped.push(nth); },
    words: async ({ each } = {}) => [...(each ? [row, row] : [row]), ...(tapped.at(-1) === 1 ? ['F7 Mill'] : [])] };
  assert.ok(await throughStatements(app, (key) => key, (words) => words.includes('F7 Mill')));
  assert.deepEqual(tapped, [0, 1]);
});
