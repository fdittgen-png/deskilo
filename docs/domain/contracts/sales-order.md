<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Sales order

## Baseline

- Refs: #4623, #5074, #5078
- A sales order is what a billing customer ordered from the business: `customer_orders` and its revisions
  `customer_order_revisions`, written only by the order commands and read through `customer_order_v1`,
  `customer_orders_v1` and `customer_order_history_v1`.

## Concepts and identity

| Concept | Meaning | Identity |
|---|---|---|
| Order | One request of one customer, numbered from the order series when it is created | `customer_orders.id`, its `reference` unique in the business |
| Revision | One version of the order's content: the working draft, or a confirmed one frozen with its totals | `(order_id, revision)` |
| Header | The header fields of a revision that are keys of one object, not columns | `customer_order_revisions.header` |
| Event | One step of the order's history, read from the rows the commands write | no row of its own |

## Relationships and cardinalities

- An order has exactly one customer, for its whole life.
- An order has one or more revisions; at most one of them is a working draft, and at most one confirmed revision is in
  force (the others are superseded).
- An order is invoiced at most once, whole (`customer_order_invoicings`).
- An order has any number of deliveries (`goods_deliveries` with `source_kind = 'order'`).

## States and transitions

Declared states: `draft`, `confirmed`, `invoiced`, `cancelled`.

The stored words never change; the app says `draft` as "Open". A confirmed order whose amendment is open stays
`confirmed` and says "Confirmed · change open" (`has_open_change`).

| from | event | guard | to | effects |
|---|---|---|---|---|
| (none) | save draft | the issuer of the business, the feature on | `draft` | order and revision 1 written, numbered |
| `draft` | confirm | the draft at the version read, complete | `confirmed` | revision frozen with its header and totals |
| `draft` | invoice, cancel or amend | always | `draft` | refused (DKQ03); a draft is discarded instead |
| `confirmed` | amend | no amendment already open | `confirmed` | a new draft revision copied from the one in force, header included |
| `confirmed` | confirm the amendment | the draft at the version read | `confirmed` | the new revision in force, the earlier one superseded |
| `confirmed` | cancel | nothing delivered from the order | `cancelled` | the open draft removed, the reason kept |
| `confirmed` | cancel | goods were delivered | `confirmed` | refused (DKQ03) |
| `confirmed` | invoice | no amendment open, the invoice draft prepared | `invoiced` | the one invoice issued |
| `invoiced` | confirm, amend or cancel | always | `invoiced` | refused (DKQ03) |
| `cancelled` | confirm, amend, cancel, invoice or deliver | always | `cancelled` | refused (DKQ03, DKJ02) |
| `confirmed` | confirm a revision already confirmed | always | *(unchanged)* | answers `replayed`, writes nothing |

## Invariants

| Rule | Enforcement |
|---|---|
| A confirmed revision never changes, header included | trigger `customer_order_revisions_frozen` |
| An order that was confirmed is never deleted | trigger `customer_orders_frozen` |
| A header holds only keys the cleaner knows, each validated | `customer_order_header_clean`, called by the save |
| A save that sends no header keeps the stored one; a header sent is merged key by key | `save_customer_order_draft_v1` |
| A revision without a header key reads that field's default | every reader of the header |
| The history is read, never stored | `customer_order_history_v1` reads the order's own rows |

## Processing

- The issuer (the right to issue invoices) writes an order; an assistant session writes and reads none.
- The issuer and a finance reader read the list, the order and its history; the list answers, when asked, one count per
  stored state over every order of the business, whatever its filter.
- Each command takes the order's row lock first, so two commands on one order run one after the other.

## Evidence

- `supabase/tests/database/872_order_status_transitions.sql`: the whole transition table.
- `supabase/tests/database/873_order_status_counts.sql`: the counts, the filter and the open change.
- `supabase/tests/database/874_order_history.sql`: the history and who may read it.
- `supabase/tests/database/875_order_header_store.sql`: the header store.
- `supabase/tests/database/717_sales_orders.sql`: drafting, confirming, amending and the rights.
- `test/features/money/customer_order_status_test.dart`: the words, the counts and the history card.
