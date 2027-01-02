// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that gives classes: who books a place, who comes, what the roster says at the end, and the membership that
// is sold for it.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { ACTS, wayOf } from './acts.mjs';
import { Book } from './book.mjs';
import { classIn, compareUses, placesOf, sameName, usesOf } from './classes.mjs';
import { momentOf } from './moments.mjs';
import { Difference } from './stops.mjs';

const line = (more) => ({ business: 'BA', date: '2031-01-07', start: '18:30', end: '19:30', link: 'BA2031-01-07', ...more });
const BOOKS = line({ id: 'E1', kind: 'Reservation', date: '2031-01-06', start: '10:15', party: 'Ada', detail: 'Stretch · 2031-01-07' });
const HELD = line({ id: 'E2', kind: 'Yoga', party: 'Bo', detail: 'Stretch · Hall' });
const COMES = line({ id: 'E3', kind: 'Attendance', party: 'Ada', detail: 'Stretch · Hall' });
const PLAN = { id: 'BA', name: 'The hall UAT', owner: { id: 'P9', name: 'Bo Reed', email: 'bo@town.invalid' }, outfit: { studio: {
  room: 'Hall', places: '8', classes: [{ name: 'Stretch', on: [{ weekday: 'Tuesday', minute: 1110 }] }], products: [{ name: 'All month' }],
} } };
const FILE = {
  People: [['ID', 'Name', 'Test email'], [['P1', 'Ada Moss', 'ada@town.invalid'], ['P9', 'Bo Reed', 'bo@town.invalid']]],
  Roles: [['ID', 'Space', 'Person'], [['P1', 'BA', 'Ada Moss'], ['P9', 'BA', 'Bo Reed']]],
  Documents: [['ID', 'Seller', 'Buyer', 'Description', 'CCY', 'EUR'], [['F1', 'BA', 'Ada', 'All month', 'EUR', 40]]],
  Calendar: [['ID', 'Date', 'Space', 'Action', 'Detail'], []],
};
const has = (one, all, plan = PLAN) => !!wayOf({ file: FILE, book: { of: () => undefined } }, { line: one, plan, all }, ACTS);

/** A town in which each window shows [words], and what is done in them. */
function scene(t, words) {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'classes-'));
  const book = new Book(path.join(folder, 'book.jsonl'), 'here');
  t.after(() => { book.close(); fs.rmSync(folder, { recursive: true }); });
  const seen = [];
  for (const who of ['P1', 'P9']) book.write('setup/' + who + '/account', { state: 'done', gave: {} });
  const windowOf = (who) => ({ who, place: 'business', inside: PLAN.name, step: async (_, act) => act(new Proxy({
    words: async () => words, has: async (what) => words.some((one) => one.includes(what)), see: async (what) => ({ text: String(what) }),
    tap: async (what) => void seen.push(who + ' taps ' + what),
  }, { get: (own, name) => own[name] ?? (async () => {}) })) });
  const said = (key, values) => (key === 'sessionActOn' ? values.action + ': ' + values.target : [key, ...Object.values(values ?? {})].join(' '));
  return { seen, book, context: { file: FILE, book, t: said, windows: { of: async (who) => windowOf(who), scroll: async (who) => void seen.push(who + ' scrolls') } } };
}

test('a line of a class names its class and its day, by the timetable of the plan', () => {
  assert.deepEqual(classIn(PLAN, BOOKS), { name: 'Stretch', date: '2031-01-07', day: 'Tue, 7 Jan 2031' });
  assert.deepEqual(classIn(PLAN, COMES), { name: 'Stretch', date: '2031-01-07', day: 'Tue, 7 Jan 2031' });
  assert.equal(classIn(PLAN, { ...BOOKS, detail: 'Desk 3' }), null);
  assert.equal(classIn(PLAN, { ...BOOKS, detail: 'Stretch · 2031-01-08' }), null, 'no class of the timetable on that day');
  assert.equal(classIn({ outfit: {} }, BOOKS), null);
});

test('a class that the plan has on one day alone is put on the timetable of that day once, in its room, and then booked', async (t) => {
  const studio = { ...PLAN.outfit.studio, otherRooms: ['Annexe'], classes: [{ ...PLAN.outfit.studio.classes[0], minutes: '60', alsoOn: [{ date: '2031-01-08', minute: 1110, room: 'Annexe' }] }] };
  const plan = { ...PLAN, outfit: { studio } }, { seen, book, context } = scene(t, ['button: sessionBookingBook: Stretch, Wed, 8 Jan 2031, 18:30–19:30, Annexe']);
  for (const id of ['E1', 'E4']) {
    const one = { ...BOOKS, id, detail: 'Stretch · 2031-01-08' };
    await wayOf(context, { line: one, plan, all: [one] }, ACTS)(context, { line: one, plan, all: [one] });
  }
  assert.equal(seen.filter((one) => one === 'P9 taps sessionTimetableAdd').length, 1);
  assert.ok(seen.includes('P9 taps Annexe') && seen.includes('P9 taps Wednesday'), seen.join('\n'));
  assert.equal(seen.filter((one) => one === 'P1 taps sessionBookingBook: Stretch, Wed, 8 Jan 2031').length, 2);
  assert.equal(book.of('class-day/BA/Stretch/2031-01-08').state, 'done');
  assert.ok(has({ ...COMES, date: '2031-01-08', detail: 'Stretch · Annexe' }, [], plan));
});

test('a class in another room than that of the timetable has no way, and nor have its people', () => {
  assert.ok(has(COMES, [HELD, COMES]));
  assert.ok(!has({ ...COMES, detail: 'Stretch · Annexe' }, [COMES]));
  assert.ok(!has({ ...HELD, detail: 'Stretch · Annexe' }, [HELD]));
});

test('the day of a class is lived when it begins', () => {
  assert.equal(momentOf([line({ kind: 'Time entry', start: '18:00' }), HELD, COMES]), 1110);
});

test('the member books a place, and is let in to no other class', async (t) => {
  const { seen, book, context } = scene(t, ['button: sessionBookingBook: Stretch, Tue, 7 Jan 2031, 18:30–19:30, Hall']);
  await wayOf(context, { line: BOOKS, plan: PLAN, all: [BOOKS] }, ACTS)(context, { line: BOOKS, plan: PLAN, all: [BOOKS] });
  assert.ok(seen.includes('P1 taps sessionBookingBook: Stretch, Tue, 7 Jan 2031'));
  assert.equal(book.of('E1').state, 'done');
});

test('whose own page names another booking is checked in by the teacher on the roster', async (t) => {
  const { seen, book, context } = scene(t, ['mySpacesDiscover', 'group: Desk 1 The office UAT', 'button: Stretch, 18:30, 2 of 8 places', 'group: Ada Moss sessionRosterStateBooked']);
  await ACTS.Attendance[0].act(context, { line: COMES, plan: PLAN, all: [HELD, COMES] });
  assert.ok(seen.includes('P9 taps sessionRosterCheckIn'));
  assert.equal(book.of('E3').gave.by, 'teacher');
});

test('who is in already, because a try before ended late, is not checked in again', async (t) => {
  const { seen, book, context } = scene(t, ['mySpacesDiscover', 'group: Stretch Tue, 7 Jan · 18:30 Class · The studio UAT myReservationsStatusCheckedIn']);
  const plan = { ...PLAN, name: 'The studio UAT' };
  await ACTS.Attendance[0].act(context, { line: COMES, plan, all: [HELD, COMES] });
  assert.ok(!seen.some((one) => one.includes('CheckIn')), seen.join('\n'));
  assert.equal(book.of('E3').state, 'done');
});

test('the roster at the end of the class has to say who came and how many places there are', async (t) => {
  assert.deepEqual(placesOf(['button: Stretch, 18:30, 2 booked of 8 places'], { name: 'Stretch' }), { booked: 2, places: 8 });
  const { context } = scene(t, ['button: Stretch, 18:30–19:30, 2 booked of 8 places', 'Hall', 'group: Ada Moss sessionRosterStateAttended', 'group: Bo Reed sessionRosterStateBooked']);
  const two = { ...COMES, id: 'E4', party: 'Bo' };
  await assert.rejects(ACTS.Yoga[0].act(context, { line: HELD, plan: PLAN, all: [HELD, COMES, two] }), /2 .*came.*1/s);
});

test('a sale that was begun and is there already is found by its number, also when another business has the same number', async (t) => {
  const sale = line({ id: 'E5', kind: 'Document', party: 'Ada', detail: 'F1 · All month' });
  const { seen, book, context } = scene(t, ['button: Ada MOSS Due today €40.00', 'button: INV-2031-0001 due 7 Jan €40.00']);
  assert.ok(sameName('Zoé Exemple'.normalize('NFD'), 'button: Zoé EXEMPLE 1'.normalize('NFC')), 'an accent may be a letter of its own');
  book.write('E99', { state: 'done', gave: { number: 'INV-2031-0001' } }); // a line of another business
  book.write('E5', { state: 'started' });
  await ACTS.Document.find(({ can }) => can(context, { line: sale, plan: PLAN })).act(context, { line: sale, plan: PLAN });
  assert.deepEqual(book.of('E5').gave, { number: 'INV-2031-0001' });
  assert.ok(!seen.some((one) => one.includes('deskTaskSell')), 'nothing is sold twice');
});

test('who holds what is not paid yet is sold nothing again, and the run stops', async (t) => {
  const sale = line({ id: 'E5', kind: 'Document', party: 'Ada', detail: 'F1 · All month' });
  const { seen, context } = scene(t, ['group: Ada Moss deskCustomersPending All month 0 0 €40.00']);
  await assert.rejects(ACTS.Document.find(({ can }) => can(context, { line: sale, plan: PLAN })).act(context, { line: sale, plan: PLAN }), /has it already/);
  assert.ok(!seen.some((one) => one.includes('deskTaskSell')));
});

test('a membership of the plan is sold as one, whatever else the business invoices', () => {
  const sale = line({ id: 'E5', kind: 'Document', party: 'Ada', detail: 'F1 · All month' });
  assert.ok(has(sale, [sale]));
  assert.ok(!has(sale, [sale], { ...PLAN, outfit: {} }));
});

test('a class with a price that is booked after the membership was paid comes out of it, and the member reads so', async (t) => {
  const studio = { ...PLAN.outfit.studio, classes: [{ ...PLAN.outfit.studio.classes[0], price: '18.00' }], products: [{ name: 'All month', aMonth: '8' }] };
  const plan = { ...PLAN, outfit: { studio } };
  const Calendar = [['ID', 'Date', 'Space', 'Action', 'Party', 'Detail'], [
    ['B0', '2031-01-06', 'BA', 'Reservation', 'Ada', 'Stretch · 2031-01-07'], ['M1', '2031-01-06', 'BA', 'Bank match', 'Ada', 'F1 · SEPA'],
    ['B1', '2031-01-13', 'BA', 'Reservation', 'Ada', 'Stretch · 2031-01-14'], ['B2', '2031-01-14', 'BA', 'Reservation', 'Ada', 'Stretch · 2031-01-21'], ['B3', '2031-01-28', 'BA', 'Reservation', 'Ada', 'Stretch · 2031-02-04']]];
  const right = scene(t, ['sessionHeldUsedThisMonth 2 8']);
  right.context.file = { ...FILE, Calendar };
  for (const [id] of Calendar[1]) if (id !== 'B2') right.book.write(id, { state: 'done', gave: {} });
  const uses = (date, of = plan) => usesOf(right.context, { plan: of, date }).map(({ used }) => used);
  assert.deepEqual([uses('2031-01-05'), uses('2031-01-06'), uses('2031-01-14')], [[], [0], [1]], 'B2 is a gap and takes nothing');
  right.book.write('B2', { state: 'done', gave: {} });
  assert.deepEqual(uses('2031-01-31'), [2]);
  assert.deepEqual(uses('2031-01-31', { ...plan, outfit: { studio: { ...studio, classes: PLAN.outfit.studio.classes } } }), [0], 'a class without a price takes nothing');
  await compareUses(right.context, { plan, date: '2031-01-31' });
  assert.deepEqual(right.book.of('uses/BA/2031-01-31/Ada').gave.compared, { used: 2, aMonth: 8 });
  const wrong = scene(t, ['sessionHeldUsedThisMonth 1 8']);
  Object.assign(wrong.context, { file: right.context.file, book: right.book });
  await assert.rejects(compareUses(wrong.context, { plan, date: '2031-01-30' }), Difference);
});
