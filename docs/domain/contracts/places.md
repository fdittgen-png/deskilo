<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Places

## Baseline

- Refs: #5605
- What a place of a business is, what it is used for, and how the floor plan, the storage and a machine name each other. The
  three are trees of their own with links between them, not one table of places.

## Concepts and identity

| Concept | Meaning | Identity |
|---|---|---|
| Site | A building or an address of the business, above its floors | `sites.id` |
| Place of the plan | A floor, a room, a table or a seat; a wing or a garden is a floor with its own name | `levels.id`, `offices.id`, `desks.id`, `seats.id`, named everywhere as a kind (`level`, `office`, `desk`, `seat`) and an id |
| Meeting room | A room that is booked as a whole and drawn at a table of the plan | a seat whose `resource_kind` is `room` |
| Class room | A room classes are held in, with a capacity; it may be a place of the plan | `session_rooms.id`, its place in `place_kind` and `place_id` |
| Storage place | Where goods lie: a store, a zone, a shelf, a bin, a counter | `stock_locations.id`, its tree in `parent_id` |
| Machine | A storage place of the kind `machine` with its slots inside it; both may be put inside any storage place | `stock_locations.id` |
| Where it stands | The link from a storage place to a site or to a place of the plan | `stock_locations.stands_kind` and `stands_id` |
| Way up | The names and ids from the site down to a place, now or on a day | no row of its own: answered by `place_path` |
| Site of a floor on a day | The site a floor belongs to from a first day on; a floor that names none is at the default site of that day | `level_sites`, one row for each floor and first day; `levels.site_id` is the site of now |

Why three trees and no central table:

- Bookings, invoices, leases and stock rest on the tables above. What a person gains comes from the links between them.
- A till sells what lies below its selling place. If the storage followed the building, a shop could sell the goods of a
  tenant in the next room.
- A machine is moved with its slots and what they hold, from one room to another, without a change of the plan.
- A new kind of place comes when a business needs one.

## Relationships and cardinalities

| question | answer |
|---|---|
| For one place of the plan, how many places is it directly part of? | exactly one: a seat of a table, a table of a room, a room of a floor; a floor of at most one site |
| For one storage place, how many places does it stand at? | none or one of its own; without one it stands where the nearest storage place around it stands |
| For one place of the plan, how many storage places stand there? | none or more |
| Which storage place may stand at a site as a whole? | one that is inside no other |
| For one class room, how many places of the plan is it? | none or one: a floor, a room, a table or a meeting room; never a chair and never a parking space |
| What is one place of the plan used for? | any of these at once: booked, used by classes, rented out, leased, named by a cost, holding goods, holding a till |

## States and transitions

Declared states: `not_said`, `own`, `from_around`.

| from | event | guard | to | effects |
|---|---|---|---|---|
| `not_said` | a place is chosen in the editor of the storage place | a place of the same business that the caller sees; a site only without a storage place around it | `own` | the revision of the storage place goes up |
| `from_around` | a place is chosen in the editor of the storage place | a place of the same business that the caller sees, no site | `own` | the revision of the storage place goes up |
| `not_said` | a storage place around it is given a place | always | `from_around` | none |
| `own` | the link is taken off, or its place is deleted | a storage place around it stands somewhere | `from_around` | the revision of the storage place goes up |
| `own` | the link is taken off, or its place is deleted | nothing around it stands anywhere | `not_said` | the revision of the storage place goes up |
| `from_around` | the storage place around it loses its place | always | `not_said` | none |

## Invariants

| invariant | enforcement |
|---|---|
| there is one way up from a place, and whoever needs the site, the floor or the names asks for it | `place_path` over `place_chain`; `test/lint/one_way_up_test.dart` names the functions that join the tables themselves, and the list only gets shorter |
| a link gives no right and moves no goods, booking or cost | nothing but `stock_place_stands` and `stock_places_standing_v1` reads `stands_kind` and `stands_id` to answer; no policy and no posting asks for them |
| a link names a place of the same business | `stock_location_stand_save` for a storage place, `session_rooms_place_rule` for a class room |
| a storage place names where it stands to whoever sees that place; anybody else reads that it stands somewhere, without a kind, an id or a name | `stock_places_standing_v1` asks `place_visible_to` |
| a link to a place the caller does not see is not made by them, and one that is there is kept when they save something else | `stock_location_stand_save`, the reason `stands_unknown` |
| nothing is linked because two names agree: the form may offer it, a person confirms | `StockPlaceStandsField` |
| a class in a meeting room and a booking of it refuse each other, as do the places it is in | the guards over `places_meet` |
| the page of a place grants nothing: a use is said only while its function is on and to whoever may open the page behind it, and a use left out is not denied | `placeUsesFromApp`; `test/app/place_uses_wiring_test.dart` holds the functions and rights of each |
| a place that is gone, one that is not open to the reader and one without a page are said in the same words, without a name | `PlacePage` |
| a floor belongs to a site of its own business, now and on every day | `levels (workspace_id, site_id)` refers to `sites (workspace_id, id)`; a day of a floor is checked by `level_site_own` when it is written, and keeps the name of a site that was deleted |
| a move of a floor counts from its day on and moves no booking, cost or figure of an earlier day | `level_sites`, written by the triggers on `levels` and `sites`; the costs of a period are placed line by line on the day of each line |
| a closed period never changes: a floor moves on no day that lies in or before one, and the refusal names the first open day | `set_level_site` over `site_day_open_from`; today is always accepted, as for a payment |
| a floor is under two leases on no day from its move on, by a lease that has ended since neither | `lease_floors_check` and `lease_places_check` with the day of the move |
| the past of a deleted site stays its own, with the name it had | `level_sites.site_name` |
| a link does not outlive its place | the trigger function `stock_locations_stand_gone` on the sites and the four tables of the plan |

## Processing

- The editor of a storage place sends its link with the rest of the form through `save_stock_location_v1`, with the revision
  it read and a request id. A request seen before is answered from the first; a stale revision changes nothing. A form that
  names no link leaves it as it is.
- The list of storage places reads `stock_places_standing_v1`, which answers for each one the way up and which storage place
  gives it.
- A business without a plan is not asked where a storage place stands.
- The page of a place, `/place/:kind/:id`, belongs to a site, a floor, a room, a table and a meeting room, and stands with
  the booking of places. It reads what the pages behind its lines read and has no answer of its own on the server. A use
  counts for a place when it is made for the place, for a part of it or for a place it is part of; what covers it from above is
  said with the name of that place, except goods and tills, which only count where they are.
- Its forms are those of the uses, with the place filled in. A class room that is this very place and a lease that covers it
  are opened instead of a second one.

## The site of a floor and its days

- A floor changes its site when it is moved (`set_level_site`), when its site is deleted, when another site becomes the
  default one and the floor names none, and by a direct write. A plan that is imported, copied or set up as a sample makes
  new floors, each with its site since always. Two triggers keep all of them, so no command has to.
- A move dated back takes the place of what was recorded from its day on. Of two moves on one day the last one counts, and
  the same move once more changes nothing. An app that sends no day means today, in the time zone of the business.
- The first site of a business that had none counts for its past as well: there is no other site the past could belong to.
- The floors that were there when the days began to be kept were taken over with the site they had on that day. That is what
  is known, not what was, so their row says so and the page of the sites shows since when it is known. A guess would look
  like a record.
- Whose day counts: a cost line that of its document or its bank line, a line of a bill the day of the bill, a booking the
  day it begins, the offices of a site the day of the line that is spread. Where goods stand and the plan are asked for now.
- An issued invoice keeps the site it was issued with.

## The figures of the sites

`site_figures_v1` answers them for whole months, and each figure is taken from the rows of the figure of the business. The sites
and what is not placed are the business: per currency to the cent, and the hours to the minute. Two currencies are two figures.

| figure | source | its day | amount | functions and rights | not placed |
|---|---|---|---|---|---|
| `bookings` | `kpi_sales_lines`, the lines `kpi_sales_quality` reads: usage, supplements and booked rooms; no membership fee and no other service | the month of the invoice; the site of the day the booking begins | without VAT | `workspaceStatus`; `viewAnalytics`, `viewFinances` | a line that sums up a month of a person who booked at more than one site in it, or whose booking has no place |
| `rentals` | `reservation_charges` of rentals that are not undone; the rental of a whole site is one of each of its floors | the month and the day the rental begins | with VAT | `spaceRental`, `moneyTab`; `manageBilling` | a rental whose place is no longer known |
| `classes` | `session_sale_facts`, the value `kpi_session_sales` shows | the day of the class | with VAT | `workspaceOverview`, `sessions`; `viewAnalytics`, `viewFinances` | a class in a room that names no place of the plan |
| `costs` | `cost_allocation_line_shares`, as `kpi_cost_allocation` | the day of the document or of the bank line | the cost of the business, with the VAT it does not get back | `purchaseAnalytics`; `viewAnalytics`, `viewFinances` | a line that names no place and that no rule spreads, or that two rules claim |
| `hours`, `room_hours` | `kpi_capacity_seats` within the offered hours and `kpi_capacity_rooms` for offices without a seat, as `kpi_seat_capacity` | the day of each hour | seconds | `capacityKpi`; `viewAnalytics` | the hours of a floor that was deleted |
| `goods` | the movements at the known cost of their lots, as `stock_valuation_v1` | today, whatever the period | the cost of the lot | `stockManagement`; `viewStock` or `manageStock`, and `viewFinances` or `managePurchases` | goods in a storage place that stands nowhere |

- A figure the reader may not see is left out of the answer, and nothing in it says so. Without any figure the read is refused, and
  an assistant is refused as by the other figures of money.
- A line of an invoice that sums up a month names no booking. It stands at a site only when every booking of that person in that
  month, also a cancelled one and also at an earlier place, was at that one site: then nothing else can be meant.
- A booking over several days gives its income to the site of its first day, and each of its hours to the site of that hour.
- The parts of a lot are rounded one after the other, so that together they are the rounded value of the lot.
- A figure says `partly` when something in it has no amount: a line without a net, a class whose value is open, goods without a cost.
- A period that begins before the sites of the floors were kept names the day since when they are (`taken_over_on`).

## Evidence

- `supabase/tests/database/1460_floor_site_history.sql`: a floor that moves and comes back, the month asked again, three months in
  one and one by one, a day ahead, a closed day, another default site, a deleted site, two leases, the floors taken over.
- `test/features/workspace/floor_site_move_test.dart`: the question from when, the refusals in words, the earlier sites.

- `supabase/tests/database/1463_site_figures.sql`: every figure against the figure of the business, three months one by one and in
  one, two currencies, a deleted site, a class in a meeting room, a whole site rented, and every mix of the rights and functions.
- `test/parity/site_figures_contract_test.dart`, `test/features/workspace/site_figures_page_test.dart`,
  `test/features/workspace/site_figures_way_test.dart`: the app reads the answer, shows each figure apart, and opens the page to
  nobody who may read no figure.

- `supabase/tests/database/1450_one_place.sql`: the way up of every kind, the class in a meeting room, where a storage place
  stands, another business, a deleted place, a place that is not open to the reader, and each refusal.
- `test/lint/one_way_up_test.dart`: red for a function that joins the tables of the plan by itself.
- `test/features/stock/stock_place_stands_test.dart`: the editor, the offered name, and a link that is not open to the reader.
- `test/features/sessions/session_room_place_field_test.dart`: a meeting room is offered to a class, a chair is not.
- `test/core/demo/demo_place_links_test.dart`: the same rules in the Demo.
- `test/features/plan/place_page_test.dart` and `test/app/place_page_ways_test.dart`: the page, what lies inside and above, a
  line that fails, the forms, and the ways to it; `test/app/place_till_and_costs_test.dart`: its tills and its costs.
