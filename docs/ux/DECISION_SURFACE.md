# What needs you: the decision surface

**#1247**, rebuilt by **#5098** · 2026-12-21

## What it is

One place that answers *does anything need me?* — and, when the answer
is no, says so and gets out of the way. It is the page **What needs you**
(`/attention`), its entry in the menu, and the first lines of the
Overview's **Needs attention** block.

Not a dashboard. The difference is a rule, not a style:

> **A line appears here only when a person must decide or act.** A number
> nobody can act on is information, and information belongs to the screen
> that owns it.

`23 occupied · 4 free · 2 no-shows` is a lovely sentence and nothing on
it is a decision. It stays on the plan.

## How a kind of work reaches the list

The list is made of **sources**. Each feature that owns a kind of work
gives one source (`AttentionSource`,
`lib/features/workspace/providers/attention_sources.dart`);
`lib/app/attention_wiring.dart` composes them, so the workspace imports
none of the features that own the data. A source:

- lives beside the feature that owns the data and reads the provider that
  feature's own screen reads. It never computes a second number;
- checks its feature and its permissions first, and does not call its read
  when either is missing;
- gives one line per kind of work (a count, the oldest wait, a route), or
  one line per event for a decision on an event;
- opens a registered route whose guard accepts the same feature and
  permissions, so a line never leads to a redirect;
- reads the condition, not the notice that told of it: the line stays
  while the condition lasts, whether the notice was read or not.

A source that fails never blanks the list and never reads as "nothing":
the other lines show, and one row names the part that could not be read,
with a retry. "Nothing needs you" is said only when every source answered.

The same person or document is said once: a join request (its event and
the count of people asking to join), a declared payment (its event and the
invoicing "Confirm payments" count).

`test/lint/attention_inventory_test.dart` keeps the inventory below
complete: every registered source has a row, every row marked in has a
source, every row left out says why, every event type is classified (a
decision, a condition a source reads, or a notice only), and every entry
of the invoicing "To do" has a sentence.

## The kinds, in the order they rank

By **what the delay costs**, never by recency. The order of the enum
`AttentionKind` is this ranking.

1. **Money that leaves** — an expense to accept, a purchase to approve, a
   supplier e-invoice, a refund to pay out, a reversal to look at. Somebody
   waits for the money, and a bill left lying costs more later.
2. **Money that comes in** — a payment awaiting confirmation, a service to
   charge, a reminder to share, a bank movement to match, a settlement
   report, a class place nobody paid for. Delay costs the business cash, or
   a member an unfair reminder.
3. **A person waiting** — a join request, a decision on a person's
   request, a personal data request, a link another business asked for.
   Somebody is blocked on an answer.
4. **Work that waits** — goods to reorder, a stock count to approve, a
   cycle count due, a transfer to receive. Nobody is blocked yet, but the
   stock drifts from the truth while it waits.
5. **A month that closes** — members to invoice, the paperwork of the
   invoicing "To do", the transport papers of goods invoiced without VAT,
   VAT returns to file, documents the accounting refused. Costs nothing today and everything on the
   last day.
6. **The installation** — kept for the server's own state. No source gives
   it today (see I1 below).
7. **Setup not doing what it says** — a required setup step, a feature
   held back by a prerequisite, the document language to confirm, an
   accounting connection to sign in to again.
8. **Yours** — the person's own work in this business: a class place
   offered to them, a booking of theirs whose answer was lost, their
   documents of this business still to pay, message requests to answer,
   their assistant access ending soon. Last, because the business waits
   on none of it. A plain member, who owes the business's work nothing,
   sees only this section; an administrator sees it after the rest.

Inside a kind: a line past its due day first, then by due day, then the
oldest wait. A line whose age is not known prints no "waiting since" and
comes after the lines whose age is known. A row saying a part could not be
read stands above everything.

## The inventory

### In: the registered sources

| Row | Source | Line | Kind | Feature | Permissions | Opens |
|---|---|---|---|---|---|---|
| decisions, P4 | `events` | The question of the request: *Has Chiara Bernard paid €60.00?* (one per pending event; a late check-in is one of them) | money, money in or person | — | the validation policy's | `/events` |
| admit | `members` | Admit n people asking to join | person | — | `manageMembers` | the person, or `/members` |
| heldBack | `features` | n switched-on features wait for … | setup | — | `manageConfiguration` | `/features` |
| setup | `setup` | Set up: … (one per required step not ready) | setup | — | `manageConfiguration` | the step's screen |
| language | `language` | Confirm the language of the documents | setup | — | `manageConfiguration`, `workspaceSettings` | `/workspace-settings` |
| reversals | `reversals` | Look at n payments the provider reversed | money | `moneyTab` | `viewFinances` | `/money/payments` |
| M1 | `invoicing` | each entry of the invoicing "To do", credit notes apart | money in for reminders, payments to confirm and to match; money for refunds; month for the rest | `invoicing` | `issueInvoices` | `/invoices`, or the invoicing wizard |
| M2 | `purchaseApprovals` | Decide on n purchase documents | money | `purchases` | `approveExpenses` | `/money/purchases/approvals` |
| M4 | `settlementReviews` | Look at n settlement reports kept for review | money in | `onlinePayments` | `manageIntegrations` | `/payment-config` |
| M5-linked | `linkedInvoices` | Take over the invoice of a linked business, by its name; several by their number | money | `purchases` | `approveExpenses`, `viewFinances` | `/money/purchases` |
| M5 | `eInvoiceInbox` | Match or reject n supplier e-invoices | money | `einvoiceCustomerDelivery` | `approveExpenses`, `viewFinances` | `/einvoice-config` |
| M6 | `bankLines` | Match n bank movements | money in | `bankImport` | `viewFinances` | `/money/bank` |
| M7 | `vatReturns` | File n VAT returns (the owner only) | month | `vatDeclarations` | `viewFinances` | `/vat-declarations` |
| M9 | `accountingConnections` | Sign in again to n accounting connections | setup | `accountingConnectors` | `manageBilling` | `/money/accounting` |
| M13 | `cardPayments` | Record what the terminal said about a card payment without an answer for 15 minutes; one line each | money in | `counterReceipts` | `issueInvoices` (an unknown one also `viewFinances`) | `/till/receipts` |
| M14 | `tillSignatures` | Look at a sale whose signature got no answer; one line each | money in | `counterReceipts` | `issueInvoices` | `/till/receipts`, or `/till/drawer` for what the sweep left |
| M15 | `invoiceMails` | Say whether an invoice or a reminder arrived; one line each | money in | `invoicing` | `issueInvoices` | the invoice |
| M16 | `orderMails` | Say whether a purchase order arrived; one line each | money | `purchaseOrders` | `managePurchases` | the order |
| M17 | `accountingTransfers` | Deliver n documents again that the accounting refused | month | `accountingConnectors` | `manageBilling`, `viewFinances` | `/money/accounting` |
| P6 | `classNotices` | Tell n people of a class what a notice did not; one line for each class, until it begins | person | `sessions` | `viewRoster` | the roster of the class |
| I5 | `refusedStatuses` | Ask the operator of a joined server that refused a message, then send it again or record that it was settled with them; one line for each server (operators of this server only) | instance | — | — | `/installation/diagnostics?tab=businesses` |
| M19 | `customerKinds` | Say of n customers whether they buy as a consumer or as a professional (a French business whose legal identity states no kind for all) | month | `invoicing` | `manageBillingCustomers`, `issueInvoices` | `/money/customers` |
| M11 | `openClassPlaces` | n class or course places open, with their sum (one line per currency) | money in | `sessions` | `manageBilling`, `viewRoster` | the roster of the class that waits longest |
| S1 | `stockLow` | Order n items at their reorder point | work | `stockReorder` | `managePurchases` | `/stock/reorder` |
| S2 | `stockCounts` | Approve or reject n stock counts | work | `stockCounts` | `approveStockAdjustments` | `/stock/counts` |
| S3 | `stockCountTasks` | Make n cycle counts that are due | work | `stockCycleCounts` | `countStock` | the task, or `/stock/cycle-counts` |
| S4 | `stockTransfers` | Receive n transfers on their way | work | `stockManagement` | `manageStock` | `/stock/transfers` |
| P1 | `rightsRequests` | Answer n personal data requests | person | `memberDataExport` | `managePrivacy`, `manageMembers` | `/members/privacy` |
| P3 | `linkRequests` | Confirm or refuse n links other businesses asked for | person | — | `manageMembers` | `/settings/customer-links` |
| P3 | `supplierLinkLimits` | Confirm or set up to where changes of the orders with a linked supplier are taken over by themselves, since the limit came; one line per link, gone once confirmed or set | configuration | `interWorkspaceOrders` | `managePurchases` | the supplier |
| P3 | `customerLinkLimits` | The same for a linked customer | configuration | `interWorkspaceOrders` | `issueInvoices` | the customer |
| P3 | `whatsappLeavers` | Take one person out of a WhatsApp group no longer meant for them; done with one tap on the line | person | `whatsappIntegration` | `workspaceSettings` | `/workspace-settings` |
| P3 | `otherServers` | Agree to a connection with a supplier on another server, or look at a message that did not arrive or at an order the two sides may not agree about; one line each, leading to the supplier or the purchase order | person | `businessesOnOtherServers` | `managePurchases` | `/money/suppliers/:id` |
| P3 | `otherServerCustomers` | The same connection for a customer on another server, leading to the customer | person | `businessesOnOtherServers` | `manageBillingCustomers` | `/money/customers` |
| P3 | `otherServerOrders` | Confirm or decline an order a customer on another server sent, or look at one the two sides may not agree about; one line each, leading to the sales order | person | `businessesOnOtherServers` | `issueInvoices` | `/money/orders/:id` |
| I3 | `assistantAccess` | Your assistant access ends soon | yours | `mcpAccess` | — | `/assistants/connect` |
| Y1 | `placeOffers` | Take n class places offered to you (due when the first offer ends; the classes page's own bookings, offers still open) | yours | `sessions` | `makeReservations` | `/sessions/book` |
| Y2 | `lostBookings` | Check n bookings of yours still without an answer (this device's) | yours | `placeBooking` | `makeReservations` | `/reserve`, whose banner opens the recovery sheet |
| Y3 | `myDocuments` | Pay n documents of yours (Me's documents to pay, this business only; due on the first due day) | yours | — | — | My finances for this business |
| Y4 | `messageRequests` | Accept or ignore n message requests | yours | — | — | Me › Messages |

The person's own pages (Y3, Y4) are named at the address the personal
shell keeps them at while it is on, and at their former address while it is
off, so their tap never passes through a redirect either. Y3 and Y4 ask no
permission: every member keeps their own documents and answers their own
message requests, as Me shows them whatever the role. The recovery of a
lost booking (Y2) is a sheet with no address, so its line opens the booking
page whose banner offers it.

### Out, with the reason

| Row | Why it is not on the list |
|---|---|
| M3 bills to pay, bills held for a variance | The To pay sheet is not a registered route, and paying and releasing a held bill need two permissions that pair with different guards. |
| M7 a submission left unconfirmed | Read only by the submit sheet of one return; no route shows that count. |
| M8 late deposits | Shown only inside the Payments to match dialog: no route, and settling one depends on the billing-manager check, not a permission. |
| M10 till sales refused or not sent | Read per till session on this device: no read for the whole business and no route. |
| P2 inquiries without an answer | The inquiries page needs its business as an argument (its address alone lands on Me), it is shown by role and no permission, and it counts unread messages, not inquiries without an answer. |
| I1 the server's schema behind the app | While the schema is behind, the schema gate sends every route but the Server screen to the update page, so What needs you never shows. |
| I2 assistant access requests | The review belongs to the database administrator, a role of the installation: no workspace permission or route guard stands for it, and knowing it would cost every person a server read. |
| Unread messages | Reading is not deciding, and Messages has its badge. |
| What I asked for and wait on | Nobody owes me an act I can take. |
| Reminders in automatic mode, figures, occupancy | Nobody owes an act; the sweep sends the reminders. |
| What a route gate already stops | Consent, an app below the server's floor, a pending membership: the gate is the answer. |
| Doctor findings | They need a Management API token and have no provider. |
| An assistant action to confirm | It is a sheet at the moment it happens. |
| Optional readiness sections, items without a price or a place | Quality of setup, read on its own screen. |
| Template updates | An offer, not a request; it waits. |

No client read exists today for: guest visits waiting for a host,
e-invoices that failed or whose outcome is unknown, class attendance left
open, an unpublished draft week of the timetable, invitations not
accepted, mentions, a kiosk offline, tax return deadlines, accounting
periods to close, memberships about to end.

## The page

- **The summary** above the list: how many lines of work wait ("3 things
  wait for you"). A part that could not be read is said on its own line
  under it ("1 part could not be read, so something may be missing"), and
  its retry rows follow, above every heading: a count that misses a part
  is never read as everything.
- **A heading per kind** that has a line, with its number of lines
  ("Money that leaves · 2"), in the order above. A screen reader hears the
  kind and "2 lines".
- **The lines** under their kind. Each says, in this order: the kind (for
  a screen reader, from the line's icon), the decision as a sentence with
  its count (*Admit 2 people asking to join*) or, for a request, as the
  question to answer (*Has Chiara Bernard paid €60.00?*), then who, how much
  and which day where the sentence does not say it already, and *Waiting
  since …* when its age is known. A request that does not carry the amount
  or the service its question names reads *Decide: Payment*. The line IS the button: one tap opens the screen where the
  decision is made, with no detail page in between. A row of a part not
  read reads that part again in place.
- The same headed list at every width, in a reading column at the desk:
  a heading of a kind has no place among a table's rows.

## The menu entry and the Overview

- The menu entry **What needs you** carries the number of lines of work,
  the number the page's summary says (a part that could not be read is not
  counted). The count is its own source and does not keep the list live:
  the list follows the open business, so a list kept on every page would
  read every source again at each change of the business (a setting saved,
  a member's role) wherever the person is. Measured on the desk walk, the
  availability page's keyboard walk, whose keys each save the business,
  slowed with every key until the test guard stopped it. Instead the count
  reads the list once for each business and lets it go, takes each new
  answer of the list while the Overview or the page keeps it live, and
  reads once more when a realtime change invalidates the list (a decision,
  a posting, an invoice, a payment) or when the features or permissions
  change. Between those it keeps its last value, so a save on another page
  reads no source. A cold start reads no more than one that opens the
  Overview.
- The Overview's **Needs attention** shows the first five lines and
  **All (n)**, which opens the page. Without the decision surface there is
  no page, so there is no **All (n)**; the five lines still show.

## What it never does

* **Never a count without its names.** The count is the summary above the
  list, never the list.
* **Never a count on an empty surface.** When nothing needs a person the
  page says so in one sentence.
* **Never an item the person may not act on.** Every source checks its
  feature and permissions; a line never leads to a redirect.
* **Never a second source of truth.** Every line is a view over a provider
  a feature's screen already reads; the surface composes and ranks.
* **Never a notification.** This is a place a person looks, not a thing
  that interrupts them. Pushes stay where they are (#1035).

## Where it lives

`WorkspaceFeature.decisionSurface` switches the page and its menu entry
(Platform, off by default). The entry sits after Classes, or first among
the destinations without them. *App open → decision made* stays at
**≤ 2 taps** (`test/ux/tap_budget_test.dart`).

## Open question for the product

Does this **replace** the alerts face behind the bell, or sit beside it?
Replacing it is the honest answer — two places that rank the same
requests will disagree the week somebody adds a row to one of them —
but it changes a surface members already use, so it is a decision to
take deliberately rather than by implication. It still sits beside it.
