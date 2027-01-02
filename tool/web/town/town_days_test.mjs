// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests of the town for what a day needs and what is compared at its end, with a tiny town of their own.
import assert from 'node:assert/strict';
import test from 'node:test';
import { ACTS, isDone, wayOf } from './acts.mjs';
import { againstFile, centsBelow, compareDay, comparedOn, figuresOf, knownUpTo } from './compare.mjs';
import { deskIn } from './bookings.mjs';
import { bandIn, shareIn } from './fees.mjs';
import { minuteAfter, momentOf } from './moments.mjs';
import { compareLeft, notEnded, sellPass, billOfMember } from './passes.mjs';
import { Difference } from './stops.mjs';
import { dayIsClosed, isClosed, newYear, weekdayOf } from './openings.mjs';
import { isIn, partOf } from './places.mjs';
import { includedIn, isPlan } from './plans.mjs';
import { letMembersBook, setRules } from './rules.mjs';
import { chargeService, takenOn } from './tabs.mjs';
import { rateOn } from './till.mjs';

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
  assert.equal(centsBelow(['Owed to suppliers', 'button: Mill To pay €48.00', 'button: Gas Paid on 9 Jan 2031 €620.00'], 'Owed to suppliers'), 4800, 'the list keeps what is paid');
  assert.equal(centsBelow(['Owed to suppliers', 'Still to pay: €48.00', 'button: Mill To pay €48.00'], 'Owed to suppliers'), 4800, 'the sum of the list is no bill');
  assert.equal(centsBelow(['group: 2 shown Total of the rows shown €1,413.80', 'button: Mill €163.80 €163.80'], 'Owed to suppliers'), 141380);
});

test('half-days that a member uses are read from the pass, and are no pass to sell', async () => {
  const line = { id: 'E3', business: 'BA', date: '2031-01-05', party: 'Ada', kind: 'Pass', qty: '-2' };
  assert.equal(wayOf({}, { line }), compareLeft);
  assert.equal(wayOf({}, { line: { ...line, qty: '10' } }), sellPass);
  const file = { People: [['ID', 'Name'], [['P2', 'Ada Low']]], Roles: [['Space', 'Person', 'Role'], [['BA', 'Ada Low', 'Member']]],
    Calendar: [['ID', 'Date', 'Space', 'Action', 'Party', 'Qty'], [['E1', '2031-01-01', 'BA', 'Pass', 'Ada', 10], ['E3', '2031-01-05', 'BA', 'Pass', 'Ada', -2], ['E9', '2031-01-07', 'BA', 'Pass', 'Ada', -2]]] };
  const read = async (left, on = line, wholeDayCountsTwoFrom) => {
    let kept;
    const app = new Proxy({ reaches: async (words) => words === 'carnetsTitle\ncarnetBalance ' + left }, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
    const context = { file, t: (key, values) => (values ? key + ' ' + values.count : key), book: { once: async (_, { act }) => { kept = await act(); } } };
    await compareLeft(context, { line: on, plan: { id: 'BA', outfit: { rules: { wholeDayCountsTwoFrom } } } }, async () => ({ step: (_, act) => act(app) }));
    return kept;
  };
  assert.deepEqual(await read(8), { compared: { halfDays: 8 } });
  await assert.rejects(read(9), Difference);
  // a whole day that the app counted as one: the line of that day stays open with the reason, a later one has what was kept
  await assert.rejects(read(9, line, '2031-01-06'), /9 half-days are left and 8 by the file/);
  await assert.rejects(read(8, line, '2031-01-06'), Difference);
  assert.deepEqual(await read(7, { ...line, id: 'E9', date: '2031-01-07' }, '2031-01-06'), { compared: { halfDays: 7, more: 1 } });
});

test('what the scenario ends of a pass is left on it where the app ends it later, or never', () => {
  const rows = [['E1', '2031-01-01', 'Ada1', 10, 'Activate'], ['E2', '2031-01-05', 'Ada1', -8, 'Debit'], ['E3', '2031-03-31', 'Ada1', -2, 'Expire unused'], ['E4', '2031-04-01', 'Ada4', 10, 'Activate'], ['E5', '2031-06-30', 'Ada4', -10, 'Expire unused']]
    .map(([ID, Date, Link, Qty, Detail]) => ({ ID, Date, Link, Qty, Detail }));
  const on = (count, rules) => notEnded(rows.slice(0, count), { id: rows[count - 1].ID }, rules);
  assert.equal(on(2), 0);
  assert.equal(on(3), 2, 'sold without an end');
  assert.equal(on(4), 2, 'and so it stays');
  const ended = { passes: [{ months: '3' }] };
  assert.equal(on(3, ended), 2, 'it ends three months after the hour of its sale, on the next day');
  assert.equal(on(4, ended), 0, 'and has ended then');
  assert.equal(on(5, { passes: [{ months: '3' }], passesEndFrom: '2031-04-01' }), 12, 'the later ones were sold with an end');
});

test('members are let book on the step that the guide of the setup has under "Later"', async () => {
  const seen = [];
  const app = { words: async () => ['button: Later (13)'], has: async () => false, idle: async () => {}, tap: async (what) => seen.push(what), see: async (what) => seen.push('sees ' + what) };
  await letMembersBook(app, (key) => key);
  assert.deepEqual(seen.slice(-4), ['Later (13)', 'setupStepTitleMemberRights', 'readinessGrantMembers', 'sees readinessGrantMembersDone']);
});

test('a service that the plan names is offered once, and one that is there already is left alone', async () => {
  const run = async (there) => {
    const seen = [];
    const app = { has: async (what) => what === there, press: async () => {}, idle: async () => {}, tap: async (what) => seen.push(what), fill: async (field, words) => seen.push(field + ' ' + words), see: async () => {}, words: async () => [] };
    const book = { once: async (id, { act }) => (id.includes('/service/') ? act() : undefined) };
    await setRules({ book, t: (key) => key }, { step: (_, act) => act(app) }, 'setup/BA', { services: [{ name: 'Oven', price: '2.00' }] });
    return seen;
  };
  assert.deepEqual((await run()).slice(-4), ['servicesNew', 'servicesName Oven', 'servicesPrice 2.00', 'commonSave']);
  assert.ok(!(await run('Oven')).includes('servicesNew'));
});

test('a business that bills by hand switches both automatic bills off, and one that says nothing keeps them', async () => {
  const run = async (rules) => {
    const seen = [];
    const app = { has: async () => true, press: async () => {}, idle: async () => {}, see: async () => {}, words: async () => ['button: billingRulesTitle When the invoices go out'], tap: async (what) => seen.push(what), set: async (what, on, { nth }) => seen.push(what + ' ' + nth + ' ' + on) };
    const book = { once: async (id, { act }) => (id.endsWith('/automatic bills switched off') ? act() : undefined) };
    await setRules({ book, t: (key) => key }, { step: (_, act) => act(app) }, 'setup/BA', rules);
    return seen;
  };
  assert.deepEqual((await run({ automaticBills: false })).slice(-4), ['billingRulesTitle', 'billingSubscriptionAuto 0 false', 'billingUsageAuto 1 false', 'commonSave']);
  assert.deepEqual(await run({}), []);
});

test('the desks of a room are drawn in rows, each in a part of its own', () => {
  const room = { x: 100, y: 100, width: 300, height: 200 };
  const desks = [0, 1, 2, 3, 4, 5].map((nth) => partOf(room, nth, 6, 3));
  assert.deepEqual(desks[4], { x: 225, y: 225, width: 50, height: 50 });
  for (const [nth, desk] of desks.entries()) {
    assert.ok(isIn(desk, room));
    assert.equal(desks.filter((other) => isIn(other, desk)).length, 1, 'desk ' + nth + ' lies alone');
  }
});

test('a desk is reserved for the hours of its check-in, and only where the plan draws it', () => {
  const plan = { id: 'BA', outfit: { places: [{ floor: 'Floor 1', rooms: [{ name: 'Hall', desks: ['Desk 3'] }] }] } };
  const line = { kind: 'Reservation', detail: 'Floor 1 · desk 3 · A1', link: 'Ada1' };
  const comes = { kind: 'Check-in', detail: 'Floor 1 · desk 3', link: 'Ada1', start: '08:30', end: '17:30' };
  assert.deepEqual(deskIn(line.detail), { floor: 'Floor 1', desk: 'Desk 3' });
  assert.ok(wayOf({}, { line, plan, all: [line, comes] }));
  assert.ok(wayOf({}, { line: comes, plan, all: [line, comes] }));
  assert.equal(wayOf({}, { line, plan, all: [line] }), null, 'nothing says for how long');
  assert.equal(wayOf({}, { line: { ...line, detail: 'Floor 1 · desk 4 · A2' }, plan, all: [line, comes] }), null, 'not drawn');
  assert.equal(wayOf({}, { line: { ...line, detail: 'Prepaid desk · 2031-01-12' }, plan, all: [line, comes] }), null, 'no desk is named');
});

test('a whole day at a desk that is paid with half-days of a pass is reserved like any other', () => {
  const plan = { id: 'BA', outfit: { places: [{ floor: 'Floor 1', rooms: [{ name: 'Hall', desks: ['Desk 3'] }] }] } };
  const line = { kind: 'Reservation', detail: 'Floor 1 · desk 3 · A1', link: 'Ada1' };
  const comes = { ...line, kind: 'Check-in', start: '08:30', end: '17:30' };
  assert.ok(wayOf({}, { line, plan, all: [line, comes, { kind: 'Pass', link: 'Ada1', qty: '-2' }] }));
});

test('a day is lived when its first person comes in, and else at its first line', () => {
  assert.equal(momentOf([{ kind: 'PO', start: '07:15' }, { kind: 'Check-in', start: '08:30' }]), 510);
  assert.equal(momentOf([{ kind: 'PO', start: '07:15' }]), 435);
});

test('what a member takes now and pays later goes on their month, and the stock is compared after it', () => {
  const plan = { id: 'BA', outfit: { items: [{ name: 'Juice', price: '2.00' }] } };
  const stock = { kind: 'Stock', detail: 'Issue', party: 'Juice', link: 'Ada1', start: '17:15' };
  const tab = { kind: 'Tab', detail: 'Juice · deferred', party: 'Ada', link: 'Ada1', start: '17:15', qty: 2 };
  const all = [stock, tab, { ...stock, party: 'Cake', link: 'Ben1' }];
  assert.equal(takenOn(all, tab), 'Juice');
  assert.ok(wayOf({}, { line: tab, plan, all }));
  assert.ok(wayOf({}, { line: stock, plan, all }).last, 'after the tabs of the day');
  assert.equal(wayOf({}, { line: all[2], plan, all }), null, 'no tab says who took the cake');
  assert.equal(wayOf({}, { line: tab, plan: { id: 'BA', outfit: { items: [] } }, all }), null, 'the business does not sell it');
});

test('a tab is charged only when the button says its amount', async () => {
  const seen = [];
  const app = { press: async () => {}, idle: async () => {}, has: async () => true, words: async () => [], see: async () => {}, choose: async (_, what) => seen.push(what), tap: async (what) => seen.push(what) };
  await chargeService(app, (key, facts) => (facts?.price === undefined ? key : key + ' ' + facts.price), { name: 'Ada Moss', service: 'Juice', cents: 200 });
  assert.ok(seen.includes('consumptionAddFor €2.00'), seen.join(', '));
  assert.equal(seen.at(-1), 'eventAccept');
});

test('a room that is booked as one is reserved, and no other', () => {
  const plan = { id: 'BA', outfit: { places: [{ floor: 'Floor 2', rooms: [{ name: 'Hall', whole: true }, { name: 'Shop', desks: ['Desk 1'] }] }] } };
  const line = { kind: 'Room', detail: 'Choir · 10 seats', resources: 'Hall', start: '17:45', end: '19:45' };
  assert.ok(wayOf({}, { line, plan, all: [line] }));
  assert.equal(wayOf({}, { line: { ...line, resources: 'Shop' }, plan, all: [line] }), null);
});

test('the half-days of a plan are read on the page of the member', () => {
  const line = { kind: 'Entitlement', detail: 'Monthly desk days', party: 'Ada', qty: 20, unit: 'days' };
  assert.ok(wayOf({}, { line, plan: { id: 'BA' }, all: [line] }));
  assert.equal(wayOf({}, { line: { ...line, unit: 'classes' }, plan: { id: 'BA' }, all: [line] }), null);
  assert.equal(includedIn(['January 2031', 'Desk 2 of 40 half-days']), 40);
  assert.equal(includedIn(['120 half-days left']), undefined);
  // half of 19 open days: the scenario writes whole days
  assert.deepEqual([18, 19, 20, 17, undefined].map((one) => isPlan(one, 9)), [true, true, false, false, false]);
});

test('a closure day is found in the words of the page, and the year begins on its first day', () => {
  assert.equal(newYear({ date: '2031-02-03' }), '2031-01-01');
  assert.ok(isClosed(['Wednesday, January 1, 2031 New Year'], '2031-01-01'));
  assert.ok(isClosed(['1 January 2031'], '2031-01-01'));
  assert.ok(!isClosed(['January 11, 2031', '11 January 2031', '31 December 2030'], '2031-01-01'));
});

test('the figures of the file stand beside those of the lines that are done', () => {
  const file = {
    Documents: [['ID', 'Seller', 'Buyer', 'CCY', 'EUR'], [['F1', 'BA', 'Ada', 'EUR', 30], ['F2', 'BA', 'Ben', 'EUR', 12], ['F3', 'BA', 'Cy', 'GBP', 9]]],
    Calendar: [['ID', 'Date', 'Space', 'Action', 'Detail'], [['E1', '2031-01-02', 'BA', 'Document', 'F1 · Dues'], ['E2', '2031-01-02', 'BA', 'Document', 'F2 · Dues'], ['E3', '2031-01-02', 'BA', 'Document', 'F3 · Ticket']]],
  };
  const words = againstFile(file, { of: (id) => (id === 'E1' ? { state: 'done' } : undefined) }, 'BA', '2031-01-02');
  assert.match(words, /invoiced +file +€42\.00 +done +€30\.00 +differs by €12\.00/);
  assert.match(words, /without: E2$/m);
  assert.match(words, /in another currency: E3/);
});

test('a day that is lived again is compared with what is recorded of later days too, and says so', async () => {
  const file = {
    Documents: [['ID', 'Seller', 'Buyer', 'EUR', 'CCY'], [['F1', 'MI', 'BA', 40, 'EUR'], ['F2', 'MI', 'BA', 25, 'EUR'], ['F3', 'MI', 'BA', 7, 'EUR'], ['F4', 'BA', 'Ada', 90, 'EUR'], ['F5', 'MI', 'BA', 3, 'EUR']]],
    Calendar: [['ID', 'Space', 'Date', 'Action', 'Detail'], [['E1', 'BA', '2031-01-04', 'Document', 'F1 · Flour'], ['E2', 'BA', '2031-01-08', 'Document', 'F2 · Lamps'], ['E3', 'BA', '2031-01-09', 'Settlement', 'F1 · SEPA'],
      ['E4', 'BA', '2031-01-31', 'Supplier bill', 'F3 · Survey'], ['E5', 'BA', '2031-01-20', 'Document', 'F4 · Plan'], ['E6', 'BA', '2031-01-21', 'Document', 'F5 · Nails'], ['E7', 'BA', '2031-02-02', 'Settlement', 'F4 · SEPA']]],
  };
  const done = new Set(['E1', 'E2', 'E3', 'E4', 'E5']), entries = new Map([...done].map((id) => [id, { state: 'done' }]));
  const book = { entries, of: (id) => entries.get(id), once: async (id, { act }) => { entries.set(id, { state: 'done', gave: await act() }); } };
  assert.equal(knownUpTo(file, book, 'BA', '2031-01-08'), '2031-01-31');
  assert.equal(knownUpTo(file, book, 'BA', '2031-01-31'), null);
  assert.equal(figuresOf(file, book, 'BA', '2031-01-08').toPay, 6500, 'what the scenario says of that day stays what it is');
  // the bill of 4 January is paid on the page, and that of 31 January is there; one that is not recorded is missing nowhere
  assert.deepEqual(figuresOf(file, book, 'BA', '2031-01-08', '2031-01-31'), { invoiced: 9000, received: 0, owed: 9000, toPay: 3200, open: [] });
  const said = [], pages = { words: async () => ['invoicingInvoicedInJanuary €90.00', 'invoicingReceivedInJanuary €0.00', '€90.00', 'purchasesOwedSuppliers', 'toPayTotal€32.00', 'button: Mill To pay €25.00', 'button: Survey To pay €7.00'], idle: async () => {}, press: async () => {}, has: async () => true, tap: async () => {}, see: async () => {}, reaches: async () => true };
  const context = { book, file, t: (key, { month, amount, date } = {}) => key + (month ?? amount ?? date ?? ''), log: (words) => said.push(words), windows: {} };
  await compareDay(context, { plan: { id: 'BA' }, date: '2031-01-08' }, async () => ({ step: (_, act) => act(pages) }));
  assert.match(said.join(), /BA 2031-01-08 .*up to 2031-01-31/);
  assert.equal(comparedOn(book, 'BA', '2031-01-08'), 'equal (known to 2031-01-31)');
  // before anything of February, the last day of the month knows nothing later; a month that is closed after days of the next one knows them
  entries.set('E7', { state: 'done' });
  assert.equal(knownUpTo(file, book, 'BA', '2031-01-31'), '2031-02-02');
  assert.equal(knownUpTo(file, book, 'BA', '2031-01-30'), '2031-02-02');
  // the payment that came after a credit note had settled the invoice is the customer's own, and no money received for an invoice
  assert.equal(figuresOf(file, book, 'BA', '2031-02-02').received, 9000);
  entries.set('E7', { state: 'done', gave: { onAccount: true } });
  assert.deepEqual([figuresOf(file, book, 'BA', '2031-02-02').received, figuresOf(file, book, 'BA', '2031-02-02').owed], [0, 0]);
});

test('a room wanted on a day on which the business is closed is known by the words of the page', () => {
  const t = (key) => ({ planClosedDay: 'Closed on this day' })[key];
  assert.equal(weekdayOf('2031-02-01'), 'Sat');
  assert.equal(dayIsClosed(['button: Seat 1 Closed on this day', 'Free'], t), true);
  assert.equal(dayIsClosed(['button: Hall Free', 'group: Closed on this day is what it says elsewhere'], t), false);
});

test('the bill of a month is the invoice of its amount, not an older one of the same customer', async () => {
  let open = false;
  const app = { idle: async () => {}, hasField: async () => true, fill: async () => {}, tap: async () => { open = true; }, words: async () => (open ? ['€152.00', 'button: INV-2031-0015 due 7 Feb €122.00', 'button: INV-2031-0002 due 7 Jan €30.00 Paid'] : ['button: Ada Low 2 €122.00']) };
  assert.deepEqual(await billOfMember(app, (key) => key, 'Ada Low', 12200), { number: 'INV-2031-0015' });
});

test('a day that is taken up again goes on after the minutes it had, and a new one has the minute of its lines', () => {
  const book = { entries: new Map([['day/LA/2031-01-07', { state: 'done', gave: { minute: 510 } }], ['day/LA/2031-01-07/2', { state: 'done', gave: { minute: 511 } }], ['day/LA/2031-01-08', { state: 'started' }]]) };
  assert.equal(minuteAfter(book, 'LA', '2031-01-07', 510), 512);
  assert.equal(minuteAfter(book, 'LA', '2031-01-07', 600), 600);
  assert.equal(minuteAfter(book, 'LA', '2031-01-08', 510), 510);
});
