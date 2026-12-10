# Findings C: stock, the till, features and settings

Demo workspace (Atelier du Marché), published web app, English interface, owner persona, 1440x900 unless a finding says otherwise. Demo "today" 13 May 2026. Code pointers are on master in the repository. Screenshots: `shots/c/`.

Session figures used below (first session, before the reset): float 100.00; R-00024 cash 18.55 (20.00 given, change 1.45); R-00025 card 25.85 (one decline, then accepted); R-00026 correction of R-00025, 1 mug 8.90, refunded 8.90 in cash; paid out 5.00 (Expense); R-00027 cash 4.20 exact; counted 117.00, 50.00 to the bank, reason Counting error; day closed as DC-0002.

### F-1 fix(demo): the day report leaves out card sales, corrections and refunds — "Sales: €22.75" for a day that sold €48.60
- Filed: as #4867
- Kind: value
- State: REPRODUCED (once on screen + the code that explains it)
- Where: `/till/day` › Close the day › report of 13 May 2026 (DC-0002)
- Steps:
  1. Tills and drawers › Front counter › Open the till, float 100.
  2. Till: sell oat milk + syrup (+ bottle deposit) + 0.350 kg coffee beans, Take cash 20 (R-00024, €18.55).
  3. Sell 2 mugs + syrup (+ deposit), Take a card › Accepted (R-00025, €25.85).
  4. Receipts › R-00025 › Correct this sale, 1 mug (R-00026, €8.90) › Give money back, Cash 8.90.
  5. Sell 2 oat milk, Take cash › Exact amount (R-00027, €4.20).
  6. Count and close, then Day close › Close the day.
- Expected: guide `docs/guide/user/05-money.en.md` anchor `user.money.till-drawer.day-close`: "each session with what was expected, counted, the difference and its reason, the takings by tender and by tax rate, the cash paid in and out, the refunds and the range of receipt numbers". Arithmetic: sales 18.55 + 25.85 + 4.20 = 48.60; by tender Cash 22.75, Card 25.85; corrections 8.90; refunds Cash 8.90.
- Actual: "Sales: €22.75 · Receipts R-00024 to R-00027 · Takings by tender · Cash: €22.75 · Cash paid in: €0.00 · Cash paid out: €5.00". No Card line, no correction, no refund, no tax-rate lines. The seeded DC-0001 does show "Card: €37.35".
- Evidence: `shots/c/day-report-dc2.png`. `lib/core/demo/data/till/demo_till_sale.dart:298` books only the cash tenders of a live sale (`recordCashSale`); `recordCardSale` is called only by the seed (`till/demo_till_seed.dart:74`). `till/demo_drawer_day.dart:108,113,114`: `salesByRate: const []`, `correctionsMinor: 0`, `refunds: const {}`. This is the Demo's data layer, not the report screen. The seeded DC-0001 also shows no tax-rate and no refund lines.
- Existing: NEW (searched issues_open.tsv for "day close", "refund", "tender": nothing)
- Done when: a Demo day with one cash sale, one card sale and one refunded correction closes into a report whose sales equal the sum of the receipts, with a Card line, the correction, the refund and the takings by tax rate.

### F-2 fix(demo): money given back in cash does not leave the drawer — expected cash stays too high by the refund
- Filed: as #4868
- Kind: value
- State: REPRODUCED (once on screen + code)
- Where: `/till/receipts` › Give money back; `/till/drawer` card of the till; Count and close
- Steps: 1. Tills and drawers › Front counter › Open the till, float 100. 2. Sell for €18.55, Take cash 20 (R-00024). 3. Sell 2 mugs + syrup, Take a card (R-00025, €25.85). 4. Receipts › R-00025 › Correct this sale, 1 mug (R-00026, €8.90) › Give money back, Cash 8.90. 5. Read the Front counter card on Tills and drawers.
- Expected: 100.00 + 18.55 − 8.90 = 109.65 (the Demo's own header comment, `lib/core/demo/data/demo_till_drawer.dart:4`: "expected cash is the float plus the cash sales and the paid-in, less the refunds and the paid-out").
- Actual: "Expected cash: €118.55" after the refund ("Refunded €8.90 of €8.90" on R-00026). At the close: "Expected cash: €117.75 — Float €100.00, sales €22.75, paid in €0.00, paid out €5.00" (no refunds term; should be 108.85). A cashier who counts correctly is told the drawer is short by the refund.
- Evidence: `lib/core/demo/data/till/demo_till_correction.dart:185` only does `rec.refunded += sum`; `cashRefunds` (`till/demo_drawer_store.dart:31`) is read in `expected` and never written anywhere.
- Existing: NEW
- Done when: a cash refund lowers the open session's expected cash by its amount and the count dialog names the refunds in its breakdown.

### F-3 fix(demo): saving a number series resets its counter — "Next number · INV-2026-0004" becomes INV-2026-0001
- Filed: as #4869
- Kind: value
- State: REPRODUCED (twice + code)
- Where: `/settings/number-sequences`, Invoices
- Steps:
  1. Page shows "Invoices · Next number · INV-2026-0004".
  2. Prefix: replace INV- by FA-, Save → "Next number · FA-2026-0001".
  3. Prefix back to INV-, Save → "Next number · INV-2026-0001".
- Expected: the page's own sentence "One series per journal, gapless … Changing the format never touches a document already issued"; the next number stays 0004, as the page announced before the save.
- Actual: 0001 after every save; the next invoice would repeat an issued number. Saving shows no confirmation.
- Evidence: `lib/core/demo/data/money/demo_document_numbering.dart:65` stores `nextValue: raiseNextValueTo ?? current?.nextValue` with `stored: true`; the held series starts at the default 1 (`demo_money.dart:174`) and `demoSeriesOf` (same file, lines 10–22) lifts it to the issuing counter only while the series is not stored. Demo data layer; whether the server does the same was not checked.
- Existing: NEW
- Done when: saving a series in the Demo keeps the next value at or above the issuing counter, and the page says the series was saved.

### F-4 fix(stock): "On hand" keeps the old quantities after a move, a receive or a take-out until Reload is pressed
- Filed: as #4870
- Kind: bug
- State: REPRODUCED (three operations, two separate visits)
- Where: `/stock` (On hand) after actions on `/stock/transfers`
- Steps:
  1. Transfers › Receive on the load MAIN → BRANCH, 4 of 6 mugs.
  2. Move goods: Coffee beans, MAIN → MAIN-SALES-A03-B02-S4, 2.5 kg.
  3. Open Stock › On hand.
  4. Later: Take out goods, Oat milk, MAIN, 1 l; open On hand again.
- Expected: On hand agrees with Movements and Stock value at once.
- Actual: On hand still "Coffee beans MAIN 12.5 kg", "Mugs TRANSIT 6 piece", and later "Oat milk MAIN 22 l". Meanwhile `/stock/movements` already lists "Coffee beans MAIN → MAIN-SALES-A03-B02-S4 2.5 kg", "Mugs TRANSIT → BRANCH 4 piece", "Oat milk MAIN → LOSS 1 l", and `/stock/value` shows "Coffee beans 10 kg" + "Coffee beans 2.5 kg". After **Reload**: 10 kg + 2.5 kg, TRANSIT 2 + BRANCH 4, 21 l. A count applied on `/stock/counts` did show at once (22 l).
- Evidence: text dumps of the session; no code pointer looked up. My inference: the transfer commands do not invalidate the on-hand read.
- Existing: NEW (not in #4811/#4812)
- Done when: after Move goods, Receive and Take out goods, On hand shows the new quantities without Reload; a widget test moves goods and reads On hand.

### F-5 fix(stock): "Stock may go below zero: Yes" changes nothing — the move is still refused
- Filed: as #4871
- Kind: bug
- State: REPRODUCED (once on screen + code)
- Where: `/stock/settings` › Stock may go below zero; `/stock/transfers` › Take out goods
- Steps:
  1. Stock settings › Stock may go below zero › Change › switch on › Save ("Now: Yes", kept after leaving and returning).
  2. Transfers › Take out goods: Oat milk, MAIN, 30 l (21 l on hand).
- Expected: the setting's own text: "On: it is recorded, and the place shows a negative quantity until goods arrive."
- Actual: "There is not that much at this place. Nothing was moved." — the same words as with the setting off. On hand stays 21 l.
- Evidence: `lib/features/stock/domain/stock_ledger.dart:239` throws `StockNotEnough` unconditionally; `stock.allow_negative` appears in Dart only in `core/settings/setting_defaults.g.dart:259` and `features/workspace/presentation/settings_labels.dart`. The Demo books through this domain ledger. Server behaviour not checked.
- Existing: NEW
- Done when: with the setting on, the Demo records the move and shows the negative quantity; or the setting is not offered where it has no effect.
- Also (setting off): the refusal does not say how much the place holds and is shown as a banner over the form, not at **Quantity**.

### F-6 fix(demo): the expiry report and the till's lots list goods the stock does not hold
- Filed: in #4811
- Kind: value
- State: REPRODUCED (screen + seed)
- Where: `/stock/expiry` against `/stock` and `/stock/items`; till basket
- Actual: the expiry report (reference date "Read as Wednesday, 13 May 2026") lists:
  - "Oat milk MILK-09 · MAIN · Main store · 2 l · 6 d past"
  - "Oat milk MILK-12 · MAIN · 6 l · in 4 d"
  - "Apples, crate APPLES-OLD · SHELF-A · Shelf A · 1 piece · 2 d past"
  - "Apples, crate APPLES-1 · BACK · Back room · 1 piece · in 12 d"
  - five "Gift basket BASKET-1 · … · BACK · Back room · 1 piece · in 9 d"

  On hand holds Oat milk only as "MAIN · No lot 24 l", and Items says "Apples, crate 0 piece", "Gift basket 0 piece". The place codes differ too: SHELF-A / BACK in the report, MAIN-SHELF-A / MAIN-BACK in Places. At the till a sold oat milk line says "Lot MILK-12 × 2"; after selling 3 l from it the report still says 6 l.
- Expected: the report's lots are lots of the ledger: same quantities, same place addresses; a sale from a lot lowers it.
- Evidence: `lib/core/demo/data/demo_stock_expiry.dart:29-31` (a constant `_lots` list with its own place codes) and `demo_till_lots.dart:32-33` (constant quantities 2 and 6), separate from `demo_stock_ledger.dart`.
- Existing: adds to #4811 (which names only the MILK-12 batch on the receipt): the expiry report as a whole is detached from the ledger.
- Done when: every line of the Demo's expiry report is a lot visible on On hand at the same place with the same quantity.

### F-7 reactive(phone): the till at 390 px hides the total and the payment keys under a second basket
- Filed: as #4872
- Kind: reactive(phone)
- State: READ (one screenshot + its text dump)
- Where: `/till`, Front counter open, 390x844
- Actual:
  - The laid-out keys take a pane of about 290 px under the title. Half of its width is the layout's empty "Basket" widget ("No line yet").
  - The keys are 82–94 px wide ("Mugs / 34 piece / in stock" on three lines) and the right-hand keys are cut at the edge.
  - "Total and change", **Take cash**, **Take a card** and **Next customer** lie at y 582–700 of that pane, behind the "Basket" panel that covers the lower half of the screen (y 410–844, mostly empty). The cashier must scroll the small pane to pay.
  - Two baskets are on screen.
- Expected: `05-money.en.md` anchor `user.money.till-layout`: "the phone and the tablet are laid out both ways"; a phone till shows the total and the payment keys without scrolling.
- Evidence: `shots/c/phone-till.png`; the Demo's Front counter layout at Phone width in the editor: `shots/c/layout-front.png`.
- Existing: NEW (#4820 is the desktop screen)
- Done when: at 390x844 the Front counter shows one basket, the total and the payment keys without scrolling.

### F-8 ux(till): the receipts list has no date, time, till or cashier, and its order follows no visible rule
- Filed: as #4873
- Kind: ux / value
- State: REPRODUCED (two visits)
- Where: `/till/receipts`
- Actual:
  - Order under "Issued": R-00003 (correction), R-00002, then after my sales R-00026, R-00025, R-00024, R-00001, R-00023 … R-00004.
  - No line shows when or on which till it was issued.
  - The shared receipt (**Show the receipt**) has no date, no business name, no tender and no change either: "Receipt R-00024 · … · VAT 20%: €3.09 on €15.46 · Total €18.55 · Issued under: Code général des impôts, annexe II, art. 242 nonies A (mentions des factures) (2026-11)" (French legal text in the English interface).
- Cause seen in the seed: a live Demo sale is stamped `DateTime.utc(2026, 11, 23, 10, …)` (`lib/core/demo/data/till/demo_till_sale.dart:294`), six months after the Demo's 13 May 2026. Same family as the stock dates in #4819, whose cause is `demo_stock_ledger.dart:78` (`_anchor = DateTime.utc(2026, 11)`): the transfer still says "Loaded on 01/11/2026".
- Also: the seeded Saturday receipts name "1 unit Mug" and "2 unit Coffee to go" (`demo_till_saturday.dart:83-84`), while the item is "Mugs", its unit "piece", and no item "Coffee to go" exists on the till or in Items.
- Existing: NEW for the list; the dates add a code pointer to #4819.
- Done when: each receipt line shows its date, time and till, the list is newest first, the shared receipt carries date, seller, tender and change, and Demo sales are dated on the Demo's day.

### F-9 fix(demo): the Mugs key said "52 piece in stock", then "34 piece in stock", without a mug being sold
- Filed: in #4812
- Kind: value
- State: READ (once; #4820 quotes 52 and #4812 quotes 34 from the earlier pass)
- Where: `/till`, Front counter, first session after entering the Demo
- Actual: first paint of the keys "Mugs 52 piece in stock"; after the first payment attempt "34". Stock › Movements holds four lines dated 13/05/2026 that account for the 18: "Mugs MAIN → CUSTOMER 12 piece", "Mugs MAIN → CUSTOMER 6 piece" (and "Installation cable MAIN → CUSTOMER 10 m", "CUSTOMER → MAIN 4 m"). 54 − 12 − 6 (transit) = 36 at MAIN + 10 + 6 = 52 before them.
- Likely cause (inferred, not traced): they are booked by the sales side (`demo_stock_ledger.dart:214-231`, goods deliveries and a credit note) some time after the till first read the stock. After **Reset the demo** the key says 34 from the start, so it could not be repeated.
- Expected: one figure for one item from the first screen on.
- Existing: adds to #4812 (the transit count): the count also changes during the session.
- Done when: the Demo's seeded deliveries are in the ledger before any page reads it.

### F-10 doc-mismatch(till): what the guide promises and the Demo till does not show
- Filed: as #4874
- Kind: doc-mismatch
- State: READ
- Where: `/till`, `/till/drawer`; `docs/guide/user/05-money.en.md`
- Items:
  1. Anchor `user.money.till.weighed`: "To sell it **By price**, tap that choice and type the **Amount asked**". The weight dialog of Coffee beans has only "Weight in kg", Cancel, OK.
  2. Anchor `user.money.till.keys`: "Where items have a till category, chips above the keys show one category at a time; **All** shows every key." The Front counter shows no chips (its seeded layout has no category keys), although `/till/categories` lists Coffee, Fresh, Gifts. With Till sessions switched off the same till shows "All · Coffee · Fresh · Gifts".
  3. "Terminal console" on `/till/drawer` is in no guide chapter (`grep -i "terminal console" docs/guide` finds nothing). The card shows "1 × Coffee beans €24.00 · Total €24.00 · of which tax €4.00" with no till, no state and no action. By its amount it appears to be the unfinished card sale that Receipts lists as "Waiting for a card answer".
  4. Anchor `user.money.till.weighed`: "No weight, or a weight of 0, is refused with *Weigh this item first.*" — true, but the dialog closes and the sentence appears at the foot of the basket panel (y 856), far from the key. Same for "The cash given is less than the total.": the cash dialog closes and must be opened again.
- Existing: NEW (item 4 touches #4820's dialog notes)
- Done when: the guide and the Demo agree on each of the four points.

### F-11 ux(till): small things around paying (adds to #4820)
- Filed: in #4820
- Kind: ux
- State: READ (item 1 tried once; the buttons are shown active after every sale)
- Where: `/till`, `/till/receipts`, `/till/drawer`
- Items:
  1. After "Sold · Receipt R-00027" **Take cash** and **Take a card** stay active. Take cash opens the dialog again for €4.20; paying 10 closes it and nothing changes or is said. The remove buttons of the lines are disabled now, so #4820's "still editable" is only partly true on this build.
  2. A card sale shows "Change due: €0.00".
  3. Give money back on a sale paid by card offers "Cash" and "Other", not the card.
  4. Count and close: "Float €100.00, sales €22.75, …" — "sales" are the cash sales only.
  5. The float field refuses "-5" with "Type an amount." (says nothing about the sign).
  6. `/till/journal`: buttons "Close 2026-04", "Close 2025" and the period "2026-04 Signed" show the raw month; "Close 2026-04" stays offered after April is closed.
  7. `/till/drawer`: the "Market stall" card is stretched to the height of the open "Front counter" card.
- Existing: adds to #4820 (items 1–3), rest NEW and cosmetic
- Done when: a sold basket offers only the receipt actions and Next customer, and the other labels say what they count.

### F-12 fix(demo): the cramped till keys come from the seeded desk layout, and the layout editor hides a key under its button
- Filed: in #4820
- Kind: ux
- State: READ (editor + live till compared)
- Where: `/till/layout/demo-till-front`, Desk width
- Actual: the Demo's desk layout is a 12-column grid in which each item key is "1 by 1" (54 px in the editor, 80 px at the till) while the "Basket" widget is "6 by 4" and empty. That is the cause of #4820's 80 px keys with broken words. Without a layout (Till sessions off) the generated keys are 156 px wide with category chips. In the editor the **Add a widget** button floats over the preview's "Next customer" key (Phone width).
- Evidence: `shots/c/layout-front-desk.png`, `shots/c/layout-front.png`; seed `lib/core/demo/data/demo_till_layouts.dart`.
- Existing: adds to #4820 (the cause is Demo data, not the key renderer)
- Done when: the Demo's Front counter desk layout gives item keys at least two columns, and the editor's action button covers no key.

### F-13 value(features): the two views of Features count differently, and a German or British feature makes a French business "Partial"
- Filed: as #4875
- Kind: value / ux
- State: READ (both views read in the same state)
- Where: `/features`
- Actual:
  1. Switches: "On 204 · Off 5 · 209 shown". Processes: 22+16+13+17+23+17+53+18+24+5 = 208 features, of which 203 on. One feature is in no process, or is counted twice.
  2. "Membership commerce. Partial. 0 of 1 subprocess active. 22 of 23 features on. Switched off: TSE at the till (Germany)"; "Billing & payments. Partial. … Switched off: Submit UK VAT returns to HMRC". The business is French, yet the whole till process reads "0 of 1 subprocess active" because of a feature for another country.
  3. The process card's **Switch on** previews "Switch on Services & pricing — Switched on (2): Till sessions and day close, TSE at the till (Germany) · Works again (9) · Already on (24)": 35 features for a process the card counts as 23, and it would switch the German TSE on in France.
- Expected: `docs/guide/setup/09-training.en.md` line 44: "You see which capabilities are on, which are waiting for a prerequisite and why" — true once something is off (see Checked), but the counts and the "Partial" state mislead.
- Existing: NEW
- Done when: both views show the same totals, a feature of another country does not lower a process's state, and the process switch-on does not include it.

### F-14 ux(features): switching and finding a feature
- Filed: as #4876
- Kind: ux
- State: READ (each seen once)
- Where: `/features`
- Items:
  1. A feature's card › **Change it among the switches** opens the Switches table at its top (Accessory supplements …, 209 rows), not at the feature: it has to be typed into Filter.
  2. **Switch off** on "Till sessions and day close" acts at once, with no word about the nine features its card names as needing it; **Switch on** asks "Switch on an experimental feature? Not yet reviewed as stable …".
  3. The page opens on Switches; the guide's exercise starts from the process cards.
  4. Escape did not close the "Switch on Services & pricing" preview (confirm outside headless).
- Existing: NEW
- Done when: the link lands on the feature's row, and switching off a prerequisite names what will wait.

### F-15 value(stock): raw or self-contradicting figures on stock pages (adds to #4812)
- Filed: in #4812
- Kind: value
- State: READ
- Items:
  1. `/stock/reorder`, No supplier chosen: "Syrup MAIN · 19.000001 l proposed" (order up to 20 l − 0.999999 l on hand).
  2. `/stock/value`: "calculated 13 May 2026 from 7 movements" while Movements lists 15 lines; after two more moves "from 9", after a count loss still 9. The amounts themselves agree: 206.25 + 28.80 + 4.10 + 1,220.78 = 1,459.93.
  3. `/stock/settings`:
     - "Now: add_one" (a code) for the repeated-scan rule.
     - "Cycle count: high-value threshold — The value, in minor units of the business currency … Between 1 and 100000000 currency units … Now: 50,000 currency units": minor units or currency units? No € amount is shown.
     - The page is headed "MY FINANCES — Statements, payments, invoices and what they are made of."
  4. Move goods / Take out goods / Count: the field is labelled "Quantity ()" and "Counted ()" until an item is chosen; "Take from" offers all ten places, also those that hold none of the item.
  5. `/settings/units`: "m² — 1 m2 = 1 m²".
  6. `/stock/items`: Mugs' home place is "DEPOT-BACK" (Central depot) while all its stock is at MAIN, MAIN-SHELF-A and on the way (`demo_stock_registry.dart:40`).
  7. A take-out made with the default "Used by the business" is listed as "MAIN → LOSS", the same as a loss.
- Existing: adds to #4812 (items 1, 3, 4); rest NEW and small
- Done when: proposals round to the purchase unit, codes are replaced by their names, and the threshold is shown as money.

### F-16 value(demo): number series that disagree with the Demo's documents
- Filed: as #4859
- Kind: value
- State: READ
- Where: `/settings/number-sequences`
- Actual:
  - "Credit notes · Next number · CN-2026-0002 · Not saved yet: until this series is saved, credit notes take invoice numbers." — a next credit-note number and the statement that credit notes use invoice numbers, on one card.
  - "Members · Next number · M-0001" and "Payments · Next number · PAY-2026-0001" in a business with members and recorded payments.
  - Each card shows an unticked box "Gapless — guaranteed" under a text that says the series is gapless (read from the text dump only, not looked at in a picture).
- Existing: NEW
- Done when: each series' next number follows the Demo's last document of that kind.

### F-17 ux(settings): an unsaved change is neither warned about nor dropped
- Filed: as #4877
- Kind: ux
- State: READ (once)
- Where: `/settings/number-sequences`
- Steps:
  1. Invoices › Prefix: type FA- (the card previews "Next number · FA-2026-0004").
  2. Click **Till** in the menu.
  3. Come back.
- Actual: no question on leaving. On return the card still shows "FA-2026-0004" and the field FA- (read with the field focused), as if saved. Nothing on the page tells saved from unsaved, and **Save** itself shows no confirmation. The stock rules (`/stock/settings` › Change › Save) also save silently, but there the "Now: …" line changes.
- Existing: NEW
- Done when: leaving with an unsaved series asks, or the page reloads the stored series, and Save confirms.

### F-18 a11y(editor): the plan is one unnamed area, and "Tap a desk to add a seat" finds no desk to tap
- Filed: as #4878
- Kind: a11y / ux
- State: READ (headless — confirm)
- Where: `/editor/level/level-1` (Ground floor)
- Actual: the accessibility tree holds one node "Floor plan drawing area"; rooms, desks and seats are not in it. With **Seat** chosen ("Tap a desk to add a seat · Done"), the selected desk is entirely covered by its four seats. A tap on the desk's edge above the seats and one in the gap between two seats added nothing and said nothing.
- Evidence: `shots/c/editor-seat2.png`, `shots/c/editor-seat3.png`
- Existing: NEW
- Done when: the editor says why a tap added no seat (desk full?) and its objects are reachable by name.

### F-19 ux(demo): the Demo's invitation QR is a join link to the live server with an invented code
- Filed: as #4879
- Kind: value
- State: READ (an automatic visit of the page)
- Where: `/workspace-code`
- Actual: the QR's content is `deskilo://join?v=2&role=user&code=GOODCODE22&url=<the production server address>&key=<its publishable key>`. By the link's content, a visitor who scans it with the app would be sent to the real server with a code that does not exist there (not tried). The key is the public one of the web app; nothing secret.
- Existing: NEW
- Done when: the Demo's code page shows a QR that the app recognises as a Demo code, or none.

## Checked and fine
- **DC-0001 (9 May 2026)** matches the guide's Demo sentence: expected €952.64, counted €952.14, difference −€0.50, "Coin dropped"; Sales €852.39 = Cash €815.04 + Card €37.35; paid out €12.40; receipts R-00004 to R-00023 (20). 150.00 + 815.04 − 12.40 = 952.64.
- **Day close number:** DC-0002 after DC-0001; closing the same day again reopens the same report (no DC-0003).
- **Receipt numbers** are consecutive: R-00024, R-00025, R-00026 (correction), R-00027; after the reset R-00024 again.
- **Prices and VAT on receipts:**
  - 0.350 kg × €24.00 = €8.40.
  - R-00024 VAT 20 %: €3.09 on €15.46 (= 18.55); R-00025 €4.31 on €21.54 (= 25.85); R-00026 €1.48 of €8.90.
  - The VAT total equals the sum of the lines. The bottle deposit (€0.25) is taxed at 20 % like the syrup it belongs to; the guide states no rate for a deposit.
- **Cash:** change 20.00 − 18.55 = €1.45; less cash than the total is refused; a declined card leaves the sale open ("The terminal declined the card: nothing was taken. Take another payment."); paying a sold sale twice sells once.
- **Drawer:**
  - A paid-out of 5.00 lowers expected cash at once.
  - The empty paid-out form marks Amount, the reference and Reason.
  - A count that differs asks its reason; "The bank amount cannot be more than the counted cash."
  - Close dialog: "Expected €117.75, counted €117.00. Short by €0.75. Taken to the bank: €50.00." (consistent with F-2's wrong expected figure).
- **Correction:** "At most 2." at the field for 3 of 2 mugs; "1 piece left to correct" afterwards.
- **Till boards card:** "Sell on this board as me" → "You sell on it until 19:09" (30 minutes from the real clock), **End** offered — as `06-owner-space.en.md` line 903 says.
- **Till journal:** Close 2026-04 → "2026-04 Signed", Save the archive offered.
- **Split payment (two tenders):** not offered; the guide does not promise it.
- **Stock arithmetic:**
  - Value = quantity × cost for every priced item, before and after a move, a count and a take-out (1,459.93 → 1,457.53 → 1,456.33).
  - Receiving more than is on the way: "More than what is still on the way cannot be received."
  - Count 22 against 24 → "Waiting for approval" → Apply → movement "MAIN → LOSS 2 l".
  - Reorder: beans 12.5 kg ≤ point 20 → 25 kg for Café Import; mugs and oat milk above their points per site and not listed.
  - Expiry offsets (6 d past, in 4 d, in 9 d) are right for 13 May 2026, a Wednesday.
- **#4811** is still true in English after four sales (on hand and movements unchanged).
- **Features, switching "Till sessions and day close" off:**
  - "Membership commerce. Needs attention … 9 features are on but wait for a switched-off prerequisite", each "On, waiting for Till sessions and day close". 23 − 2 off − 9 waiting = 12, as shown.
  - `/till/drawer` leads to `/till`, the till sells without a session, and the stock count leaves the Mugs key.
  - Switched on again, the session screen ("No till is open") is back.
- **`/setup`:** "38 steps, 38 done", "This goal: 17 of 17 checks done" (an earlier automatic visit); not walked step by step (see #4792).
- **`/availability` and `/accessories`:** 7 s and 6–7 s for `hash` + `text`, twice each, the same as `/validation` (7 s). `dump/owner-1440/_console.txt` is empty.
- **Redirects of an earlier automatic visit:**
  - `/kiosk-gate` and `/consent` are guard pages that hand back to the start when no kiosk or consent is due (`lib/app/route_policy.dart:250,380`).
  - `/plan → /reserve` and `/money/sales → /invoices` are written redirects (`lib/app/routes/plan_routes.dart:21`, `money_routes.dart:201`); `/events → /calendar?view=alerts` is `events_routes.dart:48`.
  - `/suppliers → /money/suppliers`, `/messages → /calendar`, `/pending → /reserve`, `/money/cash → /money/status` and `/demo → /reserve` were not traced.
- **Phone 390x844:** `/stock/items` (cards with a chip row per item), one item (`/stock/items/demo-item-beans`), `/features` (chips wrap, cards readable) and `/workspace-settings` (sections as chips + More, Save bar at the foot) show no overlap or cut text in the text dumps. Pictures `shots/c/phone-*.png` were taken; only the till one was looked at.

## Not reached
- **`/editor`:** no seat could be drawn or moved (the test tool has no drag; see F-18), so "save, see it on `/reserve`" was not done.
- **`/workspace-settings`:** no value changed. The readiness list ("Setting up this space") was not found on this page — it holds the settings sections and a tip strip — so the list's lines were not checked against the Demo.
- **Not opened live (earlier automatic visit text only, skimmed):** `/formats`, `/me/formats`, `/settings`, `/settings/colours`, `/settings/payment-terms`, `/settings/personal-info`, `/settings/public-page`, `/settings/questions`, `/settings/sites`, `/settings/wording`, `/settings/assistants`, `/settings/assistant-setup`, `/nfc-config`, `/badge-kiosks`, `/deployment`, `/server`, `/business-privacy`, `/privacy`, `/validation`. No change–save–return test on them. Invalid-value and unsaved-change behaviour was tested only on number sequences, the stock rules and the till and stock forms.
- **Stock pages read, nothing done:** `/stock/cycle-counts` (only the list: "High-value shelf · due 4 May 2026 · 4 of 4 still to count"), `/stock/groups`, `/stock/units`, `/stock/places`.
- **Till:** **Take goods back** on a correction, **Record the terminal's answer** on the seeded unfinished sale, the Bakery counter and Market stall tills, editing cash reasons and till categories, the administrator and member personas.
- **Server:** whether F-3 and F-5 also hold on a real server (only the Demo's data layer was read).
