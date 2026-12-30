// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests the robot of the town without a browser: node --test tool/web/town/town_test.mjs. The scenario here is made up.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { ACTS, isDone, wayOf } from './acts.mjs';
import { Book, homeOf, keepCopy } from './book.mjs';
import { daysOf, live, minuteOf, Tally } from './days.mjs';
import { giveWay, overdue } from './others.mjs';
import { fileOf, outfitOf } from './outfit.mjs';
import { assertTestBusiness, assertTestName } from './guard.mjs';
import { hoursOf, projectOf, recordsHours, typedLength } from './hours.mjs';
import { gather, personCalled, personIn } from './people.mjs';
import { count, countTable, readScenario } from './reader.mjs';
import { plannedBusinesses, setUp } from './setup.mjs';
import { rateOn, receiptIn } from './till.mjs';
import { billsPass } from './passes.mjs';
import { centsBelow, figuresOf } from './compare.mjs';
import { bandIn, shareIn } from './fees.mjs';
import { heldAfter, takenBySales } from './stock.mjs';
import { goodsOf, invoice, priceOf } from './trade.mjs';
import { MOST, Windows } from './windows.mjs';

const CALENDAR = ['ID', 'Date', 'Start', 'End', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty', 'Unit', 'Resources', 'People and contacts'];

/** A town of a baker (BA) and a mill (MI) with the given lines [id, date, start, business, kind, detail]. */
const town = (lines) => ({
  Workspaces: [['ID', 'Business'], [['BA', 'Baker UAT'], ['MI', 'Mill UAT']]],
  Documents: [['ID', 'Seller'], [['F1', 'MI'], ['F2', 'BA'], ['F3', 'Paper shop']]],
  Tickets: [['Receipt', 'Batch'], [['F2-01', 'F2'], ['F2-02', 'F2']]],
  Time: [['Entry', 'Basis'], [['T1', 'Billable'], ['T2', 'Overhead']]],
  Calendar: [CALENDAR, lines.map(([id, date, start, business, kind, detail = '']) =>
    [id, date, start, '', business, kind, 'Ada', detail, '', 1, '', '', ''])],
});

test('the lines come in the order of date and time over all businesses, at the same minute in that of the file', () => {
  const lines = readScenario(town([
    ['E3', '2031-02-01', '08:00', 'BA', 'PO'], ['E1', '2031-01-31', '09:00', 'MI', 'Quote'],
    ['E4', '2031-02-01', '08:00', 'MI', 'Quote'], ['E2', '2031-01-31', '23:59', 'BA', 'Count'],
  ]));
  assert.deepEqual(lines.map((l) => l.id), ['E1', 'E2', 'E3', 'E4']);
});

test('a document is an invoice, a bill of a supplier or the sum of the receipts of a day', () => {
  const day = '2031-01-02';
  const [sold, till, bought] = readScenario(town([
    ['E1', day, '08:00', 'MI', 'Document', 'F1 · Flour'], ['E2', day, '08:01', 'BA', 'Document', 'F2 · Bread'],
    ['E3', day, '08:02', 'BA', 'Document', 'F3 · Bags'],
  ]));
  assert.deepEqual([sold.as, sold.screen], ['step', 'invoices']);
  assert.deepEqual([till.as, till.screen], ['figure', 'till']);
  assert.deepEqual([bought.as, bought.screen], ['step', 'supplier bills']);
});

test('hours outside a project are a step with its detour named', () => {
  const [billable, other] = readScenario(town([
    ['E1', '2031-01-02', '08:00', 'BA', 'Time entry', 'T1 · x'], ['E2', '2031-01-02', '09:00', 'BA', 'Time entry', 'T2 · x'],
  ]));
  assert.equal(billable.instead, undefined);
  assert.match(other.instead, /internal project/);
});

test('nothing is left over: the sorts add up to the number of lines, for each kind and business', () => {
  const lines = readScenario(town([
    ['E1', '2031-01-02', '08:00', 'BA', 'Pack'], ['E2', '2031-01-02', '09:00', 'MI', 'Quote'],
    ['E3', '2031-01-02', '10:00', 'MI', 'Lease review'], ['E4', '2031-01-31', '22:00', 'BA', 'Reconcile'],
  ]));
  const { all, kinds, businesses } = count(lines);
  assert.deepEqual(all, { all: 4, step: 1, figure: 1, note: 1, impossible: 1, detour: 0 });
  for (const counts of [...kinds.values(), ...businesses.values()]) {
    assert.equal(counts.step + counts.figure + counts.note + counts.impossible, counts.all);
  }
  assert.match(countTable(lines), /\nsum +4 +1 +1 +1 +1 +0$/);
});

test('what does not fit stops the reader, all of it at once', () => {
  const broken = town([
    ['E1', '2031-02-30', '08:00', 'BA', 'PO'], ['E1', '2031-01-02', '24:00', 'XX', 'Juggle'],
  ]);
  assert.throws(() => readScenario(broken), (e) => {
    assert.deepEqual(e.message.split('\n').sort(), [
      'E1: "2031-02-30" is no date', 'E1: "24:00" is no time', 'no business "XX"', 'no decision for the kind "Juggle"', 'the ID E1 is there twice',
    ].sort());
    return true;
  });
  assert.throws(() => readScenario(town([['E1', '2031-01-02', '08:00', 'BA', 'Document', 'F9 · x']])), /names nothing/);
});

/** An empty folder for the book of one test, which is deleted after it. */
function folder(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'town-'));
  t.after(() => fs.rmSync(dir, { recursive: true }));
  return path.join(dir, 'book.jsonl');
}

test('a step that is done is never taken again, also not by the next run', async (t) => {
  const file = folder(t);
  let taken = 0;
  const step = { act: async () => ({ number: 'INV-' + (++taken) }), look: async () => assert.fail('nothing to look for') };
  const first = new Book(file, 'here');
  assert.deepEqual(await first.once('E1', step), { number: 'INV-1' });
  first.close();
  const second = new Book(file, 'here');
  assert.deepEqual(await second.once('E1', step), { number: 'INV-1' });
  assert.equal(taken, 1);
  second.close();
});

test('a step whose end is not known is looked for on the screen, and taken only when it is not there', async (t) => {
  const file = folder(t);
  const first = new Book(file, 'here');
  for (const id of ['E1', 'E2']) await assert.rejects(first.once(id, { act: async () => { throw new Error('the page is gone'); } }), /gone/);
  assert.equal(first.of('E1').state, 'failed');
  first.close();
  fs.appendFileSync(file, '{"id":"E3","sta'); // the run ended while it wrote
  const second = new Book(file, 'here');
  const never = async () => assert.fail('it is there already');
  assert.deepEqual(await second.once('E1', { act: never, look: async () => ({ number: 'INV-7' }) }), { number: 'INV-7' });
  assert.deepEqual(await second.once('E2', { act: async () => ({ number: 'INV-8' }), look: async () => null }), { number: 'INV-8' });
  assert.equal(second.of('E3'), undefined);
  second.close();
  assert.equal(new Book(file, 'here').of('E1').found, true);
});

test('a book is of one town, and of one run at a time', (t) => {
  const file = folder(t);
  new Book(file, 'here').close();
  assert.throws(() => new Book(file, 'there'), /another town/);
  fs.writeFileSync(file + '.lock', String(process.ppid));
  assert.throws(() => new Book(file, 'here'), /another run/);
});

test('the robot works on this machine and in a test business only', () => {
  const page = { api: 'http://127.0.0.1:55321', words: ['Baker UAT', 'Test space: practice'], name: 'Baker UAT', mark: 'Test space' };
  assertTestBusiness(page);
  for (const [change, says] of [
    [{ api: 'https://example.org' }, /not this machine/],
    [{ api: 'http://127.0.0.1.example.org' }, /not this machine/],
    [{ name: 'Baker', words: ['Baker', 'Test space'] }, /does not end in/],
    [{ words: ['The Baker UAT', 'Test space'] }, /does not say that it is in/],
    [{ words: ['Baker UAT'] }, /as a test one/],
  ]) assert.throws(() => assertTestBusiness({ ...page, ...change }), says);
  for (const name of ['UAT', ' UAT', 'BakerUAT', undefined]) assert.throws(() => assertTestName(name), /does not end in/);
});

test('a business knows its customers, suppliers and first balance from the lines of the scenario', () => {
  const scenario = {
    Workspaces: [['ID', 'Business', 'Opening EUR'], [['BA', 'Baker UAT', '900'], ['MI', 'Mill UAT', '50']]],
    Documents: [['ID', 'Seller', 'Buyer'], [['F1', 'MI', 'BA'], ['F2', 'BA', 'Ada'], ['F3', 'BA', 'Ada'], ['F4', 'BA', 'Walk-ins']]],
  };
  const outfit = outfitOf(scenario, { id: 'BA', outfit: { leaveOut: ['Walk-ins'], items: { Bun: '1.20' } } });
  assert.deepEqual([outfit.opening, outfit.customers, outfit.suppliers], [900, [{ name: 'Ada' }], [{ name: 'Mill UAT' }]]);
  assert.deepEqual(outfit.items, [{ name: 'Bun', price: '1.20' }]);
});

test('a file for the app has a number for each record and quotes a name that holds a comma', () => {
  const t = (key) => key;
  assert.equal(fileOf('customers', [{ name: 'Ada' }, { name: 'Bo, "the" baker' }], t),
    'takeOnColumnKey,exportColumnNameCompany\nC001,Ada\nC002,"Bo, ""the"" baker"\n');
});

test('the town makes room for every job that has waited longer than five minutes', () => {
  const status = [
    'free 4071 MB, level 77 %, booked 6800 of 7000 MB', '  runs  analyze 3600 MB (now 555), 717 s, pid 1, w1.noindex',
    '  waits tests-long 4500 MB (now 16), 301 s, pid 2, w2.noindex', '  waits rules 1200 MB (now 16), 300 s, pid 3, w3.noindex',
    '  waits pgtap 1500 MB (now 16), 601 s, pid 4, w4.noindex',
  ].join('\n');
  assert.deepEqual(overdue(status), [{ name: 'tests-long', seconds: 301 }, { name: 'pgtap', seconds: 601 }]);
});

/** A town of three people, of whom two are called Ada; one of them belongs to the baker. */
const PEOPLED = {
  Workspaces: [['ID', 'Business'], [['BA', 'Baker UAT']]],
  People: [['ID', 'Name', 'Test email'], [['P1', 'Ada Moss', 'ada@town.invalid'], ['P2', 'Ada Finn', 'finn@town.invalid'], ['P3', 'Bo Reed', 'bo@town.invalid']]],
  Roles: [['Space', 'Person'], [['BA', 'Bo Reed'], ['BA', 'Ada Moss']]],
};

test('a person of a line is found by the whole name, or by the first name in their own business', () => {
  assert.equal(personCalled(PEOPLED, 'BA', 'Ada Finn').id, 'P2');
  assert.equal(personCalled(PEOPLED, 'BA', 'Ada').id, 'P1');
  assert.equal(personCalled(PEOPLED, 'BA', 'Bo • oven').email, 'bo@town.invalid');
  assert.throws(() => personCalled(PEOPLED, 'BA', 'Cy'), /nobody is called "Cy" in BA/);
  const two = { ...PEOPLED, Roles: [['Space', 'Person'], [['BA', 'Ada Moss'], ['BA', 'Ada Finn']]] };
  assert.throws(() => personCalled(two, 'BA', 'Ada'), /more than one person/);
});

test('the plan names the members of a business by people whom the scenario knows', () => {
  const plan = (members) => ({ businesses: [{ id: 'BA', owner: 'P1', members }] });
  const [baker] = plannedBusinesses(PEOPLED, plan(['P3']));
  assert.deepEqual(baker.members, [{ id: 'P3', name: 'Bo Reed', email: 'bo@town.invalid' }]);
  assert.deepEqual(plannedBusinesses(PEOPLED, plan(undefined))[0].members, []);
  assert.throws(() => plannedBusinesses(PEOPLED, plan(['P9'])), /knows no person P9/);
});

test('the days are lived one after the other, in each the businesses in the order of their first line', () => {
  const lines = readScenario(town([
    ['E1', '2031-01-02', '09:00', 'BA', 'PO'], ['E2', '2031-01-02', '08:00', 'MI', 'Quote'], ['E3', '2031-01-03', '07:00', 'BA', 'PO'],
    ['E4', '2031-01-02', '10:00', 'BA', 'Lease review'], ['E5', '2031-01-04', '07:00', 'BA', 'PO'],
  ]));
  const days = daysOf(lines, { from: '2031-01-02', to: '2031-01-03' });
  assert.deepEqual(days.map((d) => [d.date, d.id, d.lines.map((l) => l.id)]), [['2031-01-02', 'MI', ['E2']], ['2031-01-02', 'BA', ['E1']], ['2031-01-03', 'BA', ['E3']]]);
  assert.deepEqual(daysOf(lines, { from: '2031-01-01', to: '2031-01-31', only: ['MI'] }).map((d) => d.id), ['MI']);
  assert.equal(minuteOf('07:15'), 435);
});

test('a kind without a way is counted and named, and no business is opened for it', async () => {
  const days = daysOf(readScenario(town([['E1', '2031-01-02', '08:00', 'BA', 'PO'], ['E2', '2031-01-02', '09:00', 'BA', 'Quote']])), { from: '2031-01-01', to: '2031-01-31' });
  const book = { of: (id) => (id === 'E2' ? { state: 'done' } : undefined) }; // what is done already is not done again
  const tally = await live({ book, log: assert.fail }, [{ id: 'BA' }], days, { Quote: assert.fail });
  assert.match(String(tally), /^PO +done 0, no way yet 1\nQuote +done 1, no way yet 0$/);
  assert.equal(String(new Tally()), '');
});

test('goods are ordered at the price before VAT of their bill, and only what the book knows an invoice of is paid', () => {
  const Documents = [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Link'], [
    ['F1', 'Mill', 'BA', 'Flour × 10', 30, 'EUR', 'L1'], ['F2', 'BA', 'Ada', 'Bread', 5, 'EUR', 'L2']]];
  const file = { ...town([['E1', '2031-01-02', '08:00', 'BA', 'Document', 'F2 · Bread']]), Documents };
  const order = { id: 'O1', kind: 'PO', business: 'BA', link: 'L1', qty: 10, detail: 'Flour' };
  const goods = goodsOf(file, order);
  assert.deepEqual([goods.supplier, goods.item, goods.quantity, goods.number], ['Mill', 'Flour', '10', 'F1']);
  assert.equal(priceOf(goods, { outfit: { identity: { vatId: 'X' } } }), '2.50');
  assert.equal(priceOf(goods, { outfit: { identity: {} } }), '3.00');
  assert.throws(() => priceOf({ gross: 1, quantity: '3' }, { outfit: {} }), /more than two decimals/);

  const plan = { id: 'BA' };
  const paid = { id: 'S1', kind: 'Settlement', business: 'BA', detail: 'F2 · card' };
  const book = { of: (id) => (id === 'E1' ? { state: 'done', gave: { number: 'INV-1' } } : undefined) };
  assert.ok(wayOf({ book, file }, { line: paid, plan }));
  assert.equal(wayOf({ book: { of: () => undefined }, file }, { line: paid, plan }), null); // nothing to pay yet
  assert.ok(wayOf({ file }, { line: order, plan }));
  assert.equal(wayOf({ file }, { line: { ...order, qty: 3 }, plan }), null); // no bill says what they cost
  assert.equal(wayOf({ file }, { line: { kind: 'Stock', detail: 'Issue' }, plan }), null);
});

test('a customer who is a person of the business is written down as one, any other as a company', () => {
  const file = { People: [['ID', 'Name', 'Test email'], [['P1', 'Ada Moss', 'a@x.invalid']]], Roles: [['Space', 'Person'], [['BA', 'Ada Moss']]] };
  const [ada, shop] = ['Ada', 'Paper shop'].map((name) => ({ name, person: personIn(file, 'BA', name) }));
  assert.equal(fileOf('customers', [ada, shop], (key) => key),
    'takeOnColumnKey,exportColumnNameCompany,exportColumnNameFirstName,exportColumnNameLastName\nC001,,Ada,Moss\nC002,Paper shop,,\n');
  assert.equal(personIn({}, 'BA', 'Ada'), null);
});

test('a big job that waits too long gets the browser and the booking of the town, which come back in this order', async () => {
  const seen = [];
  const windows = { close: async () => seen.push('closed'), start: async () => seen.push('open') };
  const answers = [[{ name: 'tests-long', seconds: 301 }], [{ name: 'tests-long', seconds: 311 }], []];
  const tools = { windows, log: () => {}, who: () => answers.shift(), call: (c) => seen.push(c), sleep: async () => seen.push('waits') };
  assert.equal(await giveWay(tools), true);
  assert.deepEqual(seen, ['closed', 'pause', 'waits', 'waits', 'resume', 'open', 'settle']);
  assert.equal(await giveWay({ ...tools, who: () => [] }), false); // nobody waits: nothing is touched
  assert.equal(seen.length, 7);
});

test('the town asks who waits before each line', async () => {
  const days = daysOf(readScenario(town([['E1', '2031-01-02', '08:00', 'BA', 'PO'], ['E2', '2031-01-02', '09:00', 'BA', 'PO']])), { from: '2031-01-01', to: '2031-01-31' });
  const seen = [];
  const person = { place: 'business', who: 'P1', step: async () => {}, app: { words: async () => ['Baker UAT', 'mark'] } };
  const context = {
    log: () => {}, t: () => 'mark', giveWay: async () => seen.push('asks'),
    book: { entries: new Map(), of: () => undefined, once: async () => ({}) },
    windows: { only: async () => {}, of: async () => person, server: async () => 'http://127.0.0.1:1' },
  };
  const act = async (_, { line }) => seen.push(line.id);
  await live(context, [{ id: 'BA', name: 'Baker UAT', owner: { id: 'P1' } }], days, { PO: act });
  assert.deepEqual(seen, ['asks', 'asks', 'E1', 'asks', 'E2']);
});

/** A context whose only person stands in "Baker UAT" and whose page says [words]; what is typed and pressed is put into [seen]. */
function scene(t, file, seen, words) {
  const app = new Proxy({ words: async () => words, has: async () => false }, {
    get: (known, name) => (name === 'then' ? undefined : known[name] ?? (async (...what) => { seen.push([name, ...what.filter((w) => typeof w === 'string')].join(' ')); })),
  });
  const person = { place: 'business', inside: 'Baker UAT', who: 'P1', step: (_, act) => act(app) };
  const book = new Book(path.join(folder(t), 'book.jsonl'), 'here');
  t.after(() => book.close());
  const said = (key, values) => (key === 'billInvoiceCard' ? 'Invoice ' + values.number : [key, ...Object.values(values ?? {})].join(' '));
  return {
    file, book, t: said, log: () => {}, giveWay: async () => {},
    windows: { only: async () => {}, of: async () => person, server: async () => 'http://127.0.0.1:1' },
  };
}

test('an invoice is due on the day of the scenario', async (t) => {
  const Documents = [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Due'], [['F1', 'BA', 'Ada', 'Bread', 5, 'EUR', '2031-01-09']]];
  const [seen, plan] = [[], { id: 'BA', name: 'Baker UAT', owner: { id: 'P1' } }];
  const file = { ...town([]), Documents };
  const context = scene(t, file, seen, ['Invoice INV-2031-0001', 'mark']);
  await invoice(context, { line: { id: 'E1', business: 'BA', detail: 'F1 · Bread' }, plan });
  assert.ok(seen.includes('fill standaloneInvoiceDueDate 09/01/2031'), seen.join('\n'));
  assert.equal(context.book.of('E1').gave.number, 'INV-2031-0001');
});

test('a receipt has a way at a till that sells its meal at its price, and only with a card', () => {
  const Tickets = [['Date', 'Space', 'Receipt', 'Covers', 'EUR'], [['2031-01-02', 'BA', 'F1-01', 3, 7.5], ['2031-01-02', 'BA', 'F1-02', 1, 9]]];
  const file = { ...town([]), Tickets };
  const plan = { id: 'BA', outfit: { till: { name: 'Till 1', float: '100.00', item: 'Bread', price: '2.50' } } };
  const receipt = (detail) => ({ id: 'U1', kind: 'Receipt', business: 'BA', date: '2031-01-02', detail });
  assert.ok(wayOf({ file }, { line: receipt('F1-01 · card'), plan }));
  assert.equal(wayOf({ file }, { line: receipt('F1-02 · card'), plan }), null); // 9.00 is no whole number of loaves
  assert.equal(wayOf({ file }, { line: receipt('F1-01 · cash'), plan }), null);
  assert.equal(wayOf({ file }, { line: receipt('F1-01 · card'), plan: { id: 'BA', outfit: {} } }), null);
});

test('a business that went on is brought back before a line of an earlier day is lived', async () => {
  const days = daysOf(readScenario(town([['E1', '2031-01-02', '08:00', 'BA', 'PO']])), { from: '2031-01-01', to: '2031-01-31' });
  const [chosen, person] = [[], { place: 'business', who: 'P1', step: async () => {}, app: { words: async () => ['Baker UAT', 'mark'] } }];
  const entries = new Map([['day/BA/2031-01-02', { state: 'done' }], ['day/BA/2031-01-05', { state: 'done' }]]);
  const context = {
    log: () => {}, t: () => 'mark', giveWay: async () => {}, windows: { only: async () => {}, of: async () => person, server: async () => 'http://127.0.0.1:1' },
    book: { entries, of: () => undefined, once: async (id) => { chosen.push(id); return {}; } },
  };
  await live(context, [{ id: 'BA', name: 'Baker UAT', owner: { id: 'P1' } }], days, { PO: async () => {} });
  assert.ok(chosen.includes('day/BA/2031-01-02/1'), chosen.join('\n'));
  entries.set('day/BA/2031-01-02/1', { state: 'done' });
  chosen.length = 0;
  await live(context, [{ id: 'BA', name: 'Baker UAT', owner: { id: 'P1' } }], days, { PO: async () => {} });
  assert.ok(!chosen.some((id) => id.startsWith('day/')), chosen.join('\n')); // it stands there already
});

test('hours go to the project of their kind, and only for who is in its team', () => {
  const file = { ...town([]), People: [['ID', 'Name', 'Test email'], [['P1', 'Ada Moss', 'a@x.invalid'], ['P2', 'Bo Lind', 'b@x.invalid']]],
    Roles: [['Space', 'Person'], [['BA', 'Ada Moss'], ['BA', 'Bo Lind']]] };
  const projects = [{ name: 'Mill', basis: ['Billable'], about: 'Mill', team: [], rate: '65' }, { name: 'House', basis: ['Payroll'], team: ['P2'], rate: '20' }];
  const plan = { id: 'BA', owner: { id: 'P1' }, outfit: { projects } };
  const line = (party, detail) => ({ id: 'U1', kind: 'Time entry', business: 'BA', party, detail, qty: 150 });
  assert.deepEqual(hoursOf(line('Bo', 'T1 · Payroll · Oven · clean')), { number: 'T1', basis: 'Payroll', work: 'Oven · clean', minutes: 150 });
  assert.equal(typedLength(150), '2:30');
  assert.equal(projectOf(plan, line('Ada', 'T2 · Billable · Survey · Mill01')).name, 'Mill');
  assert.ok(wayOf({ file }, { line: line('Bo • oven', 'T1 · Payroll · Oven'), plan }));
  assert.equal(wayOf({ file }, { line: line('Bo', 'T3 · Billable · Mill01'), plan }), null); // not in its team
  assert.equal(wayOf({ file }, { line: line('Ada', 'T4 · Billable · Hall'), plan }), null); // no project of that name
});

test('what the town keeps lies outside of build, for the robot and the server alike', () => {
  assert.equal(homeOf({ HOME: '/home/ada' }), '/home/ada/.deskilo-town');
  assert.equal(homeOf({ HOME: '/home/ada', TOWN_HOME: '/srv/town' }), '/srv/town');
  const script = fs.readFileSync(new URL('server.sh', import.meta.url), 'utf8');
  assert.match(script, /^HOME_OF_TOWN=\$\{TOWN_HOME:-\$HOME\/\.deskilo-town\}$/m);
  assert.doesNotMatch(script, /build\/town/);
});

test('the number of a receipt is read after its word, whatever its form', () => {
  const t = (_, { number }) => 'Receipt ' + number;
  assert.equal(receiptIn(['Receipts', 'Sold', 'Receipt R2031-000007 €7.50'], t), 'R2031-000007');
  assert.equal(receiptIn(['button: Receipts', 'Show the Receipt here'], t), undefined);
});

test('each run leaves a copy of the book and the sign-ins, and the last three stay', (t) => {
  const home = path.dirname(folder(t));
  fs.mkdirSync(path.join(home, 'one/people'), { recursive: true });
  fs.writeFileSync(path.join(home, 'one/people/P001.json'), '{}', { mode: 0o600 });
  fs.mkdirSync(path.join(home, 'kept/two-2030'), { recursive: true });
  for (const day of [1, 2, 3, 4]) {
    fs.writeFileSync(path.join(home, 'one/book.jsonl'), 'day ' + day);
    keepCopy(home, 'one', new Date(Date.UTC(2031, 0, day)));
  }
  const kept = fs.readdirSync(path.join(home, 'kept')).sort();
  assert.deepEqual(kept.map((one) => one.slice(0, 14)), ['one-2031-01-02', 'one-2031-01-03', 'one-2031-01-04', 'two-2030']);
  assert.equal(fs.readFileSync(path.join(home, 'kept', kept[2], 'book.jsonl'), 'utf8'), 'day 4');
  assert.equal(fs.statSync(path.join(home, 'kept', kept[2], 'people/P001.json')).mode & 0o777, 0o600);
});

test('the build marks its folder as one to keep, before the long work begins', (t) => {
  const repo = path.dirname(folder(t));
  fs.mkdirSync(path.join(repo, 'tool/web/town'), { recursive: true });
  fs.copyFileSync(new URL('server.sh', import.meta.url), path.join(repo, 'tool/web/town/server.sh'));
  fs.writeFileSync(path.join(repo, 'ram.py'), 'import os, sys\nsys.exit(0 if os.path.exists("build/.keep") else 9)\n'); // stands for the compiler
  execFileSync('bash', [path.join(repo, 'tool/web/town/server.sh'), 'build'], { env: { ...process.env, TOWN_LANE_TOOLS: repo } });
  assert.ok(fs.existsSync(path.join(repo, 'build/.keep')));
});

test('what compares a whole day comes after its other lines', async () => {
  const taken = [];
  const [stock, sale] = [async () => taken.push('stock'), async () => taken.push('sale')];
  stock.last = true;
  const lines = [{ id: 'E1', kind: 'Stock', start: '12:10' }, { id: 'E2', kind: 'Receipt', start: '12:13' }];
  const book = { entries: new Map([['day/BA/2031-01-02', { state: 'done' }]]), of: () => undefined, once: async () => ({}) };
  const app = { words: async () => ['Baker UAT', 'Me', 'Test'], idle: async () => {} };
  const person = { who: 'P001', place: 'business', inside: 'Baker UAT', app, step: async () => {} };
  const context = { book, log: () => {}, giveWay: async () => {}, t: () => 'Test', windows: { only: async () => {}, of: async () => person, server: async () => 'http://127.0.0.1:1' } };
  await live(context, [{ id: 'BA', name: 'Baker UAT', owner: { id: 'P001' } }], [{ date: '2031-01-02', id: 'BA', lines }], { Stock: stock, Receipt: sale });
  assert.deepEqual(taken, ['sale', 'stock']);
});

test('the stock holds what came in less what the sales took, up to that day', () => {
  const file = town([['E1', '2031-01-02', '07:00', 'BA', 'Stock'], ['E2', '2031-01-02', '12:00', 'BA', 'Stock'], ['E3', '2031-01-03', '07:00', 'BA', 'Stock']]);
  file.Calendar[1].forEach((row, i) => { row[6] = 'Bread'; row[9] = [5, -4, 7][i]; });
  assert.equal(heldAfter(file, 'BA', 'Bread', '2031-01-02'), 1);
  assert.equal(heldAfter(file, 'BA', 'Bread', '2031-01-03'), 8);
  const plan = { outfit: { till: { item: 'Bread' } } };
  assert.ok(takenBySales({}, { line: { detail: 'Issue', party: 'Bread' }, plan }));
  assert.ok(!takenBySales({}, { line: { detail: 'Issue', party: 'Flour' }, plan }));
});

test('a pass is billed at once only where it is sold on the same day', () => {
  const file = town([]);
  const plan = { id: 'MI', outfit: { rules: { passes: [{ halfDays: '10' }] } } };
  const line = { id: 'E1', kind: 'Document', detail: 'F1 · Pass', link: 'Ada1' };
  assert.ok(billsPass({ file }, { line, plan, all: [line, { id: 'E2', kind: 'Pass', link: 'Ada1' }] }));
  assert.ok(!billsPass({ file }, { line, plan, all: [line] }));
  assert.ok(!billsPass({ file }, { line, plan: { ...plan, id: 'BA' }, all: [line, { id: 'E2', kind: 'Pass', link: 'Ada1' }] }));
});

test('the setup makes way before each business, but not before it has done something itself', async () => {
  const app = { words: async () => ['Mill UAT', 'Test'], idle: async () => {} };
  const person = { who: 'P001', place: 'business', app, step: async () => {} };
  /** Sets up two businesses; [works] says whether the first has something left to do. */
  const run = async (works) => {
    const said = [];
    const entries = new Map();
    const book = { entries, once: async (id) => { if (works) entries.set(id, {}); return {}; }, of: () => undefined };
    const plan = { id: 'MI', name: 'Mill UAT', owner: { id: 'P001' }, members: [] };
    await setUp({
      book, log: (words) => said.push(words), t: () => 'Test', giveWay: async () => said.push('asks'),
      windows: { only: async () => {}, of: async () => person, server: async () => 'http://127.0.0.1:1' },
    }, [plan, { ...plan, id: 'BA' }]);
    return said;
  };
  assert.deepEqual(await run(false), ['MI is set up', 'BA is set up']);
  assert.deepEqual(await run(true), ['MI is set up', 'asks', 'BA is set up']);
});

test('the setup asks who waits between two people who join, and closes the window of each', async () => {
  const seen = [];
  const done = (id) => id.endsWith('/P001') || id.endsWith('/let-in'); // the first has joined in an earlier run
  const context = {
    t: () => 'Test', giveWay: async () => seen.push('asks'),
    book: { of: (id) => (done(id) ? { state: 'done' } : undefined), once: async (id) => { if (id.includes('/join/')) seen.push(id); return { code: 'ABCD' }; } },
    windows: { of: async (who) => ({ who, place: 'me' }), leave: async (who) => seen.push('closes ' + who) },
  };
  const members = ['P001', 'P002', 'P003'].map((id) => ({ id, email: id }));
  await gather(context, {}, { id: 'MI', name: 'Mill UAT', owner: { id: 'P009' }, members });
  assert.deepEqual(seen, ['asks', 'setup/MI/join/P002', 'closes P002', 'asks', 'setup/MI/join/P003', 'closes P003']);
});

test('two windows are open at most, and who has nothing more to do has none', async (t) => {
  const windows = new Windows({ stack: { api: 'http://127.0.0.1:1' }, web: '', dir: path.dirname(folder(t)) });
  /** Opens a window for [who] without a browser. */
  const open = async (who) => {
    await windows.makeRoom();
    windows.open_.set(who, { person: { email: who }, context: { storageState: async () => ({ origins: [] }), close: async () => {} } });
  };
  for (const who of ['P001', 'P002', 'P003']) await open(who);
  assert.equal(MOST, 2);
  assert.deepEqual([...windows.open_.keys()], ['P002', 'P003']);
  assert.ok(fs.existsSync(windows.file('P001'))); // the sign-in is kept
  await windows.only('P003');
  await windows.leave('P002'); // closed already
  assert.deepEqual([...windows.open_.keys()], ['P003']);
});

test('the running town books 100 MB, and 1000 MB only before its browser opens again', () => {
  const script = fs.readFileSync(new URL('server.sh', import.meta.url), 'utf8');
  assert.match(script, /^ {2}settle\) book_again 100 ;;$/m);
  assert.match(script, /^ {2}resume\) book_again 1000 ;;$/m);
});

test('hours without a price have no way through the page of a project, which refuses them', () => {
  const file = { People: [['ID', 'Name', 'Test email'], [['P001', 'Ada Moss', 'a@example.test']]], Roles: [['Person', 'Space'], [['Ada Moss', 'BA']]] };
  const line = { detail: 'T1 · Payroll · Oven', qty: 30, party: 'Ada' };
  const plan = (rate) => ({ id: 'BA', owner: { id: 'P001' }, outfit: { projects: [{ name: 'Oven', basis: ['Payroll'], team: [], rate }] } });
  assert.ok(recordsHours({ file }, { line, plan: plan('65') }));
  assert.ok(!recordsHours({ file }, { line, plan: plan(undefined) }));
});

test('who joined is not done before they are let in and their two records are one', () => {
  const states = new Map([['E1', 'done']]);
  const book = { of: (id) => (states.has(id) ? { state: states.get(id) } : undefined) };
  const the = { line: { id: 'E1', kind: 'Join', party: 'Ada' }, plan: { outfit: { customers: [{ name: 'Ada' }] } } };
  assert.ok(!isDone({ book }, the, ACTS));
  states.set('E1/in', 'done').set('E1/one', 'failed');
  assert.ok(!isDone({ book }, the, ACTS));
  assert.ok(isDone({ book }, { ...the, plan: { outfit: { customers: [] } } }, ACTS)); // nobody has a record of them
  states.set('E1/one', 'done');
  assert.ok(isDone({ book }, the, ACTS));
});

test('who joined is not done before they have the share of the plan', () => {
  const file = { People: [['ID', 'Name', 'Test email'], [['P001', 'Ada Moss', 'a@example.test']]], Roles: [['Person', 'Space'], [['Ada Moss', 'BA']]] };
  const states = new Map([['E1', 'done'], ['E1/in', 'done']]);
  const book = { of: (id) => (states.has(id) ? { state: states.get(id) } : undefined) };
  const the = (shares) => ({ line: { id: 'E1', kind: 'Join', party: 'Ada' }, plan: { id: 'BA', outfit: { shares } } });
  assert.ok(!isDone({ book, file }, the({ P001: 50 }), ACTS));
  assert.ok(isDone({ book, file }, the({ P002: 50 }), ACTS)); // the plan says nothing of this person
  states.set('E1/share', 'done');
  assert.ok(isDone({ book, file }, the({ P001: 50 }), ACTS));
});

test('a band of the fees is found by both its ends, and the button for a share by its own words', () => {
  const words = ['button: 0% to 25% €0.00', 'button: More actions for 25% to 50%', 'button: 50 % to 100 % €250.00'];
  assert.equal(bandIn(words, 25, 50), '25% to 50%');
  assert.equal(bandIn(words, 50, 100), '50 % to 100 %');
  assert.equal(bandIn(words, 0, 50), undefined);
  assert.equal(shareIn(['radio: 5%', 'radio: 50%', 'radio: 100%'], 50), 'radio: 50%');
});

test('the figures of a day are those of its month so far, and what a line without a way leaves out is named', () => {
  const file = {
    Documents: [['ID', 'Seller', 'Buyer', 'Issued', 'EUR', 'CCY'], [
      ['F1', 'BA', 'Ada', '2031-01-01', 120, 'EUR'], ['F2', 'BA', 'Ben', '2031-01-02', 30, 'EUR'], ['F3', 'MI', 'BA', '2031-01-02', 163.8, 'EUR'],
      ['F4', 'BA', 'Walk-ins', '2031-01-02', 546, 'EUR'], ['F5', 'BA', 'Ada', '2030-12-31', 9, 'EUR']]],
    Tickets: [['Space', 'Date', 'Batch'], [['BA', '2031-01-02', 'F4']]],
    Calendar: [['ID', 'Space', 'Date', 'Action', 'Detail'], [
      ['E1', 'BA', '2031-01-01', 'Document', 'F1 · Pass'], ['E2', 'BA', '2031-01-01', 'Settlement', 'F1 · SEPA'], ['E3', 'BA', '2031-01-02', 'Document', 'F2 · Dues'],
      ['E4', 'BA', '2031-01-02', 'Document', 'F3 · Flour'], ['E5', 'BA', '2031-01-02', 'Document', 'F4 · Till'], ['E6', 'BA', '2030-12-31', 'Document', 'F5 · Old'],
      ['E7', 'BA', '2031-01-03', 'Settlement', 'F2 · SEPA']]],
  };
  const done = new Set(['E1', 'E2', 'E3', 'E4', 'E5', 'E6']);
  const figures = (date) => figuresOf(file, { of: (id) => (done.has(id) ? { state: 'done' } : undefined) }, 'BA', date);
  assert.deepEqual(figures('2031-01-02'), { invoiced: 15000, received: 12000, owed: 3900, toPay: 16380, open: [] });
  done.delete('E3'); // it has no way yet, so the app cannot know it
  assert.deepEqual(figures('2031-01-02'), { invoiced: 12000, received: 12000, owed: 900, toPay: 16380, open: ['E3'] });
});

test('the rate of what the till sells changes on its day and not before', () => {
  const till = { item: 'Bread', vat: { from: '2031-01-03', rate: 'Reduced 10 %' } };
  assert.equal(rateOn(till, '2031-01-02'), undefined);
  assert.equal(rateOn(till, '2031-01-03'), 'Reduced 10 %');
  assert.equal(rateOn({ item: 'Bread' }, '2031-01-03'), undefined);
});

test('what is owed to suppliers is read below its heading, or in the total of a list without one', () => {
  assert.equal(centsBelow(['€9.00', 'Owed to suppliers', 'button: Mill · €163.80 · Due €163.80', 'button: Gas €1,250.00'], 'Owed to suppliers'), 141380);
  assert.equal(centsBelow(['group: 2 shown Total of the rows shown €1,413.80', 'button: Mill €163.80 €163.80'], 'Owed to suppliers'), 141380);
});

test('half-days that a member uses are no pass to sell', () => {
  assert.equal(wayOf({}, { line: { kind: 'Pass', qty: '-2' } }), null);
  assert.ok(wayOf({}, { line: { kind: 'Pass', qty: '10' } }));
});
