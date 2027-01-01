<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# The business invariants, and where each one is executed

#1248 asked for the invariants to be written down and executed rather
than believed. This is the list, and every row says which file runs it.
A row without a test file is a claim; this document exists so that is
visible rather than implicit.

A rule that spans data, time, authority, concurrency and a third party
at once does not fit a row. It gets a contract page in `contracts/`
(ADR 0048) — the same discipline, with the states and transitions
written out and each proposed rule naming its issue.

| invariant | enforced by | executed by |
|---|---|---|
| an unreadable place or booking answers as unknown; booking events follow the booking's visibility | place visibility helpers, booking event policy and server readers (0809) | `463_place_visibility_contract.sql`, `460_definer_place_readers.sql` |
| a customer quote's sent revision never changes, an acceptance is what the issuer recorded, expiry stops a late acceptance only, and one quote makes at most one initial invoice whatever the request id; a quote touches no invoice, ledger entry or number | `customer_quote_frozen` triggers, `record_customer_quote_decision_v1`, `customer_quote_conversions` PRIMARY KEY (quote_id), `convert_customer_quote_v1` (0828, #4166) | `476_customer_quotes.sql` |
| a service engagement is one aggregate per canonical source line (an invoice that billed a quote resolves to the quote's), its steps are append-only at a monotonically increasing revision (a stale expected revision is refused, one request is one step, a changed payload under it is refused), it is only ever ordered, started, done or cancelled with a reason, and it touches no invoice, receivable, payment, ledger entry or stock movement | `service_fulfilments` UNIQUE (workspace_id, source_kind, source_id, source_line_id), `service_fulfilment_frozen` triggers, `open_service_fulfilment_v1`, `transition_service_fulfilment_v1` (0852, #4178) | `494_service_fulfilment.sql` |
| a billing customer (`members.status = 'customer'`, no login) is invisible to coworkers and holds no booking of a place, desk or office, no badge, role, plan or door. The one exception: the business books them into a class or an appointment, and does there for them what the desk does for a client, when their record is kept, not archived, and names a person; only whoever books for anyone, and a teacher whose own client they are, finds them, by name and nothing more, and the right to see the directory does not. The billing identity is the seller's own record, edited by named fields with a revision check. One road leads out: whoever manages the customers and the members makes a member of a customer who is neither archived nor met once only. It stays the same record, with its number, invoices, open rentals and orders, and gets no login, role or plan by that. An access to the invoices given before stays or ends as whoever does it says; it shows invoices and payments, never what the member used. The billing record stays with its addresses, group, item codes and sales policies; as long as it is there, invoices print it and it is read and saved as a customer's is | `members_select`, the no-login check, `members_customer_frozen`, the `customer_subject_refused` triggers, `billing_party_save_v1` (0821, #4164), `session_bookable`, `session_person_name` (1406), `billing_customer_becomes_member_v1`, `customer_record_kept` (1410) | `474_billing_customers.sql`, `1406_customer_at_the_desk.sql`, `1410_customer_becomes_member.sql`, `1410_member_buys_online.sql`, `475_definer_member_readers.sql` (every definer reader of members is placed or reasoned) |
| a seat cannot hold two overlapping reservations | `exclude using gist` on `reservations` (0005) | `23_domain_invariants.sql` |
| a check-in is your own booking, inside its window | `check_in_reservation` | `23_domain_invariants.sql` |
| a booking replayed with the same client request id books once | `create_reservation_once` (0214) | `24_booking_idempotency.sql`; the production adapter and recovery over signed HTTP against the replayed database (`test/topology/booking_http_test.dart`, #4159: a lost answer is unknown, then recovers the one reservation) |
| an issued invoice cannot be edited or deleted | trigger `invoices_no_mutation` (0060, revised 0061) | `20_money_invariants.sql` |
| an invoice has the day of the business that issued it, and was cancelled on a day of that business: the moment is kept, and every paper, e-invoice, export and list names the day it has where the business is, on a device in any zone. A period holds an invoice by that day, never by comparing the moment with the first of a month. The audit trail writes the payments, refunds and files handed out beside the invoice on that one clock, and a person's own list of documents names the day beside the moment. A business whose zone the server does not answer has no invoices to read, rather than invoices of another day. Another business opened without a restart is read on its own calendar, and a new paper has the present day of the open business, a test business's chosen date included. The original of an invoice that was sent stays as it was sent | `Invoice.fromRow` takes the clock of the business and has no other; `onBusinessClock`; `Invoice.issuedWithin` and `issuedOn` where a day is asked for; `buildAuditEvents` takes the zone of the business; no `.toLocal()` in the packages that hold an invoice or write a document | `test/features/money/invoice_day_test.dart`, `invoice_day_periods_test.dart`, `invoice_day_trail_test.dart` and `paper_now_test.dart` there, `test/lint/format_seam_test.dart` |
| a payment webhook delivered twice creates money once | `settle_online_payment`, `for update` + status guard (0205) | `20_money_invariants.sql`, `22_reconciliation.sql` |
| a webhook whose amount disagrees with the intent is refused | `settle_online_payment` (0205, #1138) | `22_reconciliation.sql` |
| a captured payment names the one credit it posted, and one credit settles one payment | `payment_intents.ledger_entry_id` + partial unique index + `payment_intents_ledger_matches` (0240, #1452) | `40_payment_ledger_association.sql` |
| workspace A never reads workspace B | 83 RLS policies | `10_tenancy_isolation.sql`, `11_tenancy_matrix.sql` |
| a financial row never points into another workspace (ledger, invoices, matches, payments, credits, reminders, transmissions, quota extensions, usage) | 22 composite foreign keys `(workspace_id, ref) → parent (workspace_id, id)` (0242, #1453), and 18 more on reservations, events, notes, badges, invitations, conversations, access log, negotiations, expenses, managed identities and booking requests (0243); `reconcile_workspace()` (0213) stays as defence in depth | `42_tenant_reference_integrity.sql`, `44_tenant_reference_people.sql`, `22_reconciliation.sql` |
| an unconfirmed delegated action cannot take effect: nothing moves until the configured quorum, a rejection moves nothing, a replayed decision applies nothing twice | `respond_to_event` quorum and status guard (0149), the `0181` apply trigger, no write policy on `events`/`event_decisions` | `43_event_validation_rules.sql` |
| a payment awaiting or refused validation posts no ledger credit | `respond_to_event` posts the credit only on confirmation | `43_event_validation_rules.sql` |
| nobody validates their own event; the owner alone may, where a rule says so, or where the rule asks for one person and no other active member with a login can decide: that decision is recorded once as taken alone, a rule for two people is never fulfilled by one, and an assistant never decides its person's own request | `respond_to_event` eligibility check (0086), `owner_may_self_validate` (0149), the reservation-deletion owner switch (0119, narrowed by 0121), `request_decided_alone` and `record_sole_decision` (1301) | `43_event_validation_rules.sql`, `957_decide_own_bill.sql`, `961_own_requests.sql` |
| a request is taken back only by whoever asked and only while it is undecided; a yes given after it is refused | `withdraw_event_v1` (1301), under the row lock `respond_to_event` takes | `961_own_requests.sql` |
| a place rented out is changed and ended by the business: whoever rents it and holds neither the bookings nor the billing does not cancel it, alone or in a series, and changes none of its times; nobody makes it a repeat; a deletion the renter asks for is decided by the business. It uses no half day, no pass and no open booking of a member, and its rent is on one invoice, its own or the member's month | `rental_kept_from_caller` in the commands (DKK46), `reservation_counts_for_usage`, `rental_charge_lines` | `1408_rent_to_members.sql`, `970_rental_charge_invoice.sql` |
| a payment somebody else recorded is confirmed by its member's own yes and the quorum, to which that yes counts; a subject without a login, as every billing customer is, gives none, and the business's rule decides alone; a service charge for them still waits | `respond_to_event`, the subject's say | `955_payment_subject_without_login.sql`, `865_order_advance.sql` |
| a posted ledger amount never changes | trigger `ledger_entries_no_rewrite` (0212) | `21_ledger_append_only.sql` |
| a ledger row leaves only as a provisional payment credit | same trigger | `21_ledger_append_only.sql` |
| a posted row holds against the server's own role as against a client: its site, a recorded original of an invoice, a line of a finalized receipt, the pieces and handling units a stock movement carried; a table of posted documents is not emptied in one statement while it holds a row | triggers `posted_site_kept`, `invoice_originals_no_delete`, `counter_receipt_lines_frozen`, `stock_movement_units_append_only`, `stock_movement_handling_units_append_only`, `posted_rows_no_truncate` (0977, #4492) | `21_ledger_append_only.sql`, `357_verifactu_records.sql`, `431_invoice_originals.sql`, `520_counter_receipt_producer.sql`, `543_stock_movement_units.sql`, `549_stock_handling_units.sql`; `scripts/posted_documents_check.sh` tries every write on the rows the suite posts, and what still gets through is listed with its reason |
| a closed period of the books refuses a goods movement or a payment dated inside it, at every door that takes a date (DKB08); the business's own today is never refused, and reopening the period lifts the refusal | trigger `book_period_dated_guard` on `stock_movements`, `events` (a declared payment), `ledger_entries` (the credit an approved declaration books) and `outgoing_payments` (0978, #4492) | `590_closed_period_dated_writes.sql` |
| a period of the books is closed only once its last day is before today of the business, by hand and by filing a VAT return; a return the tax authority took itself is always recorded (DKB09) | `close_book_period_v1` and trigger function `book_period_vat_close` | `1557_a_period_has_ended.sql` |
| every table with a `workspace_id` is isolated | its RLS policy | `11_tenancy_matrix.sql`, generated from the catalogue |
| no definer function is callable by `anon` | the `revoke execute` at the end of every migration | `00_schema_guarantees.sql` |
| every definer function pins its `search_path` | the `set search_path` clause | `00_schema_guarantees.sql` |
| an entry of a project is on at most one line of an invoice that stands, and on at most one supplier bill: what is on a draft or an invoice is not offered again, a line taken out of a draft is offered once more, and work invoiced anew is not billed a second time | the states of `project_entry_state`, read by `project_work_v1` under 'invoice' and 'bill' | `1398_project_invoice_selection.sql`, `1381_project_book_once.sql`; `1402_project_documents.sql` for a bill that follows a purchase order too |
| what a supplier costs never becomes a sales price: work with a cost and no price adds nothing to the sales; a bill made from an entry or linked to an order of the project adds to the cost alone, once | `project_overview`, which sums prices and costs apart | `1391_project_overview.sql`, `1402_project_documents.sql` |
| a supplier's credit note for the price alone moves no goods: its line names the goods it corrects and an amount, its quantity is 0, and it takes at most what is left of those goods on the bill. Bill, order and delivery are compared with the pieces as billed and the price as credited | `purchase_lines.price_only` with its check, `purchase_write_lines`, `purchase_line_price_credit` in `apply_supplier_credit_note_v1`, `compareBill` in the app | `1571_credit_for_the_price.sql`, `test/features/money/price_credit_match_test.dart` |
| a price credit is in the cost of the goods once. Goods put away at the price of their order never cost what the bill charged above it, so the credit first takes that part back; only what goes below the price of the order lowers the cost, shared by the piece over all pieces of the item in the order, those on hand (the value of the stock) and those sold or used (the cost of what was sold). The VAT that cannot be deducted follows apart. A cost typed at the delivery stays, and a month that is closed keeps its value | `stock_price_credits`, `stock_lot_price_change` and `stock_lot_vat`, which `stock_order_vat_follow` writes as changes of a lot; `purchase_credit_goods_json` says which part went where | `1571_credit_for_the_price.sql`, `test/core/demo/demo_price_credit_test.dart` |
| an applied credit note of a supplier that is taken back leaves every total as it was before it: what the bill owes, its hold, the cost of the goods, the books and the VAT. It stays readable as withdrawn. It is refused while a part of it is used or its month is closed | `take_back_supplier_credit_note_v1` | `1571_credit_for_the_price.sql`, `test/core/demo/demo_price_credit_test.dart` |
| a piece of goods is credited, delivered or left to deliver once: a credit note takes what came back first, then what never left, and only then brings back what the customer has; what it credited before it left is not delivered any more | `invoice_line_goods`, `goods_credited_ahead`, `goods_again_credit`, `deliver_goods_v1` | `1589_credited_before_delivered.sql`, `scripts/made_up_days_check.sh`, `test/core/demo/demo_credit_note_goods_test.dart` |
| time of a member that waits for a decision, or was returned, is in no total, no list of the project, no choice for an invoice and no report made from the entries | `project_entries.review`, which `project_work_v1`, `project_overview` and the reads of the app leave out | `1407_project_member_time.sql`, `1407_project_time_decision.sql`, `test/features/projects/project_waiting_time_test.dart`; `1443_project_metrics.sql` for the hours over all projects; the margin takes no cost from the time of a member |
| who may not see an amount of a project gets no key for it, never a zero; the margin over all projects is refused | `project_overview`, `project_work_v1`, `project_documents`, `kpi_project_margin` | `1391_project_header.sql`, `1391_project_overview.sql`, `1398_project_invoice_selection.sql`, `1402_project_documents.sql`, `1443_project_metrics.sql` |
| a write of money, stock, places or entitlements sent twice has one effect: every function that may be called stands with its proof in `test/lint/twice_has_one_effect.txt`; those marked `none` have no proof yet, and their number only goes down | a request id answered again, a lock, a unique key or the state, named for each function | `twice_has_one_effect_test.dart` (the list is whole), `1010_a_write_sent_twice.sql`, `688_twice_is_once.sql`, `1570_money_twice.sql`, `scripts/money_twice_race.sh` for two at once, and the test named beside each entry |
| a request to the project book sent twice has one effect; the same id with other content is refused (DKG30) | the request ids of `project_work_v1` and `project_member_time` | `1381_project_book_once.sql`, `1398_project_invoice_selection.sql`, `1407_project_member_time.sql`, `test/features/projects/project_replay_test.dart` |
| an app of the last release gets the answers of the project book it had, and its save erases nothing it does not know | `project_work_v1` changes a later fact only where its key is sent | `1391_project_header.sql`, `1398_project_invoice_selection.sql`, `1402_project_documents.sql`, `1445_building_abroad.sql` |

## Invoice immutability is a state machine, not a wall

`invoices_immutable()` raises unconditionally at the end, and three
branches return before it. Written out, the permitted transitions are:

```
issued ──── voided_at: null → now()          (+ voided_by_name) ──▶ voided
   │        every other column unchanged
   │
   ├─────── settled_by_invoice_id: null → id ──▶ settled by another invoice
   │        every other column unchanged
   │
   └─────── settled_by_invoice_id: id → null ──▶ that settlement undone
            every other column unchanged
```

Everything else — a total, a line, a name, a date, a DELETE — raises
*"invoices are immutable"*. The comparison ignores the six system
columns (#992), so a touch trigger moving `modified_datetime` is not a
mutation.

The set has been revised at least three times (`0060`, `0061`, and
"immutability v3 / two more transitions" at
`0144_money_validation_parity.sql:107`). It is written here so the fourth
revision is a diff against a stated set rather than a new branch in a
trigger nobody reads.

## Signatures issued before 0152 are permanently unverifiable

`verify_invoice_signature` (0174) recomputes the SHA-256 over the
document's own fields and compares. When it disagrees it returns
**`unverifiable`** rather than `altered` if `signature_algo` is null —
and that is honest rather than lenient.

Migrations up to 0152 rewrote signed columns of rows that had already
been signed: the signature covers `parties`, `vat_totals` and `details`,
and those were backfilled. The stored hash therefore cannot match, and no
amount of recomputation will tell you whether the difference was the
backfill or somebody's edit.

So: **every invoice issued on the pilot before 2026-09-04 returns
`unverifiable`, permanently.** That is not a bug to fix — recomputing the
signatures would destroy the only evidence that they were ever different
— and an auditor will ask. `signature_algo` has been stamped since 0152,
so every invoice issued after it answers `verified` or `altered`.

## What the populated upgrade proves, and what it cannot (#1338)

The replay from empty proves the migrations run; the restore drill
proves a current backup comes back whole. Neither said what the next
migrations do to an instance that already holds an archive — which is
how the paragraph above came to be written. Since #1338 the database job
installs a **supported populated baseline** (0226, the first schema that
writes its own marker), seeds `supabase/restore/archive_seed.sql` on it,
runs every later migration over it, and compares
(`scripts/populated_upgrade_check.sh`).

**Proven, on every run:**

- every signed field, stored hash, algorithm stamp, posting and payment
  relation of the archive is byte-equal before and after the upgrade;
- an invoice signed the modern way (`signature_algo` 7) reads `verified`
  after the upgrade, and a synthetic alteration behind the guard reads
  `altered`;
- a legacy invoice with no algorithm stamp reads `unverifiable` before
  AND after — no migration recomputed its hash to make it look better;
- the permitted transitions (void, settle) still work on the upgraded
  schema, and an edit or a delete still raises *"invoices are immutable"*;
- the 0240 association backfill associates a captured intent only when
  exactly one credit matches it and that credit matches nothing else; the
  ambiguous pair stays unassociated and `reconcile_workspace` names both;
- the comparison can fail: `supabase/restore/destructive_control.sql`
  "repairs" the legacy hash through the same apply path, and the check
  passes only when the snapshot diff names that invoice.

**Historical, and stays so:** the pilot's pre-0152 invoices. The check
prevents a recurrence; it cannot reconstruct evidence the backfills
already replaced, and it does not claim those invoices are anything but
`unverifiable`.

**Still unproved:** baselines other than 0226 (the baseline is a
parameter of the script, not a second script — add one when a supported
instance stands on another version), storage objects (a document's PDF
is not in the database), and an upgrade interrupted mid-way through the
populated schema (the lifecycle check proves the resume on an empty one).

## Event validation: what `43` proves, and what it does not

`43_event_validation_rules.sql` drives the real RPCs as `authenticated`
with seven distinct people (owner, acting admin, independent admin, the
member a change concerns, the member a payment credits, a member without
rights, the owner of another workspace) and asserts beforehand what each
of them actually holds. Its last section rewrites `respond_to_event`
inside the rolled-back transaction twice: once without the eligibility
refusal, once with the quorum forced to one. The admin then approves
their own request, and a single confirmation posts a credit. The earlier
refusals therefore come from those two lines and not from the fixture.

Executed there:

- a delegated membership change (`request_member_status_change`, applied
  by the `0181` trigger) and a recorded payment (`record_payment`, credit
  posted by `respond_to_event`) under rules requiring two accepts;
- refusal of the actor, the member concerned, a member without rights and
  a caller from another workspace; one validator cannot count twice; a
  settled event refuses every later decision;
- writing `events.status` or an `event_decisions` row directly as
  `authenticated` changes nothing;
- `owner_may_self_validate`: refused by default, allowed for the owner
  when set, still refused for an admin;
- the reservation-deletion owner switch settles the owner's own deletion
  as a system decision and leaves an admin's pending.

Still not executed in SQL, so not claimed:

- the expiry sweep (`sweep_pending_events`), `sequential` staging, and the
  `listed` and `members` validator scopes;
- the other apply paths: the remaining `0181` types, the expense,
  negotiation, usage, stock and payment-terms triggers, and the money RPCs
  that write their own event (`match_invoice`, `settle_credit_invoice`,
  `settle_invoices`, `distribute_expense`). They share the eligibility and
  quorum code proved here, but their effects are not asserted one by one;
- the reservation-deletion admin switch (`auto_validate_admin`) set on
  its own.
| a business's receivables are one partition per currency (still to collect, declared, received and not yet matched, awaiting approval); a refund due to customers stays apart and is never netted; a draft, a quote, a voided or replaced invoice is no receivable; the summary and its detail read one definition and never add across currencies (#4167) | `business_receivable_rows`, `business_receivables_summary_v1` and `_page_v1` (0830), read-only | `481_business_receivables_reads.sql`, `test/features/money/my_businesses_test.dart`, `test/core/demo/demo_me_businesses_journey_test.dart` |
| what a business invoiced in a month is one amount in every reader: an invoice counts in its billing month, else in the month it was issued on the clock of the business; a credit note counts in the month it was issued, taken off; a voided invoice, its credit note and a settlement never count | `invoice_month` and `invoiced_in` (1575), read by `kpi_finance_summary`, `kpi_sales_lines`, `kpi_sales_quality`, `kpi_customer_quality`, `kpi_costs_summary`, `kpi_project_margin`, `workspace_status`, and through the first by `organisation_overview_v1`; `invoiced_months.dart` for the pages and the Demo; an answer that keeps what was invoiced and what was credited apart is shown as `invoicedLessCreditsMinor` / `invoicedLessCreditsCents` | `1575_invoiced_is_one_amount.sql`, `test/lint/invoiced_month_sql_test.dart`, `test/core/demo/demo_invoiced_agrees_test.dart` |
| what a business has to pay is read in two directions, suppliers and members it owes an expense back, each with its own outcome; held is a subset of what remains, never an addition; a denied or failed read says so and is never a zero (#4167) | `supplier_balances_v1` (0653), `member_reimbursements_summary_v1` (0831), `business_payables_page_v1` (0832), read-only | `339_supplier_balance_reads.sql`, `482_member_reimbursements_reads.sql`, `484_business_payables_page.sql`, `test/features/money/my_businesses_test.dart` |
| the business reads of Me need the finance (or purchases) right of THAT business, refuse an assistant's delegated session, and are native only: no MCP operation carries them; a source keeps its installation and workspace, so equal local ids never collide and a customer's link to a business grants no figure of it (#4167) | the same functions: `has_permission`, `mcp_is_delegated()`, `feature_effective` | the other-business, member, billed-customer and assistant cases of `481`, `482`, `484`; the identity cases of `test/features/money/my_businesses_test.dart` |
| the service of Me holds no rule about who may see or do something: it checks the shape of a question, hands the person's own session to the database, and the database decides; each read of a request is answered for itself, one that could not be read is said and is never an empty list; a write with a key is done once | `supabase/functions/me-api` (`handler.ts`, `own.ts`), `contracts/me/operations.txt` | `supabase/functions/me-api/handler_test.ts`, `test/tool/me_contract_test.dart`, `1590_me_asks_one_service.sql` |
| a booked place or class of a person is in their calendar and in their list or in neither, also as a guest and after leaving; the server alone says when a check-in opens | `me_own_members`, `me_class_members`, `reservation_check_in_opens_at` (1590) | `1590_me_asks_one_service.sql` |
