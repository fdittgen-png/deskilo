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
| Way up | The names and ids from the site down to a place | no row of its own: answered by `place_path` |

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

## Evidence

- `supabase/tests/database/1450_one_place.sql`: the way up of every kind, the class in a meeting room, where a storage place
  stands, another business, a deleted place, a place that is not open to the reader, and each refusal.
- `test/lint/one_way_up_test.dart`: red for a function that joins the tables of the plan by itself.
- `test/features/stock/stock_place_stands_test.dart`: the editor, the offered name, and a link that is not open to the reader.
- `test/features/sessions/session_room_place_field_test.dart`: a meeting room is offered to a class, a chair is not.
- `test/core/demo/demo_place_links_test.dart`: the same rules in the Demo.
- `test/features/plan/place_page_test.dart` and `test/app/place_page_ways_test.dart`: the page, what lies inside and above, a
  line that fails, the forms, and the ways to it; `test/app/place_till_and_costs_test.dart`: its tills and its costs.
