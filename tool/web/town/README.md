# A year in a small town

A robot lives a scenario in the built web app: the businesses of a small town, day by day, on their chosen date. It works
through the screens only. It calls no function of the server and writes nothing into the database; what a screen cannot do
is counted and named, never passed over. It uses the parts of the walk (`tool/web/walk/README.md`), which checks every step
for errors of the page and refused calls.

The scenario and the plan for the setup are private files. They are named on the command line and never copied into the
repository; the tests use a tiny town of their own.

```
tool/web/town/server.sh build                    # the web app, into build/web
tool/web/town/server.sh start                    # the local server with every migration; "stop", "off", "wipe one"
npm ci --prefix tool/web                         # Playwright, at the pinned version
export BROWSER_EXECUTABLE="<a Chrome or Edge that is installed>"
node tool/web/town/town.mjs count SCENARIO       # what each kind of line is, by kind and business
node tool/web/town/town.mjs setup SCENARIO PLAN --only BA,MI
node tool/web/town/town.mjs live SCENARIO PLAN --from 2031-01-01 --to 2031-01-05
```

- **server.sh** books 4.5 GB for the virtual machine before it starts it, downloads nothing (a missing image is named and
  the start refused), and stops a stack that another machine could reach. Mail, payments, filings and accounting are off.
  The stack `two` has ports of its own for a later move from one server to another.
- **reader.mjs** puts the lines of the scenario in the order of date and time over all businesses. `kinds.mjs` holds the
  decision for each kind: a step on a screen, a figure to compare, a note, or not possible. A line that fits nothing stops it.
- **book.mjs** keeps what is done by the ID of its line, with what the app gave for it, in `~/.deskilo-town/<stack>/book.jsonl`.
  A stopped run goes on there. A step whose end is not known is looked for on the screen first.
- **guard.mjs** asks the page after every change of business: the name ends in " UAT", the app marks the business as a test
  one, and the server is this machine. The first no ends the run.
- **windows.mjs** gives each person a window of their own, in the time zone of the town, two at most at once, and closes it when they are
  done, in a browser with a profile of its own that reaches no other machine. After each choice of a date every open
  window is loaded again: the server of the town runs without the part that tells windows of a change. A window or a browser
  that does not close in 15 seconds is ended with what hangs in it, so a run always comes to its end. Ctrl+C or a plain `kill` ends a run
  the same way: the windows are closed, the book is let go, and the next run looks up the step that was going on.
  `TOWN_SCALE=0.5` draws the pages at half their size: they stay as they are, a busy computer has up to a third less to do, and
  the pictures of a stop are smaller.
  A part of a page that says it took too long is asked for again with its own button, up to three times, as a person would.
- **setup.mjs** makes the accounts, the businesses and their functions, and chooses their date. The plan says what each
  business is; its shape stands at the top of the file.
- **outfit.mjs** gives each business its legal identity, its bank account with the first balance, its customers, suppliers
  and items from files, and its classes with teacher, room, timetable and memberships.
- **people.mjs** brings people into a business: they join with its code in windows of their own, and its owner lets them in.
- **places.mjs** draws the floors, rooms and desks of the plan in the editor of the app, each desk with one seat.
- **bookings.mjs** has the members reserve a desk for the hours of their check-in and come in at it, each in a window of their own.
  A day with a check-in is lived at the time of the first one (**moments.mjs**): the app takes nobody in much earlier. Leaving
  is no step: the app ends the stay with the booking. The owner reserves a room that is booked as one in their own name for
  whoever hires it, since a booking is for a member; the plan names "featureLevelBooking" among the functions then. **passes.mjs** sells a pass and compares
  what is left of it; "wholeDayCountsTwoFrom" in the rules is the day from which the business counts a whole day as two, and
  before it a pass whose count differs for that reason alone is a gap that says so (`Explained` in **stops.mjs**), not a failure.
- **classes.mjs** has the members book a place in a class and come in to it on their own page of today; whoever has another
  booking at that time is checked in by the teacher. The teacher reads on the roster who came, and the owner sells a
  membership or a pass at the desk, which issues its invoice. Where the scenario has a class in another room than the
  timetable ("otherRooms" in the plan), the owner moves that one date in the calendar and publishes it before anybody books.
  A class that is held on one day besides the week ("alsoOn") is put on the timetable for that day alone.
  Once their payments are matched, the memberships have to be valid on the page of the clients, and where a membership has a
  number of classes a month ("aMonth"), the page "What I hold" of the member has to say how many came out of it. A class without a price takes
  nothing from a membership. A sale that a stopped run began is looked for by its invoice, and nobody is sold what they hold and have not paid.
- **lessons.mjs** books the lessons of a class that the scenario writes with a word of its own ("called" in the plan): the desk
  books each client by name, also who booked on the page in the scenario, since a member cannot take a class with a price
  before they hold what pays for it. The ticket is an invoice, and the teacher ticks on the roster who came. Who waits for a
  full lesson is put on its waiting list; when the desk takes a booking back, the app holds the place for the first of them, and the desk books them into it. A substitute of the plan ("substitutes") gets
  the lesson of one date on the board of the classes.
  A card of ten is sold at the desk by the name of the product; where the scenario takes a class from it, the desk books its client into
  the class that is held on that day alone, and the page of the clients has to say how many are left.
- **quotes.mjs** writes and sends a quote, records that the customer accepted and makes the order from it, and bills the hours of
  a project from its page. A quote with a cap offers that many hours. A project knows only a price before VAT, and its
  invoice takes at most 100 entries: a business whose prices have the VAT in them writes an invoice of its own for its hours.
- **orderbills.mjs** makes the invoice of an order on the page of that order, "Invoice this order", from the day that "invoicesOrdersFrom" in the
  rules names; the order says "Invoiced" then. Without that day, and for what is older, the invoice is written beside its order.
- **rules.mjs** lets the members book ("membersBook") and says how a business asks for its money: the days to pay, the series of its credit notes, when reminders
  are due, the passes it sells, and the services ("services") that the owner puts on the month of a member, as the parking. A new
  business bills the subscriptions of the next month by itself three days before it begins; "automaticBills": false is for one whose scenario bills by hand.
- **openings.mjs** closes the business on the public holidays of its year ("holidays" in the rules) and says what may happen
  outside the opening hours ("evenings": "Free"). The app leaves out the holidays of a month with a bill: a business that
  was set up without them gets 1 January by hand, on that day at noon.
- **leave.mjs** has somebody ask for time away on their own page and the owner answer it in the alerts, as the scenario does; what
  was refused is asked for again with the new days. Whoever works alone answers themselves.
- **plans.mjs** compares the half-days of a member's plan for the month, on the member's own page, with the days of the file.
- **tabs.mjs** puts what a member takes now and pays later on their month, for the amount of the file; the app takes it from
  the stock, and **stock.mjs** compares what is left at the end of the day.
- **days.mjs** lives a span of days with one command, in the order of the scenario: the date is chosen, each line done by the
  person it belongs to, the figures compared, a copy of the book kept. A line that fails is tried once more in new windows and
  then becomes a gap with its reason; so does each line that builds on it (**needs.mjs**). **acts.mjs** holds the way of each
  kind, and says for which of its lines there is one. Started again, the run goes on where it stopped; what failed stays a gap until
  `--retry` asks for it. A file `stop` in the folder of the town, `touch ~/.deskilo-town/<stack>/stop`, ends the run between two lines;
  a run that is killed leaves one half done, and some of those have to be looked at by hand.
- **reminders.mjs** shares the reminder that is due from the queue of the invoicing, each level after the one before, and
  reads it on the invoice. A window of the robot has no share sheet, so the app keeps the letter as a download.
- **refusals.mjs** tries what the app has to refuse: more goods than there are, a place that is taken, one person too many in a
  lesson, somebody of the staff where only the owner may go, and a project that a customer does not share.
  `town.mjs refusals SCENARIO PLAN [--only goods,place,lesson,staff,project]` does each with the people that `refusals` of the
  plan names, and fails when the app lets one through. It goes in a town of its own, except for the lesson.
- **night.mjs** lives a month, or several in their order (`--month 2031-01,2031-02`), of several businesses with nobody looking on: `town.mjs night SCENARIO PLAN --month 2031-01 --only BA,MI`,
  in that order, each to its close on the first day of the next month. What stops one business ends that one only, with its line and a
  picture; the next begins in new windows. Too little memory or disk, and a page outside of a test business, end the night. Its report lies in
  `~/.deskilo-town/<stack>/night/` and is written anew after each business. When a job waits for memory between two of them, the town
  gives back all it has, its server too, and starts it again once there is a place. Given again, the command goes on where it was.
- **again.mjs** reads the figures of a day that is over once more, `town.mjs figures SCENARIO PLAN --on 2031-01-31 --only BA`: after
  new migrations, which must not have changed one. A business that went on comes back to that day for it, and goes forward again.
- **stops.mjs** names the few things that end a run: a figure that differs from the scenario (it is read twice), an invoice, a bill, a
  statement or a payment that nobody can explain, a page outside the test business, the third failure of one kind of line, and too
  little disk or memory. **span.mjs** is the table at the end, printed also when a run stops: day, lines done of those due, figures, minutes, gaps.
- **trade.mjs** orders goods, takes them in, records and approves the bills, issues invoices, and reads the payments of a
  day in as one statement, those to suppliers as money out; a payment has a way only once the book knows its invoice or its
  bill. The sure matches are confirmed at once, a supplier's bill is paid with its own movement.
- **prices.mjs** says of each business whether its prices have the VAT in them, and proves it from the totals of the scenario
  before a day is lived; `town.mjs prices SCENARIO` prints that. The total of each invoice, quote and order is
  compared with the scenario the moment it is made, and another one ends the run before the next line.
- **corrections.mjs** puts right what went out with another total: `town.mjs correct SCENARIO PLAN --only BA` cancels the invoice or
  the order on its page, on the day on which the business stands, and makes it again. The book keeps the wrong one, and
  `against` names it beside the figures. A quote that the customer accepted stays beside the new one; `town.mjs aside SCENARIO PLAN --only BA`
  sets it aside on its page when its total is not that of the scenario, since that cannot be undone. The wrong order made from it is cancelled
  before, where it is not invoiced and no delivery, deposit or project belongs to it; else both stay, with the reason.
  With `--missed` it reads no total again: it records the hours and matches the payments that were missed on their day.
- **before.mjs** is what a step that sells, bills or pays looks for first, also when the book knows nothing of it: what it
  made before, in this business and by its own ID. An invoice, a bill or half a statement that nobody can explain ends the
  run. The till has no such look: a receipt names no ID, so a sale whose end is not known is looked at by hand.
- **till.mjs** opens the till with its float, sells what each table had and takes the card, counts the drawer, closes the
  day and compares its report with the sum of the scenario. "vat" in the plan changes the rate of what it sells on a day. The till has no commissioning: the app only warns.
- **passes.mjs** sells a pass on the page of the member: it is a charge of their month.
- **months.mjs** bills the month of a member at its end, with the passes, the parking and the kiosk in one bill. A pass that
  is paid on the day it is sold is not billed that day, or the month would be closed for whatever comes later: its payment is
  read in and stays "To match" until that bill is there. "parking" in the rules of the plan names the service. Where the
  book says that a month was billed early, the end of the month goes onto an invoice of its own.
- **fees.mjs** gives the bands of the fees their amounts and each member the share of the plan: the app gives whoever joins
  the whole month. Who joins later gets theirs as the last part of joining.
- **compare.mjs** reads at the end of each day what the business invoiced and received in the month so far, what its
  customers owe and what it owes its suppliers, and compares it with the lines that are done; a line without a way is
  named beside the figures. `town.mjs against SCENARIO --only CO --from DAY --to DAY` prints the figures of the file beside
  those of the lines done and needs no server; `live ... --again` reads the pages of the day on which a business stands anew. No page says how much is on a bank account, so that figure is not compared.
  A business that goes back to a day has the bills and payments of its later days on the pages already: such a day is compared with all that is
  recorded by then, and the table says so ("known to 2031-01-31"). The last day of a month is always compared with its own lines alone.
- **exports.mjs** has the accounting file made at the end of the month, as the accountant gets it, and reads it: every entry balances, every
  invoice stands in it once, the customers owe in it what the scenario says, and made again it is the same file.
- **closing.mjs** ends a month: whoever closes it reads what was invoiced, what is owed both ways, what is overdue and what the
  bank still has to match, each on its page, walks the month-close wizard to its end, and closes the month in the books. The
  lock waits for every bill of its day. Both are done on the first minute of the next day: a month is closed when its last day is over. It needs "Accounting periods" among the functions of the plan.
  The first balance of the account is set aside with its reason before, since the books have no opening entry for it.
- **cards.mjs** reads the card sales of a day in as one payment of the bank and says on that movement which day of the till it pays. Both can be done
  later, on whatever day the business stands, while the month is open. `town.mjs reopen SCENARIO PLAN --month 2031-01 --only BA --reason WORDS`
  opens a closed month again on the page, with its reason; `live` up to the last day of the month closes it again.
- **stock.mjs** compares what is left of an item once the sales and the tabs of the day are done.
- **deliveries.mjs** hands over goods that an invoice sells from the stock: "fromStock": {"Lunch": "Roll"} in the plan says that "Lunch × 5" on an
  invoice is five rolls. The invoice names the item and the price of one; the goods leave with the line "Delivery" of the scenario, and the stock is
  compared after it. A thing that a customer fetches at the counter ("Pickup") is on their quote as an item of the stock and leaves on the page of the
  order; what a supplier sends to the customer himself has no "Stock · Issue" in the scenario, stays free text, and its delivery has no way. Pieces that an order sells ("2 lamps") leave on the order, and their invoice is one in words
  beside it; the business needs "featureGoodsDeliveryTitle" among its functions, or the page of the order offers no delivery.
- **customers.mjs** writes the country into the record of who buys goods, which their VAT asks for: that of the business, for a business of the same
  town and for whoever fetches the goods at the counter.
- **returns.mjs** credits a customer the whole invoice that a "Credit note" of the scenario names, pays the money back on it ("Refund"), and records
  the credit note of a supplier. A closed month takes none of them. **moneyback.mjs** reads the money of a credit note in on the bank, what went
  out and what a supplier pays back, and matches it with its note.
- **shelves.mjs** moves goods between the places of the plan ("shelves": {"kiosk": "Kiosk"}), throws goods away with their cause
  and counts them. **goodsback.mjs** takes goods of a customer back over the movement by which they left.
- An order that names its goods in words only gets the item by a second revision (`nameGoods` in **quotes.mjs**) before they leave.
- Whoever stands under "leaveOut" is no supplier: money that goes to them, such as wages, is a gap, and the month closes without it. The owner can
  open the month again.
- **hours.mjs** makes the projects with their teams and records the hours of each person on them. A project needs a
  customer, so work for the business itself is kept on one whose customer is the business. A project without a "rate" in the plan takes
  hours that are not billable: the app asks for no price then. `town.mjs hours SCENARIO PLAN --to 2031-01-31 --only BA` records what had no
  way on its day, each entry for its own day, whatever day the business stands on.
- **projects.mjs** lives the work of a project beside its hours: the authorized hours are its planned hours, a phase is a milestone with
  its day and its hours as weight, accepted by the customer at its end, and a piece of work is an event with who does it, marked
  as done on the day it is ready. The function "Project milestones" has to be in the plan. The sums of hours are compared with
  the entries on the page. Reviews, risks, requests for a change, the answer of a customer to one, and hours for a phase have no way.
  `live ... --then 2031-02-01` brings a business forward again that went back to days of its past for what it had left out.
- What the town keeps lies in `~/.deskilo-town` (or `TOWN_HOME`), never in `build/`: the book and the sign-ins of the
  people cannot be made again, and without them the data on the server is of no use. After each run a copy of both goes
  to `kept/` there, and the last three stay; to go on from one, copy what is in it back to `<stack>/`.
- **others.mjs** looks who waits for memory on this computer. The robot asks between two lines of a day, between two
  businesses and between two people of the setup: when a job has waited for 5 minutes, it closes the browser, gives the
  booking back and goes on when there is a place again. The virtual machine stays on: `server.sh off` gives that back too.
- **server.sh copy one** copies the virtual machine with the data of the town into a new folder of `~/deskilo-wt/town-copies`, before
  new migrations reach a town that has lived for long: `start` applies them unasked. It refuses while the machine runs or is booked and under
  20 GB of free disk, and checks that every file is there with its length. Whatever else lives in that machine is in the copy
  too, so no command brings it back: that is decided and done by hand.
- **server.sh settle** lowers the booking to what the running town may still take; town.mjs calls it itself.
- What stops a run lies in `~/.deskilo-town/<stack>/failures/` with the words and a picture of every window. A fault that does
  not stop it is a line in `faults.txt`.
