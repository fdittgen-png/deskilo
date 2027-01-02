# The counter receipt: the server contract (#4184, #4185)

Commands are RPCs of the `public` schema, called as the signed-in person (`authenticated`). Every write takes a **request id** (a UUID the client keeps for the retry of one intent): the same id with the same content answers the first result (`"replayed": true`), the same id with other content is refused. Amounts are **minor units**: strings inside `totals` and `commercial.amounts`, integers in `amount_cents` and in the tender fields.

## 1. `counter_receipt_draft_v1(p_workspace_id, p_request_id, p_receipt_id, p_expected_revision, p_body)`

`p_receipt_id` null makes a draft; set (with `p_expected_revision`) it replaces the lines of an open draft (a moved revision is refused, DKL10). Replacing the lines under a card authorization is allowed only for a total that still covers the card tenders (else DKL06 `tender_sum`); an accepted card tender is then flagged `reconciliation: "needed"` and the sale waits for `counter_tender_reconcile_v1`.

`p_body`:

| field | type | meaning |
|---|---|---|
| `currency` | text, optional | must be the business's own currency (DKL02 `currency` otherwise); default the business's |
| `price_basis` | `gross` (default) or `net` | how every `unit_price` is read |
| `financial_subject_id` | uuid, optional | a `members.id` of this business; absent = a sale with no customer (never creates an account, a member or a subscription) |
| `source_kind`, `source_ref` | text, optional | the sale's natural identity (`source_ref` up to 200 chars); a finalized sale per (`source_kind`, `source_ref`) exists once |
| `lines[]` | 1 to 200 objects | below |

A line:

| field | type | meaning |
|---|---|---|
| `item_id` | uuid, optional for a service line, required for a goods line | an active item of the business |
| `variant_id` | uuid, optional | for an item with variants |
| `description` | text ≤ 300 | default the item's name; required without an item |
| `quantity` | decimal **string** `^[0-9]{1,12}(\.[0-9]{1,6})?$`, > 0 | exact, never a float |
| `unit_price` | decimal string in **major** units, read on `price_basis` | default the item's price (gross basis only) |
| `base_quantity` | decimal string, default `"1"` | the price is per this quantity |
| `unit` | `{code, label ≤ 20, un_ece_code}` | default the item's inventory unit |
| `supply` | `general`, `property` or `goods` | a stockable item is `goods` and only goods (any other value: DKL02 `line_<n>_supply`); other items default `general` |
| `vat_rate_id` | uuid, optional | default the item's rate, else the business's default rate |
| `line_id` | uuid, optional | the server makes one when absent |
| `from_location_id`, `lot_id` | uuid, optional (goods) | where the goods leave from (default the place `MAIN`) and the lot to name |

**In this slice:** no line discount, no age confirmation, no weighed quantity (a weighed quantity is an ordinary decimal `quantity` with a unit), no deposit. They are not fields yet; a line with an unknown key keeps it in `input` and the server ignores it.

Answer (draft): `{receipt_id, revision, state: "draft", currency, price_basis, totals: {net_minor, tax_minor, gross_minor, currency}, lines: [<frozen line>], issue_receipt: "supported" | "unavailable" | "adapter_missing" | "no_row", replayed}`.

A frozen line (the `commercial` v1 shape of the standalone invoice's lines): `{kind: "service"|"goods", label, quantity: 1, amount_cents (gross, integer), vat_percent, vat_category, supply, commercial: {version: 1, line_id, quantity, unit: {code, un_ece_code, label}, unit_price: {amount, currency, basis, base_quantity}, supply, tax_facts: {tax_point, category, vat_percent}, amounts: {currency, net_minor, tax_minor, gross_minor, rule: "half_up_per_line"}}}`. Rounding is half-up once per line, exact in 0, 2 and 3 decimal currencies; the receipt totals are the sums of the lines.

## 2. Tenders and finalize

`counter_receipt_finalize_v1(p_workspace_id, p_request_id, p_receipt_id, p_expected_revision, p_tenders)`; `p_tenders[]` entries:

- `{ "kind": "cash" | "meal_voucher" | "other", "amount_minor": <integer > 0>, "cash_given_minor": <integer ≥ amount_minor, cash only, optional> }`: recorded accepted at once. The amounts of all tenders must add up to the total **exactly**. A cash tender may carry the cash handed over (#4971, 1156): the server keeps it and the change (`cash_given_minor − amount_minor`) on the tender, the drawer counts `amount_minor` only, and less than the amount is refused (DKL06 `cash_given`). The online till sends what the cashier typed; the receipt prints both. A `meal_voucher` is taken only while `counter.meal_vouchers` is on, or where a card already paid a part of the sale; it has no change, so it is never more than the total.
- `{ "tender_id": "<uuid>" }`: a card tender already **accepted** on this receipt (below). An accepted card tender not named still counts toward the total.

Card: `counter_tender_request_v1(ws, request id, receipt id, 'card', amount_minor)` on an open draft answers `{tender_id, part, state: "requested", provider_key, amount_minor, replayed}`; then `counter_tender_resolve_v1(ws, request id, tender_id, outcome, provider_ref)` with `outcome` `accepted`, `refused` or `unknown` answers `{tender_id, state, reconciliation, replayed}` (`reconciliation: "needed"` when it was accepted after the draft moved). While a tender of the sale is `unknown`, no new request is made (DKL11); an unknown one is settled by someone who may see the finances. `counter_tender_reconcile_v1(ws, request id, tender_id)` marks a `needed` reconciliation done (needs the right to see the finances). A refused tender is not paid. The finalize refuses while one is requested or unknown (DKL06 `tender_open`).

Answer (finalize): `{receipt_id, number, currency, totals, tenders: <count accepted>, replayed}`. The number is drawn once, from the `receipt` journal, only after every check passed. Goods lines move their goods in the same transaction (reason `sale`, linked to the receipt); a line that cannot leave refuses the whole sale, number included (the stock refusals DKG03 and friends).

Corrections and money back, each its own command: `counter_receipt_correct_v1(ws, request id, original receipt id, {reason, lines: [{corrects_line_id, quantity}]})` makes a NEW finalized receipt (`kind: "correction"`) citing the original, answer `{receipt_id, number, corrects, currency, totals, replayed}`; `counter_refund_v1(ws, request id, correction id, [{kind: "cash"|"meal_voucher"|"other", amount_minor}])` answers `{correction_id, refunded_minor, left_minor, replayed}`; `counter_goods_return_v1(ws, request id, correction id, [{corrects_line_id (a line of the correction), quantity, to_location_id?}])` takes goods back, answer `{correction_id, movements, replayed}`. It is a customer return of the sale's own movements (#4492): the goods go back into the lot they left, at its cost, no more than the line credits and no more than is still at the customer, whoever brought the rest back (the stock door's `stock_return_v1` reads the same record, `stock_reversals`). What came back already is read with `counter_goods_taken_back_v1(ws, [correction ids])`: `[{line_id, quantity}]` in the unit of the line, by the sums the return is refused by (#5918); somebody who reads the receipts and not the stock is told nothing. A correction refunds nothing and moves no goods; a refund and a return are never made by it.

## 3. Refusals (SQLSTATE and detail)

| code | when | detail |
|---|---|---|
| DKL01 | the country operation is not supported under the declared case | JSON `{operation, country, fiscal_obligation, reason: "no_row" \| "unavailable" \| "adapter_missing"}`; nothing was numbered or taken |
| DKL02 | something the receipt needs is missing | plain text: comma list of names, `line_<n>_description`, `line_<n>_unit_price`, `line_<n>_quantity`, `line_<n>_unit`, `line_<n>_supply`, `line_<n>_vat_rate`, `line_<n>_item`, `line_<n>_line_id`, `line_<n>_amount`, or `header`, `financial_subject`, `lines`, `total_amount`, `total_not_positive` |
| DKL03 | an edit of a finalized receipt, its lines, a tender's amount or a refund | none (a server guard) |
| DKL04 | not an open draft; only a finalized sale is corrected; already issued for the source | for the source case JSON `{receipt_id, number}` of the receipt that exists |
| DKL05 | the business names a customer on every sale (`counter.customerless_sales` = refused) and none was named | none |
| DKL06 | tenders | plain text: `tenders_missing`, `tender_kind`, `tender_amount`, `tender_sum`, `tender_open`, `tender_state`, `refund_part`, `cash_given`, `meal_vouchers_off` |
| DKL07 | goods cannot be sold or taken back | plain text: `goods_off`, `from_place`, `to_place` |
| DKL08 | a correction, refund or return beyond what is left | JSON `{line?, reason: "line_unknown" \| "quantity" \| "beyond_original" \| "amount_beyond" \| "empty" \| "refund_beyond" \| "return_beyond" \| "already_back" \| "refund_voucher" \| "refund_voucher_first", left?}`: the last two over all corrections of a sale, as what a voucher paid goes back as a voucher and the rest another way |
| DKO07 | a pass cannot go to this customer; a draft is refused for `holder_left` before any money is taken | JSON `{reason}` |
| DKL09 | the versioned reader met a version it does not know | none |
| DKL10 | the draft's revision moved | none |
| DKL11 | a card authorization is unknown, already settled, or does not wait for a reconciliation | none |
| DKL18 | a payment of an invoice: nothing is due on it (#4970) | none |
| DKL19 | a payment of an invoice: the amount is more than what is due | JSON `{due_minor}` |
| DKL20 | a payment of an invoice: the invoice is not one of this business | none |
| DKL21 | a payment of an invoice: it is cancelled, or settled by another | plain text: `voided`, `settled` |
| DKL22 | a payment of an invoice: it is in another currency than the business | none |
| DKN01 | not allowed | none |
| DKG01 | counter receipts are off in this business | none |

## 4. Rights and settings

- Every command above needs an **active member** of the business with the right **`issueInvoices`** and the feature **`counterReceipts`** on; an assistant session is refused. Extra rights: **`manageStock`** for `counter_goods_return_v1`, **`recordOutgoingPayments`** for `counter_refund_v1`, **`viewFinances`** for reconciling and for settling an unknown authorization. `counter_readiness_v1` and `counter_goods_taken_back_v1` need `issueInvoices` or `viewFinances`.
- Tables are readable (select) by `issueInvoices` or `viewFinances` with the feature on; nothing is writable directly.
- Settings (workspace): `counter.fiscal_obligation` (`none` | `register_required`, default `register_required`: the owner's declaration, recorded on each receipt), `counter.document_channel` (`share` | `print` | `both`, a screen choice the server does not read), `counter.customerless_sales` (`allowed` | `refused`, read by the finalize), `counter.meal_vouchers` (true | false, default false, read by the finalize).

## 5. `counter_readiness_v1(p_workspace_id)`

`{country, fiscal_obligation, ready, operations: [{operation, outcome, registry_outcome, reason, note, specification, specification_version, effective_from, adapter, confirmed}]}` with `operation` one of `issue_receipt`, `correct_receipt`, `reconcile_tender`, `sign_fiscal`, `export_fiscal`; `outcome` is `supported` only when the registry row says supported **and** its adapter is implemented, else `unavailable` with `reason` `unavailable` or `adapter_missing`; `confirmed` is false for every row today (no tax professional has confirmed one). `ready` is true when `issue_receipt` and `reconcile_tender` are supported.

## 6. The frozen document (`counter_receipts.frozen`, read through `counter_receipt_decode`)

`{version: 1, number, currency, price_basis, issued_at, tax_point, lines[], totals, tax_breakdown: [{percent, category, gross_minor, net_minor, tax_minor}], source: {kind, ref}, financial_subject_id, operation: {country, operation, regime, specification, specification_version, effective_from, adapter, confirmed}, corrects: null | {receipt_id, number, reason}}`. `counter_receipt_decode` reads version 1 and refuses another version (DKL09).

## 7. The offline sale (#4373)

Feature **`counterOfflineCash`** (under `counterTillSessions`, off by default). A till that lost its connection keeps selling **for cash only**; the sales wait on the device and are sent when the connection returns. Nothing is accepted from the device clock alone: the server checks every rule below at sync.

### 7.1 `counter_offline_sync_v1(p_workspace_id, p_session_id, p_offline_since, p_sales)`

Rights as §4 (`issueInvoices`, `counterReceipts`, `counterTillSessions`, `counterOfflineCash` on; an assistant is refused). Whoever works the till may send into the OPEN session of their business, as they sell in it online; the member who sent each sale is recorded. A session already closed takes nothing: the whole call is refused (DKL12) and nothing is recorded, so its counted cash never moves. `p_session_id` is the till session the sales were made in; `p_offline_since` the device time the till lost its connection (the start of the offline period). `p_sales[]`, at most 200 per call, in the order they were made:

| field | meaning |
|---|---|
| `seq` | the device sequence number of this sale, an integer ≥ 1, **gapless per device within a till session** |
| `device_id` | uuid, the name the device keeps for itself; two devices of one session both number from 1. Absent: the one legacy device |
| `request_id` | uuid, one per sale, kept by the device for every retry |
| `occurred_at` | the device clock when the sale was made (recorded, never used as the receipt's issue time) |
| `body` | a draft body as in §1 (lines at the prices and VAT in force when the till went offline; `till_id` is set by the server) |
| `cash_given_minor` | integer ≥ the total: what the customer handed over |
| `change_minor` | integer, 0 ≤ change ≤ `cash_given_minor`: what was given back; `cash_given_minor − change_minor` is the total of the sale, and for a refused sale the cash that stays in the drawer. It may not exceed what the body's own lines price to (plus `counter.offline_price_tolerance_percent`): more is refused for the whole call (DKL02) |

Each sale runs through the ordinary draft and finalize commands (§1, §2) with ONE cash tender of exactly the total, in its own sub-transaction: a refused sale does not stop the others. The answer is `{results: [{seq, request_id, state: "accepted" | "refused", receipt_id, number, reason, replayed}], gaps: [<missing seq numbers below the highest recorded of each device sending>], accepted, refused}`.

A sale is **refused** (`state: "refused"`, recorded, listed for the owner; its cash stays in the drawer figure) with `reason`:

| reason | when |
|---|---|
| `before_session` | `occurred_at` is before the session was opened (the session must exist before the offline period) |
| `too_long` | `occurred_at` is later than `p_offline_since` by more than `counter.offline_max_minutes` |
| `too_many` | the session already holds `counter.offline_max_sales` offline sales |
| `clock` | `occurred_at` is in the future of the server |
| `price` | a line's price of one base unit (`unit_price` divided by `base_quantity`, however it is written) differs from the item's current price by more than `counter.offline_price_tolerance_percent` |
| `item` | an item of a line is not active any more, or a line names no item |
| `cash` | `cash_given_minor` is below the total |
| `refused:<code>` | the sale command refused it (DKL/DKG code of §3, or `refused:DKO07`: a line is a pass and the sale names nobody to hold it) |

A sale already received (same `request_id`, same content) answers its first result with `replayed: true` and is never recorded twice; the same `request_id` with other content, or a `seq` already holding another request, is refused for the whole call (DKL16). A `seq` missing between recorded ones of a device is **reported** in `gaps`, never filled; a late sale carrying a missing `seq` is accepted into it.

**Receipt source of an offline sale (#4451).** The receipt a sale makes is sourced by `source_kind = 'offline_till'` and a `source_ref` that names the sale's own identity: `<session>:<seq>` for a caller that names no device (or the all-zero legacy device), `<session>:<device>:<seq>` for any other device, so two devices of one session may both send sale 1 and each makes its own receipt. A sale accepted before this rule keeps its stored source; it is found by its request id first, so replaying it answers its original receipt. The identity is at most 36 + 1 + 36 + 1 + 20 characters, inside the 200 of §1.

### 7.2 Reading

`counter_offline_list_v1(p_workspace_id, p_session_id)` (needs `viewFinances`, or `issueInvoices` for the caller's own sessions): `{sales: [{device_id, seq, state, reason, receipt_id, number, total_minor, cash_given_minor, change_minor, occurred_at, fiscal: "not_signed"}], gaps: [{device_id, seq}]}`. Every offline receipt is listed `fiscal: "not_signed"` until the country's signing (Germany CS7 #4369, France CS9 #4371) decides otherwise; nothing here claims compliance.

### 7.3 The drawer

`counter_session_cash` adds `offline_refused_cash_minor` — the cash given, less change, of refused offline sales: it is in the drawer, so it is part of `expected_minor`, and is listed apart.

### 7.4 Settings (workspace, with a UI point and a setup entry)

`counter.offline_max_minutes` (int, default 240), `counter.offline_max_sales` (int, default 200), `counter.offline_price_tolerance_percent` (int, default 0).

### 7.5 Refusal

DKL16: a request id, or a sequence number of the same device, already holds another sale. DKL12: the session is closed (the whole call). DKL02: a sale's cash is out of its bounds. DKG01 when `counterOfflineCash` is off.

## 8. A payment of an invoice at the till (#4970, 1171)

`counter_invoice_payment_v1(p_workspace_id, p_request_id, p_till_session_id, p_invoice_id, p_amount_minor, p_tenders)` makes a
finalized receipt of kind `payment`: `source_kind = 'invoice'`, `source_ref` = the invoice, no lines, no stock, `total_minor`
the amount and `tax_minor` 0. It credits the invoice's customer (a ledger credit, allocation `explicit`) and settles the invoice
by that much through `match_invoice_part` (`exact` when the amount is what is due, else `under_accepted`). A payment whose
tenders are all cash is confirmed at once; any other tender waits for the business's `invoice_payment` validation.

- **No revenue.** Every revenue reader counts `kind = 'sale'` only: the day close, the period close, the French journal's
  sales totals and the German TSE amounts leave a payment out. The drawer (`counter_session_cash`) counts its cash as
  `cash_invoice_payments_minor` and in `expected_minor`.
- **One receipt per payment.** Each partial payment is its own receipt with its own number; the same request id is a replay
  (`replayed: true`) that credits nothing twice.
- **Country.** The operation `settle_invoice` follows `issue_receipt` where no fiscal chain applies. In Germany the TSE
  signs it first (#5016), in France the journal takes it as an entry of kind `payment` (#5017); without either it is refused
  (DKL01). The till has to be commissioned for it, and an outage past its limit stops it, as for a sale (1485).
- **Refusals**, before a number is drawn: DKL02 (shape), DKL12 (no open session), DKL01, DKL18–DKL22, DKL06 (tenders: cash or
  other, adding up to the amount exactly).
- **Answer**: `{receipt_id, number, currency, invoice_id, paid_minor, due_after_minor, replayed}` (amounts as text).
- **Frozen document**: `kind: "payment"`, `settles: {invoice_id, invoice_number, due_before_minor, paid_minor, due_after_minor,
  ledger_id, event_id}`, `totals: {total_minor, tax_minor}`.

A reversal of a payment (`counter_invoice_payment_reverse_v1`, #5031) posts its own ledger entry (the credit is never deleted)
and a receipt of kind `payment` that corrects the payment: `reverses` instead of `settles`, `corrects` with the payment's
number. Its amounts are stored above zero; the receipt view, the print and the DSFinV-K export take the minus once, when
reading. Germany signs it first with the amounts below zero, France journals it as a `payment` (#4934).
