# The Demo walk of 10 December 2026, second pass

A manual test of the published web app's Demo workspace, done on 10 Dec 2026 on build `068a00124`, after the first pass of the same day (#4811–#4825). It filed 50 issues (index #4880) and 13 comments. #4882 asks for an independent review of what is written here.

## Method

- Edge 158, headless, on Windows, without a GPU; English interface (one automatic visit of every page in French); 1440×900 and 390×844.
- The Demo's four viewpoints (the owner, a member, an administrator, the kiosk tablet) in Atelier du Marché. Lindner Beratung and Hudson Cooperative Workspaces were opened; the other Demo businesses were not.
- The pages were driven through the accessibility tree of the web build. Every page of the route table was visited once automatically at both sizes, then one lead and three testers walked one area each.
- Expected results come from the guide (`docs/guide`), above all the Week-0 exercises of `docs/guide/setup/09-training.en.md`.
- **State** in a finding: REPRODUCED = done by acting on the page; READ = seen on a page once, not repeated.
- Code pointers are on master at `068a00124`.

Three traps of the method produced false findings before they were found. A reviewer who repeats the walk the same way will meet them:

1. A shell that rewrites an argument such as `/me` into a file path makes the app answer "There is no page at this address".
2. Right after the window is resized, a click by label can use the position from before the relayout.
3. The accessibility tree shows a text field's value only while the field has the focus: "the field is empty" needs a picture.

## Files

| File | Holds |
|---|---|
| `findings-a.md` | booking, calendar, classes, people, messages, the personas: 20 findings |
| `findings-b.md` | money and documents: 25 findings |
| `findings-c.md` | stock, the till, features and settings: 19 findings |
| `menu-redesign-mockup.html`, `shots/menu-redesign-mockup.png` | the menu today and as #4836 proposes it |
| `shots/` | the lead's screenshots; `shots/a`, `shots/b`, `shots/c` those of the three areas, named as in the findings |

Each findings file ends with **Checked and fine** and **Not reached**.

## Index

### Filed by the lead

| Issue | Title |
|---|---|
| #4831 | fix(web): after a publish, an open or cached tab cannot fetch the Demo's code — "The demo could not be opened", with no hint to reload |
| #4832 | ux(demo): the Demo strip — Reset acts without asking, the viewpoint is a hidden four-step toggle, and the guide describes another control |
| #4833 | fix(demo): the Demo practice Lindner Beratung issues a coworking invoice to "Flo, 1 Rue Test" without VAT, numbered INV-2026-0001 after 180 invoices — and contradicts the setup guide's worked example |
| #4834 | feat(help): the in-app guide cannot be searched — 503 headings behind one flat "Contents" drawer |
| #4835 | fix(a11y): read-only state chips are announced as unchecked checkboxes on the web — "Integrity verified, checkbox, not checked" |
| #4836 | design(nav): the menu does not show its levels — a module's pages start left of their own module. One fold, an indent, three named parts |
| #4837 | ux(planner): the week planner shows four of seven days at 1440 px, says "Nothing planned yet" over a planned week, and the panel covers a room's column |
| #4881 | fix(events): a member is offered Accept on his own request and validates it — nobody approves their own request unless a rule says so explicitly (finding A F-1, with the owner's rule) |

### From the three findings files

| Finding | Title | Where it went |
|---|---|---|
| A F-1 | fix(events): a member validates his own whole-room request | issue #4881 |
| A F-2 | fix(demo): a message sent in a workspace conversation is dated 27 Aug 2026 | issue #4838 |
| A F-3 | fix(demo): a conversation is not shared between the personas, and a sent one leaves the sender's list | issue #4839 |
| A F-4 | doc-mismatch(training): the administrator's exercise "answer the printer paper expense" cannot be done as the administrator | issue #4850 |
| A F-5 | fix(attention): accepting "New member" changes nothing for the person, and "Admit 1 person asking to join" opens the whole members list | issue #4840 |
| A F-6 | fix(attention): the deletion request names only a date — it removes S2, not P1 (correction to #4813), and it says "checked in" for a booking never checked in | comment on, or part of, #4813 |
| A F-7 | fix(reserve): the third overlapping booking is refused with "one place at a time" although the limit is 2 | issue #4841 |
| A F-8 | fix(calendar): past days offer "new booking" and answer "the seat may have just been taken" | issue #4842 |
| A F-9 | value(members): the half-day allowance of one member has three different figures | issue #4843 |
| A F-10 | ux(reserve): "View my membership" opens Settings on "Help & about"; the membership section is below the fold and shows no plan | issue #4844 |
| A F-11 | doc-mismatch(demo): four personas, not three; the order and the "View as" label differ from the guide | comment on, or part of, #4832 |
| A F-12 | doc-mismatch(discover): the neighbour's page has no "Plans and prices", the hosts do not answer, and the inquiry is listed as "demo-quai" | issue #4845 |
| A F-13 | fix(i18n): two date and time conventions inside the English interface | comment on, or part of, #4818 |
| A F-14 | ux(nav): a conversation sits under "Classes"; a member sent away from a page gets no word | comment on, or part of, #4821 |
| A F-15 | fix(alerts): counters and labels that disagree in What needs you, Overview and Alerts | comment on, or part of, #4825 |
| A F-16 | fix(members): another member's page speaks in the second person; small value gaps in Members and Roles | issue #4846 |
| A F-17 | fix(classes): the class times of #4816 are not reproduced here — the same sessions read nine hours earlier; classes on Saturday and Sunday | comment on, or part of, #4816 |
| A F-18 | fix(calendar): two level groups named "First floor"; the Meeting room is on none of Reserve's levels | issue #4847 |
| A F-19 | reactive(phone): `/calendar?view=alerts` opens the Agenda at 390 px; the view switch is cut to "Ag…" | issue #4848 |
| A F-20 | a11y(reserve): the green "Reserved …" message never leaves; small points on the booking sheet | issue #4849 |
| B F-1 | fix(statement): at the desk the member's statement says "Owed" for months whose invoice is paid, and disagrees with the phone statement | issue #4851 |
| B F-2 | fix(indicators): "Invoiced €0.00" this month while two invoices of the month are in the register; three pages give three figures | comment on, or part of, #4819 |
| B F-3 | fix(demo): an invoice made from a quote or an order gets a number outside the series, is in no list and cannot be opened | issue #4852 |
| B F-4 | fix(quotes): recording the acceptance of QUO-0004 fails with "This part could not be shown"; the answer is lost | issue #4853 |
| B F-5 | fix(invoices): "Balance due" is the invoice total, also when part or all was paid or refunded | issue #4854 |
| B F-6 | fix(quotes): a German business with a VAT number is charged 20 % although "Reverse charge for EU businesses" is on | issue #4855 |
| B F-7 | fix(payments): at the desk the member's Payments tab has no balance, no payment instructions and no "Pay online" | issue #4856 |
| B F-8 | fix(demo): a half-time member is asked to confirm the rent as "scheduled expenses awaiting you" and sees every purchase of the business | issue #4857 |
| B F-9 | fix(invoice-register): no invoice number, three different things under "Period", dates as 13/05/2026 | issue #4858 |
| B F-10 | fix(demo): documents issued inside the Demo are "Issued by Flo" from "Test Space, 2 Place du Marché" | comment on, or part of, #4833 |
| B F-11 | fix(demo): "Gapless — guaranteed", but INV-2026-0002 does not exist; the next payment number repeats existing ones | issue #4859 |
| B F-12 | fix(invoicing): the month close issues an invoice of −€120.00 | issue #4860 |
| B F-13 | fix(indicators): what the detail pages show behind #4819's "Not available" and single totals | comment on, or part of, #4819 |
| B F-14 | fix(reports): printed documents show `**` markers, a period code as the line label and "your newest invoice" over a quote | issue #4861 |
| B F-15 | fix(invoicing): the proposed due date is 14 days where the terms say 10 | issue #4862 |
| B F-16 | docs(training): the Week-0 owner exercise asks for "Preview"; the button is disabled | issue #4850 |
| B F-17 | fix(statement): three of the four statement figures are buttons that do nothing | issue #4863 |
| B F-18 | fix(status): two member rows without a name | issue #4864 |
| B F-19 | fix(l10n): identifiers and broken sentences in money screens | issue #4865 |
| B F-20 | fix(formats): four date and money notations across money pages | comment on, or part of, #4818 |
| B F-21 | a11y(money): status chips are announced as unticked checkboxes | comment on, or part of, #4835 |
| B F-22 | fix(routing): a money page closed to the administrator opens the calendar without a word | issue #4866 |
| B F-23 | fix(quotes): small defects of the quote editor | comment on, or part of, #4817 |
| B F-24 | evidence for #4817: "sent the earlier quantity" did not reproduce | comment on, or part of, #4817 |
| B F-25 | fix(invoice-register): on a phone the register shows neither number nor integrity mark, and the filters take the first third of the screen | issue #4858 |
| C F-1 | fix(demo): the day report leaves out card sales, corrections and refunds — "Sales: €22.75" for a day that sold €48.60 | issue #4867 |
| C F-2 | fix(demo): money given back in cash does not leave the drawer — expected cash stays too high by the refund | issue #4868 |
| C F-3 | fix(demo): saving a number series resets its counter — "Next number · INV-2026-0004" becomes INV-2026-0001 | issue #4869 |
| C F-4 | fix(stock): "On hand" keeps the old quantities after a move, a receive or a take-out until Reload is pressed | issue #4870 |
| C F-5 | fix(stock): "Stock may go below zero: Yes" changes nothing — the move is still refused | issue #4871 |
| C F-6 | fix(demo): the expiry report and the till's lots list goods the stock does not hold | comment on, or part of, #4811 |
| C F-7 | reactive(phone): the till at 390 px hides the total and the payment keys under a second basket | issue #4872 |
| C F-8 | ux(till): the receipts list has no date, time, till or cashier, and its order follows no visible rule | issue #4873 |
| C F-9 | fix(demo): the Mugs key said "52 piece in stock", then "34 piece in stock", without a mug being sold | comment on, or part of, #4812 |
| C F-10 | doc-mismatch(till): what the guide promises and the Demo till does not show | issue #4874 |
| C F-11 | ux(till): small things around paying (adds to #4820) | comment on, or part of, #4820 |
| C F-12 | fix(demo): the cramped till keys come from the seeded desk layout, and the layout editor hides a key under its button | comment on, or part of, #4820 |
| C F-13 | value(features): the two views of Features count differently, and a German or British feature makes a French business "Partial" | issue #4875 |
| C F-14 | ux(features): switching and finding a feature | issue #4876 |
| C F-15 | value(stock): raw or self-contradicting figures on stock pages (adds to #4812) | comment on, or part of, #4812 |
| C F-16 | value(demo): number series that disagree with the Demo's documents | issue #4859 |
| C F-17 | ux(settings): an unsaved change is neither warned about nor dropped | issue #4877 |
| C F-18 | a11y(editor): the plan is one unnamed area, and "Tap a desk to add a seat" finds no desk to tap | issue #4878 |
| C F-19 | ux(demo): the Demo's invitation QR is a join link to the live server with an invented code | issue #4879 |

### Comments added to existing issues

#4794, #4795, #4804, #4811, #4812, #4813, #4816, #4817, #4818, #4819, #4820, #4821, #4825

## Not tested

- The Demo businesses Limmat Cowork Zurich, Kontorhaus Plagwitz, Camden Yard Cowork and Navigli Coworking Milano; the Task wizard; the Document library; the sign-in screen's other entries.
- In the studio: cancelling a class, the waiting list, publishing a planner draft, the pass and membership forms.
- What each findings file lists under **Not reached**: downloads, online payment, the plan editor, most settings pages, check-in and check-out, repeating bookings.
- The server: every finding was made in the Demo, which runs on the device. Where a cause lies in `lib/core/demo`, the server may or may not behave the same.
- The lead checked about a dozen of the testers' code pointers against master; the findings themselves were not all repeated by a second person.
