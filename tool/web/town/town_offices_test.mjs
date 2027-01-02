// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the offices of the town do that sell by quote, and the lessons that are booked by name: which lines have a way, and
// what the pages are asked for. The windows are stand-ins that write down each word that is tapped or typed.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { letInByTeacher, productOf, roomIn } from './classes.mjs';
import { bookForClient, comesUnbooked, freePlace, lessonIn, letWait, replaceTeacher, useCard } from './lessons.mjs';
import { needsOf } from './needs.mjs';
import { wordsThrough } from './before.mjs';
import { noVatOnTop } from './trade.mjs';
import { setRules } from './rules.mjs';
import { billProject, makeOrder, offerOf, sendQuote } from './quotes.mjs';

const CALENDAR = ['ID', 'Date', 'Start', 'Space', 'Action', 'Party', 'Detail', 'Link', 'Qty'];
const file = {
  Calendar: [CALENDAR, [
    ['E1', '2031-01-06', '07:20', 'AT', 'Quote', 'Mill', 'Barn · hourly cap 40 h', 'Barn1', 65],
    ['E2', '2031-01-06', '07:45', 'AT', 'Sales order', 'Mill', 'Barn · approved', 'Barn1', 0],
    ['E3', '2031-01-06', '11:00', 'AT', 'Quote', 'Mill', 'Two lamps', 'Fit1', 540],
    ['E4', '2031-01-07', '13:00', 'AT', 'Sales order', 'Mill', 'Approved', 'Fit1', 2],
    ['E5', '2031-01-05', '10:00', 'LA', 'Phone', 'Ada Low', 'Named booking · 2031-01-07', 'LA2031-01-07', 0],
    ['E6', '2031-01-07', '18:00', 'LA', 'Attendance', 'Ada Low', 'Latin', 'LA2031-01-07', 1],
  ]],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'EUR', 'CCY', 'Link'], [
    ['F1', 'AT', 'Mill', 'Barn · 12 h × 65', 780, 'EUR', 'Barn1'],
    ['F2', 'LA', 'Ada Low', 'Latin ticket', 18, 'EUR', 'LA2031-01-07'],
  ]],
  Workspaces: [['ID', 'Business'], [['AT', 'Atelier'], ['LA', 'Latin school']]],
};
const line = (id) => { const row = file.Calendar[1].find(([own]) => own === id); return { id, date: row[1], start: row[2], business: row[3], kind: row[4], party: row[5], detail: row[6], link: row[7], qty: row[8] }; };
const office = { id: 'AT', name: 'Atelier UAT', owner: { id: 'P1' }, functions: ['featureCustomerQuotesTitle', 'featureSalesOrdersTitle'], outfit: { projects: [{ name: 'Barn', about: 'Barn', basis: ['Billable'], rate: '65', team: [] }] } };
const school = { id: 'LA', name: 'Latin UAT', owner: { id: 'P2' }, functions: [], outfit: { studio: { room: 'Hall', classes: [{ name: 'Spoken Latin', called: 'Latin', on: [{ weekday: 'Tuesday', minute: 1080 }] }] } } };

/** A context whose owner's window writes down what it is asked; [shows] are the words on every page. */
function standIn(shows = [], known = {}) {
  const said = [], book = { of: (id) => known[id], once: async (id, { act }) => { known[id] = { state: 'done', gave: await act() }; return known[id].gave; }, entries: new Map() };
  const app = new Proxy({}, { get: (_, name) => async (...words) => {
    if (name === 'words') return shows;
    if (name === 'amount') return 78000;
    if (name === 'has') return shows.includes(words[0]);
    said.push([name, ...words.filter((word) => typeof word === 'string')].join(' '));
    return true;
  } });
  const owner = { who: 'P1', step: (_, act) => act(app) };
  return { said, known, context: { file, book, t: (key, values) => (values ? key + ' ' + Object.values(values).join(' ') : key), owner } };
}

test('a quote by the hour offers the hours of its cap at the price of the scenario, one of a price offers the pieces that are ordered', () => {
  assert.deepEqual(offerOf(file, line('E1')), { text: 'Barn', quantity: '40', price: '65.00', unit: 'standaloneUnitHour' });
  assert.deepEqual(offerOf(file, line('E3')), { text: 'Two lamps', quantity: '2', price: '270.00', unit: 'standaloneUnitPiece' });
});

test('a quote is written and sent, and its number is kept', async () => {
  const { said, known, context } = standIn(['Quote QT-2031-0001', '€2,600.00']);
  await sendQuote(context, { line: line('E1'), plan: office }, async () => context.owner);
  assert.equal(known.E1.gave.number, 'QT-2031-0001');
  assert.ok(said.includes('choose invoicingColCustomer Mill'));
  assert.ok(said.includes('fill standaloneInvoiceLinePrice 65.00'));
  assert.ok(!said.includes('set standaloneInvoiceLineGross'), 'who charges no VAT is not asked');
  assert.ok(said.includes('tap quoteSend'));
});

test('the order comes from the quote that the customer accepted, and waits for it', async () => {
  const { said, known, context } = standIn(['Order SO-2031-0001', 'orderConfirm', '€2,600.00'], { E1: { state: 'done', gave: { number: 'QT-2031-0001' } } });
  assert.deepEqual(needsOf(context, { line: line('E2'), plan: office }), ['E1']);
  await makeOrder(context, { line: line('E2'), plan: office }, async () => context.owner);
  assert.ok(said.indexOf('tap quoteRecordAnswer') < said.indexOf('tap quoteMakeOrder'));
  assert.ok(said.includes('tap orderConfirm'));
  assert.equal(known.E2.gave.number, 'SO-2031-0001');
});

test('a business without the function for quotes has no way for one', () => {
  const { context } = standIn();
  assert.equal(wayOf(context, { line: line('E1'), plan: { ...office, functions: [] }, all: [] }), null);
  assert.ok(wayOf(context, { line: line('E1'), plan: office, all: [] }));
});

test('a named booking finds its lesson by the day it names, and no other day of the week is one', () => {
  assert.deepEqual(lessonIn(school, line('E5')), { name: 'Spoken Latin', date: '2031-01-07', day: 'Tue, 7 Jan 2031' });
  assert.equal(lessonIn(school, line('E6')).date, '2031-01-07');
  assert.equal(lessonIn(school, { ...line('E5'), detail: 'Named booking · 2031-01-08', link: 'LA2031-01-08' }), null);
});

test('the desk books a client by name on the roster of the day of the lesson, and who comes needs that booking', async () => {
  const { said, context } = standIn(['Spoken Latin, 0 of 10 places']);
  await bookForClient(context, { line: line('E5'), plan: school }, { ownerOf: async () => context.owner, nameOf: () => 'Ada Low' });
  assert.equal(said.filter((words) => words === 'tap sessionRosterNextDay').length, 2);
  assert.ok(said.includes('fill sessionClientSearch Ada Low'));
  assert.ok(said.includes('see sessionAddClientBooked Ada Low'));
  assert.deepEqual(needsOf(context, { line: line('E6'), plan: school, all: [line('E6')] }), ['E5']);
});

test('who waits for a full lesson is booked into the place that somebody gives back', async () => {
  const row = (id, at, kind, party) => [id, '2031-01-06', at, 'LA', kind, party, 'Named booking · 2031-01-07', 'LA2031-01-07', 0];
  const full = { ...file, Calendar: [CALENDAR, [row('L1', '09:00', 'Phone', 'Ada Low'), row('L2', '10:00', 'Waitlist', 'Bo Hill'), row('L3', '11:00', 'Cancel', 'Ada Low'), row('L4', '11:01', 'Promote', 'Bo Hill')]] };
  const of = (id) => { const own = full.Calendar[1].find(([one]) => one === id); return { id, date: own[1], start: own[2], business: own[3], kind: own[4], party: own[5], detail: own[6], link: own[7] }; };
  const shows = ['Spoken Latin, 1 of 1 places', 'group: Ada Low Booked', 'group: Bo Hill sessionRosterStateBooked'], { said, known, context } = standIn(shows);
  Object.assign(context, { file: full, windows: { scroll: async () => {} } });
  known.L1 = { state: 'done' };
  const by = (name) => ({ ownerOf: async () => context.owner, nameOf: () => name });
  assert.deepEqual(needsOf(context, { line: of('L3'), plan: school, all: [] }), ['L1']);
  assert.deepEqual(needsOf(context, { line: of('L4'), plan: school, all: [] }), ['L2', 'L3']);
  await letWait(context, { line: of('L2'), plan: school }, by('Bo Hill'));
  assert.ok(said.includes('see sessionAddClientWaiting Bo Hill 1'));
  await freePlace(context, { line: of('L3'), plan: school }, by('Ada Low'));
  // the sheet has to name them: a list that still moved once had the button of the person above
  assert.equal(said.indexOf('tap sessionBusinessCancelSubmit'), said.indexOf('see sessionBusinessCancelBody Ada Low') + 2); // idle between them
  shows[0] = 'Spoken Latin, 0 of 1 places'; // the place is held for them, and booked by nobody yet
  assert.equal(wayOf(context, { line: of('L4'), plan: school, all: [] }), bookForClient);
  await bookForClient(context, { line: of('L4'), plan: school }, by('Bo Hill'));
  assert.equal(said.at(-1), 'see sessionAddClientBooked Bo Hill');
});

test('a place that the scenario only gives back is booked before anybody waits for it', async () => {
  const row = (id, at, kind, party) => [id, '2031-01-06', at, 'LA', kind, party, 'Named booking · 2031-01-07', 'LA2031-01-07', 0];
  const silent = { ...file, Calendar: [CALENDAR, [row('S1', '10:00', 'Waitlist', 'Bo Hill'), row('S2', '11:00', 'Cancel', 'Ada Low')]] };
  const of = (id, kind, party) => ({ id, date: '2031-01-06', start: '10:00', business: 'LA', kind, party, detail: 'Named booking · 2031-01-07', link: 'LA2031-01-07' });
  const shows = ['Spoken Latin, 0 of 1 places'], { said, known, context } = standIn(shows);
  context.file = silent;
  const once = context.book.once.bind(context.book);
  context.book.once = async (id, way) => { const gave = await once(id, way); known[id] = { state: 'done' }; if (id === 'S2/place') shows[0] = 'Spoken Latin, 1 of 1 places'; return gave; };
  await letWait(context, { line: of('S1', 'Waitlist', 'Bo Hill'), plan: school }, { ownerOf: async () => context.owner, nameOf: () => 'Bo Hill', holderOf: () => 'Ada Low' });
  assert.ok(said.indexOf('see sessionAddClientBooked Ada Low') >= 0 && said.indexOf('see sessionAddClientBooked Ada Low') < said.indexOf('see sessionAddClientWaiting Bo Hill 1'));
  assert.deepEqual(needsOf(context, { line: of('S2', 'Cancel', 'Ada Low'), plan: school, all: [] }), ['S1']);
});

test('a place whose end a stopped run did not see is given back only when the roster still has it', async () => {
  const row = (id, kind) => [id, '2031-01-06', '10:00', 'LA', kind, 'Ada Low', 'Named booking · 2031-01-07', 'LA2031-01-07', 0];
  const shows = ['Spoken Latin, 1 of 1 places', 'group: Ada Low sessionRosterStateBooked'], { said, context } = standIn(shows, { G1: { state: 'done' } });
  Object.assign(context, { file: { ...file, Calendar: [CALENDAR, [row('G1', 'Phone'), row('G2', 'Cancel')]] }, windows: { scroll: async () => {} } });
  const seen = [];
  context.book.once = async (_, { look }) => void seen.push(await look(true));
  const the = { line: { id: 'G2', date: '2031-01-06', business: 'LA', kind: 'Cancel', party: 'Ada Low', detail: 'Named booking · 2031-01-07', link: 'LA2031-01-07' }, plan: school };
  const by = { ownerOf: async () => context.owner, nameOf: () => 'Ada Low' };
  await freePlace(context, the, by);
  shows.splice(0, 2, 'Spoken Latin, 0 of 1 places');
  await freePlace(context, the, by);
  assert.deepEqual(seen, [null, { class: 'Spoken Latin', on: '2031-01-07' }]);
  assert.ok(!said.includes('tap sessionBusinessCancelSubmit'));
});

test('a substitute whom the business knows gets the lesson of one date, in the week of that date', async () => {
  const twice = { ...school, outfit: { studio: { ...school.outfit.studio, substitutes: ['Bo Hill'], classes: [{ name: 'Spoken Latin', called: 'Latin', on: [{ weekday: 'Tuesday', minute: 1080 }, { weekday: 'Thursday', minute: 1080 }] }] } } };
  const { said, context } = standIn();
  context.file = { ...file, Workspaces: [['ID', 'Business', 'Owner'], [['BH', 'Hill teaching', 'Bo Hill'], ['LA', 'Latin school', 'Cy Roe']]] };
  const the = { line: { id: 'A1', business: 'LA', kind: 'Assignment', party: 'BH', date: '2031-01-05', detail: 'Accept teaching · 2031-01-09', link: 'LA2031-01-09' }, plan: twice };
  assert.equal(wayOf(context, { ...the, all: [] }), replaceTeacher);
  assert.equal(wayOf(context, { ...the, line: { ...the.line, party: 'LA' }, all: [] }), null, 'who is no substitute of the plan gets no lesson');
  await replaceTeacher(context, the, { ownerOf: async () => context.owner });
  assert.equal(said.filter((words) => words === 'tap calendarNext').length, 1, 'the 5th is a Sunday, and the lesson lies in the week after it');
  assert.ok(said.indexOf('tap Bo Hill') > said.indexOf('tap Spoken Latin') && said.indexOf('tap sessionPlannerPublish') > said.indexOf('tap Bo Hill'));
});

test('a card of ten is sold by its number, and a class that is held on one day takes one from it', async () => {
  const studio = { teacher: 'Cy Roe', room: 'Hall', products: [{ name: '10-class card', sessions: '10' }], classes: [{ name: 'Open Latin', minutes: '60', on: [], alsoOn: [{ date: '2031-01-09', minute: 1200 }] }] };
  const plan = { ...school, outfit: { studio } };
  const uses = { id: 'C1', business: 'LA', kind: 'Pass', party: 'Ada Low', date: '2031-01-09', qty: -1, detail: 'LA10-01 · 10 → 9', link: 'C' };
  const { said, known, context } = standIn(['Open Latin, 0 of 10 places', 'group: Ada Low deskCustomersSessionsLeft 10-class card 9']);
  assert.equal(wayOf(context, { line: uses, plan, all: [] }), useCard);
  await useCard(context, { line: uses, plan }, { ownerOf: async () => context.owner, nameOf: () => 'Ada Low' });
  assert.ok(said.indexOf('tap sessionTimetableAdd') < said.indexOf('see sessionAddClientBooked Ada Low'), said.join('\n'));
  assert.deepEqual(known.C1.gave, { compared: { left: 9 } });
  assert.equal(productOf(plan, { Description: '10-class card LA10-01' }).name, '10-class card');
  assert.equal(productOf(plan, { Description: '10-class cards' }), undefined);
});

test('the roster is turned back when it was left on a later day', async () => {
  const { said, context } = standIn(['Spoken Latin, 0 of 10 places', 'button: Thu, 9 Jan 2031']);
  await bookForClient(context, { line: line('E5'), plan: school }, { ownerOf: async () => context.owner, nameOf: () => 'Ada Low' });
  assert.equal(said.filter((words) => words === 'tap sessionRosterPreviousDay').length, 2);
  assert.ok(!said.includes('tap sessionRosterNextDay'));
});

test('while the page still shows the lesson of another day, nobody is booked', async () => {
  const { said, context } = standIn(['Spoken Latin, 10 of 10 places']);
  await assert.rejects(bookForClient(context, { line: line('E5'), plan: school }, { ownerOf: async () => context.owner, nameOf: () => 'Ada Low' }), /does not show "Spoken Latin" with 0 booked/);
  assert.ok(!said.includes('tap sessionAddClientAction'));
});

test('who stands below the edge of the roster is brought into view before they are checked in, and who came already is left alone', async () => {
  for (const [state, taps] of [['Booked', 1], ['sessionRosterStateAttended', 0]]) {
    const shows = ['Spoken Latin, 1 of 10 places'], { said, context } = standIn(shows);
    let scrolled = 0;
    context.windows = { scroll: async () => { scrolled++; shows.push('group: Ada Low ' + state); } };
    const done = await letInByTeacher(context, { line: { ...line('E6') }, plan: school }, lessonIn(school, line('E6')), async () => {}, { ownerOf: async () => context.owner, nameOf: () => 'Ada Low' });
    assert.equal(scrolled, 1);
    assert.equal(said.filter((words) => words.startsWith('tap sessionRosterCheckIn')).length, taps);
    assert.equal(!!done.found, !taps);
  }
});

test('who came to a lesson whose attendance is closed is reported, and the report is accepted under Events', async () => {
  const { said, context } = standIn(['Spoken Latin, 1 of 10 places', 'sessionRosterClosedNote', 'group: Ada Low Did not come', 'Ada Low came late to Spoken Latin']);
  const done = await letInByTeacher(context, { line: { ...line('E6') }, plan: school }, lessonIn(school, line('E6')), async () => {}, { ownerOf: async () => context.owner, nameOf: () => 'Ada Low', enter: async () => {} });
  const at = (words) => said.findIndex((one) => one.startsWith(words));
  assert.ok(at('tap sessionRosterReportLate') >= 0 && at('tap sessionRosterReportLate') < at('tap eventAccept'), said.join('\n'));
  assert.equal(done.by, 'late report');
  assert.equal(at('tap sessionRosterCheckIn'), -1);
});

test('a long statement is read to its end: what stands below the edge counts too', async () => {
  const pages = [['F1 Ada'], ['F1 Ada', 'F2 Bo'], ['F2 Bo', 'Confirm']];
  let at = 0;
  const app = { words: async () => pages[at], sleep: async () => {} }, scroll = async () => { at = Math.min(at + 1, 2); };
  assert.deepEqual(await wordsThrough(app, scroll, (words) => words.includes('Confirm')), ['F1 Ada', 'F2 Bo', 'Confirm']);
  at = 0;
  assert.deepEqual(await wordsThrough(app, scroll, (words) => words.includes('F1 Ada')), ['F1 Ada'], 'it goes no further than it has to');
});

test('who charges VAT says that the price has it in it, and an amount with VAT on top of it is refused', async () => {
  const taxed = { ...office, outfit: { ...office.outfit, identity: { vatId: 'FR1' } } };
  const { said, context } = standIn(['Quote QT-2031-0001', '€2,600.00']);
  await sendQuote(context, { line: line('E1'), plan: taxed }, async () => context.owner);
  assert.ok(said.indexOf('set standaloneInvoiceLineGross') > said.indexOf('fill standaloneInvoiceLinePrice 65.00'));
  assert.doesNotThrow(() => noVatOnTop(['Net €15.00', 'Total €18.00'], 1800));
  assert.throws(() => noVatOnTop(['Net €18.00', 'Total €21.60'], 1800), /21\.60/);
});

test('a business without automatic bills has no schedule to switch off, and one with a schedule gets it switched off', async () => {
  for (const [shows, changed] of [[['workspacePaymentsBillingTitle'], false], [['billingRulesTitle When the invoices go out'], true]]) {
    const { said, known, context } = standIn(shows);
    await setRules(context, context.owner, 'setup/AT', { automaticBills: false });
    assert.equal(known['setup/AT/automatic bills switched off'].state, 'done');
    assert.equal(said.includes('tap billingRulesTitle'), changed);
    // the series of the credit notes is saved in any case
    assert.equal(said.filter((words) => words.startsWith('tap commonSave')).length, changed ? 2 : 1);
  }
});

test('a lesson that names its limit is read on the roster, in the room of the plan', () => {
  const { context } = standIn();
  const held = { ...line('E6'), id: 'E7', kind: 'French', detail: 'Spoken Latin · limit 10' };
  assert.equal(wayOf(context, { line: held, plan: school, all: [] })?.name, 'readRoster');
  assert.equal(roomIn(school, held), 'Hall');
  assert.equal(roomIn(school, { ...held, detail: 'Flow · Annexe' }), 'Annexe');
});

test('the ticket of a lesson is an invoice, and the hours of a project are billed from the project', () => {
  const { context } = standIn();
  const doc = (id, business, detail) => ({ id, date: '2031-01-07', start: '17:55', business, kind: 'Document', party: '', detail, link: '', qty: 1 });
  assert.ok(wayOf(context, { line: doc('E8', 'LA', 'F2 · Latin ticket'), plan: school, all: [] }));
  assert.equal(wayOf(context, { line: doc('E9', 'AT', 'F1 · Barn · 12 h × 65'), plan: office, all: [] })?.name, 'billProject');
});

test('hours whose price has the VAT in it are billed by an invoice of their own', async () => {
  const taxed = { ...office, outfit: { ...office.outfit, identity: { vatId: 'FR1' } } };
  const { said, context } = standIn(['Net €650.00', 'Total €780.00', 'billInvoiceCard INV-2031-0001']);
  Object.assign(context.owner, { place: 'business', inside: taxed.name });
  context.windows = { of: async () => context.owner };
  await billProject(context, { line: { id: 'E9', date: '2031-01-07', business: 'AT', kind: 'Document', party: 'Mill', detail: 'F1 · Barn · 12 h × 65' }, plan: taxed, all: [] });
  assert.ok(said.includes('fill standaloneInvoiceLinePrice 780.00') && said.includes('set standaloneInvoiceLineGross'), said.join('\n'));
  assert.ok(!said.includes('tap projectsInvoice'));
});

test('a workshop has the day of its line, and who comes to it unbooked gets their place from the desk', async () => {
  const studio = { room: 'Hall', classes: [{ name: 'Draw a house', called: 'Draw', on: [{ weekday: 'Tuesday', minute: 570 }] }] };
  const house = { id: 'AT', owner: { id: 'P1' }, outfit: { studio } };
  const held = { id: 'W1', kind: 'Workshop', business: 'AT', date: '2031-01-07', party: 'Ada', detail: 'Draw a house', link: 'Lab1', qty: 3 };
  const came = { ...held, id: 'W2', kind: 'Attendance', detail: 'Draw workshop', party: 'Bo Hill' };
  const own = { ...file, Calendar: [CALENDAR, [held, came].map((l) => [l.id, l.date, '09:30', 'AT', l.kind, l.party, l.detail, l.link, 1])] };
  const { context, known } = standIn();
  context.file = own;
  assert.equal(lessonIn(house, came).date, '2031-01-07');
  assert.equal(lessonIn(house, { ...came, date: '2031-01-08' }), null, 'the timetable has none on a Wednesday');
  assert.ok(comesUnbooked(context, { line: came, plan: house }));
  assert.ok(!comesUnbooked({ file }, { line: line('E6'), plan: school }), 'who was booked by a line needs no other place');
  assert.equal(wayOf(context, { line: held, plan: house })?.name, 'readRoster');
  assert.equal(wayOf(context, { line: came, plan: house })?.name, 'comeToLesson');
  assert.equal(roomIn(house, held), 'Hall');
  assert.deepEqual(needsOf(context, { line: held, plan: house, all: [held, came] }), ['W2']);
  known['W2/place'] = { state: 'done' };
  const shows = ['Draw a house, 1 of 10 places', 'group: Cy Moss Booked'];
  const second = standIn(shows, known);
  second.context.file = own;
  await bookForClient(second.context, { line: { ...came, id: 'W3/place', party: 'Cy Moss' }, plan: house }, { ownerOf: async () => second.context.owner, nameOf: () => 'Cy Moss' });
  assert.ok(second.said.includes('fill sessionClientSearch Cy Moss'), 'the place of the first is counted');
  const begun = standIn([...shows, 'button: sessionWalkInSubmit'], { 'W2/place': { state: 'done' } });
  begun.context.file = own;
  await bookForClient(begun.context, { line: { ...came, id: 'W3/place', party: 'Cy Moss' }, plan: house }, { ownerOf: async () => begun.context.owner, nameOf: () => 'Cy Moss' });
  assert.ok(begun.said.includes('tap sessionWalkInSubmit') && begun.said.includes('see sessionWalkInDone Cy Moss'), 'a lesson that has begun checks them in at once');
});
