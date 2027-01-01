# The embedded till contract (v1)

#4452 (E01). What a till board and Deskilo agree on, written once, in
`contracts/embedded_till/v1`, and read by each side in its own language. The board's firmware is
native C (`firmware/till`); the adapter between the board and the database is the edge function
`supabase/functions/embedded-till`; the app is Dart. None of them carries a copy of the rules
that the others do not test: every rule below has a fixture, and every side runs it.

## Who reads the fixtures

| Fixture | What it fixes | Dart (the app) | TypeScript (the edge adapter) | C (the board) |
|---|---|---|---|---|
| `canonical_vectors.json` | the canonical form of a payload and its SHA-256 | `test/features/money/embedded_till_contract_test.dart` | `embedded-till/contract_test.ts` | — the board compares the digest the adapter sends; it computes none |
| `money_vectors.json` | amounts, quantities, currency exponents, checked sums | the same test | `embedded-till/contract_test.ts` | `firmware/till/test/host/contract_test.c` (amounts, through the board's own reader `pay_minor_from_json`) |
| `protocol_cases.json` | the protocol major and the capabilities a profile requires; the protocol a board names at enrollment | the same test | `embedded-till/contract_test.ts` | `firmware/till/test/host/profile_test.c` (the board's own reader `profile_read`) |
| `profile_cases.json` | a catalogue answer and the profile the adapter adds to it | — | `embedded-till/contract_test.ts` | `profile_test.c` (every profile spoken, its digest kept) |
| `profile_inputs.json`, `profile_expected.json` | the generated default profile of a till's keys | the same test | — | — |
| `scope_cases.json` | the scope the adapter writes into a draft or finalize answer, and which answers the board takes as its own | — | `embedded-till/operator_test.ts` (the scope of each call) | `firmware/till/test/host/scope_test.c` (the board's own check `pay_scope_ok`, `pay_classify`) |
| `layout_cases.json` | a published layout (as the app writes it) and what the board draws of it | the same test, through the app's `TillLayout` | — the adapter passes the layout as it is | `firmware/till/test/host/board_layout_test.c` (the board's own reader `board_layout_read`) |

The Dart reference reader lives in `test/helpers/embedded_till/` until an app screen previews a
profile (E04); the TypeScript one is `embedded-till/contract.ts`. CI runs the TypeScript tests in
`Publish · Edge functions` and the C tests in `till-firmware`; both workflows run when a file under
`contracts/embedded_till/` changes.

## The canonical form

Object keys in the byte order of their UTF-8 form (code points, not UTF-16 units); no whitespace
outside strings; arrays in their order; integers in decimal; `true`/`false`. A null and any number
that is not an integer are refused, never written: an absent field is omitted. Strings escape only
`"`, `\` and the controls below U+0020 (as `\u00xx`, lower-case hex); every other character is its
UTF-8 bytes. The digest is the lower-case hex SHA-256 of those bytes.

## Money and quantities

- An amount is a count of minor units written as a decimal **string**: `0`, or an optional `-`
  then digits without a leading zero, within signed 64 bits. `-0`, `+1`, `007`, `1.5`, `1e3`, an
  empty string and anything past ±2^63 are refused. JSON floating point never carries money.
- The edge adapter reads every body with `_shared/exact_json.ts`, which keeps an integer token as a
  `BigInt`: 2^53 + 1 stays 2^53 + 1 on its way to the database and back.
- The currency exponent is 0, 2 or 3.
- A quantity is the till's exact decimal: up to 12 whole digits and 6 decimals, above zero.
- A sum that leaves signed 64 bits is refused, never wrapped. Prices, tax and stock are computed by
  the server; the board adds a basket only to show it and checks change (`pay_cash_enough`).

## The operations, as they run

The board talks only to the edge function; the workspace and the till come from the board's
lease, never from the board's request.

| Board sends | The edge function calls | Notes |
|---|---|---|
| `enrollment.claim` (code, device, secret hash, firmware, protocol) | `till_terminal_claim_v1` | the board proves itself with its owner's code |
| `enrollment.status` (device, secret, firmware) | `till_terminal_status_v1` | then with its secret; the firmware it runs now is kept (a board that names none keeps the one it was connected with) |
| `operator.request` / `operator.authorize` | the lease functions | a cashier attaches themselves; their token is kept sealed |
| `command` `readiness` | `counter_readiness_v1` | country and feature blockers |
| `command` `catalogue` | `counter_board_catalogue_v1` | the till's items and its published layout (`till_layouts.layout`) |
| `command` `roll` | `counter_board_open_draft_v1` | the open draft of the board's till |
| `command` `draft` | `counter_board_receipt_draft_v1` | the server prices the lines |
| `command` `finalize` | `counter_board_receipt_finalize_v1` | one cash tender equal to the total; the cash given is the board's own |

A financial command whose answer is lost, failed or unreadable is **uncertain**: the board keeps
the attempt and sends the same request again, never a new one, and the database replays it.
The replay answers the first number, marked `replayed`; the database then holds one receipt and one
tender. The same request id with another payment, or a new request for a finalized receipt, adds
nothing (pgTAP `900_board_sale_replay.sql`; the adapter's side in `embedded-till/operator_test.ts`).

## Answers

A refusal is `{ ok: false, reason }` with a stable code. The contract's classes:

- **refused**: the server said no; nothing happened.
- **uncertain**: it may have happened; the same request is reconciled, never made again.
- **capacity**: the exchange does not fit a ceiling below.
- **unsupported**: the two sides do not speak the same protocol, or a profile requires a capability
  the board lacks. This is refused before any payment.

### What an answer was for

A draft or finalize answer carries a `scope` that the adapter writes: the lease's `workspace_id`,
the board's `device_id`, and the `request_id`, `receipt_id` and `expected_revision` the board sent
(`null` when it sent none, as on a first draft). The answer's own `receipt_id` and `currency` come
from the database. The board takes a draft answer only when the scope is its own basket's; only
that answer unlocks Pay. A finalize answer counts as paid only when the scope, the receipt and the
currency are the payment's own and the receipt has a number. Any other success, a malformed one
included, is **uncertain**: the board asks again with the same request and never starts the next
customer on it. A refusal carries no scope. The adapter goes live before boards that check the scope:
such a board takes no draft answer without one.

## Protocol evolution

A document names `protocol: {major, minor}` and `capabilities_required`. Another major is refused;
a higher minor of the same major is read for what this side knows; an optional field this side
does not know is ignored; a required capability that is unknown, or known but not implemented, is
refused.

At enrollment a board names its protocol as `"v1"` (the boards in the field) or as
`{major, minor}`; the adapter accepts major 1 in either form and refuses any other major
(`protocol_unsupported`) before the database. The database is told `v1` either way, so a board and
the adapter can be updated in any order.

## The catalogue's profile

The adapter adds a `profile` to every catalogue answer: `protocol {major 1, minor 0}`, the
capabilities its layout needs (basket, cash and next customer always; category pages for a
category key; the quantity keypad for a keypad or a quantity-times key), and `digest`, the SHA-256
of the canonical `{items, layout}` (the layout left out when the till has none). The digest is
absent when the content holds a value the canonical form cannot carry (a float, a null).

The board checks the profile before it takes anything from the catalogue. One it does not speak
leaves the catalogue it sells from in place and says the till needs a newer board. A catalogue with
the digest the board holds changes nothing. One with another digest (or none) is taken between
customers; read during a sale (a basket on the screen, a cash count, a payment), it is kept and taken
at Next customer, so neither the keys nor the basket change under the cashier's hands. Prices,
stock, rights and the country's readiness stay the server's at every draft and payment.

## Ceilings

Memory ceilings of one exchange, not business limits: 8 KiB request, 16 KiB response, 24 catalogue
entries per page, 8 keys per page, 12 profile pages, 48 bytes per label (cut at a character
boundary, marked as shortened). The edge function's own request ceiling for a board command is
16 KiB (`MAX_COMMAND_BYTES`), and it reads a database answer up to 64 KiB (`ANSWER_MAX_BYTES`):
one byte more is uncertain for a draft or finalize, and nothing of it reaches the board. The board
reads an answer up to its buffer (`RESP_MAX` in `net.c`) and treats a longer one as no answer: it
never takes part of one. The board's drawing ceilings for a published layout are in
`firmware/till/main/board_layout.h`: 6 pages, 24 keys a page. A layout past either is refused
whole, never drawn in part: the board keeps the catalogue it holds and says which ceiling
(`layout_cases.json`, the `over` cases). Anything past a ceiling is named, never dropped silently: a
projected profile counts what it left out (`omitted`).

## The layout

A till with a published layout (#4448, `till_layouts`) sends it as it is in the catalogue; the
board draws its pages, each key at its place, and greys out with its name what it cannot do
(#4589). `layout_cases.json` fixes what it draws:

- the tablet grid, else the phone's, else the desk's; a size laid out with nothing to sell gives
  way to the first size that sells, for every page;
- at most 6 pages, a grid of at most 12 × 12, 24 cells a page; a page past those is left out, and a
  cell outside its grid or of no readable shape too;
- an item key sells the product it names, or nothing when the till no longer sells it;
- a category key opens the page it names **as the board drew it**: a page left out before it moves
  the others up, and a key naming a page not drawn opens none. Its label is cut to 23 bytes at a
  whole character;
- a kind or a function the board does not know is kept and drawn greyed out (`other`);
- a layout where nothing sells leaves the board's own fixed screen. A till without one gets the generated default profile from its keys: the keys without a
category first, then one page per category, in the till's order, with the fixed quantities kept. An
item that needs what the board does not do yet (an age check, a deposit) is shown as unavailable
with its reason, never sold as an ordinary item.
