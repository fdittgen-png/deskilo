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
import { documentNumber, table } from './reader.mjs';
import { reminderBefore } from './reminders.mjs';
import { creditFor, creditOf } from './returns.mjs';
import { closesTill, ticketOf } from './till.mjs';
import { documentOf, fromStock, invoicedBy, ofNoSupplier } from './trade.mjs';
import { billsBottles, bringsBottles, deliveriesOf } from './cellar.mjs';
import { bottlesOf, countsWeek, leavesCellar, readsDay, weekDocOf, weekSales } from './weektill.mjs';

/** What only a member can do or be charged for, so they have to have joined first. */
const OF_MEMBERS = new Set(['Reservation', 'Check-in', 'Attendance', 'Tab', 'Entitlement']);

/** The lines of the business [id] in the scenario, whatever their day. */
const rowsOf = (file, id) => (file?.Calendar ? table(file, 'Calendar').filter((row) => row.Space === id) : []);

/** The number of the document that [detail] begins with, or undefined. */
const numberIn = documentNumber;

/** The time entries that a sum of hours is made of: it is compared once each of them is on the page. */
const entriesOf = ({ file }, { line }, rows) => {
  const numbers = new Set(summedBy(file, line).map((entry) => entry.Entry));
  return rows.filter((row) => row.Action === 'Time entry' && numbers.has(hoursOf({ detail: row.Detail }).number)).map((row) => row.ID);
};

/** The ID of the line that bills what [line] pays, or undefined; taxes and wages have a line too, and nothing is entered for it. */
const billFor = (file, { line, plan }) => (ofNoSupplier(file, { line, plan }) ? undefined : invoicedBy(file, plan, line)?.id);

/** The line that counts the drawer of the day on which the week's sales of [the] were made, or undefined. */
const dayOfWeek = (file, { line, plan }, rows) => {
  const doc = weekDocOf(file, { line, plan }), batches = new Set(doc && table(file, 'Tickets').map((ticket) => ticket.Batch));
  const ofDay = doc ? rows.filter((row) => row.Date === doc.Issued) : [];
  const counts = ofDay.find((row) => countsWeek({ file }, { line: { kind: row.Action, detail: row.Detail, date: row.Date, qty: row.Qty }, plan }));
  // a day without that line is closed with the sum of its tables
  return (counts ?? ofDay.find((row) => row.Action === 'Document' && batches.has(numberIn(row.Detail))))?.ID;
};

/** What each kind builds on, as IDs; [all] are the lines of the day and [rows] those of the business. */
const NEEDS = {
  Close: (_, { all }) => closingNeeds.Close(all),
  Quarter: (_, { all }) => closingNeeds.Quarter(all),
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
  // only who has a place can give it back, and only a place that was given back goes to somebody who waited
  Cancel: (_, { line, plan }, rows) => {
    const lesson = lessonIn(plan, line), booked = lesson ? bookingsOf(plan, rows, line.party, lesson) : [];
    // a place that no line booked was booked when somebody had to wait for it
    return booked.length || !lesson ? booked : rows.filter((row) => row.Action === 'Waitlist' && row.Link === line.link).map((row) => row.ID);
  },
  Promote: (_, { line, plan }, rows) => (lessonIn(plan, line) ? rows.filter((row) => ['Waitlist', 'Cancel'].includes(row.Action) && row.Link === line.link).map((row) => row.ID) : []),
  Workshop: (_, { line, all }) => all.filter((l) => l.kind === 'Attendance' && l.link === line.link).map((l) => l.id),
  French: (_, { line, all }) => all.filter((l) => l.kind === 'Attendance' && l.link === line.link).map((l) => l.id),
  Yoga: (_, { line, all }) => all.filter((l) => l.kind === 'Attendance' && l.link === line.link).map((l) => l.id),
  Stock: ({ file }, { line, plan, all }, rows) => {
    if (bringsBottles({ file }, { line, plan })) return [bottlesOf(file, { line, plan }).order];
    if (leavesCellar({ line, plan })) return weekSales(file, plan, rows, line.date);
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
    if (billsBottles(context, { line, plan })) return [bottlesOf(context.file, { line, plan }).order, ...deliveriesOf(context.file, { line, plan }).map((row) => row.ID)];
    if (closesTill(context, { line, plan })) return [...all.filter((l) => ticketOf(context.file, l)).map((l) => l.id), ...weekSales(context.file, plan, rows, line.date)];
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
  // the sales of the day, and its sum when there is one
  'Cash count': (context, { line, plan, all }, rows) => (countsWeek(context, { line, plan }) || readsDay(context, { line, plan })
    ? [...weekSales(context.file, plan, rows, line.date), ...all.filter((l) => l.kind === 'Document' && closesTill(context, { line: l, plan })).map((l) => l.id)] : []),
  // what the till took beside the dish leaves it when its day is closed
  Settlement: ({ file }, the, rows) => [billFor(file, the), dayOfWeek(file, the, rows)].filter(Boolean),
  'Bank match': (context, { line, plan }, rows) => {
    const note = lineOfNote(context.file, { line, plan }, 'Refund');
    if (note) return [note];
    const paid = rows.find((row) => row.Action === 'Settlement' && numberIn(row.Detail) === numberIn(line.detail))?.ID;
    const document = billFor(context.file, { line, plan });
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
