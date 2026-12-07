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
| 1 | "A customer says they paid. Find what they still owe and explain the amount." | [#/demo?space=pezenas&persona=owner&to=/invoices](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/invoices) | an overdue invoice with a partial payment | the amount still due, how it is made of the invoice less the payment, and that it is late |
| 2 | "Send this month's invoice to the customer who is ready to be billed." | [#/demo?space=pezenas&persona=owner&to=/invoices](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/invoices) | a draft that cannot be issued until one prerequisite is fixed | the prerequisite found and fixed, the invoice issued, its number and where the customer gets it; actor/debtor question before issuing |
| 3 | "Two people want the same place on the same morning. Sort it out." | [#/demo?space=pezenas&persona=admin&to=/calendar](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=admin&to=/calendar) | a booking conflict on one place | who keeps the place, what the other person is offered, and that both are told |
| 4 | "Enter the bill a supplier just sent you." The amount given is not a valid number at first. | [#/demo?space=pezenas&persona=owner&to=/money/purchases](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/money/purchases) | a supplier, and a bill on paper with a mistyped amount | the refused amount noticed and corrected under its field, the bill saved, what is now owed to the supplier |
| 5 | "Money came in on the bank account. Make sure it is put against the right invoice." | [#/demo?space=pezenas&persona=owner&to=/money/accounting](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/money/accounting) | a payment received but not yet matched | the suggested match checked before it is confirmed, the invoice now paid; actor/debtor question before confirming |
| 6 | "Find where you set how long people have to pay an invoice." | [#/demo?space=pezenas&persona=owner&to=/settings](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/settings) | none beyond the Demo | the setting found and its current value said, without changing it |
| 7 | "Answer the member who wrote to you, then go back to what you were doing." | [#/demo?space=pezenas&persona=owner&to=/events](https://fdittgen-png.github.io/deskilo/#/demo?space=pezenas&persona=owner&to=/events) | an unread conversation | the reply sent, and the participant back where they were, in the same business |

Whether each starting state is present in the Demo, and an automated Demo journey per walk, are the next two slices
of #4051. Until a state is confirmed present, a walk that needs it is **NOT RUN**.

## Results

| Walk | Date | Build | Role and experience | Device, browser, locale, text size | Result | Errors, wrong context, backtracks | Time | Ease 1–7 | Issue |
|---|---|---|---|---|---|---|---|---|---|
| 1–7 | | | | | NOT RUN | | | | |
