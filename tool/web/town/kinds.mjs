// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the robot does with each kind of line of a scenario. The decision was made once, for all lines of a kind, by
// comparing the kinds with the screens of the app; a kind that is not here stops the reader.
//
// as: "step"        a person does it on [screen]
//     "figure"      a number that is compared with the one the app shows on [screen]
//     "note"        says something nobody enters anywhere
//     "impossible"  the app has no place for it; [why] says so, and the line is counted in the result
// instead: the detour a step takes, named in the result, because the app does it in another way than the scenario says.
import { leavesOf } from './leave.mjs';

const step = (screen, instead) => ({ as: 'step', screen, ...(instead ? { instead } : {}) });
const figure = (screen) => ({ as: 'figure', screen });
const note = (why) => ({ as: 'note', why });
const impossible = (why) => ({ as: 'impossible', why });

const ELSEWHERE = 'what a member works for somebody else is no matter of the business; the member keeps it elsewhere';

/** For the order, the way and the proof of goods that never come into the shop. */
const STRAIGHT = impossible('no way for goods that go from the supplier straight to the customer; the bill of the supplier and the invoice say them');

/** Each kind with its decision, or a function that decides by the line and the tables of the scenario. */
export const KINDS = {
  // the beginning
  Opening: step('bank statement', 'the first statement brings the opening balance; the books have no opening entry'),
  Join: step('invitation'),
  Pass: step('customer passes'),
  Entitlement: step('plan of the member', 'the app counts the half-day that the scenario leaves out of its whole days'),

  // places and classes
  Reservation: (line) => (/^[A-Z]{2}$/.test(line.party) ? note('the room of a partner is booked once, in the business that lets it') : step('reserve')),
  Room: step('reserve'),
  'Check-in': step('check-in'),
  Redeem: step('check-in'),
  Yoga: step('timetable'),
  French: step('timetable'),
  Workshop: step('timetable'),
  Online: step('timetable'),
  Phone: step('timetable'),
  Waitlist: step('timetable'),
  Cancel: step('timetable'),
  Promote: step('timetable'),
  Attendance: step('timetable'),
  'Teaching request': step('substitute'),
  'Accept cover': note('the substitute says yes in words; the business that gives the lesson changes its teacher'),
  Assignment: step('substitute'),
  'Teaching approval': note('said in words; the bill of the substitute has a line of its own'),

  // buying, stock and selling
  PO: (line) => (/^Ship to | · direct\b/.test(line.detail) ? STRAIGHT : step('purchase orders')),
  Stock: step('stock'),
  Transfer: step('stock'),
  Count: step('stock count'),
  Quote: step('quotes'),
  'Sales order': step('orders'),
  Order: step('orders'),
  Pickup: step('deliveries'),
  Delivery: (line) => (line.detail === 'Carrier proof' ? STRAIGHT : step('deliveries', 'the signature stands in the note of the delivery')),
  Receipt: step('till'),
  Tab: step('tab of the member'),
  'Kitchen order': impossible('no kitchen orders; a receipt of the till is no proof of one'),
  Dispatch: STRAIGHT,
  Reserve: impossible('no reserving of stock for an order; only the delivery is recorded'),
  Pick: impossible('no picking list; only the delivery is recorded'),
  Pack: impossible('no packing step; only the delivery is recorded'),
  'In transit': figure('purchase orders'),
  'Return request': impossible('no page on which a customer without an account asks to send goods back; the return is recorded when they are here'),
  'Authorize return': impossible('no permission for a return before the goods are back; the return is recorded when they are here'),
  Inspection: (line) => (/supplier accepts/.test(line.detail) ? note('the supplier looks at its goods and answers; what it gives back is a credit note') : step('stock', 'the goods go to the quarantine place with the reason in the note')),
  'Credit note': step('credit note'),
  Refund: step('refund'),

  // invoices, the bank and reminders
  Document: (line, { sale, daily, unbilled }) => (daily(line) ? figure('till') : unbilled(line) ? note('wages, withdrawals, taxes and loans have no bill; the bank shows what was paid') : sale(line) ? step('invoices') : step('supplier bills')),
  'Supplier bill': step('supplier bills'),
  Settlement: step('bank statement'),
  'Bank match': step('bank matches'),
  Reminder: step('reminders'),
  'Follow-up': step('reminders'),
  Escalation: step('reminders'),
  'Stop reminders': figure('reminders'),

  // projects and hours
  Kickoff: step('project milestones', 'a phase begins as a milestone with its day; its hours are the weight'),
  Baseline: step('projects'),
  Assign: step('project work', 'an event of the project; what it comes after is not on it'),
  Deliverable: step('project work', 'the event is marked as done; the thing itself is not kept there'),
  Milestone: step('project milestones'),
  // words in a note would hold these, but no page asks for them, answers them or finds them again
  Review: impossible('no review of a piece of work: an event is done, and nobody says who checked it and against what'),
  Risk: impossible('no risks on a project'),
  Resolved: impossible('no risks on a project, so none is resolved'),
  'Change request': impossible('no request to change the plan of a project; only a shared order asks the other side'),
  Decision: impossible('no answer of a customer to a changed day of a project; only a quote and a milestone are accepted'),
  Progress: impossible('no hours planned for a phase: worked and planned hours are those of the whole project'),
  'Billing review': step('project billing'),
  'Time entry': (line, { basis }) => (basis(line) === 'Private'
    ? note(ELSEWHERE)
    : ['Billable', 'Fixed fee'].includes(basis(line))
      ? step('hours')
      : step('hours', 'an internal project that is marked as not billable')),
  'Time correction': impossible('an accepted time cannot be changed, and no entry says that it corrects another'),
  'Time summary': figure('hours'),
  'Private time summary': note(ELSEWHERE),
  Timesheet: (line) => (/ · Private$/.test(line.detail) ? note(ELSEWHERE) : figure('hours')),
  Approval: impossible('no way to share the hours of one member with somebody outside; what a project shares is its hours and their totals'),
  'Shift summary': impossible('no shifts; the hours are compared in the scenario only'),
  'Unpaid break': impossible('no breaks; the hours are compared in the scenario only'),
  Payroll: figure('time entries'),
  Sync: impossible('no exchange with this program; an export as a file stands in for it, and no exchange took place'),

  // the end of the month
  'Cut-off': figure('invoices'),
  Reconcile: figure('bank statement'),
  Receivables: figure('open items'),
  Payables: figure('open items'),
  Ageing: figure('open items'),
  'Review close': figure('bank matches'),
  Export: step('exports'),
  Close: step('close the month'),
  Lock: step('close the month'),
  Quarter: step('accounting periods', 'its three closed months stand for a frozen quarter'),

  // from May on: what a business does besides, some of it in the app
  'Cash count': (line) => (/^Cash deposit/.test(line.detail) ? step('till')
    : /^(Drinks till|Day close|Expected|Petty cash)/.test(line.detail) ? figure('till') : note('the bank and the business write to each other')),
  Asset: (line) => (/^Equipment/.test(line.detail) ? impossible('no lending of a thing: a thing of the business has its value, and nobody who has it with them')
    : /^Stock value/.test(line.detail) ? figure('stock') : /^Reorder level/.test(line.detail) ? figure('reorder list') : step('assets')),
  'Price change': (line) => (/^(Sales plan|Sale price|Price list)/.test(line.detail) ? step('prices')
    : /^Rent reduction/.test(line.detail) ? step('credit note')
      : /^(Split bill|Complimentary|Discount|Void|Loyalty)/.test(line.detail) ? step('till') : note('said, and billed to nobody')),
  'Expense claim': (line) => (/^Mileage/.test(line.detail) ? note('kilometres without an amount; where they are paid, the bill for them does it') // the app has no distance
    : /^(Donation|Purchase request)/.test(line.detail) ? note('asked and answered; nothing is paid') : step('expenses')),
  Leave: (line) => (/^(Overtime|Holiday)/.test(line.detail) || / no bill$/.test(line.detail) || !leavesOf(line).length ? note('agreed in words; the hours show it') : step('absences')),
  Event: (line) => (/^(Event plan|Lunch talk|Outing)/.test(line.detail) ? step('timetable') : note('the day itself; nothing is entered for it')),
  'Data request': (line) => (/^(Invoice copy|Rent receipt|Invoice request)/.test(line.detail) ? step('invoices')
    : /^(Export of own|Copy of own)/.test(line.detail) ? step('data of a member') : note('a file that leaves the business, or is deleted, outside the app')),
  Voucher: (line) => (/^\w+ · \d+%/.test(line.detail) ? step('promotions') : /^Meal voucher/.test(line.detail) ? step('till')
    : impossible('no voucher that is worth an amount and keeps the rest of it')),
  'Meter reading': impossible('no meters; what was used is on the bill of the supplier'),
  'E-invoice': impossible('no exchange with the platform in a test business; the bill is entered by hand'),
  Access: (line) => (/[Bb]adge/.test(line.detail) ? step('badges') : impossible('no register of keys')),

  // the scenario tells it, and nobody enters it
  Check: note('somebody looks after something, and it is as it should be'),
  Report: note('words that one gives to another'),
  Filing: note('goes to an authority, through its own pages'),
  Contract: note('signed on paper; what it costs comes with its bills'),
  Publish: note('words for a board, a website or another program'),
  Lesson: note('what is taught, and not when'),
  Maintenance: note('work on the house or on a program'),
  Incident: note('something breaks and is repaired; what it costs comes with its bill'),
  Refusal: note('nothing comes about, so nothing is entered'),
  Plan: note('what somebody means to do'),
  Complaint: note('somebody is not content and is answered; money that goes back has a line of its own'),
  Enquiry: note('somebody asks and is answered; what comes of it has a line of its own'),
  Certificate: note('a paper that somebody keeps or sends'),
  Meeting: note('people talk'),
  Tender: note('offers of others, compared outside the app'),
  Training: note('somebody learns something outside'),
  Visit: note('somebody comes and looks'),
  Permit: note('a paper of an authority'),
  Survey: note('measured or asked outside the app'),
  Claim: note('between the business and its insurer'),
  'Support ticket': note('the work is in the hours'),

  // said, and entered nowhere
  'Lease review': note('two people talk'),
  'Facilities review': note('two people talk'),
  'Roster review': note('there are no shifts to enter it at'),
  'Contact check': note('a check of the test itself'),
  'Outside diary': note('the scenario itself keeps it out of the app'),
};
