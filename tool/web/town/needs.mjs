// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which lines of the scenario a line builds on. Where one of them is not done, the line itself cannot be: nobody comes in
// at a desk that is not reserved, and a payment settles no invoice that was never issued.
import { deskIn } from './bookings.mjs';
import { classIn } from './classes.mjs';
import { closingNeeds } from './closing.mjs';
import { soldFor } from './deliveries.mjs';
import { broughtBy, leftWith } from './goodsback.mjs';
import { lineOfNote } from './moneyback.mjs';
import { bookingsOf, lessonIn } from './lessons.mjs';
import { billsMonth } from './months.mjs';
import { hoursOf } from './hours.mjs';
import { invoicesOrder, orderBilledBy } from './orderbills.mjs';
import { phaseOf, pieceOf, summedBy } from './projects.mjs';
import { quoteFor } from './quotes.mjs';
import { table } from './reader.mjs';
import { reminderBefore } from './reminders.mjs';
import { creditFor, creditOf } from './returns.mjs';
import { closesTill, ticketOf } from './till.mjs';
import { documentOf, fromStock, invoicedBy, ofNoSupplier } from './trade.mjs';

/** What only a member can do or be charged for, so they have to have joined first. */
const OF_MEMBERS = new Set(['Reservation', 'Check-in', 'Attendance', 'Tab', 'Entitlement']);

/** The lines of the business [id] in the scenario, whatever their day. */
const rowsOf = (file, id) => (file?.Calendar ? table(file, 'Calendar').filter((row) => row.Space === id) : []);

/** The number of the document that [detail] begins with, or undefined. */
const numberIn = (detail) => /^F\d+/.exec(detail ?? '')?.[0];

/** The time entries that a sum of hours is made of: it is compared once each of them is on the page. */
const entriesOf = ({ file }, { line }, rows) => {
  const numbers = new Set(summedBy(file, line).map((entry) => entry.Entry));
  return rows.filter((row) => row.Action === 'Time entry' && numbers.has(hoursOf({ detail: row.Detail }).number)).map((row) => row.ID);
};

/** What each kind builds on, as IDs; [all] are the lines of the day and [rows] those of the business. */
const NEEDS = {
  Close: (_, { all }) => closingNeeds.Close(all),
  // money that has no way would hold the month open for ever; it is named as a gap, and the owner can open the month again
  Lock: ({ file }, { plan, all }) => closingNeeds.Lock(all.filter((line) => !ofNoSupplier(file, { line, plan }))),
  'Check-in': (_, { line, all }, rows) => [
    ...all.filter((l) => l.kind === 'Reservation' && l.link === line.link && deskIn(l.detail)?.desk === deskIn(line.detail)?.desk).map((l) => l.id),
    // a desk that was paid and booked on a day before names the day, and no desk
    ...rows.filter((row) => row.Action === 'Reservation' && row.Party === line.party && row.Link === line.link && row.Date < line.date && row.Detail.endsWith(' · ' + line.date)).map((row) => row.ID),
  ],
  Attendance: (_, { line, plan }, rows) => {
    const one = classIn(plan, line);
    const lesson = !one && lessonIn(plan, line);
    if (lesson) return bookingsOf(plan, rows, line.party, lesson);
    return one ? rows.filter((row) => row.Action === 'Reservation' && row.Party === line.party && row.Detail === one.name + ' · ' + one.date).map((row) => row.ID) : [];
  },
  French: (_, { line, all }) => all.filter((l) => l.kind === 'Attendance' && l.link === line.link).map((l) => l.id),
  Yoga: (_, { line, all }) => all.filter((l) => l.kind === 'Attendance' && l.link === line.link).map((l) => l.id),
  Stock: ({ file }, { line, plan, all }) => {
    if (line.detail === 'Receipt') return all.filter((l) => l.kind === 'PO' && l.link === line.link).map((l) => l.id);
    const left = leftWith(file, { line, plan });
    if (left && /^Return to/.test(line.detail)) return [left.ID]; // what comes back went out first
    if (line.detail !== 'Issue') return [];
    if (line.party === plan.outfit?.till?.item) return all.filter((l) => ticketOf(file, l) || (l.kind === 'Delivery' && soldFor(file, { line: l, plan })?.item === line.party)).map((l) => l.id);
    const isOfIt = (l) => l.link === line.link && (['Pickup', 'Delivery'].includes(l.kind) || (l.kind === 'Tab' && l.start === line.start));
    return all.filter(isOfIt).map((l) => l.id);
  },
  Document: (context, { line, plan, all }, rows) => {
    if (invoicesOrder(context, { line, plan })) return [orderBilledBy(context.file, { line, plan }).ID]; // its page makes the invoice
    if (/ × \d+$/.test(documentOf(context.file, line)?.Description ?? '') && !fromStock(context.file, { line, plan })) return all.filter((l) => l.link === line.link && (l.kind === 'PO' || (l.kind === 'Stock' && l.detail === 'Receipt'))).map((l) => l.id);
    if (closesTill(context, { line, plan })) return all.filter((l) => ticketOf(context.file, l)).map((l) => l.id);
    // the button of the bill says its amount, and what a member took in the month is a part of it
    return billsMonth(context, { line, plan }) ? rows.filter((row) => row.Action === 'Tab' && row.Party === line.party && row.Date.slice(0, 7) === line.date.slice(0, 7)).map((row) => row.ID) : [];
  },
  Delivery: ({ file }, the) => [soldFor(file, the)?.id].filter(Boolean),
  // the piece of work was given to somebody before it is ready, and the phase began before its customer accepts it
  Deliverable: (_, { line }, rows) => rows.filter((row) => row.Action === 'Assign' && row.Link === line.link && row.Detail.startsWith(pieceOf(line) + ' ')).map((row) => row.ID),
  Milestone: ({ file }, the) => [phaseOf(file, the)?.ID].filter(Boolean),
  'Time summary': entriesOf,
  'Private time summary': entriesOf,
  // half-days leave a pass that was sold before, for a desk that is reserved
  Pass: (_, { line, all }, rows) => (Number(line.qty) > 0 ? [] : [
    ...rows.filter((row) => row.Action === 'Pass' && row.Party === line.party && Number(row.Qty) > 0 && row.Date <= line.date).slice(-1).map((row) => row.ID),
    ...all.filter((l) => l.kind === 'Reservation' && l.link === line.link && deskIn(l.detail)).map((l) => l.id),
  ]),
  Timesheet: (_, { line }, rows) => rows.filter((row) => row.Action === 'Time entry' && row.Party === line.party && row.Date.slice(0, 7) === line.date.slice(0, 7) && row.Date <= line.date).map((row) => row.ID),
  'Credit note': ({ file }, { line, plan }) => [invoicedBy(file, plan, { detail: creditOf(file, line)?.corrects })?.id].filter(Boolean),
  Refund: ({ file }, the) => [creditFor(file, the) ?? lineOfNote(file, the, 'Credit note')].filter(Boolean),
  Reminder: ({ file }, { line, plan }) => [invoicedBy(file, plan, line)?.id].filter(Boolean),
  'Follow-up': ({ file }, { line, plan }, rows) => [invoicedBy(file, plan, line)?.id, reminderBefore(line, rows)].filter(Boolean),
  Escalation: ({ file }, { line, plan }, rows) => [invoicedBy(file, plan, line)?.id, reminderBefore(line, rows)].filter(Boolean),
  'Stop reminders': ({ file }, { line, plan }, rows) => [invoicedBy(file, plan, line)?.id, rows.find((row) => row.Action === 'Bank match' && numberIn(row.Detail) === numberIn(line.detail))?.ID].filter(Boolean),
  Inspection: ({ file }, { line }) => [broughtBy(file, line)?.ID].filter(Boolean),
  Transfer: ({ file }, { line }) => [broughtBy(file, line)?.ID].filter(Boolean),
  Pickup: ({ file }, the) => [soldFor(file, the)?.id].filter(Boolean),
  'Sales order': ({ file }, { line }) => [quoteFor(file, line)].filter(Boolean),
  Settlement: ({ file }, { line, plan }) => [invoicedBy(file, plan, line)?.id].filter(Boolean),
  'Bank match': (context, { line, plan }, rows) => {
    const note = lineOfNote(context.file, { line, plan }, 'Refund');
    if (note) return [note];
    const paid = rows.find((row) => row.Action === 'Settlement' && numberIn(row.Detail) === numberIn(line.detail))?.ID;
    const document = invoicedBy(context.file, plan, line)?.id;
    const month = document && context.book.of(document)?.gave?.onMonth; // a pass on its month: the bill of that month settles it
    const bill = month && rows.find((row) => row.Action === 'Document' && row.Party === line.party && row.Date.slice(0, 7) === month && billsMonth(context, { line: { ...line, detail: row.Detail }, plan }))?.ID;
    return [document, paid, bill].filter(Boolean);
  },
};

/** The IDs of the lines that the line of [the] builds on, those of other days too. */
export function needsOf(context, the) {
  const { line, plan } = the, all = the.all ?? [];
  const rows = rowsOf(context.file, plan?.id);
  const joins = OF_MEMBERS.has(line.kind) ? rows.filter((row) => row.Action === 'Join' && row.Party === line.party).map((row) => row.ID) : [];
  const own = Object.hasOwn(NEEDS, line.kind) ? NEEDS[line.kind](context, { ...the, all }, rows) : [];
  return [...new Set([...joins, ...own])].filter((id) => id !== line.id);
}
