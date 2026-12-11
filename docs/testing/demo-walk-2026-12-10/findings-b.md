# Findings B: money and documents

Demo "Atelier du Marché", published web app, English, headless Edge, 1440x900 unless stated, Demo today 13 May 2026. Code pointers are on master in the repository. "NEW" means: not in `issues_open.tsv` by title, and `gh search issues` returned nothing for the key words.

### F-1 fix(statement): at the desk the member's statement says "Owed" for months whose invoice is paid, and disagrees with the phone statement
- Filed: as #4851
- Kind: value · State: REPRODUCED (desk read twice, phone once, code explains both)
- Where: `/money` Statement, A member (Bruno Kessler), 1440x900 against 390x844
- Steps: View as **A member** › **My finances** › **Statement** › **Previous month** to April, March, February 2026. Repeat at 390.
- Expected: `docs/guide/user/05-money.en.md` `user.money.statement`: "**Outstanding** in red means you owe it, **Settled** means nothing is left"; `user.money.statement.invoiced`: "Look for the card named **Invoice** … Once a month is invoiced, the invoice decides whether it is settled." Week-0: "You see what you owe, paid and open, for the period."
- Actual, desk:
  - May: Balance −€100.80 "Owed: you owe this amount" · 9 of 18 half-days · Subscription −€100.80 · Payments & credits €0.00.
  - April: Balance **−€50.40** · Payments & credits €50.40.
  - March and February: Balance −€100.80 "Owed", Payments & credits **€0.00**. Yet Invoices shows F-2026-0302 and F-2026-0202 **Paid**, and Payments lists "1 Apr 2026 Bank transfer 2026-03 €100.80" and "19 Mar 2026 … 2026-02 €100.80".
  - On no month: an Invoice card, "Outstanding/Settled", days left, the "Your account" card, or the failed-payment notice.
- Actual, phone:
  - April: Balance **−€100.80** "Outstanding" · "Payments & credits Bank transfer 12 May 2026 +€50.40" · "Invoice F-2026-0402 Open · Invoice total €100.80" · "Online payment failed Payment PAY-2026-0002 (€24.00 via PayPal)…".
  - May: "4.5 of 9 days used · 4.5 days left" · "Your account · All periods **−€74.40**".
- One member therefore reads −€50.40 (desk, April), −€100.80 (phone, April), −€74.40 (phone, account) and "2 open · €124.80 due" (phone, Invoices). 124.80 − 50.40 unmatched transfer = 74.40 is the whole truth, and the desk never shows it.
- Evidence: `shots/b/member-statement-may.png`, `shots/b/phone-statement-may.png`. `lib/features/money/presentation/widgets/statement_desk.dart:108-140` draws four tiles only. `lib/core/demo/data/money/demo_member_statement.dart:150-162` (#3671): a payment matched to an invoice no longer counts in the month, so every paid month reads "owed". The computation is deliberate; the desk screen drops the card that makes it readable. **Screen, not seed.**
- Existing: NEW (content, not the layout of #4795)
- Done when: an invoiced month shows its invoice, state and remainder at the desk, never "you owe" for a paid month, and desk and phone show the same balance.

### F-2 fix(indicators): "Invoiced €0.00" this month while two invoices of the month are in the register; three pages give three figures
- Filed: in #4819
- Kind: value · State: REPRODUCED (overview read three times, BI detail, `/invoices`, `/money/status`, code)
- Where: `/workspace-overview`, `/bi` (Table), `/invoices`, `/money/status`, `/invoice-register`, owner
- Actual:
  - Overview and BI: "Invoiced May 2026 **€0.00** From 0 invoices; credit notes €0.00 … Measured: nothing was invoiced." "Sales by kind €0.00 … 0 lines on 0 invoices."
  - Same BI page: "Customer concentration 100.0% — The largest 5 of 2 customers: **€198.10 of €198.10 invoiced net**" and "Credits and write-offs **€5.40 in 1 credit notes**".
  - `/invoices`: "**€244.20 Invoiced in May**", "Not yet due 2 invoices €244.20".
  - Register, 13/05/2026: INV-2026-0001 €16.20, INV-2026-0003 €228.00, CN-2026-0001 −€6.48. Net 13.50 + 190.00 − 5.40 = 198.10; gross 244.20.
  - `/money/status` Mar–May: "Invoiced €1,673.65". Register for March 800.25 + April 933.40 = 1,733.65. The difference is the €60.00 "Welcome kit and day pass" invoice (28/04, Paid); May's 244.20 is missing too. Member lines confirm it: Ada 531.75 = 201.60 + 69.70 + 201.60 + 78.85 − 20.00, without the 60.
- Cause: the KPIs keep an invoice when `period` lies between `fromMonth` and `toMonth` as strings (`lib/core/demo/data/sales_kpi_repository.dart:77-84`, `finance_kpi_repository.dart:50-63`). The Demo's standalone and goods invoices have `period` = "2026-05-13" (shown raw in the register's Period column) or none, so they fall out. Customer concentration falls back to the issue date (`customer_kpi_repository.dart:74`). **Demo fixture**; whether a live standalone invoice also stores a day as its period I could not check — confirm against the server.
- Reconciled and right: Collected €516.47 = 113.27 + 201.60 + 201.60 (the three rows of `/money/payments`). Overdue receivables €356.93 = 100.80 + 24.00 + 78.85 + 40.00 + 113.28, 5 invoices.
- Existing: adds to #4819, which names "Fakturiert 0,00 € but Eingenommen 516,47 €" without the cause or the disagreeing pages.
- Done when: Invoiced, Sales by kind, `/money/status` and `/invoices` give the same total for a month, and it includes every non-void invoice issued in it.

### F-3 fix(demo): an invoice made from a quote or an order gets a number outside the series, is in no list and cannot be opened
- Filed: as #4852
- Kind: bug · State: REPRODUCED (two documents, two paths)
- Where: `/money/quotes/quote-3` and `/money/orders/order-4`, owner
- Steps: 1. QUO-0002 (Nordlicht GmbH, Accepted) › **Invoice this quote** › **Check the invoice** › **Issue the invoice**. 2. QUO-0005 › **Create the order** › **Confirm the order** › **Invoice this order** › **Check the invoice** › **Issue the invoice** › **Open the invoice**.
- Expected: the next number of the series ("Next number · INV-2026-0004" on `/settings/number-sequences`, "gapless"); the invoice in the register and in the receivables; **Open the invoice** opens it.
- Actual: "Invoiced as **INV-0900**." (quote) and "Invoiced as **INV-0950**." (order). The register still said "90 shown · €13,381.12". `/invoices` lists neither customer. **Open the invoice** goes to `/invoices/demo-order-invoice-order-4`: "**This invoice can no longer be read.**" The order page says "Invoiced" without the number. The customer's page (`/money/customers` › Nordlicht GmbH) has no documents and no balance, so the €780.00 just invoiced is nowhere.
- Carried over correctly: quote €360.00 → order €360.00 → preview "Repro A · 3 hour €300.00 Net €300.00 Tax €60.00 Total €360.00"; states Sent → Accepted → Draft → Confirmed → Invoiced; `/money/orders` total 1,350.00 = 360 + 576 + 414.
- Evidence: `lib/core/demo/data/fake_customer_orders.dart:387`, `lib/core/demo/data/quotes/demo_quote_book.dart:91` (own counters `INV-0950…`, `INV-0900…`). **Demo fixture.**
- Existing: NEW
- Done when: invoicing a quote or an order in the Demo issues through the same series and store as every other invoice, and the invoice opens from the order.

### F-4 fix(quotes): recording the acceptance of QUO-0004 fails with "This part could not be shown"; the answer is lost
- Filed: as #4853
- Kind: bug · State: REPRODUCED twice on the same quote; cause not found
- Where: `/money/quotes/quote-5`, owner
- Steps: 1. **New quote**: Nordlicht GmbH; "Consulting test" 2.5 hour × 100; "Setup" 3 hour × 33.33; **Save draft**; **Send** (QUO-0004, €419.99 = 349.99 + 70.00). 2. Open QUO-0004 › **Record the answer** › leave "The customer accepted" › **Record the answer**.
- Expected: the quote becomes Accepted, as QUO-0005 and QUO-0007 did by the same steps.
- Actual: the side panel shows only "**This part could not be shown. Go back and open it again.**" with no close button. The console logs "Another exception was thrown: Instance of 'minified:LN<void>'". After Escape the quote is still **Sent**. The second attempt was one uninterrupted run.
- Differences from the quotes that worked: customer Nordlicht GmbH (German business with a VAT number, and already an accepted quote QUO-0002), two lines, a decimal quantity. The same console exception is logged on the successful acceptances too.
- Evidence: `shots/b/quote-answer-state.png`. Nothing customer-specific in `lib/core/demo/data/quotes/demo_quote_decisions.dart:15-34`.
- Existing: NEW
- Done when: the acceptance of a two-line quote for Nordlicht GmbH is recorded, and a refusal names its reason.

### F-5 fix(invoices): "Balance due" is the invoice total, also when part or all was paid or refunded
- Filed: as #4854
- Kind: value · State: REPRODUCED (three invoices; administrator and member)
- Where: `/invoice-register` › row; `/money` › Invoices › row
- Steps: An administrator › **Invoice register** › "28/04/2026 Chiara Rossi April 2026 €226.55 Partially paid".
- Expected: guide `user.money.statement.invoiced`: "a partly paid invoice also shows **Paid so far** and **Remaining to pay**". 226.55 − 113.27 = 113.28.
- Actual: U-2026-04-01 · "**Balance due €226.55**" · "Paid €113.27 on 3 May 2026"; no remainder anywhere. AV-2026-0001 (Refunded, "Paid €20.00 on 6 Apr 2026"): "Balance due −€20.00". CN-2026-0001: "Balance due −€6.48".
- Evidence: key `invoiceBalance` = "Balance due", `lib/l10n/app_en.arb:25008`. **Screen.**
- Existing: NEW
- Done when: the total row is called the total, and a paid-in-part invoice shows paid and remaining (113.28 here).

### F-6 fix(quotes): a German business with a VAT number is charged 20 % although "Reverse charge for EU businesses" is on
- Filed: as #4855
- Kind: value · State: READ (two documents)
- Where: `/legal-identity`, QUO-0004 PDF, QUO-0002 › Invoice this quote
- Expected: `/legal-identity`: switch **on** — "A customer with a VAT number in another member state is invoiced without tax and self-assesses it (art. 196)." Nordlicht GmbH: Hamburg, Germany, VAT DE123456789, Billed as Business.
- Actual: QUO-0004 PDF "Total HT 349,99 € · TVA 20 % 70,00 € · Total 419,99 €". QUO-0002 preview "Workshop day · 1 d €650.00 Net €650.00 Tax €130.00 Total €780.00", issued so.
- Seed or screen: the quote path ignores the switch in the Demo; whether the server does was not checked.
- Existing: NEW
- Done when: a quote and its invoice for an EU business with a VAT number carry no tax while the switch is on (or the switch says what it does not cover).

### F-7 fix(payments): at the desk the member's Payments tab has no balance, no payment instructions and no "Pay online"
- Filed: as #4856
- Kind: doc-mismatch · State: REPRODUCED (desk read twice, phone once)
- Where: `/money` › Payments, A member, 1440x900 against 390x844
- Expected: guide `user.money.payments`: "Check **Balance** under **Pay**; overdue invoices … are called out above it. Read **Payment instructions** … tap **Pay online**." The page subtitle says "Monthly balance · Overdue invoices from all periods."
- Actual, desk: eight buttons (Record a payment, Submit an expense, Scheduled expenses, Request extra half-days, Add consumption, Purchases, Premises lease, Equipment) and the payments table (28 shown, €2,642.40). No balance, no overdue callout, no IBAN, no Pay online.
- Actual, phone: "2 overdue — €124.80 to settle · Pay now", "PAY · Balance −€100.80 Outstanding · Payment instructions IBAN FR14 2004 … · Pay online · Record a payment".
- Existing: NEW
- Done when: the desk Payments tab shows what is owed and how to pay it, as the phone does.

### F-8 fix(demo): a half-time member is asked to confirm the rent as "scheduled expenses awaiting you" and sees every purchase of the business
- Filed: as #4857
- Kind: value · State: READ (once each)
- Where: `/money` › Payments at 390 and `/money/purchases`, A member (Bruno Kessler)
- Actual: "SCHEDULED EXPENSES AWAITING YOU: Cleaning service · 1 May 2026 Validated: €120.00 [Confirm this expense] · Rent of the premises · Validated: €2,220.00 · Fibre internet €49.00 · Coffee beans €36.00". The member's menu has **Purchases & suppliers › Purchases**: 39 purchases, "CHF 605.00 €32,332.40", with **Add purchase / expense**, **Premises lease**, **Equipment**.
- Note: the guide gives the Purchases page to Member too (`user.money.purchases`), so the page may be meant; the rent awaiting a member's confirmation looks like Demo data on the wrong person. The seed puts the cleaning contract on `member-3` (`lib/core/demo/seed/demo_history_seed.dart:280`). To confirm against the role table.
- Existing: NEW
- Done when: the Demo's member sees only their own scheduled expenses, and the Demo's User role holds what the guide says a member does.

### F-9 fix(invoice-register): no invoice number, three different things under "Period", dates as 13/05/2026
- Filed: as #4858
- Kind: value · State: REPRODUCED (administrator and owner)
- Where: `/invoice-register`, 1440x900
- Actual: columns DATE · NAME · PERIOD · AMOUNT · STATUS · FINGERPRINT. **No number column**, and **Columns** offers none, though Filter "INV-2026" finds rows. PERIOD holds "April 2026", the raw "**2026-05-13**", or a title cut to "Welcome kit and …". DATE reads "13/05/2026" while the sheet opened from the row says "Issued on 28 Apr 2026". "Partially paid · re…" is cut. "pageerror: Error" is logged when the page opens.
- Week-0 result "You see the lines, the status and an integrity mark" holds: lines and status on the sheet, "Integrity verified" per row, "Document fingerprint (SHA-256) demo…" on the sheet.
- Evidence: `shots/b/register-admin.png`
- Existing: NEW (the date format is close to #4818)
- Done when: the number is the first column, Period holds a period, dates follow the interface language, and no status is cut at 1440.

### F-10 fix(demo): documents issued inside the Demo are "Issued by Flo" from "Test Space, 2 Place du Marché"
- Filed: in #4833
- Kind: value · State: REPRODUCED (five documents, code)
- Where: INV-2026-0001, CN-2026-0001, INV-2026-0003 (seeded), INV-2026-0004/0005 (issued by the month close), `/report-editor`
- Actual: "Issued on 13 May 2026 · Issued by **Flo**"; all other invoices say "Issued by Ada Lindqvist". The report editor's live preview of INV-2026-0003 prints "**Test Space** · **2 Place du Marché**, 34120 Pézenas"; the seeded invoices print "Atelier du Marché · 4 place du Marché".
- Evidence: `lib/core/demo/data/money/demo_invoice_commands.dart:118-120,275` (also `:95,188,234`), `lib/core/demo/data/money/standalone/demo_standalone_issue.dart:115-116`, `lib/core/demo/data/fake_workspace_state.dart:133`. **Fixture.**
- Existing: NEW
- Done when: a document issued in the Demo carries the Demo's name and address and the persona who issued it.

### F-11 fix(demo): "Gapless — guaranteed", but INV-2026-0002 does not exist; the next payment number repeats existing ones
- Filed: as #4859
- Kind: value · State: READ (register filter, number-sequences dump, seed)
- Where: `/invoice-register` Filter "INV-2026"; `/settings/number-sequences`
- Actual:
  - Only INV-2026-0001 and INV-2026-0003 exist before my test. The page explains: "Credit notes Next number · CN-2026-0002 — Not saved yet: until this series is saved, credit notes take invoice numbers". The credit note took 0002 but prints CN-2026-0001, so the gapless invoice series shows a hole.
  - "Payments Next number · **PAY-2026-0001**" while PAY-2026-0002 (failed PayPal), PAY-2026-0003 (chargeback) and PAY-2026-0007 (owner's alerts) exist.
  - "Members Next number · M-0001" with six active memberships.
  - CN-2026-0001 (−€6.48 = −(4 × 1.35) − 20 %, right) shows "**To deliver** · Installation cable 4 of 4 left to deliver" with a **Deliver** button, status Open, and no VAT row (its invoice shows "VAT 20% €2.70").
- Evidence: `lib/core/demo/seed/demo_customer_quote_seed.dart:113-143`, `lib/core/demo/data/money/demo_invoice_commands.dart:101-148`. **Seed.**
- Existing: NEW
- Done when: the Demo's series have no hole and no next number that already exists, and a credit note shows its VAT and no delivery.

### F-12 fix(invoicing): the month close issues an invoice of −€120.00
- Filed: as #4860
- Kind: value · State: READ (run once; a second run needs a reset)
- Where: overview "Invoice 2 members for the month" → `/invoicing/wizard`, owner
- Steps: **Next** › **Issue 2 invoices**.
- Actual: step 1 "Period: April 2026 · 2 To issue · 3 Already issued · 8 Open invoices · 4 Reminders due". Step 2 lists Ada F-2026-0401 €201.60, Bruno F-2026-0402 €100.80, Chiara F-2026-0403 €201.60 as issued (they match `/billing`: 50–100 % €201.60, 25–50 % €100.80), then "−€120.00 Farid Haddad Meeting room pack · Card payment · Pack released, credited back" and "€90.00 Studio Nord Meeting room, half day · Meeting room, half day". Result: **INV-2026-0004 −€120.00** and INV-2026-0005 €90.00; register 92 shown, €13,351.12 (= 13,381.12 − 120 + 90, right).
- INV-2026-0004 "The month's extras": Meeting room pack €120.00 · Payment · Card payment −€120.00 · Pack released, credited back −€120.00 · "Balance due −€120.00" · Open · Issued by Flo · no VAT row.
- Problems: a document of the invoice series with a negative total (the guide speaks of a **Credit note** when the total is negative, and the Demo has AV- and CN- numbers); the payment is an invoice line; the pack is not on `/billing` (5-day pack €40.00, carnets €150.00 / €280.00); "4 Reminders due" against `/invoices` "Share reminders by hand 3 invoices · €232.13".
- The overview says "2 members"; `/invoices` says "Invoice April · 2 customers · credit €30.00".
- Existing: NEW
- Done when: a month close never numbers a negative total as an invoice, and the Demo's two documents can be checked against a tariff on `/billing`.

### F-13 fix(indicators): what the detail pages show behind #4819's "Not available" and single totals
- Filed: in #4819
- Kind: value · State: READ (BI table once, overview three times, source pages)
- Where: `/bi` Table, May 2026, owner
- Actual:
  - **A tile does not open its detail.** "Invoiced €0.00" opens `/bi` at the top (Seat utilisation); the reader scrolls through about 30 analyses to find it. (Click made after a scroll in the same run.)
  - **Owed to suppliers / To reimburse to members / Paid out: "—"**. Reason given: "This period holds amounts in another currency; amounts in different currencies are not added, so none is shown." Two May bills are in CHF (FX-APPROVAL CHF 125.00, CH-2026-118 CHF 480.00), both unapproved. `/money/suppliers` shows what is owed in euros: 44.00 + 47.90 + 16.00 = **€107.90**.
  - **Expected to pay (owed + contracts) €2,877.90** with the sub-line "€2,770.00 overdue, €0.00 not yet due": 2,770.00 + 0.00 ≠ 2,877.90. The missing 107.90 is the figure "Owed to suppliers" refuses to show. After I approved OT-APPROVAL (€58.80) it became €2,936.70 and Opale Télécom €106.70 — consistent.
  - **Spend by supplier €1,279.17** "6 documents from 5 suppliers": 1,077.50 + 120.00 + 39.92 + 30.00 + 11.75 (adds up; the breakdown exists in the detail, not on the tile). The purchases list has 16 documents in May, net €3,860.71 plus CHF 605.00. Rent €1,850.00, electricity €267.22, catering €200.00 and water €86.20 are in no cost indicator. Operating costs €191.67 + Equipment €900.00 = 1,091.67 ≠ 1,279.17; I could not rebuild 191.67 from the list (120.00 + 39.92 + 11.75 + 20.00 fits, 120.00 + 39.92 + 30.00 + 11.75 = 201.67 does not).
  - "Paying suppliers on time 100.0% — 6 of 6 settled bills" beside "Paid out —".
  - "Purchases to review 5 worth —": 4 bills on `/money/purchases/approvals` (CHF 605.00, €278.80) + 1 member receipt €36.00 = 5; after one approval 4. Right.
  - "Still to be billed (contracts) €2,770.00 — €2,770.00 overdue" although `/money/engagements` says "No engagement yet"; I did not find its source page.
  - "Margin of the rented rooms −€385.00 — Charged €15.00 for 1 bookings, the rooms cost €400.00 (1 rooms)": arithmetic right.
  - **Two loads, two values**: an earlier automatic visit of the page has "Credits and write-offs €0.00" and "Customer concentration Not available"; this pass had €5.40 and 100.0% from the first look. The goods seed is asynchronous (`demo_customer_quote_seed.dart:113`).
  - Seat utilisation 16.8 % = 163.0 of 972.0: right.
- Existing: adds to #4819 (causes, source pages, amounts)
- Done when: a tile opens its own analysis, "by supplier/category" tiles say what the total covers, sub-lines add up, and one unapproved foreign-currency bill does not blank euro figures that another page shows.

### F-14 fix(reports): printed documents show `**` markers, a period code as the line label and "your newest invoice" over a quote
- Filed: as #4861
- Kind: bug · State: READ (two documents, screenshots)
- Where: `/money` › Invoices › F-2026-0402 › **Quick view** (member); QUO-0004 › **View** › **Quick view** (owner)
- Actual:
  - Invoice: "`**F-2026-0402**` — Bruno Kessler · 2026-04 : 100,80 € · Total : 100,80 €". Markers printed; the only line is called "2026-04"; no issue date, due date, VAT (the sheet shows "VAT 20% €16.80", and 100.80 / 1.2 = 84.00 is right) or seller identification.
  - Quote: the default layout prints "`**Total**` … `**419,99 €**`", so the markers are not only the Demo template's fault. The dialog title is "Quick preview — your newest invoice". Lines read "2,5 hour × 100,00". "4 place du Marché" and "4 Hafenstrasse" are set smaller than the lines below them. The footer reads "Atelier du Marché · Atelier du Marché".
- Evidence: `shots/b/member-invoice-0402-quick.png`, `shots/b/quo-0004-pdf.png`; `lib/core/demo/seed/demo_documents_seed.dart:20-32`; `lib/core/demo/seed/demo_history_seed.dart:201-204` (line label = period). Seed for the label and the invoice template; renderer for `**` in the quote.
- Existing: NEW (#4817 names the unit and the missing breakdown on the quote page, not the print)
- Done when: no printed document shows markup characters, the monthly invoice names what is sold with its dates and VAT, and the preview title names the document shown.

### F-15 fix(invoicing): the proposed due date is 14 days where the terms say 10
- Filed: as #4862
- Kind: value · State: READ (three places)
- Actual: `/settings/payment-terms` "Due after: Net 10"; the quote PDF prints "Paiement à 10 jours de la date de facture"; seeded invoices are due 10 days after issue (`demoDueDays = 10`, `lib/core/demo/data/demo_money.dart:135`). **Invoice this quote**, **Invoice this order** and `/invoicing/standalone/new` (no customer chosen) all propose "Due date … 27 May 2026" for 13 May, which is 14 days. `/legal-identity` shows "Payment on receipt." under Payment terms.
- Existing: NEW
- Done when: the proposed due date is the service date plus the terms that apply, and the printed clause says the same.

### F-16 docs(training): the Week-0 owner exercise asks for "Preview"; the button is disabled
- Filed: as #4850
- Kind: doc-mismatch · State: READ
- Where: `/report-editor`, owner
- Expected: `docs/guide/setup/09-training.en.md` Week 0: "Open the report editor and look at **Preview** on an invoice. → You see an invoice as a member would receive it."
- Actual: **Preview** is disabled; **Quick preview** is enabled, 1,066 px down a 900 px window. The pane beside the editor shows INV-2026-0003 as "Test Space … `**INV-2026-0003**` — Chiara Rossi · Mugs : €228.00 · Total : €228.00": not what a member receives (the seller is "Test Space" and the markup characters are printed; both filed apart), no VAT although the sheet shows €38.00.
- Evidence: `shots/b/owner-report-quick.png`
- Existing: NEW
- Done when: the exercise names a control that works and the preview shows the Demo's own invoice.

### F-17 fix(statement): three of the four statement figures are buttons that do nothing
- Filed: as #4863
- Kind: ux · State: REPRODUCED (a click by position, code)
- Where: `/money` Statement, member, May/April/March 2026
- Actual: **This month 9 of 18 half-days**, **Subscription −€100.80**, **Payments & credits €0.00** are buttons; pressing changes nothing. They filter a lines table that is not drawn when "No other movements this month" (`statement_desk.dart:125-137,143-151`).
- Existing: NEW · Done when: a tile is a button only when it opens or filters something.

### F-18 fix(status): two member rows without a name
- Filed: as #4864
- Kind: value · State: READ (an earlier automatic visit of the page; the month close names them)
- Where: `/money/status`, Mar–May 2026, owner
- Actual: after Ada, Bruno and Chiara come "100% €0.00 / €0.00" and "100% €0.00 / €120.00" with no name (Studio Nord and Farid Haddad by their amounts; "Credits granted −€120.00"). The rest adds up: Net 1,533.65 = 1,673.65 − 20.00 − 120.00; member lines sum to 1,653.65 and 1,747.12 ("Payments received").
- Existing: NEW · Done when: every row names its payer.

### F-19 fix(l10n): identifiers and broken sentences in money screens
- Filed: as #4865
- Kind: ux · State: READ
- Actual:
  - Export dialog (`/invoice-register` › Accounting export): three choices labelled "**general_ledger**", "**trial_balance**", "**journals**".
  - Quote editor: "The quote is not complete yet: **line_1**." (Send with an empty price).
  - Accepted quote: "Recorded by you, as the issuer: 13 May 2026, **on Received outside the app**."
  - BI: "The largest 5 of 2 customers"; "1 bookings", "1 rooms", "1 credit notes" (plural family of #3482).
  - Wizard: "Meeting room, half day · Meeting room, half day".
  - Supplier bill: the payments section is titled "**Reimbursement**".
  - Approval sheet, to the owner: "Source evidence is unavailable in this approval view. To review it, ask someone authorized…"; chip "Nothing owed" on a bill awaiting approval.
- Existing: NEW (plural part adds to #3482) · Done when: no identifier reaches the screen and these sentences read correctly.

### F-20 fix(formats): four date and money notations across money pages
- Filed: in #4818
- Kind: value · State: READ
- Actual:
  - Dates: "13/05/2026" on the register, purchases, purchase orders, suppliers, accounting hub, documents and BI "Computed 13/05/2026 10:00"; "28 Apr 2026" on invoices, quotes, payments, statement.
  - Money: "€13,351.12" in lists; "1215 EUR", "1432.25 EUR", "288 EUR" on `/vat-declarations`; "3155.92 EUR" in the export summary; "€69.70 Chargeback 69.70 EUR" on `/money/payments`; "20 pc at 9.5 EUR" on invoice lines (the guide documents that form); "2.5 hour × 100" on the quote page.
  - Numbers: QUO-0004 (no year), ORD-2026-0003, purchase order "2026-0005" (no prefix, and a draft has a number), INV-2026-0004, F-2026-0402, U-2026-04-03, AV-2026-0001 and CN-2026-0001 for the same kind of document.
  - Placeholder fingerprints: "demo…", "ffffffffffff…", "aaaaaaaa".
  - Alerts stamped "12 May 04:00"; "Syrup is low at MAIN: **0.999999 l** on hand" (seen in the owner's alerts).
- Existing: adds to #4818 · Done when: one date and one money notation per interface language on every money page.

### F-21 a11y(money): status chips are announced as unticked checkboxes
- Filed: in #4835
- Kind: a11y · State: READ (accessibility tree; headless — confirm with a screen reader)
- Actual: read-only states carry role checkbox, "not checked": "Integrity verified" (each register row), "Outstanding" (statement), "Filed"/"Prepared" (VAT returns), "Approved", "Partly settled", "Awaiting approval", "Nothing owed" (supplier bill), "Gapless — guaranteed" (number sequences), the wizard steps. A filled text field exposes its value only while focused.
- Existing: NEW · Done when: a status has no checkable role.

### F-22 fix(routing): a money page closed to the administrator opens the calendar without a word
- Filed: as #4866
- Kind: ux · State: READ (four routes)
- Where: An administrator, `/billing`, `/vat`, `/legal-identity`, `/settings/number-sequences`
- Actual: each lands on `/calendar` with no message. Open to the administrator: quotes, the month close, `/vat-declarations`, `/money/accounting` (its hub hides the closed links but keeps the card "Next number INV-2026-0006"), `/report-editor`, `/bi`, the register with **Mark as paid** and **Accounting export**. `/money/purchases/approvals` says "No supplier bills await your approval." while the owner has three.
- Existing: NEW · Done when: a refused page says so.

### F-23 fix(quotes): small defects of the quote editor
- Filed: in #4817
- Kind: ux · State: READ
- Actual: with every line filled and no customer, **Save draft** and **Send** stay disabled with no hint which field is missing. After **Save draft** the address stays `/money/quotes/new/edit`. At 900 px height the "Draft saved." line and the action bar cover Quantity and Unit price until scrolled. A draft quote or order shows no total in the list or on its page (#4817). Purchase data oddity: the landlord SCI Les Remparts is the supplier of "Coffee beans CI-2026-0412" and of three purchase orders.
- Existing: partly #4817 and #4795 2.D · Done when: the editor names the missing field and the draft has its own address after saving.

### F-24 evidence for #4817: "sent the earlier quantity" did not reproduce
- Filed: in #4817
- State: three attempts, English, owner, 1440x900
  - Same editor session: qty 2 × 100, **Save draft**, quantity changed to 3 with the cursor still in the field, **Send** → QUO-0005 **€360.00** (3 × 100 + 20 %).
  - As the issue describes: save, **Close**, **Edit the draft**, quantity 3, **Send** at once → QUO-0006 **€360.00**.
  - Edit, click into Description, **Send**, with a decimal: quantity 1.5 → QUO-0007 **€180.00**.
- My first attempt did "send the earlier quantity" (QUO-0004 kept 2.5), but only because my click landed on the "Draft saved." line that covers the Quantity field at that scroll position, so the new value was never typed. That may be what the earlier tester met.
- The other points of #4817 stand: no totals while editing ("Amounts are worked out when you send the quote"), empty total on the draft row, "2.5 hour × 100" on the page.

### F-25 fix(invoice-register): on a phone the register shows neither number nor integrity mark, and the filters take the first third of the screen
- Filed: as #4858
- Kind: reactive(phone) · State: READ (screenshot)
- Where: `/invoice-register`, 390x844
- Actual: seven status chips on five rows before the first invoice; each card shows name, "13/05/2026 · 2026-05-13", amount and status, without number or "Integrity verified".
- Checked fine at 390: statement, invoice sheet (total, VAT, actions reachable by scrolling), quote editor (fields 342 px wide, action bar in view).
- Evidence: `shots/b/phone-register.png`
- Existing: NEW · Done when: a phone card carries the number and the mark, and the filters fold.

---

## Checked and fine
- **Invoice arithmetic**: U-2026-04-01 (75.00 + 80.00 + 11.00 + 10.55 + 50.00 = 226.55; VAT 20 % 25.83, 10 % 1.00, 5.5 % 0.55, training exempt); U-2026-04-02 (54.00 + 24.85 = 78.85; VAT 13.14); U-2026-04-03 (24.00; VAT 4.00; parking €6 a day on both invoices); INV-2026-0001 (10 m × 1.35 = 13.50 + 2.70); INV-2026-0003 (20 × 9.50 = 190.00 + 38.00); F-2026-0402 (100.80 incl. 16.80).
- **Tariffs against charges**: `/billing` bands €100.80 (incl. VAT 16.80) and €201.60 (incl. 33.60), overage €15.00 / €8.00 with VAT 2.50 / 1.33, equal the statements and monthly invoices; seed 9,000 and 18,000 cents × 1.12.
- **Dates and status**: no invoice after 13 May 2026; F-2026-0402 due 8 May, "overdue by 5 days"; register chips 7 + 80 + 1 + 1 + 1 = 90.
- **Receivables** (`/invoices`): Chiara €381.28 = 113.28 + 40.00 + 228.00; Bruno €141.00 = 100.80 + 24.00 + 16.20; Ada €78.85; total €601.13 = 244.20 not due + 356.93 overdue.
- **Quotes list**: 576.00 = 20 × 24 + 20 %; 780.00 = 650 + 20 %; 144.00 = 1.5 × 80 + 20 %; totals €1,500.00 and later €2,819.99. QUO-0004: 250.00 + 99.99 = 349.99, VAT 70.00, 419.99.
- **Purchases**: purchase orders 5 × 64.80 = 324.00; bill NC-8810 144.00 − 100.00 = 44.00 open; an approval removes the bill from the list, raises the supplier's open amount and lowers "Purchases to review".
- **VAT returns**: Q4 2025 1,215 × 20 % = 243. Q1 2026 bases 1,432.25 + 10 + 10 + 50 = 1,502.25, VAT 286.45 + 1 + 0.55 = 288.00; I rebuilt the 20 % base from the seed's receipts (11 invoices). Basis and period agree with `/legal-identity`.
- **Accounting export summary**: "26 documents · Issued 3155.92 EUR" equals the 2026 documents of the register after my test.
- **Week-0**: member statement shown (with F-1); administrator's register exercise holds; owner's report-editor exercise only through the side pane (F-16).
- **Badge on "My finances"**: the member's reads 1 ("1 Finance alerts", one unread money event). The owner's 2 are the two money requests waiting for the owner: Chiara's expense €24.50 "5× Printer paper" and "Coffee ×6 — for Bruno Kessler".

## Not reached
- The saved export file ("Save file and report"), Download PDF, Share PDF, E-invoice (XML), "Pay now" / online payment: a headless download or an external step.
- Issuing from `/invoicing/standalone/new` and running `/money/repartition-wizard` (both only read from an earlier automatic visit).
- Recording a supplier payment, selling a guest pass (`/money/guest-passes` has "Pass journée €18.00 per day", none sold), `/money/engagements` (empty).
- `/vat` rate names and values (the fields do not show in the dump without focus); `/payment-methods` beyond the IBAN seen in an earlier automatic visit picture.
- `/money/cash` redirects to `/money/status`: no cash page of its own was seen.
- INV-2026-0005 (Studio Nord) in detail; the wizard's steps 3 to 8; wizard steps beyond reading for the administrator.
- `/documents`, `/library`, `/reports`: read from an earlier automatic visit only.
- The cause of F-4, and whether F-2 and F-6 also hold outside the Demo.
- The May allowance "18 days open" on the statement (two fixed holidays would give 19): not settled.
