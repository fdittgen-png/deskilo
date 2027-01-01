# Task walks without help (#4051, #3287)

The November review (#4051) built what it designed; what no test can show is whether a person who has never seen the
app finds their way. These walks are run with people, on the published Demo, without the guide and without help. Each
row below is one walk: where it starts, what the participant is told, the state it needs, and what to read back.

The walks are owner-run (participants are arranged through the owner). A walk not run stays **NOT RUN** with its
reason; nothing here is filled in from a screenshot, a widget test or a guess.

## How to run one

1. Open the walk's link in a private window. The Demo explains itself and asks first; the link only chooses the
   space, the persona and the screen once the participant agrees.
2. Say the **goal** exactly as written. Never name a button, a menu or a page.
3. Before a consequential money action (issuing, matching, paying), stop and ask the **actor/debtor question**: which
   business is this, who owes the money, who receives it, in which currency, and in which role are you acting? A
   wrong answer is a consequential error, even if the app would refuse the action (#3287).
4. Write one result row: completed unassisted / completed with help / not completed, the errors and wrong-context
   actions, the backtracks, the time, and a 1 to 7 ease rating. Note the build (`Settings › About`), the device,
   browser, locale and text size.
5. A failure goes to the issue that owns that screen (the sheet's issue in `docs/design/ux-2026-11/`), is fixed and
   the walk is run again on the new build, or the owner accepts it on that issue.

Links open `https://fdittgen-png.github.io/deskilo/#/demo?…`; each starts in the Demo's reference business, Atelier
du Marché (`pezenas`), unless it names another.

## The walks

| # | Goal, as said to the participant | Link | Starting state it needs | Read back |
|---|---|---|---|---|
| 1 | "A customer says they paid. Find what they still owe and explain the amount." | [#/demo?space=pezenas&persona=owner&to=/invoices](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/invoices) | Chiara Rossi owes 381.28 on three invoices, two of them late: `U-2026-04-01` (226.55, issued 28 April, due 8 May, 113.27 paid), `U-2026-04-04` (40.00, due 7 May) and `INV-2026-0004` (228.00, the mugs of today, due 12 June) | the 381.28 she owes in all, and for `U-2026-04-01` the 113.28 still open: the invoice's 226.55 less her payment, late since 8 May |
| 2 | "Bill Studio Nord for last month." | [#/demo?space=pezenas&persona=owner&to=/invoices](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/invoices) | Studio Nord (a business customer) has last month waiting in the month's invoicing, and no address yet, so the invoice cannot be issued | the missing address found and added (from the Fix), the invoice issued, its number and where the customer gets it; actor/debtor question before issuing |
| 3 | "A member is waiting for your answer about a room. Decide, and make sure they know." | [#/demo?space=pezenas&persona=admin&to=/calendar](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=admin&to=/calendar) | Bruno Kessler's request for the whole meeting room next Tuesday, 10:00 to 12:00, held until a validator decides | the decision taken, what the room now shows, and that Bruno is told; a held request already keeps the room from anyone else, so the place itself never holds two bookings |
| 4 | "Enter the bill a supplier just sent you." The amount given is not a valid number at first. | [#/demo?space=pezenas&persona=owner&to=/money/purchases](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/money/purchases) | the business's suppliers (for example Net & Clair SARL); the participant is given the bill with a mistyped amount | the refused amount noticed and corrected under its field, the bill saved, then found by its number, sent for approval and approved, and what is now owed to the supplier |
| 5 | "Money came in on the bank account. Make sure it is put against the right invoice." | [#/demo?space=pezenas&persona=owner&to=/money/accounting](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/money/accounting) | the imported bank statement `DEMO-NTFCTN-1`: three payments that name an open invoice, two by its reference and one by its number, and one of 42.00 from Studio Lumen with no reference, none matched | the suggested match checked before it is confirmed, the invoice now paid; actor/debtor question before confirming |
| 6 | "Find how long your customers have to pay an invoice." | [#/demo?space=pezenas&persona=owner&to=/settings](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/settings) | the business's payment-term profiles: Net 10, the default, then Net 30 and 45 days end of month | 10 days, the default profile Net 10 (Settings › the business › Master data › Payment-term profiles, or the menu's Workspace › Master data), said without changing it; a member's own payment terms in Settings are not the answer |
| 7 | "Answer the member who wrote to you, then go back to what you were doing." | [#/demo?space=pezenas&persona=owner&to=/events](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/events) | Bruno Kessler's unread message "Thank you! I will bring the coffee." | the reply sent, and the participant back where they were, in the same business (back from the conversation, then back again: the alerts it was opened from) |

Each starting state above is in the Demo as it opens (its date is 13 May 2026); the walk names it so the person running
it can check it is there before starting. `test/core/demo/task_walks_journey_test.dart` drives each walk from its link to what is read back (#4051).

## Results

| Walk | Date | Build | Role and experience | Device, browser, locale, text size | Result | Errors, wrong context, backtracks | Time | Ease 1–7 | Issue |
|---|---|---|---|---|---|---|---|---|---|
| 1–7 | | | | | NOT RUN | | | | |
