<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Stock operations — reading the goods ledger exactly, a bounded page at a time

## Baseline

- Refs: #4161 (the exact quantity and the bounded Stock reads), #3823 (the goods epic), #3824 (the S1 ledger this reads).
- Refs also: #4169 (the configuration commands, `supabase/migrations/0836_stock_configuration.sql`; dimensions, variants and the supplier's article, `supabase/migrations/0837_stock_variants.sql`).
- Canonical sources: `supabase/migrations/0747_stock_ledger.sql` (the ledger, its balances, `stock_reader` and the first reads), `supabase/migrations/0833_stock_reads_paged.sql` (the paged reads), `packages/deskilo_money_kernel/lib/src/exact_quantity.dart` (the quantity), `lib/features/stock/domain/stock_page.dart` (what a reader makes of a page).

This page states the READ side and the CONFIGURATION side (the items' stock metadata, the package units and codes, the places). Writing the ledger (receipts, sales, returns, counts) belongs to the leaves that add those workflows, which extend this page rather than start another.

## Concepts and identity

| concept | meaning | identity |
|---|---|---|
| stock movement | a quantity of one item (and lot) moved between two places at an instant; append-only history | `stock_movements.id`; unique per request, line and part |
| balance | what the movements add up to for one item, lot and place | `stock_balances` row: item, lot (or none), place |
| exact quantity | a signed value of at most six decimals, `numeric(18,6)`, `|v| <= 999999999999.999999`; it carries no unit, price or right | the value itself; canonical text has one spelling |
| entered quantity | what the person typed, with its unit, kept beside the converted one | on the movement |
| persisted quantity | the entered quantity converted once to the inventory unit and rounded once to six decimals | on the movement; a client never converts again |
| stock revision | the version of one item's stock metadata (`services.stock_revision`) or of one place (`stock_locations.revision`) a save must name | on the row; moves by one with each saved change |
| package unit | a unit of one item with its own factor to the item's inventory unit, as a fraction | `item_units` (item, unit); never a registry unit |
| dimension, value | a dimension of the business (Colour) and one of its allowed values (Red); a value is deactivated, never deleted | `item_dimensions`, `item_dimension_values` (workspace, id) |
| variant | one value per dimension for one item, unique per item by its canonical combination; it shares the item's inventory unit and supply nature | `item_variants` (item, canonical) |
| supplier article mapping | a supplier's article reference, with an item, a variant and one of the item's package units, saved explicitly | `supplier_item_mappings` (supplier, article reference) |
| composition | what one inventory unit of an item, or of one of its variants, is made of | `item_compositions` (item, variant or none, revision) |
| frozen factor | the factor a movement was entered with, kept on the movement | `stock_movements.entered_factor_num/den` |
| page | at most 200 rows of one read, with whether anything follows | none: it is a view, not a record |
| cursor | the position after the last row of a page: the keys of that row and a version | none: sent back unchanged, valid for the filters it was made with |

## Relationships and cardinalities

| question | answer |
|---|---|
| For one stock row, how many businesses? | exactly one; every row carries its workspace |
| For one request, how many rows? | between 0 and the bound asked (1 to 200), never more |
| For one page that is not the last, how many continuations? | exactly one cursor |
| For one movement, how many causes? | none or more of: a receipt line, a purchase line, an event, an invoice |
| For one balance, what does it equal? | the sum of the persisted quantities of its movements, not a re-conversion of what was entered |
| For an item with no lot, what is its unit cost? | unknown (null), never zero |
| Who sees what goods cost? | a caller holding viewFinances or managePurchases; everyone else reads the movement without it |

## Configuration

| question | answer |
|---|---|
| Who writes the configuration? | a member of the business with manageStock, the feature on; a person who only sees the stock, a manager of services and prices, another business and a delegated assistant session write nothing (DKN01); the feature off refuses (DKG01) |
| What does a save name? | the revision it read and a request id; a stale revision changes nothing (DKG10); the same request id with the same body answers what it answered, with another body it is refused (DKG07) |
| How is an invalid content refused? | DKG11, with the field (`units[0].factor_den`, `codes[1].code`, `parent_id`) and the reason (`factor_invalid`, `registry_unit`, `unit_duplicate`, `default_purchase_twice`, `dimension_mismatch`, `code_duplicate`, `gtin_length`, `gtin_check`, `location_cycle`, `location_parent_foreign`, `location_occupied`, `location_has_children`, `location_default`, `location_virtual`, `stock_on_hand`) as JSON in the detail, so the screen shows it under that field |
| What may change once movements exist? | a package unit's factor (the movements from then on use it); not the inventory unit or the tracking (DKG08) |
| Does a factor change reinterpret old quantities? | never: each movement freezes the factor it was entered with; a movement before 0836 reads null, not an invented factor |
| What happens to a place? | it is deactivated, never deleted (a delete with history is refused, DKG08); it cannot go under itself or its own descendant, under another business's place or a virtual one; it is not deactivated while it holds stock or has active children; the default place (MAIN) and the virtual places are not edited |
| Do variants take part in the ledger? | yes: a movement names its variant, a lot belongs to one variant, and the balance is one row per item, variant, lot and place (nulls not distinct): five red and three blue at one place are two balances, and four blue are not taken from three blue although six are there. An item without variants has variant_id null on every row and every amount and answer is as before (the released 410 test runs unchanged) |
| What happens to a variant's combination and to a dimension's values once used? | a variant that something names (a movement, a balance, a lot, a code) keeps its combination (variant_in_use); a value left out of a dimension is deactivated, so a variant that names it keeps its label; labels are not unique across dimensions, ids are |
| What if an item has variants and a move, a sale or a shelf count names none? | refused (DKG12): an item with active variants is never moved, sold or counted without one; its count is kept per variant, and a sale of it is refused until its line carries the variant. Variants are not added to an item that holds stock without one (stock_without_variant), a variant with stock is not deactivated (variant_has_stock), and a package unit a supplier mapping names is not removed (unit_in_use) |
| When is an item tracked by lot or expiry? | when the business asks for the `stockLots` feature (under the goods ledger, off by default) and the item has no movement yet: the first movement fixes the tracking (DKG08). Off: the editor offers no tracking and what was recorded stays as it is |
| Does a name bind a supplier's article to an item? | never: the mapping is an explicit save with the supplier, item, variant and unit of the same business, one mapping per supplier article, and it survives the supplier's display name |
| Does a stock right edit a service's name or price? | no: the item is the service, and its name and prices stay under manageServices |

## Receiving a delivery into stock

A delivery of a purchase order (`record_purchase_order_receipt_v1`, 0684) is recorded independently of stock and stays valid with the feature off. With `stockReceiving` on (under the goods ledger, off by default; turning it on waits for #4170 G4-A), its lines are put away once: `put_away_receipt_v1` and `record_receipt_and_put_away_v1` (the delivery and its put-away in one transaction, 0684's function called unchanged under a request id derived from the command's).

| question | answer |
|---|---|
| Who may, and when? | a member who holds managePurchases AND manageStock, with purchases, purchaseOrders, stockManagement and stockReceiving all on; a delegated assistant session and an unauthenticated caller are refused (DKN01); the feature off answers DKG01 |
| What is frozen when goods are put away? | `stock_receipt_allocations`, insert-only: the receipt line, the item, the variant, the entered unit and quantity (in the order line's unit), the exact factor, the inventory quantity (entered times that same stored factor, rounded once), the lot, the place, the movement, and a snapshot of the order reference, the supplier's name and the line text. A later edit of a unit, a mapping, a barcode, a price or a catalogue name cannot reinterpret it |
| Why are the supplier's name and the line text frozen? | deliberate: they are the business's purchase records, kept like invoices; they leave only with the business itself (its own deletion), never by a correction. A correction is appended |
| Can more be put away than arrived? | never: the receipt lines are locked, in one order, before the already-put-away quantity is counted, so two request ids cannot together exceed the received quantity (`over_allocated`) |
| Which lots? | each put-away group makes a NEW lot; a client never names an existing lot of a supplier delivery; two deliveries make two lots even with the same external label. A tracked item needs its lot code, an item tracked by expiry its date (a past date is kept as entered: it is a captured date, not a certification) |
| What is the cost of a lot? | never guessed: `cost_state` known (with its source, `entered` or the explicit `order_price`) or unknown. A lot with no cost assertion is unknown, a known zero stays zero. The movement of an unknown lot has no unit cost, the value on hand leaves such rows out of its total and counts them (`rows_without_cost`), and a trace shows the lot's total cost as null, never 0. The order price converts by the rate between the currencies' major units and each currency's own minor digits (yen has none); a rate for an order in the business's own currency, or one at or below zero, is refused |
| What if a request names a line twice? | a receipt line id and a line number that disagree are refused (`line_conflict`); the lines are resolved once and the locked id is the one used; a malformed id, quantity or rate is a refusal of its field, never a raw cast error |
| What cannot be edited or deleted? | a receipt, its lines, an order that received goods and an allocation: history is appended, never edited (DKG08), until the business itself is deleted |
| Who reads the allocations? | managePurchases or viewFinances, like the receipts they come from (they name the order and the supplier) |
| What if the supplier sends others for refused goods? | the line has them open again (`replaced_quantity`), and what was accepted and refused stays as it was entered: open is ordered less accepted and refused, plus those for which others come. A linked supplier says it by its own return; on every other order the buyer says it with the delivery (`"again": true` on the line) or later, for a line and as the figure that is to stand (`purchase_order_goods_again_v1`): never more than was refused, never less than already arrived in their place, 0 takes it back (DKX12). On a linked order the buyer is refused (DKG32 `linked`), on a closed or cancelled one too |
| What is not yet possible? | changing an unknown cost to a known one later is a follow-up (nothing rewrites a lot's cost today) |

Evidence: `supabase/tests/database/490_stock_receiving.sql` (receipt with receiving off, two cartons of twelve, frozen factor, a retried request answers the same ids, 12 then 13 refused then 12, mixed stock/service/free-text lines, known/unknown/zero cost, the order price in dollars and yen, lot and expiry metadata, red and blue, rollback of the combined operation, permissions, immutability, an edited unit not reinterpreting an allocation, the delete of the business), `scripts/stock_receipt_race.sh` (two sessions putting away 18 of 24), `test/features/stock/supabase_stock_receiving_commands_test.dart`.

## One path: transfers, take-out, loss and the legacy bridge

Every finalized stock effect goes through ONE internal function (`stock_apply_lines`): `stock_move_v1` keeps its signature and calls it, and so do the typed commands. It locks every item of a request in id order first (two opposing requests cannot deadlock), checks the reason against the places, flags an expired lot and answers one entry per part (the line, the part, the lot, the movement). Sale mode (a commercial fulfilment) is NOT delivered here: it waits for #4162, #4163, #4165 and #4166, and the generic move refuses `sale`/`return_*` without their commercial source.

| question | answer |
|---|---|
| What is a site? | **until #4293 gives the site its own level, a site is the root ancestor of a place (a place with no parent)**; #4293 replaces this definition, and one-step transfers and the receiving place check then read the site level instead |
| Which reason fits which places? | receipt: from a supplier to a real place; transfer: between two real places (one step only inside one site); consumption and loss: from a real place to the loss place; adjustment: between a real place and the loss place; opening: with the opening place; sale: a real place to the customer place with an event or invoice source; return_in: customer to a real place with an invoice; return_out: a real place to the supplier with its receipt or purchase line. Anything else is refused (DKG11 `reason_places`) |
| How do the goods on the shelves on the first day come in? | `stock_move_v1` with the reason `opening`, from the opening place to a real place, by whoever holds manageStock and approveStockAdjustments. A line brings a `new_lot` with `total_cost_minor`, or with `cost_state` "unknown" and nothing else about its cost: the goods count, and the stock value says that a cost is unknown (never 0). Neither, or both, is refused. `stock_never_moved_v1` answers what can still be entered that way: each item, or variant of an item, without a movement (`supabase/migrations/1380_opening_stock_with_cost.sql`) |
| How do goods move between sites? | in two steps: LOAD (`stock_transfer_load_v1`) moves them to the business's in-transit place (kind `in_transit`, one per business, counted, owned by this command: nothing else may move to or from it) and remembers each lot and quantity (`stock_transfer_lines`); RECEIVE (`stock_transfer_receive_v1`) moves them onto a place of the destination's own site, all or in part. What is not received stays in transit and visible; the sum over source, transit and destination is unchanged at each step. A transfer has one source place and one request identity per step. Two steps are for goods that change site: a load onto a place of the source's own site is refused (`same_site`). The in-transit place is the system's: one per business (a unique index), never created, edited or put away into by a person (a place already called TRANSIT does not stop the system taking `TRANSIT-1`). Receiving never asks for the expiry acknowledgement again: the lot left the source with its own |
| Who may, and what must be on? | a member with manageStock in a native (not delegated) session, stockManagement on. Consumption and loss also need `stockTakeOut` (off by default, under the ledger); transfers and receiving do not; the generic `stock_move_v1` asks for it too when the reason is consumption or loss, and refuses an assistant (delegated) session like the typed commands |
| Is a quantity ever clipped? | never: less than asked refuses the whole request (DKG03) and moves nothing. The one explicit policy is `stock.allow_negative` (off by default, in the Stock settings): an untracked item may go below zero at a place, a lot never does. The legacy confirmation bridge follows the same setting |
| What does the legacy confirmation (a validated sale charge) take? | exactly the charge's quantity, from MAIN and the places inside it (MAIN first, then its children by code, lots soonest-expiry first); less there refuses the confirmation with the named code (DKG03) saying what is there; an item with variants is refused as that (DKG12, the sale must name its variant); the refusal carries a JSON detail (`scope` main_store, `item_id`, what is `held`, what was `asked`) for the screen that says it and links to the Stock page of that item; it never takes a lot past its date (what is left being only expired is refused as that, DKG15); it locks the item first like every stock command. Never a guess across other sites. With the feature off after the ledger exists the bridge confirms and leaves the count and the history alone |
| What about a lot past its date? | taking it (consumption, transfer) needs an explicit acknowledgement on the line (`expired_ack`, else DKG11 `lot_expired`); writing it off as a loss needs none. A tracked item is taken from a lot the operator names; `stock_fefo_proposal_v1` proposes the lots, soonest expiry first, and flags the expired ones. No food-compliance claim is made |
| What is `services.stock` once the ledger exists? | a read-only mirror: the first activation of stockManagement imports the old shelf count exactly once (`workspaces.stock_initialized_at`); from then on a write of the count from outside the ledger is refused (DKG13), whether the feature is on or off. Switching the feature off keeps every quantity and movement and refuses stock-affecting legacy writes; switching it on again resumes the ledger and reconciles nothing from a rounded counter |
| What about a configuration file with counts? | once the ledger exists the import ignores the file's counts (the ledger is the truth; an item new from the file is stocked, with no count); before it, the file's counts are the shelf counts the first activation imports |
| How is a lost response recovered? | by the request id: the same id with the same body answers what it answered (no second effect), another body is refused, and `stock_command_outcome_v1` reads what a command of this family (transfer, load, receive, consumption, loss) answered for the CALLER'S OWN request, with the feature the command itself asks for, without running it again |

Evidence: `supabase/tests/database/495_stock_paths.sql` (the generic reason matrix and the system in-transit place; a replenishment inside a site, exact and fractional and converted by a carton's factor; between sites only through transit; all-line rollback and no clipping; the legacy bridge taking exactly from the place inside MAIN and refusing when short; the negative policy for an untracked item and never a lot; consumption and loss with replay, a different body refused, expired lots and the proposal; stockTakeOut off; a transfer loaded, received in part, retried and received in full with the sum unchanged at each step; one source place; the outcome of a request; the count refused and off/on again changing nothing; the member who only sees the stock, the delegated session, another business and the ledger off), `scripts/stock_transfer_race.sh` (opposing multi-item transfers never deadlock; the last stock is taken once).

## What an item is made of

Behind `stockRecipes` (under `stockTakeOut`, off by default). Saved with `manageServices` or `manageStock`; read by them and with `viewStock`.

| question | answer |
|---|---|
| What is a composition? | the components of one inventory unit of an item, or of one of its variants: item, variant, quantity, unit and waste in percent, added on top of the quantity. A variant without one of its own is made by the item's |
| What is a revision? | each save of `save_item_composition_v1` writes the next one, valid from its day. A revision is frozen: neither it nor its parts are ever changed or deleted, a change is a new revision, and one without parts makes the item an ordinary one again. The save names the revision it was made from; one that is no longer the newest is refused (DKG10), and a repeated request id answers with the revision it wrote |
| What may a component be? | goods of the same business, each item and variant once in a list, with a variant where the goods have variants, in a unit that converts to its inventory unit; never the item itself, at any depth. The number of levels is limited by `item_composition_levels_max` |
| Has a composed item stock? | no: while its own places hold some, a composition is refused, with the quantity for whoever may see the stock |
| How many can be made? | `item_compositions_v1` takes the item apart down to goods with stock, over every level and with the waste, and compares with what the business's real places hold; the scarcest decides. Said only with `viewStock` or `manageStock`; null when a unit lost its factor, never a guess |
| What does a sale take? | the components, all or none, on each of the four paths (invoice, till, delivery, confirmed charge): the quantity sold in the item's inventory unit, taken apart over every level. All parts of a line are one call of the one writer of the stock. A part too small for six decimals is left out. The function `stockRecipes` switches the editor, not the sale: what is composed sells its components with it off too |
| Which revision counts? | the newest one valid on the day of the sale: today, and for a sale synced from a till that was offline the business's day it was made. Each movement of a component keeps it in `stock_movements.composition_id`, which only the sales commands set (DKG11 from any other door) and which is null for a plain item |
| A sale of a day before the first composition? | the item itself, as the plain item it was that day: it moves, or is refused for a shortage |
| What does a till that was offline do? | `counter_offline_sync_v1` sells each sale of its queue by the composition of that sale's day. A sale with a short component, or one whose unit lost its factor, is recorded as refused (`refused:DKG03`, `refused:DKG02`) as for a plain item, moves nothing, and stays refused when the queue is sent again |
| Which variant? | the one the line names on an invoice, a delivery and at the till: by its own composition, else by the item's. A charge has no field for one: an item sold in variants is refused (DKG12), and one whose variants are all retired sells by the composition of the item. The till names none either, connected or not: an item in variants is refused there (DKG12), composed or plain |
| What is locked? | the compositions of the business (shared, against a save), then the sold items and all their components of the whole document in one statement, in id order |
| Which lots? | the first to expire first; a lot past its date is never taken |
| What refuses a sale? | the code and detail each path has for a plain item, with the component's name in the hint: not enough (DKG03, DKG15 for a charge when only expired goods are left, DKI01 `stock_not_enough` on an invoice), a unit without a factor (DKG02, DKI01 `unit` on an invoice), a component tracked piece by piece, whose pieces no sale can name yet (DKG25 at the till and for a charge, DKI01 `stock_pieces` on an invoice, DKJ11 for a delivery). A pick on a composed line is refused (DKJ10, `malformed`). Nothing moves |
| What comes back? | what the sale took, read from its movements, never today's composition. Per component (item and variant) the share of the line that comes back, at six decimals; the return that completes the line brings back all that is still out, so all returns together are the sale. The stock door returns one movement at a time |
| When part of a component is back already? | the counter refuses more than the scarcest component allows (DKL08, `already_back`); `left` is how much of the sold unit can still come back, rounded down to six decimals, and a return of exactly that passes |
| What if it was sold before it was composed? | the item itself comes back: its movement names no composition |
| May a composed item be stocked? | no: receiving, putting away, transferring, opening stock, taking out, a count and a count plan are refused (DKG11, field `item_id`, reason `composition_not_stocked`). A return is not |
| What do the readers say? | `services.stock` is null, the keys of the till say how many can be made, an order's need, the low-stock list and the delivery's picks leave it out, and the margin counts what was sold at the cost of its components: an estimated contribution (`sales_contribution_v1`) by the lots that left, the item figures (`kpi_item_margins`) of a charge by the bills of the components. One component of unknown cost makes the margin unknown |

Evidence: `supabase/tests/database/905_item_composition.sql` (the rules on the server), `909_composed_items_sold.sql`, `915_composed_items_returned.sql` and `916_composed_items_on_documents.sql` (selling and returning), `919_composed_items_proofs.sql` (a sale made offline, a lost unit, variants, the margin), `scripts/composed_item_race.sh` (two tills, and a sale beside a save), `test/features/stock/item_composition_page_test.dart` (the card and the form at 390 and 1440: every refusal at its line, an older revision, a lost answer), `test/core/demo/demo_item_composition_test.dart` (the Demo).

## Reorder points, low-stock alerts and the replenishment list

Behind `stockReorder` (under `stockManagement`, off by default). Set with `manageStock`, read with `manageStock`, `managePurchases` or `viewStock`, a draft order made with `managePurchases`; an assistant session does none of it.

| question | answer |
|---|---|
| What is a point? | `stock_reorder_points`: at one site, for one item (or one variant; none = the item as a whole), a `reorder_point` (exact, inventory unit) and optionally a `reorder_quantity` (what to order) or a `target_quantity` (order up to it, above the point), never both. One point per item, variant and site. An item without a point is never low. Written only by `save_stock_reorder_point_v1` (idempotent by request id, stale revision refused, what the point is for never changes) |
| What is a site here? | the root place of a tree (`stock_site_of`): the points follow that function when #4293 gives the site its own level |
| What is low? | what the site's real places hold of the item is at or below the point; goods in transit and in virtual places are not counted; read from the ledger, never stored |
| What raises an alert? | one inbox event `stock_low` per point while it stays low (the owner is its actor and subject; one open notice per point is held by a unique index): opened when a movement or a save finds the point crossed, ended with the time when the stock rises above it; a repeated movement while low changes nothing; a new alert opens when it is low again. Read with `manageStock` or `managePurchases`; not the owner's own data (left out of the personal export) |
| Is the movement path slower? | the trigger leaves at once for an item with no active point, and for a movement between places that are not real places of a site |
| What is on its way? | `stock_outlook`, per item in its inventory unit: on order (sent and partly received purchase orders: ordered less accepted and rejected), in draft orders, promised (left to deliver on confirmed and invoiced customer orders). A line in a unit with no factor is counted as unread, never guessed. With one active point per item, projected = on hand + on order − promised, and the row is listed when on hand or projected is at or below the point; with several points the figures hold for all places and change no proposal. The alert keeps to what is on hand |
| What does the replenishment list say? | the low rows with what to order (the reorder quantity while projected is at or below the point, or what projected misses up to the target), grouped by the supplier whose article is `preferred` for the item (one per item and variant; a variant's own wins over the item's), in the article's purchase unit rounded up to whole units; rows with no preferred article are listed as "no supplier chosen"; a low row a sent order covers is listed as on its way |
| What is the draft order? | `create_replenishment_draft_v1`: a DRAFT purchase order for one supplier from lines that are that supplier's preferred article, with the article's price, purchase description, minimum, order multiple and the longest lead time, never sent; a line with no price in the order's currency stays at zero and is counted (`without_price`); the same request answers the same order |

Evidence: `supabase/tests/database/498_stock_reorder.sql` (the point and its refusals; one alert while low, ended above, a new one when low again; two sites with their own levels; a second business sees nothing; the list in whole purchase units; the draft and its replay; the three figures, the units and the supplier's terms) and `scripts/stock_transfer_race.sh` (two sessions crossing one point give one alert).

## Tracing goods to documents and payments, and the operational value

Three reads (`supabase/migrations/0865_stock_goods_trace.sql`, #4173): `stock_goods_trace_v1` (from a movement, or from a lot), `stock_document_goods_v1` (from an order, a bill or a supplier payment) and `stock_valuation_v1`. They write nothing: opening a trace performs no receiving, issuing, settling or returning.

| question | answer |
|---|---|
| What is followed? | only relations that are RECORDED: movement, receipt line, receipt, order (the put-away allocation freezes the order's reference and the supplier's name), the bills whose `purchase_order_id` names that order, each bill's obligations, each obligation's settlement allocations and reversals with their payments. Nothing is matched on a name, a date or an amount |
| Cardinality? | an order lists ALL its bills (at most 50, `truncated` says more), a bill its obligations, an obligation its allocations AND reversals; one payment funding two bills shows on both. None is flattened into one field on the movement |
| Who reads what? | each layer under its own domain's right, with its feature on: the goods (viewStock or manageStock; stockManagement), the order and receipt (managePurchases or viewFinances; purchaseOrders), the bill and obligation (the same; purchases), the payment and allocation (viewFinances or recordOutgoingPayments; purchases), the cost of goods (managePurchases or viewFinances). viewStock alone grants none of the others. Reaching goods FROM a bill needs the order right too, and FROM a payment the bill and order rights, because the walk passes through those layers: without them the answer is `unavailable` and no order or receipt id comes back |
| What does a reader without the right see? | `{"state": "unavailable"}` for that layer, the same answer whether or not the target exists: an unavailable financial source is not unpaid, and a call for a document the reader may not read tells nothing about whether it exists. A document the caller MAY read but that is not in this business is refused (DKG07) |
| States of a link? | `linked`, `not_linked` (nothing recorded: not refused, not "no goods"), `unavailable`, and `listed` for a list. A bill or payment that no recorded order link reaches is `not_linked` |
| A delegated assistant session, another business? | refused (DKN01); this surface is closed to delegated sessions |
| Bounds? | every list is bounded and says when it is cut short: a lot's trace 20 movements, a bill's list 50 bills with at most 20 obligations each, an obligation's settlement 50 allocations, the value 200 priced lines and 200 uncosted groups (`truncated`, `obligations_truncated`, `lines_truncated`, `uncosted_truncated`); the known total and `complete` always count everything |
| Paging? | `stock_document_goods_v1` is a keyset page (1 to 200, default 50) by (occurred_at, movement id); the cursor is `next`, sent back unchanged; an invalid size, kind or cursor is DKG09 |
| What is the operational value? | `stock_valuation_v1(workspace, cutoff)`: recorded movements up to the cutoff at recorded lot costs, in the business's currency, with the cutoff, the time it was calculated, the movements counted and the last time one was recorded. It is NOT a posted stock-book balance and claims no cost of goods, no stock-variation entry and no accounting completeness |
| Known, zero, unknown? | a known zero is a priced line of value 0; an unknown cost (a lot with none, or no lot) is listed by quantity in `uncosted` and stays outside `known_total_minor`; `complete` is true only when nothing is uncosted. A mixed selection is never a complete total |
| Currencies? | a lot received in another currency was converted at the rate recorded with it (`source_currency`, `source_rate`), shown on its line; nothing is converted at today's rate |
| Backdating? | the recomputation follows the movements as recorded: a permitted backdated movement changes a LATER calculation (its `movements_counted` and `last_recorded_at` move); the original facts never change |
| Does linking a bill change a lot's cost? | no: nothing here rewrites a cost; a lot received before its bill stays as qualified when it was put away |

Evidence: `supabase/tests/database/504_stock_goods_trace.sql` (the whole chain with two bills, one payment over both and a reversed allocation; known, known-zero and unknown cost; a reader of the stock only gets the physical trace and nothing of the supplier leaks; the same unavailable answer for a real and an invented document; purchases off and back on; the three documents reaching the goods, a page and its cursor; the refusals; the value and a backdated movement; nothing written).

## Returns and corrections

Behind `stockReturns` (under `stockManagement`, off by default). Made with `manageStock`, read with `viewStock` or `manageStock`; reversing an adjustment needs `approveStockAdjustments`; an assistant session does none of it.

| question | answer |
|---|---|
| What is a return? | `stock_returns`: one logical physical event with a stable `return_id` (per business), a kind (`customer`, `supplier`, `correction`), the digest of its content and its result; immutable. Each line is a `stock_reversals` row with its own stable `return_line_id`, the source movement it reverses, the quantity (in the item's inventory unit) and the movement it wrote; immutable |
| What bounds it? | the sum of every reversal ever made on a source movement never exceeds that movement's quantity: the source row is locked while the previous reversals are summed (items first, then the source movements, each in id order), so two returns with different identities cannot return more than there was (DKG17). The source row and its frozen cost are never edited |
| What is a customer return? | from the customer place of a sale to a real place chosen, in the original item, variant and lot, at that lot's frozen unit cost (DKG18 for a source that is not a sale; DKG05 for a virtual or unknown place) |
| Are the goods sent again? | a line of a customer return may say so (`again`): then the order they left on has them open again (`docs/domain/contracts/sales-order.md`, "Refused goods that are sent again"). Not said is no; on a supplier return or a correction the word is refused (DKG07) |
| What is a supplier return? | from the real place where the goods are now, to the supplier place of the receipt, in that receipt's lot: the on-hand quantity falls once (DKG03 when it is not there) and the receipt is not subtracted a second time (DKG18 for a source that is not a receipt) |
| What is a correction? | a movement back (reason `correction`): from the place the source went to, to the place it came from. A correction of a correction names the earlier correction's movement as its source, so the chain is explicit. The opening and the in-transit legs of a transfer are not corrected here; reversing an adjustment needs `approveStockAdjustments` |
| How is a lost reply recovered? | by the identities: the same request id with the same body answers what it answered; the same `return_id` under a new request id answers the recorded result and writes nothing; the same `return_id` with other content, or a line id of another return, is refused (DKG16) |
| What about money? | none is made: no payment, refund, credit, payable settlement or posting. A return names the movement it follows (and so the sale or delivery); a payment reversal alone returns no goods |
| What is read? | `stock_reversible_v1`: for movements, the quantity, what was reversed, what remains and the reversals |

Evidence: `supabase/tests/database/505_stock_returns.sql` (a return of 3, repeated under a new request id; a changed quantity under the finalized identity; a line id of another return; a distinct return of the remaining 7; beyond the sale refused; a return that re-enters the original lot at its frozen cost; the wrong kind of source and a virtual place; a supplier return that lowers the on-hand once and is bounded by the receipt; a correction and a correction of a correction; the rights, an assistant, another business, the feature off; immutability) and `scripts/stock_transfer_race.sh` section F (two distinct returns of 6 of a sale of 10: the second waits and is refused, 6 returned once).

## Stock counts

Behind `stockCounts` (under `stockManagement`, off by default). Recorded with `manageStock`, decided with `approveStockAdjustments`; an assistant session does none of it.

| question | answer |
|---|---|
| What is a count? | `stock_counts`: the scope (item, variant, lot, real place), the observed quantity, the ledger's quantity there when it was counted (`baseline_quantity`), how many movements had touched the scope (`baseline_moves`; the ledger is append-only, so only a growing number says it moved), the author and a reason. It has a stable `count_id` per business, apart from the transport request id |
| What does recording do? | nothing moves. The same count sent again, under the same request id or a new one, answers what was recorded; other content under the same `count_id` is refused (DKG16). A scope names a variant where the item has variants (DKG12) and a lot where it is tracked by lot (DKG06) |
| How is a count decided? | `apply`, `reject` or `cancel` (`stock_count_decide_v1`). Apply and reject need `approveStockAdjustments`; a count is cancelled by its author or by whoever may approve. A decided count is final (DKG19); the same decision sent again answers the same result and posts nothing more |
| What does apply post? | exactly one adjustment movement of the difference, to or from the loss place, in the scope's lot and variant, and only if no movement has touched the scope since the count (otherwise DKG20: the stock moved, count again; nothing is overwritten, whoever approves). A difference of zero applies with no movement. Reject and cancel post nothing |
| What about a one-person business? | whoever holds both rights records and applies the count themselves when no OTHER active member may approve adjustments; the author and the approver are both kept. While another member may approve, whoever counted does not apply their own count (DKG21) |
| What about an item with no lots? | an item not tracked by lot is counted as a whole: a cost lot a receipt put on it is part of the baseline, and a decrease is taken across its lots, oldest first |
| Can the generic move make an adjustment? | only for whoever may approve adjustments: `stock_move_v1` with the reason `adjustment` needs `approveStockAdjustments` on top of `manageStock`. The shelf count of an item is already refused once the ledger exists (DKG13) |
| What is read? | `stock_counts_v1`: each count with whether it is stale (recorded, and its scope has moved) |

Evidence: `supabase/tests/database/506_stock_counts.sql` (a clerk records and applies nothing; the owner applies exactly the difference; the same decision again answers the same; a decided count is final; a stale count refused even for the same person, then a fresh one applied; reject, cancel and a zero difference move nothing; a variant and a lot are part of the scope; the generic adjustment needs the right to approve; rights, another business, an assistant, the feature off; immutability) and `scripts/stock_transfer_race.sh` section G (two applies of one count: one adjustment).

## Cycle counts

Behind `stockCycleCounts` (under `stockCounts`, off by default). Planned and counted with `manageStock`; the approval is `stockCounts`'s; an assistant session does none of it.

| question | answer |
|---|---|
| What is a plan? | `stock_count_plans`: a name, a scope (`places`: these places and every place inside them; `items`: these items in every real place; `high_value`: what a place holds of an item is worth at least a threshold, the quantity times the unit cost of its lot), a schedule (every `interval_days` from `next_due_on`, or once) and whether it is active. The threshold is the plan's own, else the setting `stock.cycle_count_high_value_minor`; the days of grace of an overdue task are `stock.cycle_count_overdue_days`; both have a place in the settings and in the setup questionnaire |
| What makes a task? | `stock_cycle_counts_due()` (a job every hour, and callable by the service role): one task per plan and due day, in the business's own day (`workspace_today`), with a line for every non-zero balance of the scope at a real, active place; then the plan moves on (never into the past) or, with no interval, becomes inactive. A second run makes nothing; two runs at once skip the plan the first holds |
| What does the counter see? | `stock_count_task_v1`: each line (item, variant, lot, place, state), never a quantity: no baseline, no expected figure |
| What does counting do? | `stock_cycle_count_line_v1` records a count of `stock_counts` whose stable id is the line's: the stock revision it was counted against is recorded there; the approval and the one idempotent adjustment are that leaf's, so a movement between the count and the approval makes it stale (DKG20) and nothing here moves stock. A line is skipped with a reason (1 to 300 characters); a task is complete when every line is counted or skipped, and takes nothing more (DKG19) |
| What is overdue? | an open task whose due day plus `stock.cycle_count_overdue_days` has passed: one inbox event `stock_count_overdue` per task (the owner is its actor and subject; read with `manageStock`; nobody decides it); it ends when the task is complete or cancelled |
| What is the history? | `stock_count_history_v1`: per item and place, when it was last counted, how many counts, how many exact |

Evidence: `supabase/tests/database/507_stock_cycle_counts.sql` (plans and their refusals; one task per due plan, none twice; the business's own day; places with sub-places, items, high value; the blind task; counting, a stale count, skipping with a reason, completion; one overdue notice that ends; history; rights, another business, an assistant, the feature off) and `scripts/stock_transfer_race.sh` section H (two runs of the job at once: one task).

## States and transitions

Declared states: `start`, `open`, `complete`.

A walk is a reader following pages. The server keeps no walk; the states are the reader's.

| from | event | guard | to | effects |
|---|---|---|---|---|
| `start` | first page read | rows found, more follow | `open` | rows and the cursor of the last row |
| `start` | first page read | everything fits in one page | `complete` | rows, no cursor |
| `open` | page read from the cursor | more follow | `open` | the next rows and a new cursor |
| `open` | page read from the cursor | nothing follows | `complete` | the last rows, no cursor |
| `start` | page read | size outside 1 to 200, or no right, or feature off | `start` | refused; nothing is read |
| `open` | page read | a cursor that is not version 1 or is malformed | `open` | refused (DKG09); the walk may restart from `start` |

## Invariants

| rule | enforced by |
|---|---|
| A read needs viewStock or manageStock in the business and stockManagement on; a person who is no member, another business and an unauthenticated caller are refused (DKN01), the feature off is refused (DKG01) | `stock_reader`, `stock_page_reader` |
| A delegated assistant session reads nothing of the ledger | `stock_page_reader` (DKN01) and the `mcp_delegated_deny` policies |
| A page is bounded: a size outside 1 to 200 is refused (DKG09), never clamped | `stock_page_reader` |
| A list is never silently truncated: a page is `complete`, or it carries the cursor to continue | the two paged reads; the reader throws on a page that neither ends nor continues |
| The order is total over immutable keys, so equal keys never repeat or skip a row: on-hand by item, place, lot; movements newest first by instant and id | the two paged reads |
| Pages are not one snapshot: a row that exists throughout a walk appears exactly once; a row added behind the cursor is not seen by that walk; a quantity read twice is its value at each read | the keyset comparison; this page |
| A quantity travels as text of the stored value and is read exactly; no JSON number, no `double`, no re-conversion | the paged reads; `ExactQuantity` |
| Purchase cost is finance data: `unit_cost`, `purchase_line_id` and `receipt_line_id` (and a lot's cost, source currency and rate in the trace) are returned only to a caller holding viewFinances or managePurchases, and are null otherwise; a reader who may only see the stock is shown "cost not shown", never a zero | `stock_sees_cost`, the movements page and `stock_movement_trace_v1` (0833) |
| The same cost columns cannot be selected straight from `stock_movements` and `stock_lots` by the signed-in role (column-level select grants leave them out), and the value of the stock (`stock_value_at_v1`), which is the cost of the goods, is refused to a reader who may only see the stock (DKN01) | the column grants and `stock_value_at_v1` (0833) |
| A movement has an address: the movements read with a movement id returns that one movement, or none for an id of nothing or of another business | `stock_movements_page_v1` (`p_movement_id`) |
| An unknown valuation is unknown: a missing cost is null, never zero, and a missing lot reads no value | the paged reads (`unit_cost` as text or null) |
| A refused or failed read is never an empty list | `SupabaseStockQueries` throws; the Stock screen shows the refusal |

| rule | enforced by |
|---|---|
| A save of a revision that is no longer current changes nothing and says so | `save_stock_item_v1`, `save_stock_location_v1` (DKG10) |
| Several items put on sale or off it at the till in one request: each at the revision that was read, all or none, and a repeated request changes nothing twice | `set_items_on_sale_v1`, through `save_stock_item_v1` (DKG10, DKG33, DKN01) |
| A used factor is frozen with the movement: a later factor change only affects what follows | `stock_record` freezes `entered_factor_num/den` from `stock_unit_factor` |
| Codes are unique per business; a GTIN has 8, 12, 13 or 14 digits and its check digit; the same code in another business does not collide | `save_stock_item_v1` (code_duplicate, gtin_length, gtin_check) |
| Red and blue are separate stock; a take is from that variant's stock; two sessions moving one variant: the second waits, then is refused; moves of one item, whatever the variant, serialise on the item | `stock_balances` key, `stock_movements_apply`, `stock_take` (variant), `scripts/stock_variant_race.sh` |
| A place is never deleted once a movement names it | `stock_locations_keep_history` (DKG08) |

## Processing

A screen asks for a first page with its filters (item, place) and a size; the server checks the caller and the feature, validates the size and the cursor, reads the page plus one look-ahead row, and answers rows, `complete` and the cursor. The reader keeps its filters, shows the rows, and asks for the next page from the cursor when the person scrolls or taps More. A failed read leaves the rows already shown and the cursor unchanged, so the person can retry the same page; a refusal is shown in the person's language and nothing is shown as empty. Reading writes nothing; there is no financial effect and no external call.

## Evidence

- `supabase/tests/database/483_stock_reads_paged.sql`: three thirds persisted at 0.333333 sum to 0.999999 as text; 0.5 kg reads 0.5 when the legacy shelf count is 0; stock on two places is shown at each; a page of three is not complete and carries its cursor; walking two at a time returns every balance once; two lots of one item at one place come one per page; a balance changed between two page reads leaves the walk with every row once; the movements page is newest first and every movement appears once, among them three with one instant; an unknown valuation is null; size 0, 201 and none, another cursor version and a malformed cursor are refused; a member who may see the stock reads; a person who is no member, another business and an unauthenticated caller are refused; a delegated session reads nothing; another business's item id reads no row; the feature off is refused; a reader who only sees the stock gets no cost, receipt or purchase cause (null, not zero) on the page and in the trace, while the owner keeps them; the cost columns are not selectable from the tables (permission error for a reader of the stock and for the owner alike, who read them through the RPC); the value of the stock is refused to a reader of the stock; a movement is read by its id, with its names, and an id of nothing or of another business reads as none.
- `test/features/stock/supabase_stock_queries_test.dart`: the reader of the server's pages: quantities from text, the cursor handed back and sent again with the filters and the bound, a page without continuation or an unreadable row throws.
- `supabase/tests/database/487_stock_configuration.sql`: 1 carton is 12 pieces and 1 glass is 1/5 litre; a zero or negative factor, a registry unit as a package and a unit of another dimension are refused under their field; a used factor change leaves the old movement at 24 pieces with 12/1 and the next at 10/1; the inventory unit and tracking of an item with movements stay (DKG08); an own code and a valid GTIN save, a duplicate, a short GTIN and a wrong check digit are refused, and the same code in another business does not collide; two saves of one revision: only the first wins; a repeated request answers replayed and another body is refused; a place is created, cannot form a cycle or go under another business's place, a virtual place and the default place are not edited, an occupied place is not deactivated and a place with history is not deleted; a stock-only member, a manager of services, another business, a delegated session and the feature off write nothing, a stock manager writes and the service's name and price stay.
- `supabase/tests/database/488_stock_variants.sql`: dimensions and values are created, names and labels are unique; red/M and blue/M are variants with a price and the item revision moves; a duplicate combination, a value of another dimension and of another business are refused; five red and three blue at one place are two balances, taking two red leaves three and three, four blue are refused although six shirts are there; a variant of another item is refused; two values labelled Red are two ids and a variant reads as `Colour: Red · Size: M`; a value left out is deactivated and the variant keeps its label; a combination with stock stays (variant_in_use); a barcode may name a variant of its item and not another item's; a lot of red is not moved as blue; a supplier article is mapped to an item and variant, once, with a unit the item lists, a supplier and a variant of the same business, and the mapping survives the supplier's name; a stale revision, a member who only sees the stock, a delegated session and a repeated request are as for the configuration. The released `410_stock_ledger.sql` and `483_stock_reads_paged.sql` run on this migration unchanged in meaning (variant_id null).
- `scripts/stock_variant_race.sh` (the Quality database job): two sessions moving the last red shirts at one place: the second waits on a lock and is refused; a blue move of the same item waits for the first too (every move of one item serialises on the item's row, through the shelf-count mirror: decided) and then completes; the winner replayed under its request id writes nothing.
- `test/features/stock/supabase_stock_config_commands_test.dart`: a save carries its revision, request id and complete lists; stale, invalid content with field and reason, and in-use become typed failures; another failure is not swallowed.
- `packages/deskilo_money_kernel/test/exact_quantity_test.dart`: the quantity's range, canonical text, refusals and arithmetic.
- Not yet evidenced here (they arrive with the Stock screen): the widget states at 390 and 1440 and a direct link past the guards.
