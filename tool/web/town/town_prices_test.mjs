// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a price has the VAT in it, for each business; what is made with another total stops the run, and is put right.
import assert from 'node:assert/strict';
import test from 'node:test';
import { correctedIn, madeOf, putRight } from './corrections.mjs';
import { CHARGES_VAT, pricesTable, proofOf, provePrices, sameTotal, totalIn, vatInPrice } from './prices.mjs';
import { stopIn, WrongDocument } from './stops.mjs';

/** What each business sells in this small town: its text, its amount, and the receipts of a day at a till. */
const SELLS = {
  CO: ['Dues', 30], IM: ['Lease', 1080], PI: ['Lunch till · 5 covers', 70, [42, 28]], YO: ['All month', 89], AR: ['Barn · 117 h × 65', 7605],
  BE: ['Outside · 3 h × 55', 165], IT: ['Mill · 120 h × 58', 6960], FR: ['Ticket', 18], TU: ['A lesson for somebody', 65], DS: ['Lamp', 65],
};

/** The file of a town where the business [id] sells one thing, paid with [more] of its price on top. */
function fileOf(id, more = 1) {
  const [text, price, receipts = []] = SELLS[id];
  return {
    Workspaces: [['ID', 'Business'], [[id, 'One UAT']]],
    Documents: [['ID', 'Issued', 'Seller', 'Description', 'EUR', 'Paid'], [['F1', '2031-01-04', id, text, price, '2031-02-01']]],
    Tickets: [['Receipt', 'EUR', 'Batch'], receipts.map((one, i) => ['F1-' + i, one, 'F1'])],
    Cash: [['Month', 'Space', 'Billed', 'In'], [[1, id, price, 0], [2, id, 0, price * more]]],
  };
}
/** The plan of the business [id], with a VAT number where it [charges]. */
const planOf = (id, charges = CHARGES_VAT[id]) => ({ id, name: 'One UAT', outfit: { identity: charges ? { vatId: 'FR1' } : {} } });

for (const id of Object.keys(SELLS)) {
  test(id + ': ' + (CHARGES_VAT[id] ? 'its prices have the VAT in them' : 'it charges no VAT') + ', and its totals prove the price', () => {
    assert.equal(vatInPrice(planOf(id)), CHARGES_VAT[id]);
    assert.doesNotThrow(() => provePrices(fileOf(id), planOf(id)));
    assert.throws(() => provePrices(fileOf(id, 1.2), planOf(id)), /not proven: .* received in month 2/, 'tax on top of the price');
    assert.throws(() => provePrices(fileOf(id), planOf(id, !CHARGES_VAT[id])), /VAT number/);
    assert.match(pricesTable(fileOf(id)), CHARGES_VAT[id] ? /VAT in the price  1 documents/ : /no VAT            1 documents/);
  });
}

test('hours and receipts that do not come to their document prove nothing, and neither does a business that sells nothing', () => {
  const file = fileOf('AR');
  file.Documents[1][0][4] = 9126;
  assert.match(proofOf(file, 'AR').wrong.join(), /AR F1: 7605 instead of 9126/);
  assert.match(proofOf(fileOf('AR'), 'IT').wrong.join(), /nothing that proves/);
});

test('the total of a page is its largest amount beside no list, and another one than that of the scenario is a stop', () => {
  assert.equal(totalIn(['Mill €2,160.00 Sent Before VAT: €1,800.00', 'button: QUO-1 €31,980.00', 'group: 2 shown €34,140.00', '2 lamps × €900.00']), 216000);
  assert.equal(totalIn(['nothing']), null);
  assert.doesNotThrow(() => sameTotal({ id: 'E1' }, 'QUO-1', 1800, 1800));
  assert.throws(() => sameTotal({ id: 'E1' }, 'INV-1', 2160, 1800), (e) => stopIn(e) instanceof WrongDocument && /INV-1 says 21\.6 with VAT, the scenario 18/.test(e.message));
});

/** A business with an invoice, a quote and its order, each with a total of its own on its page, and a book that a run may go on with. */
function office(totals) {
  const file = { Documents: [['ID', 'Seller', 'EUR'], [['F1', 'AR', 18]]] }, said = [], entries = new Map();
  const book = {
    entries, of: (id) => entries.get(id), write: (id, entry) => entries.set(id, { ...entries.get(id), ...entry }),
    once: async (id, { act, look }) => { if (book.of(id)?.state === 'done') return; book.write(id, { state: 'done', gave: (book.of(id) && await look()) || await act() }); },
  };
  const lines = [['E1', 'Quote'], ['E2', 'Sales order'], ['E3', 'Document']].map(([id, kind], i) => {
    book.write(id, { state: 'done', gave: { number: 'NR-' + (i + 1) } });
    return { id, kind, business: 'AR', detail: 'F1 · Ticket' };
  });
  const gone = new Set();
  const app = { words: async () => (gone.has(app.on) ? ['gone'] : []), idle: async () => {} };
  const kind = (stays) => ({
    due: () => 1800, show: async (_, __, { number }) => { app.on = number; }, total: async () => totals[app.on] ?? 1800, gone: 'gone',
    cancel: async () => { said.push('cancels ' + app.on); if (stays) return { stays }; gone.add(app.on); },
    make: async (_, { line }) => { said.push('makes ' + line.id); book.write(line.id, { state: 'done', gave: { number: 'NEW-' + line.id } }); },
  });
  const kinds = { Document: kind(), Quote: kind('Accepted'), 'Sales order': kind() };
  const owner = { step: (_, act) => act(app) };
  return { said, book, run: () => putRight({ book, file, t: (key) => key }, { id: 'AR' }, lines, kinds, async () => owner) };
}

test('what differs is cancelled, the order before its quote, and made again; the book keeps what was wrong', async () => {
  const { said, book, run } = office({ 'NR-1': 2160, 'NR-2': 2160, 'NR-3': 2160 });
  assert.equal((await run()).length, 3);
  assert.deepEqual(said, ['cancels NR-2', 'cancels NR-1', 'cancels NR-3', 'makes E1', 'makes E2', 'makes E3']);
  assert.deepEqual(correctedIn(book, 'AR'), ['E1 NR-1 €21.60 stays, now NEW-E1', 'E2 NR-2 €21.60 cancelled, now NEW-E2', 'E3 NR-3 €21.60 cancelled, now NEW-E3']);
  book.write('aside/AR/E1', { state: 'done', gave: { number: 'NR-1', cents: 2160 } });
  assert.equal(correctedIn(book, 'AR')[0], 'E1 NR-1 €21.60 set aside, now NEW-E1');
  book.write('aside/AR/E1', { state: 'done', gave: { number: 'NR-1', kept: 'its total is right' } });
  assert.equal(correctedIn(book, 'AR')[0], 'E1 NR-1 €21.60 stays, now NEW-E1');
  assert.deepEqual(await run(), [], 'a second run finds nothing any more');
});

test('a run that was stopped while it made the new quote goes on with it, and then with its order', async () => {
  const { said, book, run } = office({ 'NR-2': 2160 });
  book.write('corrected/AR/E1', { state: 'done', wrong: 'NR-1', cents: 2160, gave: { number: 'NR-1', cents: 2160, stays: 'Accepted' } });
  book.write('E1', { state: 'failed', gave: null });
  await run();
  assert.deepEqual(said, ['cancels NR-2', 'makes E1', 'makes E2']);
});

test('a page whose total cannot be read is an error, and nothing is cancelled for it', async () => {
  const { said, run } = office({ 'NR-1': NaN });
  await assert.rejects(run(), /NR-1 says no total/);
  assert.deepEqual(said, []);
});

test('what is right stays as it is, and a run that was stopped after a cancellation only makes the new one', async () => {
  const { said, book, run } = office({});
  assert.deepEqual(await run(), []);
  book.write('corrected/AR/E3', { state: 'done', wrong: 'NR-3', cents: 2160, gave: { number: 'NR-3', cents: 2160 } });
  await run();
  assert.deepEqual(said, ['makes E3']);
});

test('an invoice is not read again once its payment was matched', () => {
  const book = new Map([['E3', { state: 'done', gave: { number: 'INV-1' } }], ['U3', { state: 'failed' }]]);
  const lines = [{ id: 'E3', kind: 'Document', detail: 'F1 · Ticket' }, { id: 'U3', kind: 'Bank match', detail: 'F1 · card' }];
  const made = () => madeOf({ book: { of: (id) => book.get(id) }, file: { Documents: [['ID', 'Seller', 'EUR'], [['F1', 'AR', 18]]] } }, { id: 'AR' }, lines).map((one) => one.id);
  assert.deepEqual(made(), ['E3']);
  book.set('U3', { state: 'done' });
  assert.deepEqual(made(), []);
});
