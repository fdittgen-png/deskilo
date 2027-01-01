<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Sales order

## Baseline

- Refs: #4623, #5074, #5077, #5078
- A sales order is what a billing customer ordered from the business: `customer_orders` and its revisions
  `customer_order_revisions`, written only by the order commands and read through `customer_order_v1`,
  `customer_orders_v1` and `customer_order_history_v1`.

## Concepts and identity

| Concept | Meaning | Identity |
|---|---|---|
| Order | One request of one customer, numbered from the order series when it is created | `customer_orders.id`, its `reference` unique in the business |
| Revision | One version of the order's content: the working draft, or a confirmed one frozen with its totals | `(order_id, revision)` |
| Header | The header fields of a revision that are keys of one object, not columns | `customer_order_revisions.header` |
| Kind | What kind the order is: `sales`, `return`, `project` or `retail`, with the order a return order takes goods back from and the project a project order is for | `customer_orders.order_type`, `returns_order_id`, `project_id` |
| Currency | The currency every price of a revision is in: the business's; fixed from the first confirmation on | the header key `currency` of `customer_order_revisions.header` |
| Payment method | How the order will be paid: a method of the app's list, or none; the customer's usual one unless the order names another. Its invoice states the same | the header key `payment_method`; the customer's in `members.default_payment_method`; the invoice's in `standalone_invoice_drafts.payment_method` and `invoices.payment_method` |
| Payment | Whether the order's invoice is unpaid, partly paid, paid, credited in full or cancelled (`void`), and how much is paid and open; none before the order is invoiced | no row of its own: read from the invoice's matching by `customer_order_payment` |
| Advance | Money received for a confirmed order before its invoice: a payment of the customer, which once confirmed is a credit on the customer's account; what is left of it is `advance_minor`, per payment `advances`, and what still awaits its confirmation is `advance_pending_minor` | `customer_order_payments` (order, payment event), written only by `record_order_payment_v1`; read by `customer_order_payment` |
| Contact | The person to talk to at the customer, as a copy {contact_id, name, email, phone}: one of the customer's contacts, or a person typed | the header key `contact`; the customer's contacts in `customer_contacts` |
| Line origin | The quote line an order line came from: `{kind: 'quote', id, revision, line_id}`, the quote, its accepted revision and the quote line | the line key `origin` of `customer_order_revisions.lines`, by the line's `line_id` |
| Day wanted | The day the customer wants the order, or one line, by: part of what was ordered, frozen with the revision | `customer_order_revisions.requested_on`; the line key `requested_on`; on a quote, the header key `requested_on` of `customer_quote_revisions.header` |
| Price source | Where a line's price comes from: `negotiated_price`, `negotiated_discount`, `order_discount`, `promo`, `list`, `manual` or `none`, with the list price and the percentage it was chosen from and the first day of the agreement that gave it | the line keys `price_source`, `list_unit_price`, `discount_percent`, `agreed_from` of `customer_order_revisions.lines` and `customer_quote_revisions.lines`; read per revision as `line_prices` by `line_id` |
| Order discount | A percentage on the whole order that stands in place of what was negotiated with the customer, 0 to 100 with at most two decimals; none when the key is absent | the header key `discount_percent` of `customer_order_revisions.header`, decimal text; what an agreement would have given is the line key `negotiated_unit_price` |
| Ship day | The day the seller promises to ship the order, or one line: the seller's, set without a new revision | `customer_order_ship_dates` (`line_id` `''` the order's own), `customer_orders.ship_dates_version` |
| Canceller | The member who cancelled the order; none for an order not cancelled, or cancelled by an account that is no member | `customer_orders.cancelled_by_member_id` |
| Event | One step of the order's history, read from the rows the commands write | no row of its own |

## Relationships and cardinalities

- An order has exactly one customer, for its whole life.
- An order has one or more revisions; at most one of them is a working draft, and at most one confirmed revision is in
  force (the others are superseded).
- An order is invoiced at most once, whole (`customer_order_invoicings`).
- An order has any number of deliveries (`goods_deliveries` with `source_kind = 'order'`); a return order has none.
- A return order names exactly one order of the same business and customer; an order has any number of return orders.
- A project order names exactly one project of the same business (`freelance_projects`).
- An order names at most one contact. A customer has any number of contacts, at most one of them preferred.
- An order is made from at most one quote (`customer_orders.origin_quote_id`), and a quote makes at most one order;
  each line of such an order names at most one line of that quote, and a line added by hand names none.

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
| `confirmed` | cancel | nothing delivered from the order | `cancelled` | the open draft removed, the reason and the member who cancelled kept |
| `confirmed` | cancel | goods were delivered | `confirmed` | refused (DKQ03) |
| `confirmed` | invoice | no amendment open, the invoice draft prepared | `invoiced` | the one invoice issued |
| `invoiced` | confirm, amend or cancel | always | `invoiced` | refused (DKQ03) |
| `cancelled` | confirm, amend, cancel, invoice or deliver | always | `cancelled` | refused (DKQ03, DKJ02) |
| `confirmed` | confirm a revision already confirmed | always | *(unchanged)* | answers `replayed`, writes nothing |
| `confirmed` | deliver or invoice a return order | always | `confirmed` | refused (DKQ11): a return order is a document only |

## Invariants

| Rule | Enforcement |
|---|---|
| A confirmed revision never changes, header included | trigger `customer_order_revisions_frozen` |
| An order that was confirmed is never deleted | trigger `customer_orders_frozen` |
| A header holds only keys the cleaner knows, each validated | `customer_order_header_clean`, called by the save |
| A save that sends no header keeps the stored one; a header sent is merged key by key | `save_customer_order_draft_v1` |
| A revision without a header key reads that field's default | every reader of the header |
| The history is read, never stored | `customer_order_events`, read by `customer_order_history_v1`, reads the order's own rows |
| The cancellation names the member who cancelled, whoever writes the order later; an order cancelled before the column was given the member of the account that wrote it last, once | `cancel_customer_order_v1` writes `cancelled_by_member_id`, the history reads it |
| The history comes by page when asked: at most 50 events, newest first, with the cursor {at, rank, id} of the next page; asked without a page it is the whole array, oldest first | `customer_order_history_v1` (DKQ06 `before` for a cursor it did not give) |
| Every order has a kind; one written before the kinds, made from a quote or saved without one is `sales` | the column's default |
| The kind is sent as the header keys `order_type`, `returns_order_id`, `project_id` and kept on the order, never in the header | `customer_order_header_clean`, `customer_order_type_set` |
| A return order, and only one, names its order; a project order, and only one, names its project | checks of `customer_orders`, `customer_order_type_set` (DKQ06) |
| The kind is fixed from the first confirmation on, also in an amended draft | `customer_order_type_set` (DKQ03 `order_type`) |
| A project order is written only while the project book is available (standalone invoicing on) | `customer_order_type_set` (DKQ06 `order_type`) |
| A return order names a confirmed or invoiced order of the same customer that is no return order | `customer_order_return_check` (DKQ06 `returns_order_id`) |
| A return line names a line of that order's revision in force and takes back no more than was delivered less what the other return orders not cancelled hold | `customer_order_return_check` at save and at confirmation (DKQ12) |
| All kinds share the `order` number series | `save_customer_order_draft_v1` |
| Every save states the draft's currency in its header: the one sent, else the one the draft states, else the one the order was confirmed in, else the business's; an amendment copies it and an order made from a quote states the business's | `customer_order_currency_set`, `amend_customer_order_v1`, `create_order_from_quote_v1` |
| A currency is a code of the currency reference, written as the reference writes it | `customer_order_header_clean` (DKQ06 `currency`) |
| An order is in the business's currency; a currency other than that is refused unless the order was confirmed in it before the business's currency changed | `customer_order_currency_set` (DKQ06 `currency`) |
| The currency is fixed from the first confirmation on, also in an amended draft | `customer_order_currency_set` (DKQ03 `currency`) |
| A line has no currency of its own, not even the order's | `save_customer_order_draft_v1` (DKQ06 `line_<n>_currency`) |
| The frozen totals are in the order's currency: a revision the issuer would price in another one is not confirmed; the confirmed header states it | `confirm_customer_order_v1` (DKQ06 `currency`) |
| A revision written before the currency was stated is never rewritten: it reads the currency its frozen totals name, else the business's | `customer_order_revision_currency`, read by `customer_order_json` |
| The list adds up amounts of one currency only | the records table's totals per currency |
| A payment method is one word of one list, the app's payment methods, for a customer, an order and a recorded payment alike | `payment_method_ids`, the check of `members.default_payment_method`, `customer_order_header_clean` (DKQ06 `payment_method`), `record_payment` (P0001), `record_standalone_payment_v1` (DKC17 `method_unknown`) |
| A new order takes its customer's usual method unless its first save names one, or none (the key sent as null); an order made from a quote takes it too; a later save keeps, replaces or removes the order's own | `customer_order_header_defaults`, `save_customer_order_draft_v1`, `create_order_from_quote_v1` |
| The method is frozen with the header at the confirmation and an amendment copies it; the customer's usual method changing later moves no order | `confirm_customer_order_v1`, `amend_customer_order_v1` |
| The customer's usual method is set by whoever may manage billing customers, for a customer of the business, while sales orders are on | `set_customer_payment_method_v1` (DKN01, DKU02, DKU04, DKQ10, DKQ06) |
| The order stores no payment and no "paid" flag: it reads the state of its invoice's payment, counting only confirmed matches; a reversed match is no payment; a remainder written off leaves nothing open | `customer_order_payment`, read by `customer_order_json` |
| A cancelled invoice counts for nothing: `void`, nothing paid, nothing open. The order stays invoiced and is not invoiced again | `customer_order_payment`; one row per order in `customer_order_invoicings` |
| Credit notes that stand reduce what is owed, and what was paid counts against the rest; once they reach the total the payment is `credited`, never unpaid. A cancelled credit note does not count | `customer_order_payment` |
| The default layouts head an order by its kind: a sales order as an order confirmation, any other by the name of its kind; a layout the business saved itself is not touched | `order_kind` of `orderReportData`, `orderHeading` |
| The invoice draft takes the method of the revision in force each time it is prepared, and the issuer copies it to the invoice, which keeps it; an invoice without an order, or issued before, has none | `prepare_order_invoice_v1`, `standalone_invoice_issue_core`, `invoices_immutable` |
| The method is no part of the signed content of an invoice: the signature covers what it covered before | `standalone_invoice_issue_core`, `verify_invoice_signature` |
| The invoice prints the sentence the order prints, after its payment terms; without a method it prints what it printed before | `withDueTerms`, `termsWithMethod` |
| The electronic invoice (UBL and CII) states the payment means of the method: 30 for a bank transfer, 48 for a card, 10 for cash, 68 for an online wallet, and for any other or none 30 where the business has an account. The account and the payment reference are named for a transfer only. XRechnung asks for the details of the card, which no order holds, so a card is stated there as a transfer | `paymentMeansOf` |
| The Italian and the Polish electronic invoice state the method in the codes of their own country. FatturaPA: `MP05` for a bank transfer, `MP01` for cash, `MP08` for a card. KSeF FA(3): `6` for a bank transfer, `1` for cash, `2` for a card, and for an online wallet, which its list does not hold, the wallet's name (`PlatnoscInna`, `OpisPlatnosci`). Any other method or none is a transfer in both, and so is a wallet in FatturaPA, whose list has no code for it. The account is named where the document states a transfer only, the due date always; a credit note states no payment | `paymentCode` of `fatturapa_profile.dart` and of `ksef_fa3_profile.dart` |
| The method charges no fee and starts no payment | no writer reads it for either |
| A contact of a customer has a name of 1 to 120 characters, a function of at most 60, an e-mail that is an address or nothing, a phone of at most 40 and a note of at most 200; a customer has at most one preferred contact, never a retired one | `customer_contact_save_v1` (DKQ06 with the field), the checks and the partial unique index of `customer_contacts` |
| A contact is written only by whoever manages the billing customers, in the app, while sales orders are on, at the revision the editor read; it is read by whoever reads the billing customers | `customer_contacts_write_guard` (DKN01, DKU02, DKQ10), DKQ02, the table's read policy |
| A retired contact is kept and stays on the orders that name it, but is suggested for nothing new; an erased one is deleted, and the orders keep their own copy | `customer_contact_retire_v1`, `customer_contact_erase_v1` |
| An order's contact names one of its customer's contacts, copied as it stands at the save, or a person typed without an id; a contact of another customer is refused; an id the business no longer holds is kept as typed | `customer_order_header_clean` (DKQ06 `contact`), `customer_order_contact_set` (DKQ06 `contact_id`) |
| The contact is frozen with the header at the confirmation and an amendment copies it: a contact edited, retired or erased later moves no confirmed order | `confirm_customer_order_v1`, `amend_customer_order_v1` |
| An order is suggested the customer's contacts in use, the preferred one first; then, only for a confirmed link to another business, the persons that business's published card shows, by the name it publishes and nothing else; the linked business's member list is never read | `order_contact_suggestions_v1` |
| The order confirmation is shared proposing the contact's e-mail first, else the customer's | the order's print |
| Each line of an order made from a quote names the quote line it came from; only the order made from the quote writes it | `create_order_from_quote_v1` |
| A line keeps its origin by its identity: a save that sends none keeps the stored one; a different one, or one on a line that had none, is refused; a line removed takes its link with it | `customer_order_line_origins_kept`, called by `save_customer_order_draft_v1` (DKQ06 `line_<n>_origin`) |
| Line numbers may change freely within the numbering rules; neither a new number nor a new place touches a line's identity or origin | `document_lines_numbered`, `save_customer_order_draft_v1` |
| An amendment copies every origin and the confirmation freezes them with the lines as entered | `amend_customer_order_v1`, `confirm_customer_order_v1` (`frozen.lines_input`) |
| The quote an order was made from never changes | trigger `customer_orders_origin_kept` (DKQ05) |
| The order's day wanted replaces the days of its lines: set, every line is stored with it; empty, each line keeps its own, and a line that sends none keeps the day stored for it | `document_lines_dated`, called by `save_customer_order_draft_v1` and `save_customer_quote_draft_v1` |
| A day wanted, or a ship day, before the order's date is refused | DKQ06 `line_<n>_requested_on`, `ship_confirmed_on`, `line_<n>_ship_confirmed_on` |
| Ship days change at their own version, never a revision, on any order but a cancelled one, under the right that saves the order; the order's day replaces the lines' as the day wanted does; a line must be the draft's or the revision in force's | `set_order_ship_dates_v1` (DKQ02 stale, DKQ03 cancelled, DKQ06 `line_<n>_line_id`) |
| The confirmation of an amendment removes the ship days of the lines it removed | `confirm_customer_order_v1` |
| A ship day after the day wanted is kept and said (`late_vs_requested`); an order is late when goods are left to deliver on a line whose ship day, else its day wanted, is before today | `customer_order_line_dates`, `customer_order_late`, `customer_orders_v1` (`p_late`) |
| An order made from a quote carries the quote's day wanted and its lines' days, but none already before the order's date | `create_order_from_quote_v1` |
| The order's JSON gives each revision's line origins by line identity with the quote's number and the quote line's own number; an order made before the lines named their origin is read through the accepted revision of its quote, and no row is rewritten for it | `customer_order_line_origins`, read by `customer_order_json` |
| A line's configured price is the customer's negotiated price of the item; else the lower of today's price (the promotion, or the list price) and the list price less the negotiated percentage; else none. The negotiation counts by the document's date, the promotion by the business's today, each only while its feature is on | `document_line_price`, asked by the editor through `order_line_price_v1` |
| A price is never converted from one currency to another: in a currency other than the business's nothing is configured | `document_line_price` |
| The server chooses the price at every save of a draft, a quote's too; of what is sent only `manual` is taken, and such a price is never replaced | `document_lines_priced`, called by `save_customer_order_draft_v1` and `save_customer_quote_draft_v1` |
| A line that does not say where its price comes from keeps the stored source while nothing its price was given for changed; else it is `manual` | `document_lines_priced` |
| A price the customer accepted is kept, in the currency it was accepted in: an unchanged line of the order made from a quote, and a line of a return order at the price of the order returned | `document_line_agreed` |
| An amendment keeps the confirmed price and source of each line whose item, variant and unit are those of the revision in force; a new or changed line takes the configured price of the day, and a kept one only when it is asked for | `document_line_agreed`, `document_lines_priced` |
| An accepted price that a save replaced does not come back: it is kept only while the draft still stores it, and the draft's JSON names the lines that keep theirs (`accepted_lines`) | `document_lines_priced`, `document_lines_accepted` |
| A document is not confirmed or sent while a configured price differs from the one saved; the refusal names the line with both prices, and a new save takes the new price | `document_prices_current`, called by `confirm_customer_order_v1` and `send_customer_quote_v1` (DKQ13 `line_<n>_unit_price:<saved>:<now>`) |
| While the order has a discount, a line with a configured price costs its list price less that percentage, rounded to the currency's minor unit, whatever was negotiated or promoted; `manual` lines, lines that sell nothing of the catalogue and items without a configured price keep theirs | `order_line_price`, called by `document_lines_priced`, `document_prices_current` and `order_line_price_v1` |
| The discount is taken from the list price at every save, never from a reduced price, so it counts once | `order_line_price` |
| Setting, changing or clearing the discount in a draft prices its lines again, those an amendment or a quote had kept too; an unchanged discount keeps them, and a cleared one gives the configured prices of the day | `document_lines_priced`, told the discount before and after the save |
| A discount is 0 to 100 with at most two decimals; a save that does not name it keeps the stored one | `customer_order_header_clean` (DKQ06 `discount_percent`), `save_customer_order_draft_v1` |
| A discount above the setting `sales.max_order_discount_percent` is neither saved nor confirmed, except the one the order's revision in force has | `customer_order_discount_check` (DKQ14 `discount_percent:<maximum>`) |
| A quote has no discount of its own | `save_customer_quote_draft_v1`, `send_customer_quote_v1` price without one |
| An advance is recorded for a confirmed order without an invoice, under the right to issue invoices, in the business's currency; it goes through the checks and the confirmation of any payment, and the same request records it once | `record_order_payment_v1` (DKQ03 state, DKQ11 return order, DKQ06 `currency`, DKC15 request), calling `record_standalone_payment_v1` |
| A customer has no login, so the confirmation of an advance never waits for the customer: the business's validation rule for payments decides alone. Whoever recorded it does not confirm it, except the owner where the rule allows it; until then the order's page says that the advance awaits confirmation | `respond_to_event`, `advance_pending_minor` |
| A deposit is asked on an accepted quote that is not invoiced, also when a confirmed order was made from it, as a share or an amount above zero and below the total in force; one that stands per quote, in France, the United Kingdom, Germany and Austria. Its invoice has one line per VAT rate, category and kind, VAT included, the missing cents to the largest remainders | `prepare_quote_deposit_v1`, `issue_quote_deposit_v1` (DKQ03 state, DKQ06 share or amount, DKQ18 country, DKQ02 changed, DKQ08 to review), `customer_quote_deposits` |
| The final invoice of the quote or of its order takes the deposit off by itself, one line below zero per line of the deposit invoice less what was credited, and names it. Only a deposit paid with confirmed money is taken off, and never more than a VAT rate has | `standalone_invoice_issue_core` through `standalone_invoice_deposit_lines` (DKI01 `deposit_unpaid`, `deposit_exceeds`) |
| A deposit invoice that a live invoice takes off is neither credited nor marked void until the line that takes it off was given back; the credit notes of such an invoice never exceed it, and one may come to exactly zero. A credit note a deposit rests on is not marked void: one the final invoice reckoned with, or one that gave the line back of a deposit that changed since | `deposit_deducted_by`, `credit_note_kept_by` (DKI01 `deposit_deducted:<number>`, DKI04 `deposit_deducted`), `credit_note_lacks_deposit_line` (DKI01 `deposit_line`) |
| The advances of one order never pass the total of its revision in force, one that awaits its confirmation included; one refused, withdrawn, taken back or moved to another customer counts neither there nor in `advance_minor` | `record_order_payment_v1` under the order's row lock (DKC18, the detail is what is left in minor units), `customer_order_advances` |
| Where no deposit invoice is known for the country, or invoices without a month are off, an advance raises no receivable, no VAT, no fee and no invoice; a cancelled order leaves it as the customer's credit | `record_order_payment_v1`, `order_deposit_applies`, `cancel_customer_order_v1` |
| Elsewhere each confirmed payment recorded on a confirmed order makes one deposit invoice of exactly its amount, on a retail order too, issued that day in the name of who recorded it, stating the day the money came in with the VAT rate of that day (never a day after today), and paid with that payment in the same transaction, also while an amendment is open; its VAT falls due on the day the money came in, or in the open period where the books of that day are closed or its VAT return is filed. The assignment keeps who confirmed the money as its decision. A payment that waits makes nothing. The payments may use the whole total up; the final invoice then comes to 0.00 | `order_deposit_make`, trigger `ledger_order_deposit`, `counter_invoice_part_confirm`, `book_period_closed` |
| The page is told before a payment is recorded what it makes on the day the money came in, and is refused what the command refuses, by one check | `order_payment_deposit_v1`, `record_order_payment_v1` through `order_payment_refused` |
| A payment on an invoice counts from the day the money came in, in the journal, the VAT return, the period check, the statement and the recorded payments: never before the day of the invoice, and from its entry or approval where the books of that day are closed or its VAT return is filed. What was recorded before this rule keeps its day | `invoice_payment_day`, `payment_day_closed`, triggers `invoice_match_payments_dated` and `invoice_part_dated_on_approval` |
| What the issuer reports as missing for that invoice never stops the payment: it stays a credit, `deposits_missing` says why (`deposits_apply`: a payment confirmed now makes its invoice), and the invoice is made later from the same payment, once. Any other error undoes the whole step | `customer_order_payments.deposit_missing`, `make_order_deposit_v1` |
| An order asks for a deposit with or without a quote behind it; one unpaid at a time, and no more than what neither a deposit nor a payment holds of the total (DKQ06 `below`). While any deposit of the order is unpaid, asked or left without its payment, a payment on the order is refused and names that invoice (DKQ23) | `prepare_order_deposit_v1`, `issue_order_deposit_v1`, `order_deposit_asked_refused`, `order_deposit_unpaid_refused` |
| What counts as paid in advance is every deposit that stands, paid or not, and of the payments what no deposit took. The rest is not closed below it, and an amendment is not confirmed below the deposits that stand; a payment without a deposit invoice does not stop an amendment | `customer_order_prepaid_minor`, `close_customer_order_rest_v1`, `confirm_customer_order_v1` (DKQ16 `advance,<over>`) |
| Every deposit takes what each VAT rate of the order in force still has. The final invoice takes off every deposit that stands; net and tax may pass a rate by one cent for each deposit, the gross never. After a change of a rate a later deposit is shared over the lines as they are taxed today, and what was taken before is found by the rate it was taken at | `deposit_split` over `quote_deposit_split_left`, `deposit_shares`, `standalone_invoice_deposit_lines` |
| In France and the United Kingdom what was paid in advance keeps the VAT rate it was paid with after a change of the rate, and the rest of the sale takes the rate of the final invoice's day; the deposit is not corrected. The sold lines stay whole at the rate of the day. Beside them stands, for each part paid in advance at another rate, a pair: `rate_off` below zero takes the part out of today's rate, `rate_paid` states it at the rate it was paid with, net for a net price and gross for a gross one. Then the deposit is taken off at its own rate. It is shared over the lines whose own rate had its percentage on its day, never more than they have | `deposit_rate_pairs` through `standalone_invoice_deposit_lines`, `deposit_shares`, `vat_rate_had` |
| In Germany and Austria the VAT of a deposit invoice falls due with its money, whatever rule dates the other invoices, cash accounting included: nothing while it is unpaid, each part on the day it came in (in the open period where the books of that day are closed), a credit note when the money goes back. Germany: UStG par. 13 (1) no. 1 a sentence 4, https://www.gesetze-im-internet.de/ustg_1980/__13.html . Austria: UStG 1994 par. 19 (2) no. 1 a (RIS). All read on 27 and 28 Dec 2026, none confirmed by a professional. Not read: whether Germany and Austria ask for the invoice also towards a private person | `deposit_vat_on_receipt` (row `quote_deposit_vat_on_receipt`), `vat_return_parts`, trigger `invoice_match_payments_deposit_day`; the app's twin `taxPointsOf`; pgTAP 933, `deposit_tax_point_test.dart` |
| In Germany the VAT rate of the supply applies to the whole sale, also to what was paid in advance at another rate, and the tax on the advance is corrected in the period of the supply (UStG par. 27 (1), https://www.gesetze-im-internet.de/ustg_1980/__27.html , read 28 Dec 2026). The sold lines stand whole at the new rate, without a pair, and the deposit is taken off with its own amount and tax, so the group of the old rate comes out below zero: 1,000.00 net at 12 % less a deposit of 110.00 at 10 % leaves 1,010.00, of it VAT 110.00. A deposit higher than its part of the sale, or than the whole sale after the rate fell, is refused. In Austria no official text was found that decides it: the final invoice is refused | `deposit_new_rate_whole` (row `quote_deposit_new_rate_whole`), `deposit_rate_pairs`, `standalone_invoice_deposit_lines` (DKI01 `deposit_exceeds`); pgTAP 933 |
| A deposit invoice made from money that came in before its own day states that day (Germany: UStG par. 14 (4) no. 6): in words on the document, as the day of the VAT (BT-7) in EN 16931, and as `FechaOperacion` in the Spanish records. One asked before the money states none. The invoice that takes a deposit off is titled as the final invoice | `order_deposit_issue` (`received_on` on the line), `documentReasonLine`, `verifactuRecordFor`; pgTAP 933, `deposit_invoice_print_test.dart`, `verifactu_test.dart` |
| Spain: money received on a confirmed order gets its deposit invoice, one for each payment, and the VAT return, the SII export and the libro registro put it in the period its VAT falls due in: the day of the money, or the open period where the books of that day are closed (Ley 37/1992 art. 75.Dos, https://www.boe.es/buscar/act.php?id=BOE-A-1992-28740 ; AEAT, Preguntas frecuentes SII 1.1 of 25 Nov 2026, answer 3.12; read 28 Dec 2026, not confirmed by a professional). `FechaOperacion` is the day of the money, which is our reading. The modelo 347 follows the libro (RD 1065/2007 art. 35.1, https://www.boe.es/buscar/act.php?id=BOE-A-2007-15984 ). The credit note of a deposit counts in the return when the money goes back; the registers take it in the same period and give it the day of the operation of the deposit (same answers, 3.12 and 2.13). Until then it is in neither; money given back in parts over several months stands in the registers whole, in the month of the first part. Where the payment itself was taken back, deposit and credit note stand in the registers by their own days and come to nothing. A deposit asked before the money is refused with DKQ18, reason `received_only`, and after a change of the VAT rate the final invoice is refused | row `order_deposit_received` without `quote_deposit`; `received_deposit_supported`, `order_deposit_applies`, `order_deposit_none_reason`; `periodDay` of `RegisterDocument`; pgTAP 934; `deposit_registers_es_test` |
| Whether a country keeps the rate is a row of the tax reference (`quote_deposit_rate_kept`), read on the day of the final invoice. Without the row the invoice is refused, and the check says that the rate changed; with it, the refusal is left for a deposit whose rate was not in force on its own day because the new one was entered late, and for the next row | `deposit_rate_kept`, `deposit_rate_changed` (DKI01 `deposit_exceeds`) |
| A deposit that was asked before the change of the rate and paid, whole or in part, on the day of the change or after it, is refused where its VAT falls due with the money, by the rule the VAT return dates it with: France, unless the business declares its VAT by its invoices. In the United Kingdom the invoice before the payment is a tax point of its own, so its rate stands, with cash accounting too. How a French business corrects such a deposit invoice was not found in an official text, so the app makes no final invoice | `deposit_paid_at_another_rate`, `vat_tax_point_policy` (DKI01 `deposit_exceeds`, `deposit_rate_changed`) |
| A credit note gives the pair and the deduction of one deposit back together or not at all; what is left of a deposit is compared with its deduction alone | `credit_note_lacks_deposit_line` (DKI01 `deposit_line`), `credit_note_kept_by` |
| The page of a credit note types the three lines of a deposit whose rate was kept together: a quantity on one stands on the other two, and each says so. The pair is no sale: contribution reads the lines of the order, a delivery the sold lines alone. The Demo makes the same lines after a rate was edited; its clock stands still, so it reads which deposits were paid when the rate was saved | `creditedTogether`, `credit_note_lacks_deposit_line`; `demoDepositRatePairs`; tests 931, `credit_note_rate_pair_test.dart`, `demo_deposit_rate_change_test.dart` |
| A payment that is taken back credits the deposit made from it in full in the same step. Where a live final invoice took it off, or a part of it was credited before, what is left of it is unpaid again instead: taking back is never refused for it. A cancelled order leaves its deposits standing and names them in `deposits` | `order_deposit_payment_back`, `bank_line_take_back`, `move_payment_credit_v1`, `order_deposits_json` |
| Nothing assigns an advance to the invoice by itself; what an invoice took is no longer in `advance_minor` | `apply_payment_to_invoices`, `payment_used_cents` |
| The order confirmation says the discount on the order when it is above 0 | the order's print |
| The order confirmation says the list price, and the percentage, only of a price below it | the order's print |

### The VAT rate of a deposit after a change of the rate

Read on 28 December 2026.

| Country | Rule | Source |
|---|---|---|
| European Union | VAT on a payment on account falls due when it is received, on the amount received; the rate is the one in force then. A member state may adjust it to the rate of the day of the supply | Directive 2006/112/EC, art. 65, 93 and 95, https://eur-lex.europa.eu/eli/dir/2006/112/oj/eng (the original text; the consolidated text of 14 April 2025 was not read) |
| France | The advance keeps the old rate, the rest takes the new one, and the final invoice shows the split between the two. For goods too the VAT falls due on the advance, for money received from 1 January 2023 | BOI-TVA-LIQ-50, version of 21 July 2014, 80 (an example for services; the comments were withdrawn on 23 August 2023 because the change of 2014 was over, and no text replaced them); ACTU-2022-00148, https://bofip.impots.gouv.fr/bofip/13758-PGP.html/ACTU-2022-00148. No general French text that uses art. 95 was found |
| United Kingdom | A payment or an invoice before the supply is a supply of its own, to its extent, on that day. The seller may choose the rate of the day of the supply instead, with a credit note within 45 days after the change; the app does not offer that choice | VAT Act 1994, s. 6(4), https://www.legislation.gov.uk/ukpga/1994/23/section/6, and s. 88(2), https://www.legislation.gov.uk/ukpga/1994/23/section/88; VAT Regulations 1995, reg. 15, https://www.legislation.gov.uk/uksi/1995/2518/regulation/15 |
| Germany | The new rate applies to the whole sale, also to the part paid in advance, and the tax on the advance is corrected in the period of the supply. The app does this, see the row on Germany above | UStG, section 27 (1), https://www.gesetze-im-internet.de/ustg_1980/__27.html |

Not found in an official text: what a final invoice in the United Kingdom has to state about the two rates. It states them as in
France. Every other country has no row and keeps the refusal.

## Processing

- The issuer (the right to issue invoices) writes an order; an assistant session writes and reads none.
- The issuer and a finance reader read the list, the order and its history; the list answers, when asked, one count per
  stored state over every order of the business, whatever its state filter. Filtered by kind (`p_type`), the list and
  its counts hold the orders of that kind only.
- The return orders of one order are checked one after the other: each check takes the returned order's row lock.
- Each command takes the order's row lock first, so two commands on one order run one after the other.

## Handover and delivery address

How the goods of a quote and an order change hands is the header key `delivery_mode`: `as_is` (they stay where they are),
`counter`, `pickup` or `delivered`. In `delivered` the header key `addresses` holds two copies: `invoice`, the customer's
own address, and `delivery`, the one the goods go to. A revision without the keys says nothing of it. A goods line may hold
an address of its own under the line key `delivery_address`, which wins over the order's; the readers give it beside the
lines as `line_addresses`.

| Rule | Enforcement |
|---|---|
| A new quote or order that names no mode takes the setting `sales.default_delivery_mode` where the business delivers goods (`goodsDelivery`); a retail order takes `counter`, a return order none; a mode named as null stays unsaid | `document_handover_defaults` |
| A caller chooses an address and never writes one: the customer's own, or a saved one that is the customer's and not archived; without a choice the customer's default delivery address, else its own | `document_handover_clean` (DKQ06 `delivery_mode`, `addresses`), `document_addresses_set` (DKQ06 `delivery_address`) |
| A quote and an order may name a delivery term, the header key `delivery_term` with `code` (one of the eleven of `delivery_terms`) and `place` (one line, at most 80 characters): both or none; a save that does not name the key keeps it, null takes it away; the order takes that of its quote | `delivery_term_clean` (DKQ06 `delivery_term`, `delivery_term_code`, `delivery_term_place`), `create_order_from_quote_v1` |
| The term proposes who sends the goods and decides no VAT: `goods_abroad.term.senders` holds one sender or the two it leaves open, and `state` stays what it is without a term. Without `goodsDelivery` it is not answered | `document_goods_abroad` |
| An invoice with goods made from a quote or an order keeps its own copy, `parties.delivery_term`, under the signature; a credit note, a deposit request and an invoice written free have none. The electronic invoice leaves it out: EN 16931 has no field for it. On paper the quote, the order and the invoice say it in one line, code and place as entered (placeholder `delivery_term`) | `standalone_invoice_issue_core`, `invoice_credit_note_lines_core`, `invoice_credit_note_whole_core` |
| The addresses are copied as they stand when they are taken and stay until somebody chooses again; a copy sent back as it was read changes nothing; a draft without one takes one at its next save | `document_addresses_set` |
| Every mode but `delivered` stores no address | `document_addresses_set` |
| A line's address is chosen and copied as the order's is, and is kept on goods lines in `delivered` only; a line that does not name the key keeps the one it has, null takes it away | `document_address_choice_valid`, `document_line_addresses_set` (DKQ06 `line_<n>_delivery_address`) |
| An order with goods lines in `delivered` is confirmed only with an address for each of them, its own or the order's, while the business delivers goods | `confirm_customer_order_v1` (DKQ15) |
| Mode and addresses are frozen with the header at the confirmation; an amendment copies them, and the order of a quote takes them over as the quote holds them | `confirm_customer_order_v1`, `amend_customer_order_v1`, `create_order_from_quote_v1` |
| The VAT follows the customer, never the place of delivery. A revision with goods says in `goods_abroad` whether each line can be invoiced and what is missing, the page shows it with the button that supplies it, and it is not sent or confirmed before. `tax_place_warning` is still answered for the last released app | `document_tax_place_warning`, read by `customer_order_json` and `customer_quote_json` |
| The order confirmation prints mode and address of an order with goods; the invoice names the customer's own address | `orderReportData`, `standalone_invoice_buyer` |
| One delivery goes to one address: lines to different ones are refused together. The delivery keeps the mode and the address as the revision in force confirmed them (`delivery_mode`, `ship_to`), whatever the customer's record says later; one from an invoice takes those of its order or its quote; a delivery from before has neither | `goods_delivery_destination`, called by `deliver_goods_v1` (DKJ07, the lines) |
| The carrier's name (up to 80 characters) and the tracking code (up to 64) are said once the goods have left, by whoever may write orders; a blank takes the word away, the same said again changes nothing, and the order's history shows the newest change as `tracked` | `set_delivery_tracking_v1` (DKJ08 `carrier_name`, `tracking_code`; DKJ09), `customer_order_events` |
| The delivery note prints the address, the carrier and the code of its delivery | `deliveryNoteReportData` |
| The copies, on a revision, a line and a delivery, are part of the document, as its contact is: they leave with the business's records export and stay when the customer's saved addresses are erased | `export_tables` (the revisions, the deliveries), `customer_addresses_erase` |

## Partial delivery

Whether a part of an order line may leave is one policy, `partial_delivery`, said at five levels. The first level of this
list that says something wins; nothing said anywhere is allowed.

| Level | Where it is kept | Read |
|---|---|---|
| Line | the line key `policies` of `customer_order_revisions.lines` | from the revision in force |
| Order | the header key `policies` of `customer_order_revisions.header` | from the revision in force |
| Customer | `sales_policy_overrides`, scope `customer` | on the day of the delivery |
| Customer group | `sales_policy_overrides`, scope `group` | on the day of the delivery |
| Business | the setting `sales.partial_delivery` | on the day of the delivery |

| Rule | Enforcement |
|---|---|
| The level that wins is named with the answer: `line`, `order`, `customer`, `group`, `workspace` or `default` | `sales_policy_effective` |
| A stopped line leaves with all that is left of it, or not at all | `order_delivery_policy_check`, called by `deliver_goods_v1` (DKJ05 `<line>:<left>`) |
| When the order's own value, said by itself or inherited, is stop, one delivery takes every goods line with something left, except the lines that allow parts themselves and those that go to another address, which leave whole on a delivery of their own | `order_delivery_policy_check` (DKJ06, the lines missing) |
| The check reads what is left under the order's row lock, so two deliveries of one order take turns; the same request sent again gives the first answer | `deliver_goods_v1` |
| The rule holds for deliveries of an order only: a quote and an invoice deliver as before | `deliver_goods_v1` |
| A policy is on, off or not said; another key or value is refused, and an empty one is removed | `customer_order_header_clean` (DKQ06 `policies`), `customer_quote_line_clean` (`line_<n>_policies`) |
| A save that does not name a line's policies keeps the stored ones | `document_lines_dated` |
| A customer's and a group's policy is set by whoever manages the billing customers, and read by whoever reads them | `set_sales_policy_v1`, `sales_policies_v1` |
| The order's JSON says `none`, `partial` or `complete`, and per goods line what was ordered, delivered and is left, whether a part may leave and which level says so; an order that delivers no goods has none | `customer_order_delivery`, read by `customer_order_json` |
| An order invoiced while the invoice took the goods out is complete, and stands in no backlog | `order_goods_left` |
| The backlog is one row per line of a confirmed or invoiced order with something left | `order_backlog_v1` |
| `delivery_charges` is said at the same levels; the business's own word is the setting `sales.delivery_charges`. A line's own word only takes that line out: see [Delivery charges](#delivery-charges) | `sales_policies_valid`, `sales_policy_effective` |

## Delivery charges

Freight, packing and handling are lines of the quote or the order, with the line key `charge`: `{code, auto, group}`, the
code of the business it was made from (`charge_codes`), whether the server made it, and the group of the lines one charge is
split into. The feature is `deliveryCharges`; without it no code is read.

A charge is one unit of a general supply, of no item and no service. So it has a number, a price, VAT and a place in the
totals like any line, is frozen, amended and invoiced with the others, is never delivered (an order is complete once its
goods are), and neither a price list nor a discount changes it.

**How it is taxed.** The code says one of two ways:

- `follow`: the charge takes the VAT rates of the lines it goes with. With several rates its amount is shared by the net of
  those lines per rate, in whole minor units; the units left go to the largest share, of equal ones to the lowest line
  number. One line per rate, one group. A line's rate is its own, else its item's, else the business's default.
- `own_rate`: the charge has the rate of its code and is never split.

**When its VAT falls due.** With the goods, not with the payment, wherever goods have a day of their own (France: the delivery,
while services wait for the money). What the official texts say, read on 27 December 2026:

- BOI-TVA-BASE-10-20-10 (bofip.impots.gouv.fr, version of 29 June 2022, in force), paragraphs 140
  to 170: transport that the seller bills to the customer is part of the taxable price of the goods. It is an operation of its own
  only when the goods travel at the customer's risk (a sale "départ") and the transport is paid for separately; paragraphs 200 to
  220 add that the seller must have ordered it in the customer's name and for the customer's account, from a carrier, and pass it
  on at exactly the carrier's price. Paragraph 280 treats the postage of parcels the same way. These pages cite article 267, I, 2
  of the general tax code; the article itself was not read here.
- [BOI-TVA-BASE-20-10](https://bofip.impots.gouv.fr/doctrine/pgp/534-PGP) (version of 21 December 2022, in force), paragraph 1: the
  VAT of goods falls due when they are delivered; paragraph 65: a deposit received before the delivery falls due when it is received.

So a charge that is part of the price falls due with the goods. This reading has not been confirmed by a tax professional. The texts
leave two things open, and both stay as they were: how one charge over goods of several rates is shared (here by the net per rate),
and which day counts when the goods of one invoice were delivered on several days (here the last one).

- A `follow` code always belongs to the goods. An `own_rate` code says which it is in `vat_with`: `goods` (the default, also for the
  codes that existed) or `service`, a service of its own whose VAT waits for the payment. The business chooses; the app explains both
  and recommends neither.
- The server writes the choice of an `own_rate` code into the line, as `charge.with`; a line without it belongs to the goods.
- An issued invoice says it in its commercial facts: `commercial.charge = {code, with}`. `with` is `goods` only when the same
  invoice has a line of goods; beside services alone the charge is one more service. An invoice issued before has no such key and
  keeps its day. A credit note keeps the key of the line it credits.
- The charge has no day of its own: it takes the last day of the goods beside it. The VAT return, the books and the French sales
  report all read the same rule.
- The part of a deposit that is asked for such a charge counts as goods. The lines of a deposit split that way say
  `deposit.charges = goods`. An invoice that takes off a deposit without that mark, one split under the older rule, issues its
  charges as services, so that what was asked and what is taken off stay of one kind.
- Materials of work on a building abroad are stored as goods and are part of that work. A charge beside nothing but such materials
  is a service (`invoice_charges_settled`; `InvoiceChargesOfGoods` in the app).
- The accounts do not move: the revenue of a charge is still that of a service. Only the day of its VAT is another one.

The VAT category is the one of a general supply for that customer, as the issuer finds it for goods too: a charge and goods
come out in the same category. Beside work on property alone the charge has the rate of that line but the category of a
general supply.

**What it goes with.** The goods lines of the document, less those whose own policy stops the charges; without goods lines, a
typed charge goes with all other lines. Their net is what the issuer works out for that customer, also from a price with
VAT in it; a line still without a price counts as nothing.

| Rule | Enforcement |
|---|---|
| Every save of a draft drops the automatic charges it was sent and makes them anew, after the lines are priced: one per active code that comes by itself, when the goods are `delivered` and the policy allows, at the amount the code has that day | `document_charges_set`, called by `save_customer_quote_draft_v1` and `save_customer_order_draft_v1` |
| An automatic charge goes when the net of the goods it goes with reaches the code's free amount, when the policy stops it, when the goods are no longer delivered, when its code is switched off, or when the document declines it | `document_charges_set` |
| A charge a person deleted is declined by the header key `charges_declined`, the list of codes, and stays away until the header no longer names it. A line that is only missing declines nothing. The order of a quote takes the list over | `document_charges_declined_clean` (DKQ06 `charges_declined`), `create_order_from_quote_v1` |
| A charge made anew keeps its `line_id`, number, origin and group, by code and rate, so an order still knows the line of its quote; a number another line was given meanwhile is given up | `document_charge_lines` |
| A typed charge keeps its amount and is never dropped for the free amount; an amount changed on one part is shared again as a whole; without an amount it is one line that misses its price | `document_charges_set` |
| Under a stop no charge is made and a typed one is refused, with the level that says so. The order's own word decides over its customer's; when every line a charge could go with says stop, the level is `line`. A line that allows does not bring back what its order stops | `document_charges_set` (DKQ17 `line_<n>_charge:<source>`; `feature` while the feature is off) |
| A charge has one unit, no item and no service, a code of the business, and no key besides `code`, `auto`, `group` and `with`; whatever `with` was sent, the save writes the code's | `customer_quote_line_clean` (DKQ06 `line_<n>_charge`, `_quantity`, `_base_quantity`, `_supply`, `_item`, `_service`), `document_charges_set` (`line_<n>_charge` for an unknown code) |
| A line sent without the key is what the draft stores it as, so an app that knows no charges neither loses nor doubles one; the key sent as null makes it an ordinary line | `document_charges_set` |
| The charges count among the 100 lines of a document; one that would be line 101 refuses the save | `document_charges_set` (DKQ06 `lines_too_many`) |
| A return order gets no charge, and a draft in another currency than the business's no automatic one | `document_charges_set` |
| A confirmed revision is never rewritten; a charge after the confirmation comes by amending | trigger `customer_order_revisions_frozen` |
| Closing the rest of an order shares the amount agreed of each charge again over the goods that were delivered, by the rule of the draft. The amount, the basis, the group, and the number and origin of each line whose rate stays are kept; a charge with a rate of its own is not shared, the free amount is not asked again, and no charge comes or goes | `order_charges_reshared`, asked by `customer_order_rest_worked` for the command and for `customer_order_rest_preview_v1` alike |
| The page shows the total now and after closing before the person confirms, and sends the total it showed. Goods that leave in between change the total and not the revision: the command then keeps nothing. An app that sends no total closes as before | `customer_order_rest_preview_v1`, `close_customer_order_rest_v1` (`p_total_minor`, DKQ02 `total`) |
| A code is made and changed by whoever changes the business's settings, at the revision it was read, and read also by whoever issues invoices or reads the finances. Its word never changes; it is switched off, never deleted | `save_charge_code_v1` (DKN01, DKQ01, DKQ02, DKQ06), `charge_codes_v1` |

## What leaves, from where and on which day

| Rule | Where |
|---|---|
| Confirming an order freezes how each goods line is tracked: the mode, the tag mode and the level that says the mode, with the group's name. A later change of the item leaves the order as it was | `document_lines_tracking`, frozen key `line_tracking` |
| A draft, and an order confirmed before this was kept, say what the item says today, and that it is today's | `customer_order_line_tracking` (`line_tracking_frozen`) |
| A delivered line may name what leaves: `picks`, each a lot, a piece or a tag code with its quantity. A lot's quantity is in the unit of the line, a piece is one of the item's stock unit. The picks name exactly what the line delivers (DKJ11) | `goods_delivery_pick_parts` |
| An item kept piece by piece names every piece, also in part, from an order, a quote and an invoice. With stock tags switched off nothing can name a piece, and it leaves as before | `goods_delivery_by_piece` |
| A lot item without picks leaves by the earliest expiry | `stock_take` |
| A pick on an untracked item, of another item, unknown, retired, expired, gone, in another place or named twice is refused with its line and number (DKJ10). One of another business is unknown. A piece named on an item that is not kept piece by piece is refused as well: its lot is named instead | `goods_delivery_pick_parts` |
| Picks never turn into the choice by expiry, and what moves is exactly what the line says; else the whole delivery is refused | `deliver_goods_v1` |
| A line of an invoice that names its lot or pieces keeps them: a pick may only say the same | `deliver_goods_v1` |
| A delivery may say its day: not in the future, not before the order's first confirmation, the quote's acceptance or the invoice's issue (DKJ12). The movement keeps the moment of entry. Without one it is today | `goods_delivery_day`, `goods_deliveries.delivered_on` |
| A delivery may say its place, one of the business's own that may sell (DKJ13). Too little there is refused with its name and never filled up from another one. Without one it is the sale place of the settings | `deliver_goods_v1` |
| The same request answers the same delivery; the same request id with other lines, picks, day or place is refused (DKG30) | `goods_deliveries.request_digest` |
| The lots and pieces that left are read from the movements, per line and delivery, and stored nowhere else | `goods_delivery_tracking`, key `delivered_tracking` |

pgTAP 859 runs these rules.

## What the customer calls the goods

| Rule | Where |
|---|---|
| A customer has codes of its own for an item, a variant or a unit: a barcode, an RFID code or a reference. They are the function `customerItemCodes`, which needs the customers and the stock, and never become codes or tags of the business | `customer_item_codes`, `customer_item_codes_on` |
| A code stands once per customer and kind, also when it is no longer used. Barcodes and references are compared exactly, an RFID code is kept as the tags are | `save_customer_item_code_v1` (DKG11, `code_duplicate`) |
| Of the codes in use at most one is preferred per customer, item, variant and unit | `save_customer_item_code_v1` (`preferred_twice`) |
| Whoever may read the customers reads the codes, by item too. Saving one also takes the right to configure the stock | `customer_item_codes_v1`, `save_customer_item_code_v1` |
| A scanned or typed code means our own code first (as typed, then the same trade number in another length), then a tag in force, then a tag that carries the number of our barcode, then the customer's code; `matched_by` says which. What is no longer used is passed over, and so is the tag of a place. Nothing is said about places, lots or quantities | `customer_item_code_resolve_v1` |
| A code of the customer that fits two articles, or two units of one, is refused with both named (`articles`) | `customer_item_code_resolve_v1` (DKG11, `code_duplicate`) |
| Each goods line of a draft names the preferred code of its unit, else the one without a unit. Confirming freezes them; a later change leaves the order as it was | `document_lines_customer_code`, keys `line_customer_code` and `line_customer_code_frozen` |
| A line without a code has no entry. Switched off there are no such keys, and an order confirmed without them gets none afterwards | `customer_order_line_customer_code` |

The order of our own codes and tags is written twice: in `customer_item_code_resolve_v1` for the order, and in
`stock_resolve_code_v1`, which also answers places and lots, for the stock. Whoever changes one reads the other.

pgTAP 898 runs these rules.

A preferred code may ask that every unit delivered bears a code of its own (`customer_item_codes.per_unit`; DKG11 at that
field, `needs_preferred`). A delivered line then takes `unit_codes`, one per unit in the unit that code names, else in the
item's inventory unit, also from a quote and an invoice. What counts is what the customer asks on the day of the delivery,
not what the order froze. Too few or too many, a part of a unit, an empty code, one over 96 characters, one twice in the
delivery, and codes on a line that asks for none are refused before anything moves (DKJ10 with the line and the reason,
`goods_delivery_unit_codes`). The codes are the customer's own numbering: they stand on the delivery alone
(`goods_delivery_line_codes`), never become codes or tags of the business, and nothing looks one up. An order and
`goods_delivery_facts_v1` say what is asked (`unit_codes`) and what left (`delivered_unit_codes`); with
`customerItemCodes` switched off nothing is asked, and recorded codes stay readable. pgTAP 895 (`delivery_unit_codes`) runs
this.

## An order kept with a linked business

Two businesses that are linked both ways, the seller to its customer and the buyer to its supplier, may keep one order, each with
its own document. Both switch on `interWorkspaceOrders`.

| Rule | Where |
|---|---|
| The payload is the only thing shared. Its keys: `reference`, `issued_on`, `valid_until`, `wanted_on`, `currency`, `net_cents` and `lines`, each with `id`, `description`, `quantity`, `unit`, `unit_price_cents` (net, after every discount), `article_code` (the seller's) and `service` where the seller sells the line as one. The server builds it from this list; nothing is taken over from a document by leaving something out | `interworkspace_sales_terms`, `interworkspace_purchase_terms` |
| The seller proposes a sent quote or a confirmed sales order, the buyer a sent purchase order, each with the right to write such a document, to the business it names: a customer or supplier can be linked to several. A quote sent again is the next version; both read what each version changed | `propose_counterpart_v1` |
| Accepting makes the receiver's own document with its own save, rights, VAT and number. Of a quote: a purchase order that stands as ordered, and the quote is accepted, answered by the linked business. Of a purchase order: a draft sales order, never confirmed by itself. Of a sales order: a draft purchase order | `accept_counterpart_v1` |
| Only the version that was read and is still current is accepted. The same acceptance sent twice makes one document | `accept_counterpart_v1` (DKQ20) |
| A proposal is sent back with a reason. The proposer's document stays as it is | `refuse_counterpart_v1` |
| The receiver finds each line's item by the article code: the buyer by its supplier's articles, the seller by its own codes and then by the reference or barcode of that customer. A code the customer uses for two articles finds none | `interworkspace_line_item`, `interworkspace_seller_item` |
| The buyer makes an item of a line that found none, once, with its rights over items and stock. With an article code the supplier's article is made too, at the net price, and the next order finds the item. The item is not for sale until it has a sales price. A draft order takes the item; a sent one stays as sent. A service needs none | `add_counterpart_item_v1` (DKQ21) |
| Each side reads its own documents, the payload and the answer: no id of the other's document, no customer, person, margin, cost, note or approval | `counterparts_v1` |
| When a link ends, an open proposal can no longer be accepted, a joined order reads as ended, and both documents stay | `interworkspace_stands` (DKQ22) |
| Switched off, a business proposes, accepts and adds nothing (DKG01); it still sends back what waits | `require_feature` |
| No bill, invoice, posting or payment is made for the other side | |

Once joined, both documents may still change, and neither side changes the other's.

| Rule | Where |
|---|---|
| What the seller confirms again, closes or cancels is a change that waits for the buyer. Accepted, it is written into the purchase order at once | `interworkspace_sale_changed`, `accept_counterpart_change_v1` |
| What the buyer wants changed of a sent order is a wish: lines, quantities and the day, never a price. Accepted, it becomes an amended draft of the seller. Confirmed with the same terms it is written into the purchase order; confirmed with others, those wait for the buyer instead | `change_counterpart_v1`, `interworkspace_into_sales_draft` |
| One change waits per side; a newer one takes its place. An answer names the change and its number, and one that was replaced is refused. The same answer twice has one effect | `interworkspace_changes` (DKQ20 `stale`, `answered`) |
| A change is refused with a reason and writes nothing | `refuse_counterpart_change_v1` |
| Only an agreed change is written into a sent purchase order: its lines, quantities, prices, VAT rate and day, with a revision of its own. Supplier, number, currency and note stay, and by hand a sent order is edited as little as before. The terms before and after are kept, with who agreed and when | `interworkspace_into_purchase_order`, `purchase_orders_guard`, `purchase_order_lines_guard` |
| A line never goes below what arrived, and one that arrived keeps its item and unit. A line on a bill that waits or is approved keeps its price and rate and does not go down; more of it, or a new line, stays possible. A refused or cancelled bill holds nothing | the two guards, `purchase_order_line_bill` (DKQ19 `line_N_received`, `line_N_billed:<bill>`) |
| What the purchase order cannot take never stops the seller's confirmation: the order stays as it is and the two are `diverged`, with the reason: `terms`, `price`, `currency`, `cancelled`, `received`, `billed`, `closed`, `sending`, `delivered` or `invoiced`. Which line and which bill, only the buyer reads | `interworkspace_settle` |
| Whether they agree is worked out from the two documents: quantity, unit, net price, words, article code and the day. Two orders agree only in the same currency, and terms of another one are taken into neither document (DKQ19 `currency`). VAT is each side's own and is not compared. `in_sync`, `pending_seller`, `pending_buyer` or `diverged` | `interworkspace_sync`, `interworkspace_agree` |
| Where they are diverged, a side takes the other's terms as it read them, or sends its own | `take_counterpart_v1`, `send_counterpart_v1` |
| Cancelling runs one's own command and asks the other side. Accepted, its own command runs with its own rules; where goods arrived or left, the order stays | `interworkspace_carry_out` |
| Each side reads the other's terms while the link stands and both have the function on: those it sent or confirmed, never a draft. Its own terms, and what was exchanged, it always reads | `interworkspace_side` in `counterparts_v1`, `my_waiting_v1` |
| With the function off at either side, or the link ended, nothing is told, accepted, refused, taken or sent, `theirs` is missing, and `sync_state` stays what was last written down. Both documents stay. On again, the two are compared again | `interworkspace_tells`, `interworkspace_open` |

### Taken over by itself

Either side may switch on, at its own link to the other business, that what the other sends is taken over by itself: the seller at its
customer's link with the right to invoice, the buyer at its supplier's link with the right to purchase. It starts off, also for a new link.

| Rule | What the server does |
|---|---|
| The switch | A person in the app, never an assistant; on asks for the function and a confirmed link, off is always possible. Its own side alone reads whether it is on, since when and who switched it on. |
| At the buyer | A sales order that comes in becomes a draft purchase order; the seller's change is written within the limits above; its cancellation is followed while nothing arrived and no bill waits or is approved. |
| At the seller | A purchase order that comes in becomes a draft sales order; the buyer's change becomes an amended draft; its cancellation is followed while nothing was delivered or invoiced. Nothing is confirmed by itself. |
| What waits for a person | A quote, for accepting it places an order; everything a person's acceptance would be refused; and all of it while whoever switched it on is not active or has lost the right. What waited before stays waiting. |
| The sender | Its own command goes through either way and nothing is half written. It reads that the order or the change was accepted, not how. |
| Who answered | The member who switched it on, with a mark that only the own side reads. |

### What the seller ships

The buyer reads when the seller ships and what is on its way. Nothing of it waits for an answer, and nothing of it is a receipt.

| Rule | Where |
|---|---|
| The day the seller ships stands beside the day the buyer wants, for the order and for each line: `seller_ships_on` on the purchase order and its lines. Said, moved or cleared by the seller, it follows in the same transaction. The day wanted, the revision and `sync_state` do not move | `set_order_ship_dates_v1`, `interworkspace_tell_shipment` |
| The expected day is the seller's day of the line, else of the order, else the day wanted | `order_supply_v1` |
| A delivery is told with its day, its number among the deliveries of this order, the quantity per line of the purchase order, and the carrier and tracking code, also when they are said later. No address, person, note, lot, serial number, warehouse or cost, and no id of the seller's | `interworkspace_deliveries` |
| A delivered line that belongs to no line of the purchase order, or is counted in another unit, is left out and counted, without its words. Once the buyer agrees to the line, it is told | `interworkspace_tell_shipment` |
| Goods that came back to the seller, by a return, a correction, a credit note or a void, are said on the delivery (`taken_back`); it stays in the list | `goods_delivery_line_back` |
| On its way is what was shipped and did not come back, less all that arrived of the line, accepted or rejected, over all receipts, and never below zero. Refused goods the seller has back are taken off once. A receipt proposes that, but no more than the line has open | `interworkspace_shipment` in `counterparts_v1` |
| What arrived, the state of the order, stock, bills and postings move only with the buyer's own receipt and bill | `record_purchase_order_receipt_v1` |
| Nothing is told while the link has ended, the function is off at either side, or one of the two documents is a draft, nor to a purchase order that was cancelled or closed. The seller's command goes through all the same, and the buyer keeps what it was told | `interworkspace_tells` |
| An order that is joined, amended, sent or switched on again takes what stands then, once | the triggers on `interworkspace_orders`, `purchase_orders` and `workspaces` |
| The seller reads nothing of what the buyer was told or received | `interworkspace_side` |

pgTAP 1004, 1418, 1419 and 1442 run these rules; `scripts/linked_order_race.sh` runs what two processes do at the same moment.

### Goods credited before they left

An order, or an invoice whose goods leave with deliveries of their own, can be credited while a part of it has not left.

| Rule | Where |
|---|---|
| The pieces a credit note credits are taken in this order: those the customer returned already, those that lie here to be sent again, those that never left, and last those the customer has. Only the last come back into the stock, in whole pieces | `invoice_line_goods`, `goods_again_credit`, `invoice_credit_goods_return` |
| What was credited before it left is not left to deliver: left is ordered, less delivered, less credited before it left. It holds for the invoice, its order, late orders, the backlog and what the stock still promises. More is refused with what is left (DKJ03) | `goods_credited_ahead`, `deliver_goods_v1`, `order_goods_left`, `customer_order_delivery`, `customer_order_late` |
| A credit note whose customer keeps the goods takes nothing off what is left to deliver; a credit note marked void gives its pieces back to it | `invoice_line_credited` |
| The page of the invoice and of the order, and the delivery note, name the pieces credited before they left | `goods_delivery_facts_v1` (`credited`), `GoodsDeliverySection`, `deliveryNoteReportData` |

pgTAP 1589 runs these rules; the made-up days (`docs/testing/MADE_UP_DAYS.md`) credit partly delivered goods between every other step.

### Refused goods that are sent again

Goods the customer refused can be sent again on the order they left on, without a second invoice and without a credit note.

| Rule | Where |
|---|---|
| Whoever takes sold goods back says whether they are sent again. Without an answer nothing is open again, also for every return entered before the question was asked | `stock_return_v1` (`again` per line), `stock_reversals.goods_again` |
| It is asked where goods can still leave: they left with a delivery, and the order is neither closed nor cancelled nor its invoice void | `goods_may_go_again`, `may_go_again` in `stock_reversible_v1` |
| Yes on an order that is closed or cancelled meanwhile is refused, and the goods do not come back by that request | `goods_again_check` (DKQ16 `closed`, `cancelled`) |
| What a linked buyer accepted is not sent again: goods go again up to what was told as sent less what was accepted. More is refused with the number that may still go again, and nothing moves. Accepted goods that come back are closed and credited | `goods_again_accepted`, `goods_again_room`, `goods_again_check` (DKQ16 `accepted,<number>`), `again_most` in `stock_reversible_v1` |
| A return answered with yes is not corrected any more once its order is closed or cancelled: the goods would be with the customer, and nobody would invoice them. Any other return is corrected as before | `goods_again_check` (DKQ16), `goods_again_movements` |
| Delivered is what left less what came back to be sent again. What is left to deliver, late orders, what the order still needs, and what a rest closes at follow from it | `goods_delivered`, `order_goods_left` |
| A line whose pieces the document names goes again whole or not at all (DKJ04); the delivery names the pieces the customer has | `goods_again_check`, `goods_delivery_tracking` |
| A credit note over such goods takes them off what is open first, then what never left, and only then brings goods back. A credit note marked void opens them again | `goods_again_credit`, `invoice_credit_goods_return`, `goods_again_credited` |
| The invoice stands. The goods it counts are those the customer has; goods that came back and left again count once | `sales_contribution_left` |
| A linked buyer is told per delivered line how much of what came back is sent again (`again` beside `taken_back`). Its line then has that much open again, never more than it refused, and a complete order is partly received again | `interworkspace_tell_shipment`, `interworkspace_replaced_settle` |
| What the buyer accepted and refused stays as it was entered. What is open of a purchase line is what was ordered, less accepted and refused, plus the refused goods for which others come | `purchase_order_lines.replaced_quantity`, `purchase_order_arrival_state` |
| A purchase line that ever arrived, also one refused in full, stays the line it is: it is not taken out and does not become another item, description or unit. Its quantity goes down to what was accepted, and the refused goods for which nothing comes | `change_counterpart_v1`, `interworkspace_line_moves` (DKQ19 `received`) |
| An order is cancelled when all that left is back to be sent again; what is out, or came back for good, still counts. The buyer of a linked order is then asked to cancel its own. Where the buyer's order is complete or closed it could not follow, and the cancellation is refused | `cancel_customer_order_core` (DKQ03, with `buyer_done`) |
| A closed or cancelled purchase order stays as it is, and so does one whose seller cancelled, until its buyer answers | `interworkspace_replaced_settle` |
| A return and a receipt of the same goods at the same moment: one waits for the other, and whichever is first, the refused goods are open again. The buyer's order is held by its id before its state is read | `interworkspace_replaced_settle`, `record_purchase_order_receipt_v1` |
| The return holds the invoice and the order before it asks, as a delivery and closing the rest do | `goods_again_hold` |

pgTAP 1486 and `three_businesses.sql` run these rules; case G of `scripts/linked_order_race.sh` runs a return beside a delivery and beside a receipt, and its correction beside a cancellation.

## An order with a business on another server

A purchase order goes to a supplier on another DesKilo server, over a link both agreed to, and the answer comes back. Each server keeps
its own row in `remote_orders` under the same `order_ref`. Both switch on `businessesOnOtherServers`, the seller also `salesOrders`.

| Rule | Where |
|---|---|
| Only the terms go over: `reference`, `issued_on`, `wanted_on`, `currency`, `net_cents`, `delivery` and `lines`, with a fingerprint over all of them. No note, no person, no id of the buyer. At most 100 lines | `remote_order_terms`, `remote_order_terms_ok` (DKR18) |
| Sending gives the order its number and makes it sent. While it is under way or confirmed it goes no other way, by e-mail neither | `remote_order_send_v1`, `remote_order_no_other_way` (DKR19) |
| The buyer reads `sending`, `received`, `confirmed`, `declined`, `withdrawing`, `withdrawn` or `check`; the seller `open`, `confirmed`, `declined`, `withdrawn` or `check`. `check` names a reason and waits for a person | `remote_orders_v1`, `remote_order_seen_v1`, `my_waiting_v1` |
| At most as many orders of one connection wait for an answer as the seller set in `sales.open_orders_per_connection`; an order that has to be looked at counts until its draft is answered. The next one makes no draft, the buyer reads why and may send it again later | `remote_order_placed`, `remote_order_settled`, pgTAP 1533, `scripts/open_orders_race.sh` |
| An order makes one draft at the seller, however often it arrives. Another currency makes none and is told; the buyer may then send it another way | `remote_order_placed` |
| A line finds its item by the code the buyer names. Where it finds `no_item`, `several_items`, a missing variant or an unknown unit, a person chooses, or leaves it as it is written | `remote_order_line_found`, `remote_order_line_choose_v1` (DKR20, DKR23) |
| The seller confirms the terms it was sent and no others: lines, quantities, prices and days of the draft must be those. VAT rate, notes and address are its own | `remote_order_confirm_v1`, `remote_order_draft_same` (DKR21) |
| Declining needs a reason, which the buyer reads. The draft is discarded, and the purchase order is a draft again with the same number | `remote_order_decline_v1`, `remote_order_reopen` |
| The buyer takes back what is not confirmed. Where a withdrawal meets a confirmation, what the seller decided first holds on both sides | `remote_order_withdraw_v1`, `remote_order_withdrawn` (DKR22) |
| A paused link holds the messages; an ended one closes what is open, and both documents stay. New keys carry an order under way on, and it still counts once | `remote_orders_link_ended`, `business_outbox_take` |
| Nothing here makes a bill, moves goods or books a payment | `scripts/business_exchange_check.sh` |

## What is still needed

An order says per goods line what it still needs, before and after it is confirmed. Asking reserves nothing and writes
nothing, and confirming stays possible whatever the answer.

| Rule | Where |
|---|---|
| What is left to deliver of a line is what is there, what is on its way and what is still needed, together. Of a draft every goods line is left whole | `order_supply_v1` |
| There is what the real places of the business hold, all of them, after the promises to other confirmed and invoiced orders. Goods at a supplier, at a customer, on the road or lost are not there | `order_supply_v1`, `stock_real_site` |
| On its way is what is left of the purchase orders that were sent, after what the other orders still take of it where the shelf does not cover them, with the earliest day one of them names. A purchase draft brings nothing yet | `order_supply_v1`, `stock_outlook` |
| What purchase drafts hold of the needed goods is a part of what is still needed and told beside it, shared by the lines in their order and never more than is needed. A draft line in a unit that cannot be converted adds nothing. When exactly one draft holds something of the order, the answer names it | `order_supply_v1`, `stock_outlook` |
| Two lines of one item share what is there and on its way, in the order of the lines. Stock is counted per item, also for a line that names a variant | `order_supply_v1` |
| The figures are in the item's stock unit. When a unit of the item cannot be converted, on the order, on another order or on a purchase order that was sent, only what is left is told, in the unit of the line | `order_supply_v1` |
| A return order, an order that was cancelled or whose rest was closed, an order without goods and a business without stock management answer nothing | `order_supply_v1` |
| Whoever reads orders and may see the stock, manage it or buy may ask; anyone else, and anyone who names an order of another business, is refused | `order_supply_v1` (DKN01) |
| Whoever may buy also reads the offers for what is needed and stands in no purchase draft yet: every active article of an active supplier, with the quantity after its minimum and multiple, its price in its own currency, and the day it would arrive against the day wanted. What is unknown is told as unknown | `order_supply_offers` |
| The purchase draft takes the article that was chosen, or the preferred one when none is named | `create_replenishment_draft_v1` (DKG11) |

## What a quote or an order is estimated to earn

The net sale less the known cost of its goods, without freight, labour and tax. It is worked out when it is asked for
and never stored, printed, exported or sent.

| Rule | Where |
|---|---|
| Goods that left cost what they had cost when they left. What is still to deliver comes first from what lies free of the item, at the cost recorded there, then from the item's preferred article at its recorded price | `sales_contribution_v1`, `sales_contribution_left` |
| A quote that became an order counts that order's deliveries and promise as its own, so both say the same | `sales_contribution_v1` |
| A cost that is not recorded, stands in another currency or in a unit that cannot be converted is never guessed: the answer is not complete, has neither a sum nor a percentage, and names per line what has no cost. A line without goods has none | `sales_contribution_v1` |
| A line of a draft that is not finished leaves the net sale open | `sales_contribution_v1`, `sales_contribution_draft_net` |
| A return order, a cancelled document, a document without goods and a business without stock management answer nothing | `sales_contribution_v1` |
| Whoever reads the document and may see costs may ask; anyone else, and anyone who names a document of another business, is refused | `sales_contribution_v1` (DKN01) |
| The page asks when the line is opened, not before. Closed it holds no figure, and it is closed on every visit | `SalesContributionSection` |

## Evidence

- `supabase/tests/database/872_order_status_transitions.sql`: the whole transition table.
- `supabase/tests/database/873_order_status_counts.sql`: the counts, the filter and the open change.
- `supabase/tests/database/874_order_history.sql`: the history, who cancelled, the pages, and who may read it.
- `supabase/tests/database/875_order_header_store.sql`: the header store.
- `supabase/tests/database/876_order_type.sql`: the kind, its default, when it may change, the project order and the
  filter by kind.
- `supabase/tests/database/877_order_return.sql`: what a return order names and takes back, and that it is never
  delivered or invoiced.
- `supabase/tests/database/878_order_currency.sql`: the currency stated, refused and fixed.
- `supabase/tests/database/879_order_currency_readers.sql`: revisions written before, the list and the order of a quote.
- `supabase/tests/database/880_payment_method_governed.sql`: the one list of methods, the customer's usual method and
  who may set it, and the payments that keep to the list.
- `supabase/tests/database/881_order_payment_method.sql`: the method a new order takes, names, keeps and freezes, and
  that its invoice states it.
- `supabase/tests/database/957_invoice_payment_method.sql`: the method on the draft and the invoice, after an amendment,
  none without an order, outside the signature, and never changed on an issued invoice.
- `supabase/tests/database/882_order_payment_state.sql`: the payment read from the invoice through its states, a
  reversal, and who may read it.
- `supabase/tests/database/927_order_deposit.sql` and `928_order_deposit_books.sql`: the deposit invoices of an order, and the
  money once in the VAT return, the postings and the source of the French report. `scripts/order_deposit_race.sh` runs what two
  people do at the same moment.
- `supabase/tests/database/865_order_advance.sql`: money received before the invoice: once per request, within the total,
  its credit through invoice, assignment, cancellation, move and return, who may, and another business refused.
- `supabase/tests/database/890_customer_contacts.sql`: a customer's contacts saved, preferred, retired and erased,
  who may, and that another business reads and writes none.
- `supabase/tests/database/891_order_contact_suggestions.sql`: the suggestions, their order, and the published card of
  a linked business.
- `supabase/tests/database/892_order_contact.sql`: the contact an order names, copies, refuses and freezes.
- `supabase/tests/database/850_order_line_origin.sql`: the origin each line of an order made from a quote names,
  kept through renumbering and reordering, and read for an order made before.
- `supabase/tests/database/851_order_line_origin_kept.sql`: a changed or new origin refused, a line removed, the
  origins through amendment and confirmation, and the order's quote that never changes.
- `supabase/tests/database/853_order_requested_dates.sql`: the day wanted of the order replacing its lines', kept and
  cleared, and carried from a quote.
- `supabase/tests/database/854_order_ship_dates.sql`: the ship days set, replaced, refused, at their version, by whom.
- `supabase/tests/database/855_order_ship_dates_amended.sql`: the ship day of a line an amendment removed.
- `supabase/tests/database/856_order_late_filter.sql`: the late orders, listed while goods are left to deliver.
- `supabase/tests/database/893_order_line_price.sql`: the price configured for a line, by customer, date, unit, variant,
  currency and feature.
- `supabase/tests/database/894_order_line_prices_kept.sql`: the prices a save takes and keeps, the accepted ones, those an
  amendment keeps, and the confirmation and sending refused when one moved.
- `supabase/tests/database/896_order_discount.sql`: the discount on the order in place of the negotiated price, taken off
  once through saves, amendments and confirmations, its rounding, shape and maximum, the totals and the invoice.
- `supabase/tests/database/960_order_handover_address.sql`: the defaults, the address copied and kept, the confirmation
  refused without one, the warning with the VAT as it was, and a quote that gives both to its order.
- `supabase/tests/database/961_line_delivery_address.sql`: the address of a line, one delivery per address, the address a
  delivery keeps, an order that leaves whole to two addresses, and who says the carrier.
- `supabase/tests/database/897_order_charges.sql`: the codes, the split over the rates, a rate of its own, the free amount, the
  stop at each level, what was declined, an app that knows no charges, and the same charge on quote, order and invoice.
- `supabase/tests/database/895_partial_delivery.sql`: the policy at its five levels, the stopped line and the stopped
  order, a delivery sent again, what is left, the backlog and who may read and set a policy.
- `supabase/tests/database/717_sales_orders.sql`: drafting, confirming, amending and the rights.
- `test/features/money/customer_order_status_test.dart`: the words, the counts and the history card.
- `test/features/money/customer_order_type_test.dart`: the kind picker, the titles and the filter by kind.
- `test/features/money/customer_order_currency_test.dart`: the currency read, shown on the list, the order and the
  editor, and the list's totals per currency.
- `test/features/money/customer_order_contact_test.dart`: the contacts in the customer's record, the contact picker
  of the order, Save as contact, and the address the confirmation is shared to.
- `test/features/money/order_dates_test.dart`: the line days read, the line fields locked while the order's day is set,
  the ship days and the late list, and the print of both days.
- `test/features/money/quote_dates_test.dart`: the quote's day wanted set, cleared, reloaded and refused in its editor,
  and carried to the order.
- `test/features/money/order_line_origin_test.dart`: the quote line each line names in the editor and on the order's
  page, through a move and Renumber.
- `test/features/money/line_price_test.dart`: the price source read, sent, kept beside frozen lines, refused and printed.
- `test/features/money/line_price_screens_test.dart`: the source in both editors and pages, a typed price and its reset,
  a price that cannot be read, and a changed price seen before anything is confirmed or sent.
- `test/features/money/order_discount_test.dart`: the discount read, typed, sent, refused, asked for with the lines'
  prices and printed, and what the negotiated price would be.
- `test/features/money/order_partial_delivery_test.dart`: the control at its levels, the locked line of the delivery
  sheet, the list's filter and what is left to deliver, and none of it without goods deliveries.
- `test/core/demo/demo_line_prices_test.dart`: the Demo's prices by the same rules.
- `test/core/demo/demo_order_discount_test.dart`: the Demo's discount on an order by the same rules.
- `test/features/money/customer_order_payment_test.dart`: the usual method in the customer's editor, the method a new
  order shows and takes, the payment on the order and the list, and the method in the print.
- `test/features/money/invoice_payment_method_test.dart`: the sentence on the invoice in five languages, none without a
  method, and the Demo's invoice of an order.
- `packages/deskilo_invoice_model/test/payment_means_test.dart`: the code of each method in both formats and every
  profile, and the document without a method byte for byte as before.
- `supabase/tests/database/991_order_supply.sql`: what is there, on its way and needed, the offers, who may ask, and the
  purchase draft from the article that was chosen.
- `supabase/tests/database/992_sales_contribution.sql`: the estimate of quotes and orders, what is missing, and who may ask.
- `test/features/money/sales_contribution_test.dart`: the closed line on both pages, its figures, what is missing, who
  finds no line, the failure, an older server, and the Demo's.
- `test/features/money/order_supply_read_test.dart`: the answer as the app reads it, and the Demo's.
