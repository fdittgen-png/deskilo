<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Made-up days

`scripts/made_up_days_check.sh` lets the coworking space of [three businesses](THREE_BUSINESSES.md) work through days that nobody
wrote by hand. A seed gives some hundred steps in any order, each on the real functions of the server and signed in as the owner. The
same seed gives the same days.

| Step | Sent twice or broken off |
|---|---|
| an invoice for goods or for a service, an order that is confirmed and invoiced | yes, where the function takes a request id |
| goods delivered from an invoice or an order, in parts | yes |
| a payment by transfer or in cash, whole or in part, dated between the invoice and today | yes |
| a credit note for some of the pieces, which brings delivered goods back | yes |
| an unpaid invoice cancelled, money paid back | yes |
| goods ordered, received, put on the shelf, their bill approved and paid in parts | yes |
| goods thrown away, a day that passes | yes, the goods |

Three steps in ten are not sent once: they are sent twice, are lost before the server wrote and sent again, or are sent again because
the answer was lost. The second time must write no row and give the same answer.

## What is compared

The days write down for themselves what each step should come to, from the numbers they sent and never from a figure the server gave.

| When | Against what the days wrote down |
|---|---|
| after each step | the statement of each customer, the open bills of the supplier, the pieces on the shelf by the movements, and `reconcile_workspace`, which must report nothing |
| after every tenth step | the journal: each posting comes to nothing, and it says what customers owe and the supplier is owed; its VAT is the VAT of the return; the overview shows the same amount invoiced |

At the end of the days seven faults are put in past every guard, one at a time, and undone again: a payment that settles more than it
brought, a payment whose entry is a cent less, goods without a document, a bill a cent higher, an invoice with another tax, a credit
note that is gone, an invoice that stands twice. A fault that no comparison finds makes the run red.

## Run it

- `scripts/made_up_days_check.sh DATABASE_URL`: two short runs that are always the same, as on every merge, about half a minute.
- `scripts/made_up_days_check.sh DATABASE_URL SEED 300`: the days of one seed with every step and what was compared.
- The nightly run takes ten new seeds, 300 steps each. A red night names the seed.

Everything happens in one transaction that is rolled back.

## Not in the days

- A credit note for goods that were delivered only in part, and a delivery after a credit note: #5910.
- Bank lines, the till, deposits, a month that is closed and a second person at the same moment. The months are closed in
  `three_businesses.sql`; two people at once are in the race scripts.
