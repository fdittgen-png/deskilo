<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Three businesses through whole months

`supabase/tests/database/three_businesses.sql` lets a coworking space (A), a studio (B) and a freelancer abroad (C) work together
on the real functions of the server, each step signed in as the person who does it. The figures of each month stand at the top of that
file, worked out by hand before the first run.

| Cycle | Shown | Date | Commit |
|---|---|---|---|
| June 2027: selling | memberships, goods from stock, a room by the hour to a business abroad, passes and a single place; paid by transfer, online and in part | 2026-12-28 | 07aad6a2b7 |
| June 2027: buying | order, goods received, bill approved and paid, each lot at its own cost | 2026-12-28 | 07aad6a2b7 |
| June 2027: between businesses | a linked order from its draft to the invoice that arrives, is taken over and paid in part; both sides show the same open amount | 2026-12-28 | 07aad6a2b7 |
| June 2027: classes and teachers | attendance, passes used, fee statements, one answered by an invoice without VAT across the border, one by a bill the app makes | 2026-12-28 | 07aad6a2b7 |
| June 2027: month end | the check without a difference, A's VAT return filed, the month closed, a payment dated in it refused | 2026-12-28 | 07aad6a2b7 |
| July 2027: selling | the last month of a member who leaves, a deposit, money paid ahead that makes its invoice by itself, a credit note for part of a June invoice | 2026-12-28 | 912ab1f80f |
| July 2027: buying | goods that come with their freight, which is part of what each piece cost; the bill stays open into August | 2026-12-28 | 912ab1f80f |
| July 2027: between businesses | goods sent, partly refused, taken back and credited, sent again on a second order; both sides show the same quantities at each step; one transfer pays three invoices | 2026-12-28 | 912ab1f80f |
| July 2027: classes and teachers | a pass of June used up, another used on, a third bought; a rest of June paid a month late; two fee statements | 2026-12-28 | 912ab1f80f |
| July 2027: month end | the check without a difference, A's return, which differs from its turnover and deducts the VAT of what it bought, the month closed | 2026-12-28 | 912ab1f80f |
| July 2027: after its close | a payment dated in July refused, the month opened again with its reason, the payment entered, the month closed again; one answer changes | 2026-12-28 | 98fd74e884 |
| August 2027: selling | a new price, a wrong invoice cancelled by its credit note and issued again, a rent less its deposit, goods less what was paid ahead, one place for a customer whose pass is used up | 2026-12-28 | 98fd74e884 |
| August 2027: buying | a bill above its order held until it is released with a reason, then paid | 2026-12-28 | 98fd74e884 |
| August 2027: classes and teachers | a fee statement with an adjustment, and the bill the app makes of it | 2026-12-28 | 98fd74e884 |
| August 2027: month end | the three months closed; every answer for June and July reads as when the month was closed, but for the payment entered afterwards | 2026-12-28 | 98fd74e884 |

Two points are marked `todo` in the file, because the app answers something else than is asked for: the cost of goods whose VAT cannot be
deducted (June), and goods the buyer refused and the supplier took back, which cannot be sent again on their order (July).

## Run it

Locally: `python3 ~/.claude/lane-tools/db.py --no-write three_businesses.sql three_businesses_undone.sql`, about fifteen seconds.
The database job of CI runs both files with all the others.

## The clock

The test brings a clock of its own that every function and column of the app asks instead of the real time, and only the test moves it,
always forward. It lives in the transaction of the test: `three_businesses_undone.sql` proves that nothing of it is left.
