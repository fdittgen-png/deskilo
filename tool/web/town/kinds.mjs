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

const step = (screen, instead) => ({ as: 'step', screen, ...(instead ? { instead } : {}) });
const figure = (screen) => ({ as: 'figure', screen });
const note = (why) => ({ as: 'note', why });
const impossible = (why) => ({ as: 'impossible', why });

/** Each kind with its decision, or a function that decides by the line and the tables of the scenario. */
export const KINDS = {
  // the beginning
  Opening: step('bank statement', 'the first statement brings the opening balance; the books have no opening entry'),
  Join: step('invitation'),
  Pass: step('customer passes'),
  Entitlement: step('plan of the member'),

  // places and classes
  Reservation: step('reserve'),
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
  'Accept cover': step('substitute'),
  Assignment: step('substitute'),
  'Teaching approval': step('substitute'),

  // buying, stock and selling
  PO: step('purchase orders'),
  Stock: step('stock'),
  Transfer: step('stock'),
  Count: step('stock count'),
  Quote: step('quotes'),
  'Sales order': step('orders'),
  Order: step('orders'),
  Pickup: step('deliveries'),
  Delivery: step('deliveries', 'the signature stands in the note of the delivery'),
  Receipt: step('till'),
  Tab: step('tab of the member'),
  'Kitchen order': impossible('no kitchen orders; a receipt of the till is no proof of one'),
  Dispatch: impossible('no way for goods that go from the supplier straight to the customer; the invoice has lines of text'),
  Reserve: impossible('no reserving of stock for an order; only the delivery is recorded'),
  Pick: impossible('no picking list; only the delivery is recorded'),
  Pack: impossible('no packing step; only the delivery is recorded'),
  'In transit': figure('purchase orders'),
  'Return request': step('messages', 'a message: a return has no number of its own'),
  'Authorize return': step('messages', 'a message: a return has no number of its own'),
  Inspection: step('stock', 'the goods go to the quarantine place with the reason in the note'),
  'Credit note': step('credit note'),
  Refund: step('refund'),

  // invoices, the bank and reminders
  Document: (line, { sale, daily }) => (daily(line) ? figure('till') : sale(line) ? step('invoices') : step('supplier bills')),
  'Supplier bill': step('supplier bills'),
  Settlement: step('bank statement'),
  'Bank match': step('bank matches'),
  Reminder: step('reminders'),
  'Follow-up': step('reminders'),
  Escalation: step('reminders'),
  'Stop reminders': figure('reminders'),

  // projects and hours
  Kickoff: step('projects'),
  Baseline: step('projects'),
  Assign: step('project tasks'),
  Deliverable: step('project tasks'),
  Review: step('project tasks', 'the review stands in the words of the task'),
  Risk: step('project tasks', 'the risk stands in the words of the task'),
  Resolved: step('project tasks', 'the end of the risk stands in the words of the task'),
  'Change request': step('project tasks'),
  Decision: step('project tasks', 'the decision of the customer stands in the words of the task'),
  Milestone: step('projects'),
  Progress: figure('projects'),
  'Billing review': step('project billing'),
  'Time entry': (line, { basis }) => (['Billable', 'Fixed fee'].includes(basis(line))
    ? step('hours')
    : step('hours', 'an internal project that is marked as not billable')),
  'Time correction': step('hours'),
  'Time summary': figure('hours'),
  'Private time summary': figure('hours'),
  Timesheet: figure('hours'),
  Approval: step('hours'),
  'Shift summary': impossible('no shifts; the hours are compared in the scenario only'),
  'Unpaid break': impossible('no breaks; the hours are compared in the scenario only'),
  Payroll: step('bank matches', 'the given cost is booked from the bank movement; nothing is worked out'),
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
  Quarter: step('exports', 'the export of the quarter stands in for a frozen quarter'),

  // said, and entered nowhere
  'Lease review': note('two people talk'),
  'Facilities review': note('two people talk'),
  'Roster review': note('there are no shifts to enter it at'),
  'Contact check': note('a check of the test itself'),
  'Outside diary': note('the scenario itself keeps it out of the app'),
};
