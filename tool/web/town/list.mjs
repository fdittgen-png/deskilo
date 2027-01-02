// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The list of docs/testing/TEN_BUSINESSES.md, written from the decisions themselves (kinds.mjs, acts.mjs):
//
//   node tool/web/town/list.mjs            says what the page should hold
//   node tool/web/town/list.mjs --write    writes it between the two marks of the page
//
// town_list_test.mjs stops when the page says something else than the robot does.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { ACTS } from './acts.mjs';
import { KINDS } from './kinds.mjs';

export const PAGE = fileURLToPath(new URL('../../../docs/testing/TEN_BUSINESSES.md', import.meta.url));
export const MARKS = ['<!-- written by tool/web/town/list.mjs -->', '<!-- to here -->'];

/** What a kind is whose lines are not all alike, in the words of the page. */
export const BY_LINE = {
  Document: 'a figure of the till for its daily sum, an invoice for a sale, a supplier\'s bill for a purchase; wages, withdrawals, taxes and loans have none',
  Reservation: 'the bookings; a room of a partner is booked once, in the business that lets it',
  PO: 'the purchase orders; goods that go from the supplier straight to the customer have no order',
  Delivery: 'the deliveries, with the signature in their note; goods that go from the supplier straight to the customer have none',
  Inspection: 'the quarantine place of the stock, with the reason in the note; what the supplier finds out itself is a note',
  'Time entry': 'hours of a project; those nobody bills go to an internal project marked as not billable; what a member works for somebody else has no place in the business',
  Timesheet: 'the hours of a month on the page of the hours; those a member works for somebody else have no place in the business',
  'Cash count': 'the drawer on the page of the till; letters between the bank and the business are notes',
  Asset: 'the value and the order level of goods, and things of the business; lending a thing has no page',
  'Price change': 'prices, a credit note for a rent, and discounts at the till; what is only said is a note',
  'Expense claim': 'expenses; kilometres without an amount, and what is asked and answered, are notes',
  Leave: 'absences; what is agreed in words is a note, and the hours show it',
  Event: 'the timetable, where somebody books a place; the day itself is a note',
  'Data request': 'invoices sent again and the data of a member; a file that is made outside the app is a note',
  Voucher: 'promotions and meal vouchers; no voucher keeps the rest of its amount',
  Access: 'badges; there is no register of keys',
};

const cell = (words) => words.replaceAll('|', '\\|');
const table = (head, rows) => ['| ' + head.join(' | ') + ' |', '|' + head.map(() => '---|').join(''), ...rows.map((row) => '| ' + row.map(cell).join(' | ') + ' |')].join('\n');

/** The list in the words of the page. */
export function listOfKinds(kinds = KINDS, acts = ACTS) {
  const all = Object.entries(kinds), fixed = (as) => all.filter(([, one]) => one.as === as);
  const robot = (kind) => (Object.hasOwn(acts, kind) ? 'yes' : 'not yet');
  return [
    '### Done on a page, or compared with one',
    table(['Kind', 'Page', 'The robot does it', 'The detour it takes'],
      [...fixed('step'), ...fixed('figure')].map(([kind, one]) => [kind, one.screen + (one.as === 'figure' ? ' (compared)' : ''), robot(kind), one.instead ?? ''])),
    '### Decided line by line',
    table(['Kind', 'What it is', 'The robot does it'], all.filter(([, one]) => typeof one === 'function').map(([kind]) => [kind, BY_LINE[kind], robot(kind)])),
    '### The app has no page for it',
    table(['Kind', 'Why'], fixed('impossible').map(([kind, one]) => [kind, one.why])),
    '### Said, and entered nowhere',
    table(['Kind', 'What it is'], fixed('note').map(([kind, one]) => [kind, one.why])),
  ].join('\n\n');
}

/** [page] with [list] between its marks. */
export function withList(page, list) {
  const [from, to] = MARKS.map((mark) => page.indexOf(mark));
  if (from < 0 || to < from) throw new Error('the page has not both marks');
  return page.slice(0, from + MARKS[0].length) + '\n\n' + list + '\n\n' + page.slice(to);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (process.argv.includes('--write')) writeFileSync(PAGE, withList(readFileSync(PAGE, 'utf8'), listOfKinds()));
  else console.log(listOfKinds());
}
