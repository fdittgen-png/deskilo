<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Ten businesses of a small town, through the screens

Ten made-up businesses work together for half a year: a coworking association and its landlord, a restaurant, a yoga studio,
a language school and the teacher who stands in there, two architects, a consultant and a shop. A robot does what they do on
the pages of the app, day by day, each step as the person it belongs to. It writes nothing into the database and calls no
function of the server by itself. How it works: [`tool/web/town/README.md`](../../tool/web/town/README.md).

The scenario is a private file: its people, papers and amounts are not in this repository. What stands here is which
**kinds** of things happen in it, and what the app can do with each.

## How to read the list

- **Done on a page**: a person does it on the page named. "Compared" is a number of the scenario that the page has to show.
- **The detour it takes**: the app does it in another way than the scenario says, and the robot goes that way.
- **Not yet**: the app has the page, the robot has no way for it so far. Each such line is counted in the result of its day.
- **The app has no page for it**: nothing is entered, and nothing is put in its place.
- **Said, and entered nowhere**: words between people. They prove nothing about the app.

A kind that stands under "done" can still have single lines without a way; the table of each day names them.

## The list

<!-- written by tool/web/town/list.mjs -->

### Done on a page, or compared with one

| Kind | Page | The robot does it | The detour it takes |
|---|---|---|---|
| Opening | bank statement | yes | the first statement brings the opening balance; the books have no opening entry |
| Join | invitation | yes |  |
| Pass | customer passes | yes |  |
| Entitlement | plan of the member | yes | the app counts the half-day that the scenario leaves out of its whole days |
| Room | reserve | yes |  |
| Check-in | check-in | yes |  |
| Redeem | check-in | not yet |  |
| Yoga | timetable | yes |  |
| French | timetable | yes |  |
| Workshop | timetable | yes |  |
| Online | timetable | yes |  |
| Phone | timetable | yes |  |
| Waitlist | timetable | yes |  |
| Cancel | timetable | yes |  |
| Promote | timetable | yes |  |
| Attendance | timetable | yes |  |
| Teaching request | substitute | not yet |  |
| Assignment | substitute | yes |  |
| Stock | stock | yes |  |
| Transfer | stock | yes |  |
| Count | stock count | yes |  |
| Quote | quotes | yes |  |
| Sales order | orders | yes |  |
| Order | orders | yes |  |
| Pickup | deliveries | yes |  |
| Receipt | till | yes |  |
| Tab | tab of the member | yes |  |
| Credit note | credit note | yes |  |
| Refund | refund | yes |  |
| Supplier bill | supplier bills | yes |  |
| Settlement | bank statement | yes |  |
| Bank match | bank matches | yes |  |
| Reminder | reminders | yes |  |
| Follow-up | reminders | yes |  |
| Escalation | reminders | yes |  |
| Kickoff | project milestones | yes | a phase begins as a milestone with its day; its hours are the weight |
| Baseline | projects | yes |  |
| Assign | project work | yes | an event of the project; what it comes after is not on it |
| Deliverable | project work | yes | the event is marked as done; the thing itself is not kept there |
| Milestone | project milestones | yes |  |
| Billing review | project billing | yes |  |
| Export | exports | yes |  |
| Close | close the month | yes |  |
| Lock | close the month | yes |  |
| Quarter | accounting periods | yes | its three closed months stand for a frozen quarter |
| In transit | purchase orders (compared) | not yet |  |
| Stop reminders | reminders (compared) | yes |  |
| Time summary | hours (compared) | yes |  |
| Payroll | time entries (compared) | yes |  |
| Cut-off | invoices (compared) | yes |  |
| Reconcile | bank statement (compared) | yes |  |
| Receivables | open items (compared) | yes |  |
| Payables | open items (compared) | yes |  |
| Ageing | open items (compared) | yes |  |
| Review close | bank matches (compared) | yes |  |

### Decided line by line

| Kind | What it is | The robot does it |
|---|---|---|
| Reservation | the bookings; a room of a partner is booked once, in the business that lets it | yes |
| PO | the purchase orders; goods that go from the supplier straight to the customer have no order | yes |
| Delivery | the deliveries, with the signature in their note; goods that go from the supplier straight to the customer have none | yes |
| Inspection | the quarantine place of the stock, with the reason in the note; what the supplier finds out itself is a note | yes |
| Document | a figure of the till for its daily sum, an invoice for a sale, a supplier's bill for a purchase; wages, withdrawals, taxes and loans have none | yes |
| Time entry | hours of a project; those nobody bills go to an internal project marked as not billable; what a member works for somebody else has no place in the business | yes |
| Timesheet | the hours of a month on the page of the hours; those a member works for somebody else have no place in the business | yes |
| Cash count | the drawer on the page of the till; letters between the bank and the business are notes | yes |
| Asset | the value and the order level of goods, and things of the business; lending a thing has no page | not yet |
| Price change | prices, a credit note for a rent, and discounts at the till; what is only said is a note | not yet |
| Expense claim | expenses; kilometres without an amount, and what is asked and answered, are notes | not yet |
| Leave | absences; what is agreed in words is a note, and the hours show it | yes |
| Event | the timetable, where somebody books a place; the day itself is a note | not yet |
| Data request | invoices sent again and the data of a member; a file that is made outside the app is a note | not yet |
| Voucher | promotions and meal vouchers; no voucher keeps the rest of its amount | not yet |
| Access | badges; there is no register of keys | not yet |

### The app has no page for it

| Kind | Why |
|---|---|
| Kitchen order | no kitchen orders; a receipt of the till is no proof of one |
| Dispatch | no way for goods that go from the supplier straight to the customer; the bill of the supplier and the invoice say them |
| Reserve | no reserving of stock for an order; only the delivery is recorded |
| Pick | no picking list; only the delivery is recorded |
| Pack | no packing step; only the delivery is recorded |
| Return request | no page on which a customer without an account asks to send goods back; the return is recorded when they are here |
| Authorize return | no permission for a return before the goods are back; the return is recorded when they are here |
| Review | no review of a piece of work: an event is done, and nobody says who checked it and against what |
| Risk | no risks on a project |
| Resolved | no risks on a project, so none is resolved |
| Change request | no request to change the plan of a project; only a shared order asks the other side |
| Decision | no answer of a customer to a changed day of a project; only a quote and a milestone are accepted |
| Progress | no hours planned for a phase: worked and planned hours are those of the whole project |
| Time correction | an accepted time cannot be changed, and no entry says that it corrects another |
| Approval | no way to share the hours of one member with somebody outside; what a project shares is its hours and their totals |
| Shift summary | no shifts; the hours are compared in the scenario only |
| Unpaid break | no breaks; the hours are compared in the scenario only |
| Sync | no exchange with this program; an export as a file stands in for it, and no exchange took place |
| Meter reading | no meters; what was used is on the bill of the supplier |
| E-invoice | no exchange with the platform in a test business; the bill is entered by hand |

### Said, and entered nowhere

| Kind | What it is |
|---|---|
| Accept cover | the substitute says yes in words; the business that gives the lesson changes its teacher |
| Teaching approval | said in words; the bill of the substitute has a line of its own |
| Private time summary | what a member works for somebody else is no matter of the business; the member keeps it elsewhere |
| Check | somebody looks after something, and it is as it should be |
| Report | words that one gives to another |
| Filing | goes to an authority, through its own pages |
| Contract | signed on paper; what it costs comes with its bills |
| Publish | words for a board, a website or another program |
| Lesson | what is taught, and not when |
| Maintenance | work on the house or on a program |
| Incident | something breaks and is repaired; what it costs comes with its bill |
| Refusal | nothing comes about, so nothing is entered |
| Plan | what somebody means to do |
| Complaint | somebody is not content and is answered; money that goes back has a line of its own |
| Enquiry | somebody asks and is answered; what comes of it has a line of its own |
| Certificate | a paper that somebody keeps or sends |
| Meeting | people talk |
| Tender | offers of others, compared outside the app |
| Training | somebody learns something outside |
| Visit | somebody comes and looks |
| Permit | a paper of an authority |
| Survey | measured or asked outside the app |
| Claim | between the business and its insurer |
| Support ticket | the work is in the hours |
| Lease review | two people talk |
| Facilities review | two people talk |
| Roster review | there are no shifts to enter it at |
| Contact check | a check of the test itself |
| Outside diary | the scenario itself keeps it out of the app |

<!-- to here -->
