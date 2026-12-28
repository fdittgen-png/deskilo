<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Three businesses through whole months

`supabase/tests/database/three_businesses.sql` lets a coworking space (A), a studio (B) and a freelancer abroad (C) work together
on the real functions of the server, each step signed in as the person who does it. The figures of the month stand at the top of that
file, worked out by hand before the first run.

| Cycle | Shown | Date | Commit |
|---|---|---|---|
| September 2026: selling | memberships, goods from stock, a room by the hour to a business abroad, passes and a single place; paid by transfer, online and in part | 2026-12-28 | 07aad6a2b7 |
| September 2026: buying | order, goods received, bill approved and paid, each lot at its own cost | 2026-12-28 | 07aad6a2b7 |
| September 2026: between businesses | a linked order from its draft to the invoice that arrives, is taken over and paid in part; both sides show the same open amount | 2026-12-28 | 07aad6a2b7 |
| September 2026: classes and teachers | attendance, passes used, fee statements, one answered by an invoice without VAT across the border, one by a bill the app makes | 2026-12-28 | 07aad6a2b7 |
| September 2026: month end | the check without a difference, A's VAT return filed, the month closed, a payment dated in it refused | 2026-12-28 | 07aad6a2b7 |

Two figures are marked `todo` in the file, because the app answers something else than the law asks for: the cost of goods whose
VAT cannot be deducted, and the month in which VAT on goods falls due.

## Run it

Locally: `python3 ~/.claude/lane-tools/db.py --no-write three_businesses.sql three_businesses_undone.sql`, about five seconds.
The database job of CI runs both files with all the others.

## The clock

The test brings a clock of its own that every function and column of the app asks instead of the real time, and only the test moves it,
always forward. It lives in the transaction of the test: `three_businesses_undone.sql` proves that nothing of it is left.
