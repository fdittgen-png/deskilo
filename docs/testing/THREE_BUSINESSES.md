<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Three businesses through whole months

`supabase/tests/database/three_businesses.sql` lets a coworking space (A), a studio (B) and a freelancer abroad (C) work together
on the real functions of the server, each step signed in as the person who does it. The figures of each month stand at the top of that
file, worked out by hand before the first run.

| Cycle | Shown | Date | Commit |
|---|---|---|---|
| June 2027: selling | memberships, goods from stock, a room by the hour to a business abroad, passes and a single place; paid by transfer, online and in part | 2026-12-28 | e41d2141c9 |
| June 2027: buying | order, goods received, bill approved and paid, each lot at its own cost | 2026-12-28 | e41d2141c9 |
| June 2027: between businesses | a linked order from its draft to the invoice that arrives, is taken over and paid in part; both sides show the same open amount | 2026-12-28 | e41d2141c9 |
| June 2027: classes and teachers | attendance, passes used, fee statements, one answered by an invoice without VAT across the border, one by a bill the app makes | 2026-12-28 | e41d2141c9 |
| June 2027: month end | the check without a difference, A's VAT return filed, the month closed, a payment dated in it refused | 2026-12-28 | e41d2141c9 |
| July 2027: selling | the last month of a member who leaves, a deposit, money paid ahead that makes its invoice by itself, a credit note for part of a June invoice | 2026-12-28 | a97d55915f |
| July 2027: buying | goods that come with their freight, which is part of what each piece cost; the bill stays open into August | 2026-12-28 | a97d55915f |
| July 2027: between businesses | goods sent, partly refused, taken back and credited, sent again on a second order; the same three bags sent again on their own order without a credit note, tried and undone; both sides show the same quantities at each step; one transfer pays three invoices | 2026-12-28 | a97d55915f |
| July 2027: classes and teachers | a pass of June used up, another used on, a third bought; a rest of June paid a month late; two fee statements | 2026-12-28 | a97d55915f |
| July 2027: month end | the check without a difference, A's return, which differs from its turnover and deducts the VAT of what it bought, the month closed | 2026-12-28 | a97d55915f |
| July 2027: after its close | a payment dated in July refused, the month opened again with its reason, the payment entered, the month closed again; one answer changes | 2026-12-28 | a97d55915f |
| August 2027: selling | a new price, a wrong invoice cancelled by its credit note and issued again, a rent less its deposit, goods less what was paid ahead, one place for a customer whose pass is used up | 2026-12-28 | a97d55915f |
| August 2027: buying | a bill above its order held until it is released with a reason, then paid | 2026-12-28 | a97d55915f |
| August 2027: classes and teachers | a fee statement with an adjustment, and the bill the app makes of it | 2026-12-28 | a97d55915f |
| August 2027: month end | the three months closed; every answer for June and July reads as when the month was closed, but for the payment entered afterwards | 2026-12-28 | a97d55915f |
| Eight comparisons after each month | each asked after the close of June, July and August; the first seven once more after the correction of July, and again for June and July at the end; for each one fault was put in, named with its figures and undone | 2026-12-28 | a97d55915f |
| 1 What is open | statement of each customer, its invoices less the money entered, the list of open invoices and the journal; bills of each supplier less the money that left, the list of what is owed and the journal. Fault: a payment matched twice | 2026-12-28 | a97d55915f |
| 2 Sales and VAT per rate | invoices, journal and the invoices in the accounting export; the return against what the documents make due, the journal's VAT and the return as filed. Fault: an invoice whose VAT stands at another rate | 2026-12-28 | a97d55915f |
| 3 Goods | movements, stock and its value lot by lot; received less delivered; both sides of each linked order; lots against the suppliers' bills. Fault: a movement without its delivery | 2026-12-28 | a97d55915f |
| 4 Between the businesses | what one owes on its bills and its list is what the other's statement has open, and each invoice is the bill it became. Fault: a bill one cent off | 2026-12-28 | a97d55915f |
| 5 No duty twice | fee statements and bills, rents charged and invoiced, orders against deposits and invoice, one membership invoice a month. Fault: a second bill for one month of fees | 2026-12-28 | a97d55915f |
| 6 The app's own checks | the reconciliation and the check of the month report nothing. Fault: an online payment without its entry in the account | 2026-12-28 | a97d55915f |
| 7 A closed month stays | every answer of the month, and its journal, return, export and customer statements word for word, after the next months. Fault: a document dated into closed June | 2026-12-28 | a97d55915f |
| 8 Each reads only its own | three owners, a member of the staff without finances and a customer: every table that carries a business, and the reading functions that need no more than a business and days. Fault: a policy that opens the invoices | 2026-12-28 | a97d55915f |
| A sale followed from every end | a place in a class, an hour in a hired room, a rent with its deposit, a class taught by a freelancer, a linked order of goods, an invoice paid online: from the booking, the invoice, the bill at the partner and the money on each side the same documents are reached, read by the owner of each business; none leads to another customer. Nobody reads who the customers and suppliers of another business are or what its goods cost. Faults: a bill that lost its invoice, a policy that opens the bills | 2027-01-01 | f86993be48 |

No point is marked `todo` in the file: the app answers what is asked for in each of these cycles.

## What people still have to show

The test runs on the server alone, with invented businesses. It says nothing about these cycles:

- what a freelancer sells to people of their own in a room they hire: the app does not hold it yet (#5166), so the trace of a room ends at the payment for it;
- the screens and the printed papers: that a person finds each step, and that an invoice, a statement or a fee statement reads right on paper;
- a real provider of online payments, with its own settlement and fees; here the server is told what a provider would report;
- the export read into a real accountant's program; here only what the app hands over is compared;
- an invoice sent through a real e-invoicing platform; here the invoice goes from one DesKilo business to another;
- two month ends of real businesses beside their old system, with the stock counted by hand, an update and an interruption in between.

## Run it

Locally: `python3 ~/.claude/lane-tools/db.py --no-write three_businesses.sql three_businesses_undone.sql`, about half a minute.
The database job of CI runs both files with all the others.

## The clock

The test brings a clock of its own that every function and column of the app asks instead of the real time, and only the test moves it,
always forward. It lives in the transaction of the test: `three_businesses_undone.sql` proves that nothing of it is left.
