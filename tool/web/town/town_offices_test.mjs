// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the offices of the town do that sell by quote, and the lessons that are booked by name: which lines have a way, and
// what the pages are asked for. The windows are stand-ins that write down each word that is tapped or typed.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { wayOf } from './acts.mjs';
import { letInByTeacher, roomIn } from './classes.mjs';
import { bookForClient, lessonIn } from './lessons.mjs';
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
  for (const [shows, changed] of [[['workspacePaymentsBillingTitle'], false], [['billingRulesTitle'], true]]) {
    const { said, known, context } = standIn(shows);
    await setRules(context, context.owner, 'setup/AT', { automaticBills: false });
    assert.equal(known['setup/AT/automatic bills off'].state, 'done');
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
