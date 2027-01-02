<!-- anchor: user.space.overview -->
## Your space, set up by you (Workspace settings)

This chapter is for the people who run a space: owners, co-owners and the administrators they trust with the settings. Here you draw the floors, decide who may come in and when, choose which features exist, give the space its look and its words, and take a copy of everything.

In this chapter:
- [Draw your floors, rooms and desks](help:user.space.editor.levels)
- [Invite people with the workspace ID](help:user.workspace.code)
- [Say when the space is open](help:user.workspace.availability.open-weekdays)
- [Switch features on and off](help:user.features.processes)
- [Fill in the workspace settings](help:user.workspace.settings.country)
- [Give the space its colours and words](help:user.workspace.settings.wording)
- [Decide who may do what](help:user.roles.matrix)
- [Run a wall tablet and badges](help:user.kiosk.mode)
- [Keep a library of documents](help:user.documents.add)
- [Export and import the space](help:user.workspace.export.space-xml)

> **Tip** Most screens in this chapter sit in the menu under **Workspace**, **Availability**, **Features** and **Roles**. Each entry only appears for people who hold the permission it needs, and some only while their feature is switched on. An administrator sees these screens only if the owner has given them the permission in the role matrix.

<!-- anchor: user.space.editor.levels -->
### Space editor: add, rename and delete floors

**Audience:** Owner · Administrator

You want to give the building its floors, in the order people expect them. The **Workspace editor** lists every floor of the space.

<p><img src="images/user-space-editor-levels.en.jpg" width="280"></p>

**Steps**

1. Open [Workspace editor](app:/editor), or tap **Edit workspace** on the Reserve screen.
2. Tap **Add level**, type the name and tap **Save**.
3. Drag the handle at the left of a floor to change the order.
4. Tap the three dots (**Level actions**) to **Rename** or **Delete** a floor.
5. Tap a floor to draw on it.

**Good to know**

- Deleting a floor removes every office, desk and seat on it. The confirmation says what becomes of bookings that point at them.
- The line under each floor tells you whether it is **Bookable as a whole** or **Not bookable as a whole**.
- Without any floor the editor says **No levels yet. Add the first floor of your workspace.**

**See also:** [Book a whole floor](help:user.space.editor.level-booking) · [Draw rooms, desks and seats](help:user.space.editor.rooms)

<!-- anchor: user.space.editor.level-booking -->
### Let members book a whole floor

**Audience:** Owner · Administrator

You want one team to be able to take a complete floor for a day.

<p><img src="images/user-space-editor-level-booking.en.jpg" width="280"></p>

**Steps**

1. In the [Workspace editor](app:/editor), tap the layers button on the floor's row.
2. Switch on **Bookable as a whole**.
3. Type the **Price per half-day**.
4. Tap **Save**.

**Good to know**

- The layers button is filled when the floor is bookable as a whole.
- Booking a whole floor, office or desk also needs the **Desk, office & level reservations** feature. Each member needs the level-reservation right; administrators have it automatically. See [A feature switch](help:user.features.switch). While the feature is off, the switch says so, with **Switch it on** for whoever may switch functions on.

**See also:** [Office and desk properties](help:user.space.editor.office)

<!-- anchor: user.space.editor.rooms -->
### Draw rooms, desks and seats

**Audience:** Owner · Administrator

You want the plan on screen to look like the real floor. Everything sits inside a room: you draw a room, put desks in it, then put seats on the desks.

<p><img src="images/user-space-editor-rooms.en.jpg" width="280"></p>

**Steps**

1. Open a floor from the [Workspace editor](app:/editor). An empty floor offers **Draw the first room**.
2. Tap **Office** and drag on the grid to draw a room.
3. Tap **Desk** and drag inside the room to draw a desk.
4. Tap **Seat**, then tap a desk to add a seat to it.
5. Tap **Image**, then tap where an illustration should go.
6. Tap an element to select it. The bar at the bottom offers **Duplicate**, **Properties** and **Delete**.

**Good to know**

- Tapping the armed tool a second time puts it down again, and the canvas goes back to selecting.
- The app refuses a shape that is **Overlaps an existing element.** or **Must be fully inside an office.** Seats can only be placed on a desk, and a desk that is full says **No room left on this desk.**
- The picture button at the top right sets, replaces or removes the **Background image** of the floor, for example a scan of the real plan.
- Deleting a room takes its desks and seats with it.

**See also:** [Seat properties](help:user.space.editor.seat) · [Desk transparency](help:user.workspace.settings.desk-transparency)

<!-- anchor: user.space.editor.office -->
### Name an office or a desk and put a price on it

**Audience:** Owner · Administrator

You want a room or a desk to carry its own name, and to be bookable in one piece.

<p><img src="images/user-space-editor-office.en.jpg" width="280"></p>

**Steps**

1. Select the office or the desk on the floor and tap **Properties**.
2. Change **Office name** (or **Desk name**).
3. Switch on **Bookable as a whole** if somebody may reserve it entire, with everything inside it.
4. Type the **Price per half-day** that appears.
5. Tap **Save**.

**Good to know**

- The price field only appears while the switch is on.
- A room that is bookable as a whole can only be reserved while nothing inside it is booked.

**See also:** [Book a whole floor](help:user.space.editor.level-booking) · [Seat properties](help:user.space.editor.seat)

<!-- anchor: user.space.rental -->
### Renting out a place

**Audience:** Owner · Billing administrator

You rent a level, an office, a table or a seat of your business to a company that is not a member, for a number of hours, half days, days, weeks, months or years, or for any time, and want it booked and charged in one step.

**Steps**

1. Switch on **Renting out spaces** (with **Billing customers**) on the features page.
2. Open [Rooms and rentals](app:/money/space-rental), under **Sales & collections** or from the card **Rental prices** on the **Master data** page, and tap the place under **Places and prices**. **Add a price** for each line of its rate card: a **Unit**, the band of counts it covers (**From**, **To**; an empty **To** has no end), whether it is **Per unit** or **In all**, and its **Price**. For example: day 1–4 at €120 each, day from 5 at €100 each, week from 1 at €450 each.
3. On the same page, tap **Rent out**; or on the plan, tap the place, then **Rent out**. Both open the same form.
4. Choose the **Customer**, or tap **New customer** to add one, and the **Space to rent out**: a place, a whole floor or a whole site. The list shows what has a price; **Show places without a price** shows the rest.
5. Choose the **Day**, **From** and **Until**; or under **Length** a unit, and how many of it, for example 1 month. The form shows the time and the price with its VAT, for example “2 × hour · €24.00 = €48.00 incl. VAT 20% (net €40.00)”.
6. To rent the place again every week or month, choose **Weekly** or **Monthly** under **Repeats**, and the **Last day**. The form names the dates that are taken, for example “3 of 24 dates are taken: …”, and shows the price of the others together.
7. Tap **Rent out**. With **Rent out and invoice** the place is rented out in the same way, and a new invoice for this customer opens with the rental.

**Good to know**

- A table, an office or a seat without prices of its own is not priced by its parent unless you switch on **Use the prices of …** on its rate card.
- A length is charged in its unit, by the line whose band holds the count; a rental until a time is charged the lowest total of the place's lines.
- The bands of one unit must not overlap; the rate card says so before it is saved.
- The rental is a booking of the place for the customer: nobody else books it then (a rented level holds everything in it), and a class held in it refuses the time.
- The customer is charged on their account; cancelling the booking takes the charge back. When the rental is already on an invoice, that invoice stays as it is: the question before cancelling names it, and **Credit the invoice** opens a credit note for this rental alone. A place without a price for that length cannot be rented out: the task says so, and **Set the price** opens its rental prices.
- A member can rent too: choose them in **Customer**, where the members stand under the customers, and nobody is entered a second time. Whoever rents sees the booking, and only you change or cancel it.
- A place on a floor you rent from someone else is rented to a customer only when its lease says so, with **Rent out to customers**. If it does not, the task says so, and whoever may manage the rented rooms goes on with **Open the rented rooms**. When no active lease is recorded, the task says so; whoever may manage the rented rooms goes on with **Record the lease**, or with **It is our own floor** to mark the floor as yours, which makes the place rentable.
- A repeated rental holds at most 60 dates. Each keeps its time of day and is a booking with its own charge: cancelling one leaves the others. A month without that day takes its last day.
- Only dates that are taken are left out. When a date is refused for another reason, such as a missing price, no date is booked and the form names it. A whole site does not repeat.
- With **Rent out and invoice**, the invoice of a repeated rental takes the dates in the month of the first one. Later dates wait: once their day has come, the customer is under **To do** in [Invoicing](app:/invoices).
- **Rentals to come** lists the places rented out from now on; tap one to cancel it. For another time or place, cancel it and rent the place out again. **We rent**, on the same page, holds what you rent from others: the premises lease and the rented floors.

<!-- anchor: user.space.place-page -->
### Everything about one place

**Audience:** Everyone

You want to know what a room, a hall, a table, a meeting room, a floor or a whole site is used for, and what happens in it next.

**Steps**

1. On the plan, tap the place, then **Everything about this place**. The same way stands beside a class room, a storage place, a place of a lease and a site.
2. The top shows the site, the floor and the room it lies in; tap one to open its page.
3. **What it is used for** has one line for each use, in a few words: **Bookings**, **Classes**, **Rented out**, **Goods kept here**, **Till**, **Lease** and **Share of the costs**. Tap a line to open the page behind it.
4. **What is next here** names the next bookings and classes of the coming two weeks.
5. Under **Use it for something else too**, choose for example **Give classes here** or **Keep goods here**. The form opens with this place filled in.

**Good to know**

- You see only the lines whose page you may open yourself. A line that is missing does not mean that the place is not used for it.
- What is inside the place counts too. What holds for the whole floor or the whole site is named with it, for example a lease “(for Ground floor)”.
- The page has an address of its own: copy or bookmark it. Whoever opens it sees what they may see.
- A single seat and a parking space have no page of their own; tap them on the plan.

<!-- anchor: user.space.site-figures -->
### The sites side by side

**Audience:** Owner · Administrator

Your business has more than one site, and you want to see what each one brought in, cost and was used.

**Steps**

1. Open **Reporting**, then **Sites side by side**. The page of a site leads there too, with **Compare the sites**.
2. Choose **Month**, **Quarter** or **Year** and step back and forth with the arrows. The page starts with the current month.
3. Each site has a row, or a card on a phone: **Bookings**, **Rentals**, **Classes**, **Costs**, **Hours used** and **Goods today**.
4. Look at **Not placed**: these amounts name no site. Below, the page says why and, where you can do something, opens the form that places them.
5. **Sum** is the figure of the whole business.

**Good to know**

- Bookings are without tax, rentals and classes with tax. So the page adds up no figures of different kinds and shows no profit. Two currencies stand apart.
- Goods are those of today, whatever period you chose.
- You see only the figures you may also open for the whole business. One that is missing is not named.
- A floor that moved counts at each site for the days it was there. A deleted site stays, marked as deleted, in the periods in which it had something.

<!-- anchor: user.space.editor.seat -->
### Set up a seat

**Audience:** Owner · Administrator

You want a seat to say which way the chair faces, what comes with it and when it is out of service.

<p><img src="images/user-space-editor-seat.en.jpg" width="280"></p>

**Steps**

1. Select the seat on the floor and tap **Properties**.
2. Change **Seat name**.
3. Pick the **Sitting direction**: the arrow shows which way the chair faces on the plan.
4. Choose a **Chair type**.
5. Tap the **Accessories** that belong to this seat. A price shown beside one is a supplement per half-day.
6. If the seat carries a tag, type its number into **NFC/RFID tag**, or use **Read a tag now**. The tag field appears when the **NFC/RFID chair tags** feature is on, and reading needs a device that can read tags.
7. Switch on **Blocked (maintenance)** to take the seat out of service, then tap **Save**.

**Good to know**

- A tag number can only belong to one chair: **This tag is already linked to another chair.**
- With no accessory yet, the sheet offers **No accessories yet — set them up**.

**See also:** [NFC badge check-in](help:user.badges.nfc)

<!-- anchor: user.workspace.code -->
### The workspace ID

**Audience:** Owner · Administrator

You want people to find your space and ask to join. The **Workspace ID & QR** screen shows the member invite: a QR code and the ID behind it.

<p><img src="images/user-workspace-code.en.jpg" width="280"></p>

**Steps**

1. Open [Workspace ID & QR](app:/workspace-code). The **Member invite** tab is shown.
2. Tap **Copy ID** to paste the ID anywhere, or **Share as PNG** to print or post the QR code.
3. To choose an ID people can remember, open the menu of the page, choose **Change workspace ID** and confirm: printed QR codes and messages with the old ID stop working. Then type 4 to 20 letters or digits and tap **Save**.

**Good to know**

- The ID is unique across DesKilo. If it is taken, or not 4 to 20 letters or digits, the app says **That ID was rejected**.
- Anyone who scans the code or types the ID asks to join as a member. Nobody gets in without approval.
- Once you change the ID, the old one stops working. Print the QR code again.
- The **Administrator invite** tab is for owners and co-owners.

**See also:** [Administrator invite](help:user.workspace.code.admin) · [Invite someone](help:user.workspace.code.invite)

<!-- anchor: user.workspace.code.admin -->
### Invite an administrator

**Audience:** Owner

You want to bring in a person who will help run the space. The **Administrator invite** tab gives you a code for exactly one person.

<p><img src="images/user-workspace-code-admin.en.jpg" width="280"></p>

**Steps**

1. Open [Workspace ID & QR](app:/workspace-code) and tap **Administrator invite**.
2. Give the code, or its QR, to the person it is meant for.
3. For the next administrator, tap **New administrator code**.

**Good to know**

- The code admits one person as an administrator, then it expires.
- There is no owner invite. Only an owner can grant ownership, in **Members & plans**.

**See also:** [The workspace ID](help:user.workspace.code) · [The role matrix](help:user.roles.matrix)

<!-- anchor: user.workspace.code.invite -->
### Invite someone by message

**Audience:** Owner · Administrator

You want to send a friendly, ready-made invitation instead of a bare code.

<p><img src="images/user-workspace-code-invite.en.jpg" width="280"></p>

**Steps**

1. On [Workspace ID & QR](app:/workspace-code), tap **Invite someone**.
2. Fill in **First name (optional)**, **Last name (optional)** and the phone number if you want.
3. Under **Roles on arrival**, tap any role this person should receive when they join.
4. Pick the **Message language**.
5. Send it with **WhatsApp**, **SMS** or **Share…**. The code and the message stay in the window, each with a button to copy, until you close it; **Make the code without sending it** shows them without sending.

**Good to know**

- The message explains the steps: download, create an account, join. It is written in the language you pick, and starts from the one set as [Workspace language](help:user.workspace.settings.language).
- Each message carries its own personal code. You can write your own text under [Invitation message](help:user.workspace.settings.invitation-message).

**See also:** [The workspace ID](help:user.workspace.code)

<!-- anchor: user.workspace.availability.open-weekdays -->
### Open weekdays

**Audience:** Owner · Administrator with the permission

You want the space to be open only on the days you work. The **Availability** screen starts with the days of the week.

<p><img src="images/user-workspace-availability--open-weekdays.en.jpg" width="280"></p>

**Steps**

1. Open [Availability](app:/availability).
2. Under **Open weekdays**, tap a day to open or close it.

**Good to know**

- At least one weekday must stay open.
- A booking that touches a closed weekday is refused, and the plan draws that day as closed.

**See also:** [Closure days](help:user.workspace.availability.closure-days) · [Granularity](help:user.workspace.availability.granularity)

<!-- anchor: user.workspace.availability.granularity -->
### Granularity

**Audience:** Owner · Administrator with the permission

You want bookings to follow a rhythm that suits your space: half days, full days, or any time you like.

<p><img src="images/user-workspace-availability--granularity.en.jpg" width="280"></p>

**Steps**

1. Open [Availability](app:/availability).
2. Under **Booking granularity**, choose the shape of a booking.

**Good to know**

- The choices are **Free time period**, **5-minute slots**, **15-minute slots**, **30-minute slots**, **1-hour slots**, **Half days (morning & afternoon)**, **Full days only** and **Real hours (exact from–to, half/full days as shortcuts)**. **Real hours** appears when the **Working hours** feature is on.
- The plan, the booking sheet, a scanned code and the kiosk all offer only what the granularity allows.

**See also:** [Working hours](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.working-hours -->
### Working hours

**Audience:** Owner · Administrator with the permission

You want a morning, an afternoon and a day to mean the same thing everywhere.

<p><img src="images/user-workspace-availability--working-hours.en.jpg" width="280"></p>

**Steps**

1. Open [Availability](app:/availability).
2. Under **Working hours**, tap **Day starts**, **Half-day boundary** and **Day ends** and set each time.
3. With **Real hours** granularity, also set **Hours billed as a half day** and **Hours billed as a full day**.

**Good to know**

- Half-day and full-day windows in reservations, check-in and invoicing follow these hours.
- The small tag under the title says whether the hours are the product default, come from a template or are your own. **Reset to template** and **Reset to product default** take them back.
- The day must run in order: start, then the half-day boundary, then the end.
- This section is part of the **Working hours** feature.

**See also:** [Outside the opening hours](help:user.workspace.availability.outside-hours)

<!-- anchor: user.workspace.availability.closure-days -->
### Closure days

**Audience:** Owner · Administrator with the permission

You want a holiday, a week in August or a day for the plumber to close the space without anyone booking it.

<p><img src="images/user-workspace-availability--closure-days.en.jpg" width="280"></p>

**Steps**

1. Open [Availability](app:/availability) and go to **Closure days**.
2. Tap **Add closure day**, pick the date and, if you like, a **Reason (optional)**.
3. To remove one, tap the bin beside it.

**Good to know**

- A booking on a closure day is refused and the reason is shown.
- Days that are already invoiced cannot be turned into closure days by the public holidays generator.

**See also:** [Public holidays](help:user.workspace.availability.public-holidays)

<!-- anchor: user.workspace.availability.public-holidays -->
### Public holidays

**Audience:** Owner · Administrator with the permission

You want a whole year of public holidays as closure days in one go.

**Steps**

1. In [Availability](app:/availability), under **Closure days**, tap **Add public holidays**.
2. Use the arrows to choose the year. The sheet lists the dates that would become closure days.
3. Tap the button at the bottom to create them.
4. Prefer an open-data list? Tap **Import public holidays (open data)**, pick the region and confirm.

**Good to know**

- Nothing is created before you confirm, and days that already exist are marked.
- Months that are already invoiced are skipped.
- These entries appear when the **Public holidays** feature is on. **Import public holidays (open data)** also needs the **Import public holidays** feature.
- Importing the same year and region again first shows what the open-data source changed: renamed days, days it no longer lists (they stay until you remove them) and dates listed twice. Your own closure days are never overwritten, and new days start unticked so a holiday you kept open stays open. Each imported day shows its source, year, region and when it was last confirmed.

**See also:** [Closure days](help:user.workspace.availability.closure-days)

<!-- anchor: user.workspace.availability.policies -->
### Booking policies

**Audience:** Owner · Administrator with the permission

You want to relax or tighten the rules of booking. Whatever you set here holds on every way of booking: the app, a scanned code and the kiosk.

<p><img src="images/user-workspace-availability--policies.en.jpg" width="280"></p>

**Steps**

1. Open [Availability](app:/availability) and go to **Booking policies**.
2. Switch the policies you want on or off.
3. Under **Outside the opening hours** and **Booking limits**, set the rest.

**Good to know**

- The two switches are off by default.
- This section is part of the **Booking policies** feature.
- The line **What the plan tells apart** below it explains the states members see on the plan.

**See also:** [Allow past bookings](help:user.workspace.availability.allow-past) · [Admins may check members out](help:user.workspace.availability.admin-checkout) · [Booking limits](help:user.workspace.availability.limits)

<!-- anchor: user.workspace.availability.allow-past -->
### Allow past bookings

**Audience:** Owner · Administrator with the permission

You want members to record a booking after the fact, for a space that notes attendance later.

**Steps**

1. In [Availability](app:/availability), under **Booking policies**, switch on **Allow past bookings**.

**Good to know**

- Off, a booking that already ended on an earlier day is refused.
- Booking an earlier window on the same day is always allowed.

**See also:** [Booking policies](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.admin-checkout -->
### Administrators may check out

**Audience:** Owner · Administrator with the permission

You want staff to close the room in the evening and end the check-ins people forgot.

**Steps**

1. In [Availability](app:/availability), under **Booking policies**, switch on **Admins may check members out**.

**Good to know**

- Off, check-out is strictly personal.
- With it on, an administrator can end a member's running check-in.

**See also:** [Booking policies](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.outside-hours -->
### Outside the opening hours

**Audience:** Owner · Administrator with the permission

You want to say what happens when somebody arrives early or stays late. One answer applies to every granularity.

<p><img src="images/user-workspace-availability--outside-hours.en.jpg" width="280"></p>

**Steps**

1. In [Availability](app:/availability), find **Outside the opening hours**.
2. Choose **Off**, **Spontaneous only**, **Free** or **Charged**.

**Good to know**

- **Off**: nothing outside the hours, no booking ahead, no walk-up.
- **Spontaneous only**: walk-up check-ins stay possible, evening overtime included, but booking ahead outside the hours is refused.
- **Free**: allowed, never counted and never charged.
- **Charged**: allowed and counted like ordinary usage, except on a day when the member already holds a regular booking.
- A booking that touches the working hours is an ordinary booking.

**See also:** [Working hours](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.limits -->
### Booking limits

**Audience:** Owner · Administrator with the permission

You want to say how far ahead people may book, how short or long a booking may be, and how many they may hold at once.

<p><img src="images/user-workspace-availability--limits.en.jpg" width="280"></p>

**Steps**

1. In [Availability](app:/availability), find **Simultaneous reservations per member** and use the minus and plus buttons.
2. Under **Booking limits**, set **Advance booking horizon**, **Longest series**, **Minimum duration** and **Maximum duration**.

**Good to know**

- **Simultaneous reservations per member** is how many overlapping bookings one member may hold. 1 keeps one place at a time.
- **Longest series** is how many days after its first booking a repeating booking may run (180 days unless you change it). A later end is refused.
- A booking ends on the day it starts, so a full day is the longest it can be.
- The minimum cannot exceed the maximum, otherwise no booking would be accepted. The screen warns you.
- Every refusal names the limit and its value.

**See also:** [Booking policies](help:user.workspace.availability.policies)

<!-- anchor: user.features.processes -->
### Switch whole processes on or off

**Audience:** Owner · Co-owner

You want a bird's-eye view of what the space can do, and to switch a whole area on at once. The **Features** screen opens on one card per business process.

<p><img src="images/user-features-processes.en.jpg" width="280"></p>

**Steps**

1. Open [Features](app:/features). The **Processes** view is shown.
2. Read each card: its state, how many subprocesses are active and how many features are on.
3. Open a card and tap **Switch on** or **Switch off** for the whole process or one subprocess.
4. Read the preview, then confirm.

**Good to know**

- A card is **Active** when all its features work, **Partial** when some do, **Available** when none is on yet, and **Needs attention** when a feature is on but waits for a prerequisite that is off.
- The chips **All**, **Active**, **Available** and **Needs attention** narrow the cards, and **Search processes and features** reaches everything.
- The preview lists what is switched on, what is **Also needed** from another process and what is already on. Switching something off that other features need is refused until you choose what happens to them.

**See also:** [A feature switch](help:user.features.switch)

<!-- anchor: user.features.switch -->
### A feature switch

**Audience:** Owner · Co-owner

You want to turn one single feature on or off.

<p><img src="images/user-features-switches.en.jpg" width="280"></p>

**Steps**

1. Open [Features](app:/features) and tap **Switches**.
2. Find the feature with **Search features**, or narrow the list with **Changed** or **Maturity**.
3. Flip its switch.

**Good to know**

- Switch a feature on and every part of it appears: the tab, the button, the link. Switch it off and none remains, even a saved link.
- A feature that needs another sits under it with **Requires…** and says **Waiting on the feature above** while the parent is off. Its own choice is kept.
- Switching a feature on can also switch on what it needs, even where that stands elsewhere in the list. One question names all of it first, and one yes switches it on.
- If a feature you work with needs one that was switched off, a line on this page offers to switch it on or to switch the feature off as well. Until you choose, everything works as before.
- A feature in **Alpha** asks you to confirm first: it may change and has known limits. A **Beta** feature carries a small mark and comes on at once.
- To switch several on in one go, tap **Switch on together**, tick them and tap **Switch on**. All of them come on in one step with what they need, or none does.
- Something already done stays done. An invoice issued while a feature was on keeps what it says.

**See also:** [Switch whole processes on or off](help:user.features.processes)

<!-- anchor: user.workspace.settings.business-kind -->
### What kind of business is it?

**Audience:** Owner · Administrator with the permission

You run a studio, a practice or a salon rather than a coworking space, and want the app to match. The setup guide asks it on its first step; you can change it here later.

<p><img src="images/user-workspace-settings--business-kind.en.jpg" width="280"></p>

**Steps**

1. Open [Workspace](app:/workspace-settings?section=business), section **Business**.
2. Tap **What kind of business is it?**, choose a kind and, if the business is several things, tick further kinds below (optional).
3. Read the lists **Comes on** and **Goes off**, untick what you do not want, then tap **Use this**. Where the business gives classes or appointments, the sheet also asks [Which activities do you give?](help:setup.kind.activities)

**Good to know**

- Every kind gets what its first day needs: services with categories and prices, **Billing customers**, monthly invoices and **Standalone invoices**, **Credit notes for invoices**, **VAT management**, **Purchases** and **Supplies from expenses**. A **Studio**, a **Practice**, a **Salon** and a **Service business** also get online payment, messages and a public page.
- With **Classes and appointments** on, members book the classes of the timetable ([Classes](help:user.sessions.booking)) and, with **Appointments** on, a free time ([Appointments](help:user.sessions.appointments)); you can also book for a client ([Book for a client](help:user.sessions.book-for-client)). With **Session passes** on, you sell passes, trials and single sessions with their invoice ([Passes and memberships](help:user.sessions.products)).
- A kind without places switches off everything about places — seats, the floor plan, the kiosk, rooms. What stays is named under **Stays on**.
- Nothing changes until **Save**; **Cancel** leaves everything as it is. Choosing a kind later proposes again and never switches anything silently.
- A feature not yet reviewed as stable is switched on only if you tick it; switch it on later in **Features** otherwise.
- Coworking proposes its places, and switching places off deletes nothing: switch them on again and the floor plan and bookings are back.

- **Freelancer** is for one person who sells services to customers: it keeps places off and switches on invoicing, billing customers, quotes and purchases, and never a provider, messages or a public page.
- **Shop** is for a business that buys, keeps in stock and sells goods. It keeps places off and proposes the stock (receiving, take-out, lots by date, reorder points), services as the catalogue, purchases and purchase orders. You also choose the **type of shop** — grocery, bakery, butcher, florist, corner shop, wholesale or another shop: it changes words and examples, never what the app does. If you sell by weight, switch on **Goods are sold by weight** in the stock settings and a new item is proposed in kilograms. The till (**Counter receipts**, **Till sessions and day close**) is proposed to every shop and switched on in France, Germany, Spain and the United Kingdom, the countries where the app has a till; RFID tags are offered, never proposed.
- **Association** is for a club, an association or a cooperative. It keeps places off and proposes a fee for each member, invoices, purchases, messages, documents and events. An expense or a payment waits for a decision; whoever is alone decides alone.
- Me names the kind each of your businesses set, beside its country and currency.
- The same section has the line **Icon of the business**, a picture or letters that stand beside its name: see [Icon of the business](help:user.workspace.settings.branding).

**See also:** [Features](help:user.features.processes)

<!-- anchor: user.workspace.settings.country -->
### Country

**Audience:** Owner · Administrator with the permission

You want the space to know where it is established. **Workspace** lists its sections: on a computer the list stays beside the section you read, on a phone the list comes first and a section opens in its place.

<p><img src="images/user-workspace-settings--country.en.jpg" width="280"></p>

**Steps**

1. Open [Workspace](app:/workspace-settings?section=general), section **General details**.
2. Pick the **Country**.
3. Tap **Save** at the bottom.

**Good to know**

- The country proposes the currency and the time zone, and decides which VAT rates are offered.
- Once the space has issued a document or recorded money, the country can no longer be changed: saving says "The currency and the country are fixed once this space has issued a document or recorded money. Nothing was saved."
- **Save** writes the whole form together. If someone changed these settings meanwhile, nothing is saved and what you typed stays on screen.

**See also:** [Currency and time zone](help:user.workspace.settings.currency-timezone)

<!-- anchor: user.workspace.settings.currency-timezone -->
### Currency and time zone

**Audience:** Owner · Administrator with the permission

You want prices and days to be counted the way your space counts them.

<p><img src="images/user-workspace-settings--currency-timezone.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=general), under **General details**, pick the **Currency**.
2. Search for the **Time zone** and choose it.
3. Tap **Save**.

**Good to know**

- The currency is proposed from the country. You can override it until the space has issued a document or recorded money; after that it is fixed.
- The time zone is not cosmetic: a working day, a half-day boundary and a closure day are all counted in it, so a member abroad sees the space's day rather than their own.

**See also:** [Country](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.language -->
### Workspace language

**Audience:** Owner · Administrator with the permission

You want invitations and documents to speak the language of your community.

<p><img src="images/user-workspace-settings--language.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=general), under **General details**, open **Workspace language**.
2. Pick a language, or **Sender's app language**.
3. Tap **Save**.

**Good to know**

- Invitations are written in this language by default.
- It is not your own app language. That one only changes what you see, and lives in your personal settings.

**See also:** [Invitation message](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.paper -->
### Paper of the documents

**Audience:** Owner · Administrator with the permission

You want your invoices and letters printed on the paper your country uses.

<p><img src="images/user-workspace-settings--paper.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=general), under **General details**, open **Paper of the documents**.
2. Keep the paper usual in your country, or pick another one it allows.
3. Tap **Save**.

**Good to know**

- The United States and Canada print on US Letter; other countries print on A4 unless you choose US Letter.
- In Switzerland only A4 is offered: an invoice ends on a payment part printed on A4.
- On US Letter the address is printed for a US #10 window envelope (4 1/8 × 9 1/2 in, one window on the left): fold the letter in three, address panel outward, and seat it at the bottom of the envelope. A left or a right window both mean that one window; the recipient has room for five lines; a longer address is printed whole at the start of the text instead, and the window stays empty.
- An invoice keeps the paper it was issued on. Changing the paper changes the invoices issued after it.
- A letter, a reminder, a statement or a report is printed on the paper chosen when you print it.
- If you move the space to a country that does not use the paper you chose, the space follows that country's usual paper.

**See also:** [Country](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.master-data -->
### Master data

**Audience:** Owner · Administrator with the permission

Master data is the lists your business is set up with and that its pickers read: the units, the VAT rates, the items, the suppliers and the rest. **Master data** shows every kind in one place, grouped. Each card names the kind, says in one line what it is and how many records it holds, and opens the screen that edits it.

**Steps**

1. In [Workspace](app:/workspace-settings?section=appearance), open **Master data**, or choose **Master data** under **Workspace setup** in the menu.
2. Type in **Search** to keep only the cards whose name matches.
3. Tap a card and edit its records on the screen it opens.

**Good to know**

- You see a card only when you may open its screen: its feature is on and you hold its permission.
- A count that cannot be read says so, with **Try again**; it is never shown as 0.

**See also:** [Bring data from a file](help:user.money.from-file)

<!-- anchor: user.workspace.master-data.measures -->
#### Measures and taxes

**Units of measure** with their conversions, and **VAT rates**. The units are always here, whether or not the **Units of measure** feature is on.

<!-- anchor: user.workspace.master-data.catalogue -->
#### Catalogue

**Items**, **Item groups** and **Services**: what the business stocks and sells.

<!-- anchor: user.workspace.master-data.places -->
#### Places and stock

**Places**, where the goods are kept, and **Tills**: the tills at the counter, each with its key layout, and **Devices**: the till boards, each connected by its QR code or its code (see [Devices](help:user.workspace.settings.devices)).

**Session rooms**: see [Session rooms](help:user.sessions.rooms).

<!-- anchor: user.workspace.master-data.partners -->
#### Partners

**Suppliers**, **Billing customers** and **Customer groups**.

<!-- anchor: user.workspace.master-data.organisation -->
#### Organisation

**Sites**: the business's addresses and the levels at each.

**Practitioners**: see [Practitioners](help:user.sessions.practitioners).

**Number sequences**: how each journal numbers its documents (prefix, date, digits, when the counter restarts), when the **Number sequences** feature is on and you hold **Manage tariffs and billing rules**. The card opens [Number sequences](app:/settings/number-sequences). When a series has used nearly all its digits, its card says from which number on they are one digit longer.

**Retention policies** and **Data stores**, when the business keeps its privacy records (see [Privacy records](help:user.workspace.settings.privacy-records)).

<!-- anchor: user.sessions.rooms -->
### Session rooms

**Audience:** Administrator · Owner

You keep the rooms your sessions are given in: their kind and how many people each holds.

**Steps**

1. Open **Master data** and tap **Session rooms**.
2. Tap **Add a room**, give the room a name, its **Kind of room** and its **Capacity**, and save.

**Good to know**

- The card shows when the **Classes and appointments** feature is on and you may manage the services.
- Two rooms in use never share a name. A room is never deleted: retire it, and bring it back from the retired list.
- **Kind of room** is matched with the kind of room a service asks for; leave it empty for any kind. Choose one from the list, or make another one with **New kind**; two spellings of the same word are one kind.
- **This room is a place** says which floor, room, table or **Meeting room** of your plan it is; a class in it and a booking of that place then never overlap.

**See also:** [Practitioners](help:user.sessions.practitioners)

<!-- anchor: user.sessions.practitioners -->
### Practitioners

**Audience:** Administrator · Owner

You keep who gives your sessions, the services each one gives, and when they work.

**Steps**

1. Open **Master data** and tap **Practitioners**.
2. Tap **Add a practitioner**, fill in **Name shown** and **A few lines about them**, and choose the **Services they give**. If the person may be here already, the form says so: [Who is here already](help:user.members.already-here).
3. Add their hours and exceptions (below), and save.

**Good to know**

- Only services offered as a session can be chosen: with none, the sheet says so.
- The public page shows a practitioner only once they agreed to it themselves; changing the name or the lines asks again.
- A practitioner is never deleted: retire them, and bring them back from the retired list. Before that, the task names the other roles the person keeps; see [Roles here](help:user.members.roles-here).
- **Account** links the person to their membership: open them and tap **Change**, then choose an active member who is no practitioner yet. They then find the classes they give under their own, and are told; **Take the link back** ends it, and statements confirmed for them stay theirs. It is written at once, not with **Save**, and asks for the right to manage the services and the right to manage the members.
- A teacher who runs their own business on the app can be linked to it, with its consent: open the teacher and use **Linked business** (see [Work with a linked business](help:user.money.customers.link) for the code).

<!-- anchor: user.sessions.practitioners.hours -->
#### Hours and exceptions

**Weekly hours**: each line is a day with a start and an end; **Add hours** adds the next day over the business's working day. **Exceptions**: a date with a start and an end, and **Works in these hours** switched on for extra hours or off for hours not worked. Two lines of one day may touch (9:00–12:00 and 12:00–14:00) but never overlap; an exception needs its date. A line that breaks a rule says so under it, and nothing is saved until it is corrected.

**Taken elsewhere**: a practitioner can let your business know when they are taken at another business on the same server. You learn the start and the end only, as time away: no appointment is offered then, and a class is not moved to it. Of a business on another server nothing is known, which never means that the person is free. **Minutes needed between two places** (0 to 240): when a moved class leaves less time than that, the planner says that the time to get there is short. Go on with a reason, which is kept with the change, or go back to the draft. Customers are not affected.

<!-- anchor: user.sessions.practitioners.engagements -->
#### Engagements

How the person works for the business, each with its dates; several can run at once. Tap **Add an engagement**, choose **How they work here** — **Owner**, **Employee** (linked to a member of the business), **Independent contractor** or **Supplied by another business** (each linked to one of your suppliers) — and the day it starts **From**; **End** ends one today. Two engagements of one kind never overlap, while one ending on a day and the next starting that day do. A contractor or a supplied practitioner needs **Purchases**: while it is off, those two are shown greyed with the reason. **Also an employee** opens the member and **Also a supplier** opens the supplier, for whoever may read them: the member with the pay right, the supplier with the purchases right. A practitioner from before, or one with no engagement, reads **Not stated**. Nothing here bills or pays anyone. Under **Services under this engagement** an engagement may name the services the person gives under it — employed for the classes, contracted for the private lessons; none chosen covers every service they give. To change them, end the engagement and add another that day.

An engagement may also name rooms and hours, when you add it or later: tap **Rooms and hours** on it. With **Rooms** chosen, the person gives sessions under this engagement in those rooms only; with none, in **All rooms**. With **Weekly hours** of its own, those hours count for the sessions under it; without them, the practitioner's hours count. The line of the engagement then names its rooms and says **own hours**.

**See also:** [Session rooms](help:user.sessions.rooms) · [Offered as a session](help:user.money.services.session)

<!-- anchor: user.sessions.practitioners.waiting -->
#### Sessions waiting for an engagement

Under the practitioners, the sessions still to come whose engagement is to be chosen. A session is given under its practitioner's engagement in force on its day that covers its service, and takes it by itself when there is exactly one; **Not stated** counts only when no stated engagement covers it. A session waits when **Several engagements could be chosen** — choose one under **Given as** —, when its engagement has ended by then (ending an engagement lists its sessions still to come), or when **No engagement covers this service on that day**: then change the practitioner's engagements. A choice made over someone else's is refused and the list is read again. A completed session keeps the engagement it was given under, even when that engagement ends later. The seller of a session is always the business; nothing here bills or pays anyone.

<!-- anchor: user.sessions.timetable -->
### Timetable

**Audience:** Administrator · Owner

You put your classes on the week once; their sessions are made for the coming weeks.

**Steps**

1. Open **Master data** and tap **Timetable**.
2. Tap **Add a class to the week**, choose the **Class** or **New class** (see [Your first class](help:user.sessions.timetable.first)), the **Teachers and organisers** (the **Practitioner**, where one person leads each class), the **Room** or **No room yet**, and the **Day**. Set the **Start time**.
3. Check **Duration in minutes** and **Places** (they start from the class's own) and the **First day**, then save: the page says how many sessions were made.

**Good to know**

- The timetable is one week that stands for every week. Show it as a calendar, **By room**, **By practitioner** or as a **List**. A tap on a class opens it, a tap on free time adds a class there. The weeks ahead and the closure days stand above it.
- Drag a class to another day or hour, pull its end, or drag it to another room or practitioner. It is saved at once for every date to come, and **Undo** takes it back. A class given on one date only stands in the Calendar, under **Classes**.
- A session is never made on a closure day or a public holiday; a Saturday or Sunday class is made like any other.
- Tap the line at the top that says how many weeks ahead sessions are made, then **Weeks ahead**, to change how many weeks ahead the sessions are made; every hour the next ones are added.
- A practitioner or a room already busy at that time is refused, and the message names the day.
- Under **More**, **When the clock changes on that day** decides a time the clock skips or repeats: **Time before the change** or **Time after the change**.
- Retiring an entry takes away its sessions nobody booked; a booked session stays as it is. **Retired** lists such classes, to bring them back.
- When you plan a class you give yourself and have not agreed to be named, the class form asks once: **Show my name to clients**. Only you can agree.

**See also:** [Plan classes in the Calendar](help:user.sessions.planner) · [Practitioners](help:user.sessions.practitioners) · [Session rooms](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.first -->
#### Your first class

A studio with no classes, teachers or rooms yet puts its first class on the timetable in one form.

1. In **Timetable**, tap **Add a class to the week**. **New class**, **You** and **No room yet** are already chosen.
2. Fill in the **Name of the class** and its **Price**. Under the price stands what a customer pays.
3. Tap each **Day** the class is given on, and set the **Start time**.
4. Check **Duration in minutes** (60) and **Places** (12, or as many as the room holds when it holds fewer), then tap **Save**.

- Several days are saved at once, each with the same time. Each day then stands on the timetable by itself: open it to change that day alone.
- The class is then one of your **Services**, and whoever gives it one of your **Practitioners**. **You** links your own account; customers read your name only once you agree to it.
- A class with **No room yet** can be booked: the timetable and the Calendar say so, and customers read no place. Open it later and choose the **Room**.
- When a day cannot be saved, because the teacher or the room is taken, nothing is saved and the form keeps what you typed.

**See also:** [Offered as a session](help:user.money.services.session) · [Practitioners](help:user.sessions.practitioners) · [Session rooms](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.course -->
#### A course on the timetable

A course is a run of sessions that people book and owe as one thing: six Monday evenings for one price, for example.

1. Offer the service as **A course** (see [Offered as a session](help:user.money.services.session)).
2. In **Timetable**, tap **Add a class to the week** and choose that service. The form then also asks for the course.
3. Fill in the **Title of the course** and the **Number of sessions**.
4. In **Price of this course**, write what the whole course costs. Left empty, it costs what its service costs.
5. Set the day, the time and the **First day**, and save.

- The course has one session a week from its first day. A closure day is stepped over: the course keeps its number of sessions.
- The course has at least as many sessions as were held or are booked already.
- A new price applies to whoever books from then on. Who has booked keeps the amount they agreed to.

**See also:** [Book a course](help:user.sessions.course) · [Roster](help:user.sessions.roster)

<!-- anchor: user.sessions.timetable.leaders -->
#### Teachers and organisers

Several people can lead a class together: teachers, who give it, and organisers, who welcome the people and check them in.

1. In **Timetable**, open the class and go to **Teachers and organisers**.
2. Under **Add**, tap the person. Who gives this class joins as a teacher, anyone else as an organiser.
3. Choose **Teacher** or **Organiser** beside each name, and set the order with the arrows. The first in the list is a teacher and **Leads the class**.
4. Save.

- People who book read the names in this order, of those who agreed to be named.
- In the Calendar, under **Classes**, a class names everyone who leads it, the lead first.
- An organiser finds the class among their own, reads its roster and checks people in. The note of the class and the records of its clients stay with the teachers.
- One date can have its own people and places: tap the class in the Calendar, under **Classes**, change **Teachers and organisers** or **Places**, tap **Add to the draft**, then **Publish**. **Use the teachers and organisers of the timetable** and **Use the places of the timetable** give the date back what the timetable says.
- To close a date for booking, set its **Places** to the number already booked. Nobody else can book, and whoever asks waits for a place.

**See also:** [Practitioners](help:user.sessions.practitioners) · [Roster](help:user.sessions.roster)

<!-- anchor: user.sessions.planner -->
### Plan classes in the Calendar

**Audience:** Administrator · Owner

One week is not like the others: a teacher is away, a room is taken, a class is added. Change it in the Calendar; nobody who books sees anything until you publish.

**Steps**

1. Open the [Calendar](app:/calendar) and choose **Classes**. Show the days as a calendar, **By room**, **By practitioner** or as a **List**.
2. Drag a class to its new day, hour, room or practitioner. The Calendar asks whether only this date changes or every week from it.
3. Tap free time, or **New class**, to add one. Tap a class to change its people or its places on that date, or to choose **Cancel this date**.
4. Every change stands in the draft below the days. Tap **Review** to read the changes or take one out, then **Publish**.

**Good to know**

- Who booked the date you move comes along and is told once, unless **Session notices** are off. In **Review** you can choose otherwise: **Keep the class as it was**, **Move it with the people booked** or **Cancel it for the people booked**, which gives back what paid for their place. A change for every week leaves the dates somebody booked as they are.
- **Publish** applies every change or none: if one no longer fits, the draft stays and names it. Afterwards a list names the booked classes that were kept, moved or cancelled, and each date that was not changed because its room is taken.
- A class that has begun stays as it is, with its people and what paid for them, and no class is put at an hour that is over: **Review** names it, with its day and hour, before you publish.
- **Copy last week** adds each class of the week before that the timetable does not bring back by itself. A class already copied is not copied again.
- **By project** gives each project a row with its dated work; a tap opens the project. It is offered to who issues invoices from Sales.

**See also:** [Timetable](help:user.sessions.timetable) · [Reserve a room](help:user.sessions.reserve-room) · [Day, week, month and list in the Calendar](help:user.reserve.calendar-views)

<!-- anchor: user.sessions.products -->
### Passes and memberships

**Audience:** Administrator · Owner

You keep what your business sells to pay for its sessions: a pass of a number of sessions, a trial, a single session, or a membership.

**Steps**

1. Open **Master data** and tap **Passes and memberships**.
2. Tap **Add a product** and choose its kind: **Pass**, **Trial**, **Single session** or **Membership**.
3. Give it a name and what it gives: for a pass or a trial, its **Sessions** and how many days it is **Valid for** from its activation; for a membership, the **Sessions allowed** (unlimited, per week or per month). The numbers start filled in: a pass like the first one on sale, by name, or 10 sessions and 180 days; a trial or a single session 1 session and 30 days. A number you typed stays when you change the kind.
4. Fill in its **Price**, VAT included; the amount without VAT stands under it. Choose the **Service categories it covers** (none: every session service), and, if the till sells it, the item it is **Sold at the till as**. Save.

**Good to know**

- The card shows when the **Session passes** feature is on and you may manage the services.
- With the **Passes and memberships catalogue** on, this page is the catalogue showing only what is counted in sessions, and the studio's passes and memberships are changed there.
- With an [activity](help:user.money.service.categories.activity) among your service categories, the passes stand together under the activity they are for: when one is sold, when a place in a class is bought, and on this page, with the catalogue on or off. A pass for more than one stands under **Several activities**, a pass for everything under **All activities**.
- A change applies to the next sale. What a person already holds keeps the terms it was sold with.
- Two active products are never sold as the same till item.
- If someone changed the product since you opened it, your change is refused and the list is read again.
- A product is never deleted: tap **Retire** to stop selling it, and **Bring back** from the **Retired** list.

**See also:** [Session rooms](help:user.sessions.rooms)

<!-- anchor: user.sessions.booking -->
### Classes

**Audience:** Member · Administrator · Owner

You book a place in the business's classes of the coming weeks (8 unless the business sets another number), join the waiting list of a full class, and cancel.

[Interactive example](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=en-class) · Léa books one of twelve places. Compare her confirmation in Me Space with the eleven places still available to the studio.

**Steps**

1. Open **Classes**. The classes to come stand in a list by day; choose **Week** or **Month** and **Calendar** to see them on their hours. Each names its room, who leads it and how many places are left, or how many people wait. Of several people who lead a class, those who agreed to be shown are named, the lead first; when nobody did, it reads **Teacher not named**. **Filters** narrows the list to a class, a practitioner or a level. A class with a price shows it with its VAT, or **Covered by your pass** when something you hold pays for it; a free class says nothing about money.
2. Tap **Book** for a place, or **Join the waiting list** when the class is full. The message that follows offers **Undo** as long as giving the place back costs nothing.
3. To come on another date instead, tap the class, then **Change date**, then **Move here** beside the date you want.
4. To give a place back, tap **Cancel booking**; on the waiting list, **Leave the list**.

**Good to know**

- If nothing you hold pays for a class, the booking is refused and the message says what the class costs. While the business sells a pass for it, **Buy this place** stands beside the message. When the prices could not be read, the page says so and shows none; you can still book.
- When a place frees up, the first person waiting takes it. If something must be paid first, the place is held for them for a while: **Take the place** books it; after that time it goes to the next person.
- **Change date** goes to another date of the same class that has a place left, and takes along what paid for it. Your place stays yours until the new one is. It is offered as long as cancelling is free.
- A cancellation after the business's deadline is late: you are asked first, and under the business's rule the session the booking used may stay spent. A booking keeps the rule it was made under.
- If the answer does not arrive, **Send again** is safe: nothing is booked twice.
- **Cancel booking** and **Leave the list** ask first and name the class; **Keep my place** changes nothing.
- With a screen reader, each button names its class: its day, time, room and practitioner.
- A course is booked whole: every one of its sessions, or none ([Book a course](help:user.sessions.course)).

<!-- anchor: user.sessions.course -->
### Book a course

**Audience:** Member · Administrator · Owner

You book a course as one thing: one button gives you a place on every date to come, for one price.

**Steps**

1. Open **Classes** and find a session of the course. Its button is **Book the course**.
2. Tap it. The sheet names the course, every date to come and the price of the whole course.
3. Tap **Book the course** in the sheet: every date is booked. A course joined on request has **Ask for the course** instead, which sends one request for all its dates.
4. To give the course up, tap **Cancel the course**.

**Good to know**

- A session of a course is booked with the course, not by itself. When one date is full, the message names it and the course is not booked: every date needs a place. A course has no waiting list.
- The price is owed once, for the whole course, and the studio settles it with you by one invoice. A pass does not pay a course. When the course has begun already, you book the dates still to come at the full price.
- You can cancel until the deadline of the first session booked with the course: then you owe nothing, and an invoice already issued is credited. After it, the business's rule for late cancellations decides about the whole amount; once that first session has begun, your places to come are freed and the amount stays.
- Giving up one evening frees your place that evening and changes no amount. When the business calls off one evening of several, it settles that with you.

**See also:** [Classes](help:user.sessions.booking) · [Ask to join a class](help:user.sessions.requests)

<!-- anchor: user.sessions.requests -->
### Ask to join a class

**Audience:** Member · Administrator · Owner

Some classes are joined on request: you ask, and the studio accepts or declines.

**Steps**

1. Open **Classes**. A class joined on request says **Joined on request** under its places, and its button is **Ask to join**.
2. Tap **Ask to join**, write a **Message (optional)** for whoever decides, and tap **Send the request**.
3. The class now says **Waiting for the studio**. To take the request back, tap **Withdraw** and confirm with **Withdraw**; **Keep it** changes nothing.

**Good to know**

- A request holds no place while it waits. Accepted, your place is booked with the class's rules and what pays for it checked again, and you are told. If the class is full by then, the acceptance is refused and the request keeps waiting, or you go on the waiting list, as the business sets it (**Classes: accepting a request when full**).
- Requests close 24 hours before the start unless the business changes it (**Classes: requests close before the start by**); a request still waiting then lapses.
- The message holds at most 280 characters unless the business changes it (**Classes: length of a request’s message**); at 0 no message is offered.
- A request not accepted says so on the class, with the reason when one was given; you may ask again.
- A course is asked for once, for all its sessions, with **Ask for the course** ([Book a course](help:user.sessions.course)).
- If the answer does not arrive, send again: the request is never sent twice.

**See also:** [Classes](help:user.sessions.booking)

<!-- anchor: user.sessions.held -->
### What I hold

**Audience:** Member · Administrator · Owner

Your passes, trials, single sessions and memberships in the business you are in: what is left and until when, and your monthly subscriptions.

**Steps**

1. Open **Classes** and tap **What I hold**, or choose it behind the three dots of [My finances](app:/me/data?view=finances).
2. Each pass shows the sessions left of those it was sold with, and the day it is valid until; a membership with a quota shows the sessions used this week or this month.
3. Under **Monthly subscriptions**, each shows its price a month, the month that runs, the next month billed, and the day a pause, a cancellation or an end takes effect. **End subscription** ends one with the month that runs, without a reason; the question names the last day.

**Good to know**

- What you hold keeps the terms it was sold with: a later change of the product changes nothing here.
- A pass sold and not yet paid shows **Waiting for its payment**; it pays for a session once its payment is settled.
- Frozen dates move the end of a pass by as many days; a session on those dates is not paid from it.
- To pause or cancel a subscription, ask the business: it makes the change, and billing follows it.

<!-- anchor: user.sessions.withdrawal -->
### Withdraw from a pass bought online

**Audience:** Member · Administrator · Owner

Send a notice that you withdraw from a pass or a membership you bought online, and read what came of it.

**Steps**

1. Before you buy, the purchase dialog says until when a notice can be sent here for the pass, that no period is recorded, or that one class on a fixed date is left out.
2. Open **Classes**, then **What I hold**, or the class directory in **Me** if you are not a member. **Passes bought online** lists your passes.
3. Tap **Withdraw from this purchase**, read what is cancelled, add a message if you like, and tap **Send notice**.
4. The dialog shows when the notice was received, what went back and what is still open. The same text stays under **Passes bought online**.

**Good to know**

- Booked classes still to come that the pass pays for are cancelled. Classes you attended, missed or cancelled too late stay used, under the business’s rules.
- What was not used is credited with a credit note. The app moves no money: the business says whether it was refunded or kept as your credit.
- Where no period is recorded, your notice is kept and your pass stays as it is until the business decides.
- For the business: open notices stand on **Payments to match**, and each one on its invoice. Whoever manages the billing settles them; accepting a notice or trying its credit again also needs the right to issue invoices.

<!-- anchor: user.sessions.notices -->
### Notices I get

**Audience:** Member · Administrator · Owner

When the business sends session notices, you are told in your account and by push about the classes you book: the booking confirmed, a reminder before the start, a place held for you from the waiting list, a class called off.

**Steps**

1. Open **Classes** and tap **Notices I get**.
2. Turn **When a booking is confirmed** or **A reminder before the session starts** off or on. Each switch is saved at once.
3. Tap an entry in your account to open the class it speaks about.

**Good to know**

- A place held for you and a class called off are always told: they change what you have to do or what you paid.
- A push never says which class, when or where; the entry in your account does.
- A reminder is checked again just before it goes out: a class that moved, was called off or that you cancelled sends none, and neither does a reminder you turned off after booking.
- The business sets how long before a class the reminder comes, in its settings (Classes: remind a person who booked); 0 sends none.
- If a push cannot reach your phone, the entry in your account stays, and your booking is not touched.
- If you teach classes, three more switches appear: someone books one of your classes after its cancellation deadline, someone cancels their place after it, and a class of yours called off because too few people booked. Each entry opens the class's people. You are not told what you did yourself, and once another teacher takes a class, its notices are no longer yours.
- If the business sells passes, one more switch appears: **My pass ends soon**. A pass, a trial or a membership sold for a time is told once in your account and by push when its last day comes near, with its name and that day; the entry opens what you hold, where you renew it. Nothing is told if you renewed it, if it was extended or used up, or if a running subscription renews it. The business sets how many days ahead in its settings (Classes: tell a holder their pass ends soon); 0 tells nobody.

<!-- anchor: user.sessions.appointments -->
### Book an appointment

**Audience:** Member · Administrator · Owner

When the business gives appointments (a massage, a private class), you book one in a practitioner's free time: a service, a practitioner or anyone, a day and one of the free times.

**Steps**

1. Open **Classes** and tap **Book an appointment**.
2. Under **What**, pick the service; under **With whom**, a practitioner or **Anyone**.
3. Pick a **Day**, then one of the **Free times**, and tap **Book**.

**Good to know**

- The free times come from the practitioner's hours, less what is already booked, with the time the service keeps free before and after it. The business sets those times and the step between two free times in its settings (Appointments: step between free times, time kept free before, time kept free after); a service can set its own on its sheet, under **Appointment times**.
- Where a service asks a deposit (a share of its price, set by the business or on the service's sheet under **Appointment times**), booking holds the time and issues the deposit invoice. The time is held for the business's hold time (30 minutes unless it sets another), and it ends before the free cancellation does. Pay the invoice from your finances: **Pay** on the confirmation opens them. Paid in full in time, the appointment is confirmed.
- Unpaid when the hold ends, the time is free again and the deposit invoice is cancelled by a credit note: you owe nothing. Money that still arrives stays your credit with the business, which notes whether it was refunded or is kept as credit; the appointment does not come back.
- A deposit is asked only where the business's country invoices one (France and the United Kingdom today); elsewhere a service that asks one cannot be booked, and its sheet says why. A time too close to the end of its free cancellation is not held for a deposit, and you hold at most as many unpaid deposits as the business allows (Appointments: unpaid deposits a person may hold, one unless it sets another).
- For the business: a deposit paid after its hold ended is listed at the top of **Payments to match**, where whoever manages the billing marks it **Refunded** or **Kept as credit**.
- When a room is also a place members book (an office, a desk), a time is offered in it only while nobody has booked that place, the level it is on or a seat inside it, for that time. Another free room of the same kind still offers the time.
- **Anyone** gives the time to the first practitioner who has it, in a fixed order. Only practitioners who agreed to be shown are named.
- If someone else booked the same time a moment before you, you are told and offered the **Next free times**: tap one to pick it.
- If the connection drops while you book, tap **Send again**: you are never booked twice.
- Your appointment then appears in **Classes** like a class of one person. While its free cancellation lasts, **Move** beside it opens the free times of the same service: pick one and tap **Move to**. A deposit, paid or still held, and the price follow it to the new time, and the old time is free again.
- **Cancel** frees the time. Cancelled in time, a paid deposit is returned by a credit note; an unpaid one is cancelled by a credit note, as when its hold ends. Cancelled after the free cancellation, or when you do not come, the service's rules may keep the deposit: the business treats it as its owner chose.
- When the appointment took place, the rest of the price (the price less the deposit) is invoiced to you, naming the deposit invoice; the two add up to the price.
- Before you book, the page shows the price, the length, the practitioner and the deposit with the time until which it has to be paid. Before you cancel, the question says whether a paid deposit is given back or kept, and why, or that the business may charge the price.
- For the business: an appointment without a deposit that was attended stands under **What needs you** with its price, until it is invoiced from its page. One that was missed or cancelled late stands there too, where the rules of the service make that cost something, and its invoice says which it was. Appointments from 1 January 2027 on are listed to be invoiced in this way; older ones stay as they are.
- For the business: under **Settings values**, below the settings of the appointments and while a deposit is asked (by the business or by one of its services), **Deposits kept on a late cancellation** sets how a kept deposit is treated: kept as invoiced, credited with a cancellation indemnity outside the scope of VAT, or returned by a credit note. The treatment your country suggests is preselected; confirm it with your accountant, then tap **Confirm this choice**. Until you do, every deposit is returned. The settings' history keeps who chose and when. A credit note is settled with the person as any credit note is (refunded, or set against an invoice); nothing is refunded automatically.
- In **Me**, an appointment shows as one, beside your classes and your places. An assistant you connected can book an appointment for you, under the same rules.

<!-- anchor: user.members.client-records -->
### Keep a customer's client record

**Audience:** Member · Administrator · Owner

A customer's client record keeps notes about them for one purpose, and the consents they gave. It is on the member's record, tab **Client record**, and on a billing customer's record, under **Client records**.

**Steps**

1. Open the customer, then **Client record**.
2. Tap **New record**, say what it is for, and tap **Save**.
3. Open the record and tap **Add a note**; tap a note to correct it.
4. Tap **Record a consent**: the purpose, the version of the document, the decision and, when you record it for the customer, where they gave it.

**Good to know**

- A practitioner reads a customer's record while an appointment with them is to come, and for some months after the last one; the setup step **Client records: reading window** sets how many. An appointment counts when someone else booked it, or when the customer attended it.
- Outside that time, only the record administrator's assignment opens the record. A note marked sensitive is read only by its author, an assigned practitioner and the administrator.
- A correction never overwrites: each version stays. If someone changed the note since you opened it, you are told and open it again.
- Every opening of a record is recorded. A page you may not open only says that it is closed to you.
- A consent covers the version of the document it names; a new version is asked again. A withdrawal is a new decision, and the earlier ones stay.
- **Who read this client's record** opens a list of who opened something, when, on what ground, what was opened and how many note revisions, the newest first; tap a line to see what that person read. Only people with the right **See who read client records** see it: the owner, and whoever the owner gives it to on the roles page. The list never says what a record holds, and it opens none.
- The record administrator can **Export the record for the client**, for example when the client asks for it. Say why: the reason is kept, and the client can read it in the export of their own data. The file (JSON) holds the records, every version of the notes, the consents and the assignments. It leaves out, and says so, whether the business has to keep a record longer and who read it. Every export stands in the list of who read.
- A file that was exported, printed or passed on lies outside DesKilo: what is changed or removed here later does not change those copies.

<!-- anchor: user.members.client-record-disposal -->
### Dispose of client records

**Audience:** Administrator · Owner

The page is there for whoever administers the client records, while the client records are on. The line "Client records that have reached the end of their policy" stands on the members' page and on the privacy desk.

A record that has reached the end of its retention policy is **due**. The page lists what is due today, by the day of the business: whose record it is, its kind, when it was created, under which policy and version it is kept, what will be done with it and since when it is due. It never shows what a record says. When somebody's membership was erased, the records about them are due as well.

**What each action does**

- **Made anonymous:** the content and the link to the client are removed. What stays of a record made anonymous is its kind, the policy it was kept under and the day the record was created.
- **Erased:** the record is removed with everything in it.
- **Archived:** the record stays and can be read, and no longer changes.

Making anonymous and erasing cannot be taken back.

**Steps**

1. Open the page. Nothing is chosen beforehand.
2. Tick the records, or choose all that are shown and can go.
3. Tap the button. The question says for each action how many records it concerns. Confirm.
4. Read what became of each record: done, left as it is with the reason, or failed. Every record is judged again at that moment: one that changed since, is held or is no longer due stays as it is.

If the answer does not arrive, the page says that it does not know the outcome. Ask again: it is the same disposal and nothing is done twice.

**Keep a record: the hold**

A hold keeps records from being disposed of until somebody releases it. It stands on one record, or on all client records of the business. The page lists the holds in place below the records, the one on the whole business first: who placed it, when and why, and of a record its client, kind, day and state. Whoever administers the client records sees the holds, places them and releases them; nobody else is shown one.

- **Place a hold:** tap **Place a hold** at a record, or **Place a hold on all records** below the list, and write the reason. A hold on all records stops the disposal for every client while it stands, whatever is due.
- **See why:** tap **Why it is kept** at a record a hold keeps.
- **Release it:** tap **Release the hold** and write the reason. The release itself disposes of nothing; a record that is due and that no other hold keeps can then be chosen. If somebody else released it first, the page says so.

**Name a policy for a record to review**

1. At the record, tap **Name a policy**. The policies in force for records of its kind are shown, each with its months and what happens at the end.
2. Choose one and confirm. Naming a policy disposes of nothing; from then on it says when the record is due.

If somebody changed the record in the meantime, the page says so and shows it anew. If no policy fits, whoever may change the settings of the business sets one under **Retention policies**.

**Good to know**

- Nothing is disposed of by itself. A disposal always starts with a person on this page.
- Choose a later day to see what will be due by then. That view only looks ahead; nothing can be disposed of from it.
- A record kept by a **hold** is shown and says so. It cannot be chosen and stays as long as the hold does.
- **To review** lists the records no policy disposes of, each with its reason: it names no policy, its policy is retired, not in force yet, was changed since, or sets no period.
- What stays after a disposal: the consents, the list of who opened a record, and the entry that the disposal was done.
- What is not covered: copies outside DesKilo, such as exported files and printouts, and backups until they run out.
- The business sets its periods and answers for them. DesKilo suggests none.

<!-- anchor: user.members.employment -->
### Employment and employees

**Audience:** Owner · Administrator
While the feature "Employees" is on, a member's record has the section **Employment** in place of the switch "Employed by this workspace". It shows the terms that hold today, the **next change**, the **history** and whether a **bank account** is given. Nothing is paid or booked from here, and the app works out no gross, net or tax: the amount is what the pay office states.

**Who reads what**

- You read your own terms and your own bank account.
- "See pay" reads everybody's terms, and whether an account is given.
- "Manage pay" reads the terms and the accounts, and changes them.
- An owner whose role holds neither right reads only whether an account is given.
- Nobody else has the section.

**Change an employment** (with "Manage pay")

- **Add terms** from a day. Terms that are still open end the day before; the form says so before you save.
- **Correct these terms** when something was stated wrongly.
- **End the employment** on its last day. Terms that would begin later are taken back; the form names them. Before that, the task names the other roles the person keeps; see [Roles here](help:user.members.roles-here).
- **State the bank account**, or say that there is none any more. An account that does not pass the check is kept and marked.

The history keeps every version. An amount nobody gave reads "Amount not given" and is never counted as zero. If somebody else changed the employment while you were typing, the form says so, reads it again and keeps your entries.

**The page Employees** stands in the menu for whoever holds one of the two rights. It lists since when, the amount, the basis, the due day, the account and the next change of each person, with a total for each currency. Whoever has no amount is named beside the total.

**Absences** stand on the same record for whoever holds the right to manage members, while absences are on: ask for time away for this person, report them away now, and end it when they are back. The person sees it in Me. The reason is not shown on the record.

<!-- anchor: user.sessions.roster -->
### Roster

**Audience:** Administrator · Owner

The people booked into a class, who came and who did not: check them in as they arrive.

**Steps**

1. Open **Roster** from the menu. It lists today's sessions with how many came and how many are booked; **Mine** shows the sessions you give, **All** every session (all of them only if your rights allow it); if you give no session, the roster opens on all of them and offers **Mine** only while you hold a room. The arrows move to another day.
2. Tap a session. Its people are listed under **Participants**, each with their state. On a wide window they stand beside the day's list, and another tap shows another session's people.
3. Tap **Check in** when a person arrives. Tap **Did not come** for a person who is not there once the session has started, and **Undo** to book them again.
4. When someone comes without a booking, or wants a place in a coming session, tap **Add a client**. Type at least two letters of their name and pick them, or tap **New client** and enter a **First name** and a **Last name**. The sheet says what happens now and what pays. Once the check-in is open, tap **Add and check in**: the person is booked and checked in at once. Before that, whoever books for clients taps **Book**; in a full class, **Add to the waiting list**.

**Good to know**

- You need the rights **See the rosters of classes** to read a roster and **Check people in to classes** to check people in. Administrators have them by default; others receive them through Role management.
- Staff check people in from 30 minutes before the start by default (setting **Classes: check-in opens before the start by**); a person checks themselves in from the app from 15 minutes before until the end (**Classes: self check-in opens before the start by**, 0 turns it off), never over a place staff marked as not come. Who checks in too early reads when it opens: **Check-in opens at 12:00.**
- Beside the time a person came, the roster says how when it was not staff: **Checked in from the app** for a person who checked themselves in, **Checked in at the door** for a badge at the door tablet.
- Once a class is full, **Waiting list** stands under its people: whoever a freed place is held for comes first, with the time until which it is held, then the others with their number in line. Call them if they do not use the app. The list is gone once the class is over, and appointments have none.
- The attendance closes 30 minutes after the end by default (setting **Classes: attendance stays open after the end for**): nobody is checked in or marked after that, and whoever has not come then counts as a no-show under the business's no-show rule.
- After the close, a person marked as not come who did come can still count: tap **Report a late check-in** on their row. It is a request the validators decide (validation rule **Late check-in to a class**); the row stays **Did not come** until it is accepted. Accepted, the person counts as checked in and what their place used comes back once; refused, nothing changes. A place is reviewed once, and there is no time limit for asking.
- On a session of **Mine** still to come, tap **Ask for a substitute** if you cannot give it. Add a note if you wish and tap **Send the request**: those who plan sessions receive it once and decide it (validation rule **Substitute for a session**). You remain the session's practitioner until a planner changes it; while a request is open, a second one for the same session is refused.
- Above a session's people stands its **Session note**: a short logistical note (the room changed, the mats to bring), at most 500 characters. Tap **Write a note** or **Edit the note**, then **Save the note**; the note shows who wrote it last and when, and an empty note removes it. The session's practitioner and whoever books for any practitioner read and write it; another practitioner sees nothing of it. A client's health or case details never go here: they belong in the client records.
- The word for the people follows the business kind (participants, or clients for a practice or a salon) and can be renamed in **Wording**.
- A walk-in takes a place of the session, and a missing pass never stops anyone at the door: a priced class takes what the person holds, and with nothing to take the place stays **open**. The same holds when you book a class for somebody else. A person who books or walks in for themselves needs a pass, as before, and so does anyone your assistant adds.
- Whoever manages the billing or the services reads what paid under each name, **Pass · 9 left** or **Membership**, or **No pass · €20.00 incl. VAT open**, and above the people how many places are open and for how much. Everybody else sees no amount and nothing about payment. An open place is settled in one of three ways, in the row's menu on a phone: **Use a pass** when the person holds one, **Sell a pass**, whose invoice must be paid before the pass counts, or **Charge this class**, which issues one invoice of the class at its price, VAT included, and needs the right to issue invoices. A place is never charged twice. Voiding the invoice opens the place again; a credit note does not. A place cancelled in time owes nothing, and an invoice already issued for it is credited; one cancelled late without a pass owes nothing either. Somebody who did not come owes the class unless your rules say that an absence costs nothing. Places booked before a class had a price stay free.
- A place of a course names the course and its one amount, **Course: Breathwork · £90.00 open for the whole course**. **Charge this course** issues one invoice of the whole course; settled from one evening, it is paid on all of them. A pass does not pay a course. A course somebody cancelled and still owes stands below the people of its first session, under **Cancelled courses, still open**, and is charged there.
- Whoever manages the billing and sees the rosters also finds the open places in **What needs you**: how many there are and what they owe together, VAT included, those of past days too. The line opens the class that has waited longest, and it is gone once every place is settled. A course counts once, with its whole amount.
- A new client is kept with a name only: no sign-in, no subscription, no membership. Two clients of the same name stay two people, so pick the one found before you add a new one. If somebody of that name may be here already, the form says so: [Who is here already](help:user.members.already-here).
- If the connection drops, tap **Add and check in** again: the person is never added twice.

<!-- anchor: user.sessions.reserve-room -->
### Reserve a room

**Audience:** Administrator · Owner

A practitioner holds a room for a time, and nobody else is given a class, an appointment or a booking there.

**Steps**

1. Open **Roster**, or **Classes** in the [Calendar](app:/calendar), go to the day, and tap **Reserve a room**.
2. Say what the room is for: **Sessions of the business**, or **The practitioner’s own clients**. Nothing is chosen for you. Whoever manages the services also chooses the practitioner, or **Cleaning or maintenance** to block the room for nobody.
3. Set the day and the hours. Every room is listed: the free ones can be chosen, the others are greyed with the reason (what takes the room and until when, or a rule of the business).
4. Choose a room and tap **Reserve**. It then stands under **Rooms reserved** on that day, in the Calendar under **Classes**, and for the practitioner under **My rooms this week** in **Mine**.
5. Tap a reservation to open it. **Move the reservation** gives it another room, day or time; **Cancel the reservation** frees the room.
6. In a reservation for the sessions of the business, a planner taps **Plan a class here**: the class form opens with the room, the day, the time and the practitioner filled in.

**Good to know**

- The right **Reserve rooms** lets a practitioner reserve for themselves only; it needs their own practitioner record. Whoever has **Manage services & packages** reserves for anyone and is not bound by the rules below.
- The hours, the notice, the shortest and longest time, whether own clients are allowed and whether a reservation waits for an approval are set for the business and for each room (**Rooms: approval** and the settings beside it).
- A reservation that waits for an approval already holds its room. If a manager moves it, somebody else decides on it.
- Whoever may only see the roster reads that a room is **Taken** and when, never by whom or what for.
- A class planned in a reservation is a draft until you tap **Publish**: customers see nothing before that. The planner refuses a class on a room somebody else holds.
- A reservation in which people are already booked is neither moved nor cancelled; you are told how many they are. Move or call off those sessions first.
- If the connection drops, tap **Reserve** again: the room is reserved only once.

**See also:** [Roster](help:user.sessions.roster) · [Timetable](help:user.sessions.timetable)

<!-- anchor: user.sessions.room-hire -->
### Hire a room for your own clients

**Audience:** Administrator · Owner

A practitioner who reserves a room for their own clients pays its price. They read it before they confirm and find it in the reservation afterwards.

**Steps**

1. Under **Session rooms**, tap **Hire prices** on a room and set what an hour, a half day or a day costs, for every practitioner or for one of them.
2. Open a practitioner and tap **Choose the customer**: their rooms are invoiced to this customer. Without one they cannot reserve a room for their own clients.
3. When a practitioner reserves a room for **The practitioner’s own clients**, the sheet shows the price, how it came about and until when cancelling is free. Nothing is sent before the price was read.
4. Tap the reservation to read its price, what is charged and the invoice it is on. **Cancel the reservation** says first what cancelling costs.
5. A practitioner who does not see the roster opens **My rooms** from the menu or from the calendar in **Me**.
6. Whoever issues invoices opens **Rooms reserved** from the menu, chooses the day and taps the room hired. **Choose the customer** says there who pays. Once the room was used, **Invoice now** makes its invoice at once instead of at the usual time; its number then stands there, and **Open the invoice** opens it.

**Good to know**

- The price is read by the practitioner and by whoever may see the finances. Whoever only manages the services reads that a price applies.
- The price is kept when the room is reserved: changing the prices later changes nothing about it. If it changes while the sheet is open, you are asked to look at the new price first.
- Cancelling too late costs the share the business set. It costs nothing when the business cancels, or when the business reserved or moved the room itself.
- When the business reserves a room for a practitioner or moves their reservation, the practitioner is told. The notice names the room and the time, not the price, and opens the reservation.
- Whoever only issues invoices reads of a hired room the practitioner, the time and whether it is invoiced, not the note. Every other reservation reads **Taken**. They neither move nor cancel anything.
- What holds an invoice back is said under **Invoice now**: no customer is chosen, no service is chosen in the setting **Room hire: service on the invoice**, or the price was agreed in another currency. Put it right and tap again: an invoice is never made twice.

**See also:** [Reserve a room](#reserve-a-room)

<!-- anchor: user.sessions.requests.decide -->
### Requests to join

**Audience:** Administrator · Owner

Accept or decline the requests to join a class that wait for a decision, and set how one session is joined.

**Steps**

1. Open **Roster**. While requests wait, **Requests to join** stands above the day: each names the person, the class and its time, their message and when it lapses. A session's own requests also stand above its people.
2. Tap **Accept**: the person is booked.
3. Or tap **Decline**, write a **Reason (optional)** the person reads, and tap **Decline the request**.
4. To set how one session is joined, open its people and choose **Way to join this class**: **As its service sets it**, **Book a place** or **On request**. The choice is saved at once.

**Good to know**

- Whoever books for anyone decides. The session's practitioner decides their own sessions too when **Classes: who decides a request** is **Staff, and the practitioner for their own sessions**. Nobody decides their own request.
- Accepting books the place with the class's rules and what pays for it checked again. A full class refuses the acceptance and the request keeps waiting, unless **Classes: accepting a request when full** puts the person on the waiting list.
- A reason holds at most 500 characters; a longer one is said under the field.
- When two people accept the last place at once, one acceptance goes through and the other is told the class is full.
- A request nobody answers lapses when requests close before the start. The person is told of each decision.
- A service's way to join is set on the service (**Way to join**), the business's in **Classes: way to join**. Only whoever manages the services sets a session's own.

**See also:** [Roster](help:user.sessions.roster)

<!-- anchor: user.sessions.book-for-client -->
### Book for a client

**Audience:** Member · Administrator · Owner

Staff book any client into a coming class, or an appointment with any practitioner; a practitioner books appointments for clients in their own free times.

**Steps**

1. Open **Roster** and tap **Book for a client** in the bar. The services stand under **Classes** and **Appointments**.
2. For a class, tap it, then one of its coming dates: each shows how many places are taken. Pick the client, or tap **New client**, read what happens and what pays, then tap **Book**.
3. For an appointment, type at least two letters of the client's name and pick them, or tap **New client** and enter a **First name** and a **Last name**.
4. Under **What**, pick the service; under **With whom**, the practitioner. Pick a **Day**, then one of the **Free times**, and tap **Book**.

**Good to know**

- Booking a client into a class needs **Manage reservations of others** or **Manage services & packages**.
- Before you book, the sheet names the pass or membership that pays, or the amount that stays open. A full class puts the client on the waiting list, which takes nothing from a pass.
- A booking is not a visit: the client counts as present from the check-in on.
- You need the right **Book appointments for my clients** to book with yourself as the practitioner, or **Manage reservations of others** or **Manage services & packages** to book with any practitioner. Nobody holds the first by default; an owner gives it through Role management.
- With the right for your own clients, only you are offered under **With whom**, and the server refuses any other practitioner: "You can book only your own appointments."
- The search shows names only, with the last time you had the client in a session. It shows no balance and no client record.
- A booking you make for a client, which the client neither attended nor confirmed, opens no client record to you.
- The free times, the deposit and the **Next free times** follow the same rules as an appointment a person books for themselves.
- A new client is kept with a name only: no sign-in, no subscription, no membership. If somebody of that name may be here already, the form says so: [Who is here already](help:user.members.already-here).
- At the desk, on a large window, tap an appointment still to come and **Reassign** to hand it to another practitioner at the same time: pick the **Practitioner** among those who give the service, keep the room or pick another free one of the same kind under **Room**, and tap **Reassign**. You can also drag the appointment to the row of the other practitioner. The client keeps the same booking.
- Reassigning needs **Manage reservations of others** or **Manage services & packages**. The server refuses a practitioner who does not give the service, one who is not working or not free then (it names their next free time), and a room that is not free then; nothing changes when it refuses.

<!-- anchor: user.sessions.customers -->
### Clients

**Audience:** Member · Administrator · Owner

The people who come to your sessions, as a table: what each holds and until when, their last visit, their late cancellations and their no-shows.

Somebody you have only invoiced so far is found too when you book or sell and may book for anyone: type their first or last name. They need no account for it, and join this table with their first pass or booking.

**Steps**

1. Open **Clients** from the menu, in the studio's group.
2. Type part of a name in the filter to find someone, or tap **Holding something** to keep those who hold a pass or a membership now.
3. Tap a column's header to sort by it: **Until** puts what ends first at the top.
4. To sell before any booking, tap **Sell a pass**. Type the client's name and pick them, choose the product (each shows its price with VAT and what it gives), and tap **Sell a pass**. The invoice is written, and the pass counts once it is paid. A membership with a price is sold by the month: choose whether it starts today or on the first of the next month, and read which days the first price covers.
5. For someone new, tap **New client** (on a phone, under the ⋮) and book their first class or appointment. They are then in the list, and you can sell them a pass.
6. For their invoice, open the client and tap **Address and tax details**: it opens the form of the record they already have. Somebody with an account keeps both in their own profile, and the page says so.

**Good to know**

- Staff who hold **Manage reservations of others** or **Manage services & packages** see every client: a person appears once booked into a session or holding something. Under **Holds**, a pass shows the sessions left, a frozen one the day its freeze ends, and one sold and not yet paid says so.
- A practitioner with **See the rosters of classes**, **Check people in to classes** or **Book appointments for my clients** sees their own clients only, with the last visit with them. They see nothing of what a client holds, no late cancellation and no no-show.
- On a client's page, under what they hold, each monthly subscription shows the month that runs and the next one; whoever may issue invoices ends it there with **End subscription**, and the question names the last day.
- The **Open** column and the **With an open amount** chip are there only for whoever holds **View workspace finances** or **Issue invoices & match payments**. Each currency stands on its own line; amounts in two currencies are never added.
- A missing product is made from the sale with **New pass or membership**, if you may manage the services. A sale writes an invoice: while invoices to customers are switched off, it is refused and says so. It is refused as well while the business's own details for invoices are incomplete, and names what is missing. If the connection drops, tap **Sell a pass** again: it is sold once.
- Whoever manages the billing also finds **Valid at once, paid later** in the sale. Use it when you bill first and are paid afterwards, for example by an employer at the end of the month: the pass counts from the day of the sale, its invoice stays open, and the reason you give is kept with the pass. Leave it off when the person pays now or online: the pass then counts once it is paid.
- The invoice of a pass and that of a month of a membership are due by the payment terms of the customer, or else by those of your business. Paid at the desk at once, it is settled, whatever day it names.
- When the invoice of a pass is cancelled, or credit notes give it back in full, the pass ends: it pays for nothing more, and the visits made with it stay in the history. Places booked with it for later stay booked, and you decide about them. An invoice credited in part changes nothing.

<!-- anchor: user.sessions.fees -->
### Fee statements

**Audience:** Owner · Administrator with the permission

A fee is what a freelance teacher earns for a session or an hour. One statement per supplier and month gathers the sessions they gave, says what you owe for them, and makes sure you owe it once.

**Steps**

1. Open the teacher from **Practitioners**. Under an engagement that names a supplier, tap **Set a fee** and choose **Per session** or **Per hour**, the amount and the first day, for every service or for one. The fee in force on the day of a session counts. With **Share of the worth** you enter a percentage in place of the amount: at 60 % a class worth 149.00, VAT included, earns 89.40. The teacher sees on their statement what each of these classes was worth.
2. Open **Fee statements** from the menu, choose the month and the supplier, and tap **Make the statement**. Each session is one line with its day, service, minutes, attendance, rate and fee; a session called off stands at 0. **Bring up to date** reads the sessions and the fees again.
3. Look at **Sessions to settle**: a session without an engagement, without a fee or with its attendance still open is listed there, with the button that leads to what is missing. With a share, a class that somebody has still to pay, or that is not invoiced yet, waits there too. Settle it, or leave it for the next statement.
4. Tap **Add an adjustment** for an amount beside the sessions, such as travel. A minus sign takes it off.
5. Once the month is over, tap **Confirm the statement**. The question says what will be owed. After that the lines no longer change, and each teacher reads their own.
6. When the supplier's invoice comes, enter it under **Purchases**, then tap **Link the supplier’s invoice** on the statement. You can link it before or after confirming.

**Good to know**

- When a payment is refunded or an invoice corrected after the confirmation, the confirmed statement stays as it is. The next open one lists the class under **Classes whose worth changed**, with the worth and the fee then and now. **Take the difference over** opens the correction filled in; nothing is corrected before you save it.
- What confirming does is set in **Teachers’ fees: when a statement is confirmed**: a bill is made at once, or none is made and the supplier's invoice is awaited. A bill made here is your own record, not the teacher's invoice; it states no tax, and is owed only once a second person approved it.
- **One supplier, another choice**: where you set the fee, **When a statement of this supplier is confirmed** says it for this supplier alone: **Make the bill to approve** or **Wait for the teacher’s invoice**. It holds for everybody who teaches through them. For a supplier with a VAT number, waiting is proposed, because their invoice states the VAT and a bill made here does not.
- The supplier's invoice takes the place of the bill made here, also when that bill is approved already, as long as nothing is paid or credited on it. The approved bill is then withdrawn: **Purchases** shows it as replaced by the invoice, a **Withdrawal of a bill** dated today takes it back in the books, and no earlier month changes. The invoice still has to be approved before it is owed. Either way the fees are owed once.
- Withdrawing an approved bill needs the permission **Approve expenses**. If you entered the invoice yourself, somebody else with that permission links it, unless your business lets you decide on your own.
- A bill on which something is paid or credited stays. An invoice of the amount still owed that states no tax is filed with it; any other is refused. If a payment was recorded by mistake, reverse it on the bill and link the invoice again. Otherwise a credit note of the supplier takes back what is too much, and a further bill adds what is missing.
- **The amounts differ**: if the invoice is of another amount, you see both and the difference. Accept it, and the invoice is what is owed; go back, and nothing changes. If a linked invoice is changed later, the statement shows the difference: correct the bill while it is not approved, or bring the difference onto the next statement as an adjustment.
- If the bill was rejected, nothing is owed by it: tap **Make the bill again**, or link another invoice.
- A confirmed month stays as it is. On the next statement, tap **Correct an earlier session**, choose the session and enter the right fee: only the amount missing, or paid too much, is added there.
- An employee gets no fee and no statement. A fee that paid a confirmed session can be ended, not changed.
- DesKilo does not pay the teacher, does not issue the teacher's invoice and withholds no tax.

<!-- anchor: user.workspace.settings.privacy-records -->
### Privacy records

**Audience:** Owner · Administrator with the permission

A business may keep its privacy records: its **Retention policies**, how long it keeps what each covers and on what basis, and its **Data stores**, where it keeps personal data, for what purpose and under which policy. A privacy notice and a retention hold then name a policy instead of describing it in words. A business that keeps none writes its retention in words, as before. The **Privacy records** feature turns this on.

**Steps**

1. Open **Master data**, then **Retention policies**, and tap **Add a policy**. Fill in a name, the **Period in months** (empty when the basis sets the term, such as a contract's duration) and the **Legal basis or reason**, then save.
2. Open **Data stores** and tap **Add a data store**. Fill in a name and the **Purpose of the processing**, pick its **Retention policy**, and save.
3. Tap **Retire** on a record no longer in use; **Retired records** lists it, with **Bring back**.
4. When you place a retention hold, pick the **Retention policy** it follows beside its reason.

**Good to know**

- A privacy notice that names a policy shows its period and basis from the record. A policy retired later stays on the notices, stores and holds that name it; a new one names an active policy only.
- Two active records of one kind cannot share a name. A record is never deleted, only retired.
- A period is a whole number of months from 1 to 1200.

<!-- anchor: user.workspace.settings.units -->
### Units of measure

**Audience:** Owner · Administrator with the permission

Your items, quotes and invoices are measured in units, and some units convert into others: 1 km is 1000 m. Every business starts with the usual ones (piece, g, kg, ml, cl, l, mm, cm, m, km, m², min, h); you add your own, such as a cable drum of 50 m.

<p><img src="images/user-workspace-settings--units.en.jpg" width="280"></p>

**Steps**

1. In [Units of measure](app:/settings/units), reached from **Master data**, tap **New unit**.
2. Fill in **Unit code** (it cannot change later), **Your name for the unit**, **It measures** and **One unit equals** in the base unit of what it measures: 1000 for a km counted in m, 0.001 for a mm.
3. Optionally fill in **UN/ECE code (for e-invoices)**, which e-invoices carry (KMT for a km).
4. Tap **Save**.

**Good to know**

- A built-in unit keeps its dimension and its factor; you can give it your own name.
- A unit that is in use (an item counted in it, a stock movement, a quote or an invoice line) keeps its dimension and its factor for good: a correction is a new unit. A unit nobody uses can be archived (**Archive**) and shown again (**Show again**).
- A conversion is exact: 2.5 km is 2500 m. Two kinds of unit never convert, and an answer that six decimals cannot hold is refused, never rounded.
- Only the owner and the administrators allowed to change the workspace settings maintain the units.
- The units are always here. The **Units of measure** feature under **Features** decides whether quotes and invoices offer your own units and whether the pickers of an item offer every unit; while it is off they offer the usual units only.

**See also:** [Paper of the documents](help:user.workspace.settings.paper)

<!-- anchor: user.workspace.settings.devices -->
### Devices

**Audience:** Owner · Administrator with the permission

A till board is the small screen at the counter that takes payments. You connect it to your business from **Devices**: the app reads the board's QR code, shows which board it is, and gives you the code that connects it to one till. The board then waits until you approve it.

**Steps**

1. Turn on **Till boards** under **Features** (it needs **Till sessions and day close** and is off until you ask for it).
2. On the board, hold the **BOOT** button for 3 seconds: it shows its QR code and its code, such as 3DNGP-UN9CG. A board not yet set up shows them by itself.
3. In [Devices](app:/settings/devices), hold the QR code in front of the camera. Compare the board and its **Fingerprint** with the board's screen.
4. Choose the **Till** the board serves and tap **Get a connection code**. The code is valid once, for this board only, for the minutes your settings give (5 by default).
5. When the board has used the code, it appears in the list as **Waiting for your approval**. Tap **Approve**, check that the board's screen shows the fingerprint the app names, and confirm: the board is **Connected**.

**Good to know**

- Only the business's owner gets a code, approves a board or removes one. Whoever may open the settings sees the list.
- **Remove** ends a board's connection to the business. To use it again, connect it with a new code.
- Typing the code beside the QR (where there is no camera) shows which board it is; to connect it, scan its QR code. A board whose QR code is not accepted for connecting needs the new firmware first.
- A board without Wi-Fi (the Elecrow CrowPanel Advance 10.1 for now) reaches the business through the device it is plugged into. Plug it into a computer, phone or tablet where DesKilo is open and, there, press **Connect through this device** under **Boards on this device**; then connect it with its QR code as any board, while that computer stays on.
- **Checked on its own device**. Before a board without Wi-Fi gets a code, the device it is plugged into asks it, over the cable, to prove it is the board whose QR code you scanned, and checks that your business's server answers. Scan its QR code on that device: on any other, Devices names the device to use and gives no code. When the check stops, Devices says why: no such board is connected through this device, a port is held by another app, the server cannot be reached, the board on the cable is another board or is set up for another server, or nothing answered in time. **Try again** checks it again. A code given and not yet taken is shown again when you scan the board again, never a second one; the app waits for the board to take it, and **Wait again** waits once more.
- **Waits** under **Boards on this device** sets, in seconds, how long this device waits for the board's answer to its check, for the server's answer, and for the board to take its code (10, 10 and 120 by default, each from 3 to 900). They are kept on this device only.
- **Found again by itself.** A board connected through this device is connected again by itself when it comes back: after its cable was pulled and plugged in again, after the computer slept, on another port, or when DesKilo starts again. Meanwhile **Boards on this device** says it is looked for, with the tries so far; once the search ends it says the board was not found, and **Forget** stops looking for it. **Stop** on a board ends this too. A board just installed from this device is connected as it starts, without pressing **Connect through this device** again. Each port says what it is (the board's installation port, its own USB, or a port of unknown kind) and why it cannot be used: another app holds it, the computer refuses it, or the driver of the board's USB chip is not installed. In the same **Waits** sheet, **Finding a board again** sets the first try (after 2 seconds), the longest pause between tries (60 seconds), when to stop looking (after 60 minutes) and how long a port waits for a board to name itself (12 seconds). They are kept on this device only.
- A board with a touchscreen set up to follow the app (its use **auto**) also shows a QR code that changes, and connects itself as a board without a touchscreen does: tap **Connect**, nothing to type.
- A code a wrong board presents too often is used up (5 times by default). Both numbers are in the business settings: **Board connection code: minutes** and **Board connection code: attempts**.
- A board sells only for a cashier who authorized it, in their own sign-in. **A cashier stays signed in at a board for** (30 minutes by default) is how long one authorization lasts, never longer than the cashier's sign-in; signing out ends it.
- **Sell on a till board.** In **Tills and drawers**, **Till boards** lists the connected boards for whoever may sell. A board that **Asks for a cashier** offers **Sell on this board as me**: from then on it sells in your name, until the time shown (**You sell on it until** …). **End** stops it; the board keeps its basket and asks for a cashier again. In **Devices**, each board says who sells on it and until when, and the owner can **End** it.
- A board draws at most 6 pages of its till's layout, and 24 keys a page. When the published layout is larger, the board's card in **Devices** says so, and the board keeps the layout it had.
- **Preview on the board** shows what a board draws of its till's published layout, before you connect a board (once a till is chosen) and on each board's card: every page at the board's proportions, the keys it runs, and the keys it greys out with why: an item no longer sold, a category key whose page it does not draw, or a key it does not run yet (only at the app's till).
- **Price tag**. On a connected board's card, **What it is for** makes it a **Till** or a **Price tag**. A price tag shows one item, chosen under **Item shown** among the items the business sells: its name and its price, read again every minute. It sells nothing and asks for no cashier. A board that keeps a payment stays a till until that payment is settled. An item no longer sold leaves the tag empty; when the board cannot reach the server, it keeps the last price and says since when.
- **Seat display**. **What it is for** can also make a connected board a **Seat display** of one place on your plan, chosen under **Place shown**: a seat, a desk, a room or a level. The board shows the place's name, **Free** or **Taken** with the booking's time, and the next booking of the day; a booking of the desk, room or level that holds the place counts too. It never shows who booked. It shows the place's code: whoever scans it with the Deskilo app checks in or books there, as themselves. When the board cannot reach the server, it keeps what it last showed and says for how long; it never shows **Free** for a place it could not read.
- **Kiosk**. **What it is for** can make a connected board the **Kiosk** of one level, chosen under **Level shown**: a wall screen at the entrance that shows each place of that level (the rooms and desks booked as a whole, then the seats) **Free** or **Taken** with the booking's time, and the next booking of the day. It never shows who booked. A tap on a place opens its code: whoever scans it with the Deskilo app checks in or books there, as themselves; the card closes by itself after a minute. A level with more places than the board shows says so. When the board cannot reach the server, it keeps what it last showed and says for how long; it never shows **Free** for a place it could not read. A board set up to follow the app (the 10.1 in board) changes between **Till** and **Kiosk** from here, without a new installation.
- **A board without a touchscreen** (the small board) connects itself. Set up for its network once, it shows its QR code by itself: scan it, choose the till and tap **Connect**. Within a few seconds it appears as **Waiting for your approval**: approve it, then choose under **What it is for** whether it is a **Price tag** or a **Seat display**, and the board shows it. Its QR code changes each time it is shown and every few minutes while it is: only the QR code on its screen now connects it.
- A board that keeps a payment it could not prove says so on its card: the amount, the receipt and since when. **Remove** still removes it, once you confirm after reading which receipt to check at the till; a code that would connect it to another till waits until that payment is settled.
- Each board's card shows the firmware it runs and **Last contact** with the date and time the server last heard from it, or **No contact yet**. It is a time, not a sign that the board is on now: read it against the clock.
- A code never holds 0, O, 1, I or L. One wrong character, or two swapped, is refused at once, in words under the field; capitals, spaces and dashes do not matter.

<!-- anchor: user.workspace.settings.devices-install -->
### Install on a board

**Audience:** Owner · Administrator with the permission

A new board, or one to start again, is installed from the computer it is plugged into: the app writes the firmware and the board's settings over the USB cable, with no other program.

**Steps**

1. Plug the board into this device with a USB cable that carries data. It appears under **Boards on this device** in [Devices](app:/settings/devices).
2. Tap **Install on a board** beside its port.
3. Tap **Choose the package files** and pick install.json and the images it names, as the firmware build packages them for your board.
4. Check the **Board model**, as printed on the board. Choose its **Use** and the **Language of its screen**.
5. Type up to three Wi-Fi networks and their passwords, in the order the board tries them.
6. Tap **Install**. The app shows each step: the board in its download mode, the chip read, the package checked, the backup, the writing and reading back, the restart and, on a USB link, the board coming up.

**Good to know**

- The board will reach the installation this app is signed in to, with its public key: nothing else is typed.
- A package built for another board model or chip is refused before anything is written. So is an image that is not what the package says.
- Each image is read back by the board after it is written. When one does not read back, the board is not restarted on it: try again.
- What the board held is replaced, its Wi-Fi networks included. Then connect it with its QR code, as above.
- On Windows, the board's USB chip needs its driver installed first (most boards carry a CH340 or a CP2102). A board plugged in without it, a port another app holds and a port the computer refuses are each said in words.
- Before anything is written, the app reads the board's whole memory into a backup on this device. The backup holds the board's sign-in and its Wi-Fi settings: it is encrypted, only this device can read it, and it is deleted once the install is done, when the board is forgotten, or after the days set under **Waits** › **Finishing an install**.
- The app reads the board's chip, its revision and its address, and shows them. Several board models share one chip: then the app asks **Which board is this?** before anything is written.
- An install that stopped (the cable pulled, the computer asleep) offers **Resume** on the same port: it goes on from its last step read back. **Start again** gives it up and deletes its backup.
- A board on its USB link (the CrowPanel P4) is done once it says hello after the restart, says where it stands and shows its first screen on its use. Each of these has its own wait under **Waits** › **Finishing an install**, and the step it waits for is named. A board on Wi-Fi is done at its restart.
- **Update** writes a newer package of the same board and keeps its settings, its identity and its unsettled sales. **Repair** writes the same version again, and keeps them too. Neither asks for the networks.
- **Configure**, beside a board that said who it is, chooses its use, its place or what it shows, as on its card, without writing it; then the app waits until the board shows its new use.

<!-- anchor: user.workspace.settings.devices-update -->
### Update a board

**Audience:** Owner · Administrator with the permission

A board's firmware is updated by the link it uses. A board on Wi-Fi takes a newer firmware by itself. A board on its USB link (the CrowPanel P4) does not look for one: it is updated from the app, over its cable. Either way the board keeps its settings, its identity and its unsettled sales, and a new firmware that does not start well is undone by the board itself.

**Steps** (a board on its USB link)

1. Plug the board into this device with a USB cable that carries data. It appears under **Boards on this device** in [Devices](app:/settings/devices) and says which firmware it runs.
2. Tap **Update** beside its port.
3. Tap **Choose the package files** and pick install.json and the images it names, of a newer version for the same board model.
4. Tap **Update**. The app shows each step, as for an install, and the board is done once it says hello after its restart and shows its first screen.

**Good to know**

- **Update** writes only a newer version than the board runs. A package that is not newer, or a board whose version is not known yet, is refused before anything is written: connect the board first, or install it.
- **Over Wi-Fi**, a board looks for an update a minute after it starts, then every six hours. It takes only an update signed by a key its firmware trusts, built for its own board model and chip, newer than the version it runs, and not below the lowest version allowed. A firmware that trusts no key never takes an update over Wi-Fi.
- The board writes the new firmware beside the one it runs while it goes on selling, and checks it whole before it uses it. A download that stops is tried again, up to three times; a failed one changes nothing, and the board keeps running its firmware.
- The board restarts into the new firmware only when nothing is in progress: no payment sent and not answered, no payment kept and not settled, and no basket or screen in use. Until then it waits. Nothing is deleted to make room for the update.
- **Rollback.** After the restart the new firmware is on trial. Its records must open, and its screen and its touch or keys must work at once; the server must answer within six tries, 30 seconds apart. Until then no payment is taken and no record changes. When a check fails, or the board restarts before the firmware was accepted, the board goes back by itself to the firmware it came from. An update over Wi-Fi never brings an older version.
- **Repair** writes the version the board runs again, over its cable, after it failed to start or to pass its checks: the way back for a board that no longer comes up. A board whose version is not known can be repaired too. A package of another version is refused.
- **Update** and **Repair** keep the board's settings, its identity and its unsettled sales, and do not ask for the Wi-Fi networks. A package that would write over them is refused before anything is written. Before writing, the app keeps a backup of the board's memory on this device, as for an install, and an update that stopped offers **Resume** or **Start again** on the same port.

<!-- anchor: user.workspace.settings.organisation -->
### Organisation

**Audience:** Owner

Your business has sites abroad, in another country or another currency. Each of them is a house: a business of its own with its country's rules, its currency and its own books. Together they form one organisation with one head.

**Steps**

1. In [Workspace](app:/workspace-settings?section=business), under **Business**, open **Organisation**.
2. If the business is in no organisation yet, tap **Make this business the head of an organisation** and give it a name.
3. Tap **Add one of my businesses** to make another business you own a house of the organisation.
4. Tap **Take out of the organisation** beside a house to make it a business on its own again.
5. Tap **Make it the head** beside a house you own to make it the head. The owner of another house sees **Leave the organisation** beside that house.
6. Tap **Add a house abroad** to make a business of its own in another country or currency: choose its country first; its currency, time zone and the language of its documents are proposed from it. The form says what travels, what arrives inactive to be priced, and what does not travel. Tap **Create the house**: you land in it, and its home shows once how it began.
7. In the new house, its home lists its first task: first its country's tax rates, then **Name your prices** for the services and packages that arrived inactive. Give each a price (0 makes it free) and a rate, and activate it; the fee bands, the document layout and links, and the payment instructions and bank account are the house's own to set. Tap **Done** when nothing is left.
8. In a house you own, switch on **Members of the other houses are welcome here** to take a member of another house of the organisation at once when they ask, with this house's terms for a new member. Off, the request waits for your decision, which names the house the person comes from.

**Good to know**

- Each house shows its country, its currency and your own role there. Who else owns a house is shown inside that house.
- A member of one house sees the organisation's other houses in [My places](app:/me/spaces), under **Other houses of** the organisation, and taps **Ask to join**. One question first says what joining means: their profile becomes visible to that house, which is a business of its own with its own terms, prices and currency.
- In My places, the houses are listed together under the organisation's name: the head first, then by country.
- Inside a house, tap the business's name at the top to move to another house of the organisation.
- Amounts in different currencies are shown side by side and never added up.
- **Overview** sets the figures of the houses side by side. With more than one house it says below **Totals per currency**: **Includes what these businesses invoiced to each other.** If one house invoices another, that amount is in the total and is not taken out.
- The head leaves last: take the other houses out first.
- Only an owner of the business and of the head may change the organisation.

**See also:** [Country](help:user.workspace.settings.country)

<!-- anchor: user.businesses.summary -->
### My businesses

**Audience:** Owner · Administrator

You run two businesses or more and want to see at a glance where each stands today. The app opens on **My businesses**.

**Steps**

1. Open the app: a person who runs two businesses or more lands on **My businesses**, one card per business.
2. Each card shows today's bookings (and sessions), the decisions waiting for you, and the invoices still to collect, with those overdue and their amount in that business's own currency.
3. Tap a card to open that business; tap the decisions to open them, or the overdue line to open its invoices.

**Good to know**

- Amounts in different currencies are never added up. Businesses that share a currency get a total of their own, and it says when one of them gave no figure.
- A business whose figures you may not read says so, and one that did not answer keeps its **Try again**. The other cards are shown all the same.
- Today is each business's own day, in its time zone.
- Switch on **Open on the last business I used** to open in the business you last used, as before. This choice is kept on this device.
- A person with one business keeps opening in it. The owner can switch the page off with the **Summary of my businesses** feature.

**See also:** [Organisation](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.settings.address -->
### Letterhead address

**Audience:** Owner · Administrator with the permission

You want your postal address on the paper the space sends out.

<p><img src="images/user-workspace-settings--address.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=general), under **General details**, tap **Workspace address**: it opens [Legal identity & e-invoicing](app:/legal-identity).
2. Fill in the street, the post code and the town, then tap **Save**.

**Good to know**

- The address is entered once: letters, invoices and e-invoices all take it from there.
- Only an owner can change it. Everybody else who opens this page reads it.

**See also:** [Country](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.whatsapp-group -->
### WhatsApp group

**Audience:** Owner · Administrator with the permission

You have one or more WhatsApp groups, and each person should find the ones meant for them.

<p><img src="images/user-workspace-settings-community--whatsapp-group.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=community), open **Community & invitations**.
2. Tap **Add a group** and enter the name, what the group is for and the **Invitation link**. In WhatsApp, open the group, tap its name and choose “Invite via link”.
3. Under **For whom**, choose everybody, certain roles, or the people of an activity, a class, a course or a site.
4. Tap **Save**. The line of a group opens its form again; its menu moves it up or down, shows its **QR code for the wall** and deletes it.

**Good to know**

- Each group is shown above the list of members, and only to the people it is for. Nobody else learns its name or its link.
- The QR code leads to a page of DesKilo, which looks each time whether the group is meant for the person. A print stays right when you replace the link.
- The sheet of a class in the shop and its entry in the **Timetable** show the group meant for the person. Whoever may change the class finds **Send to WhatsApp** there: a text with the class, the day, the time and the room, **As planned**, **Changed** or **Cancelled**. It names nobody who takes part. Copy it, open WhatsApp and paste it.
- When somebody who said **I am in** leaves, loses the role or has had no place in the class for 14 days, **What needs you** tells you to take them out of the group in WhatsApp. DesKilo does not know who is in the group and takes nobody out. Tap **Done** afterwards.
- If you reset the link in WhatsApp, the old one stops working: enter the new one here. Do that too when a group for everybody becomes one for some.
- The line of a group says how many people report that its link does not work.
- **Older versions of the app** know one group only. The link of the group you choose there is also shown by them to people whose membership still waits or is paused. **None** shows them no link.

**See also:** [Invitation message](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.invitation-message -->
### Invitation message

**Audience:** Owner · Administrator with the permission

You want invitations to sound like you, in every language you use.

<p><img src="images/user-workspace-settings-community--invitation-message.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=community), open **Community & invitations**.
2. Under **Message language**, choose which language's text you are editing.
3. Write the text. Tap a tag such as {firstName} or {inviteLink} to insert it where the cursor is.
4. Tap **Save**.

**Good to know**

- Leave the box empty to use the built-in message in that language.
- The **Message language** row only says which draft is on screen. It is not saved, and it opens on the workspace language each time.
- The tags are filled in when you send an invitation. The code and the link come from the app, so do not paste them yourself.

**See also:** [Invite someone by message](help:user.workspace.code.invite)

<!-- anchor: user.workspace.settings.new-members -->
### Start new members the same way

**Audience:** Owner · Administrator with the permission

You want everyone who joins to begin with the same subscription and the same rule for when their days run out.

<p><img src="images/user-workspace-settings-members--defaults.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=membership), open **New members**.
2. Set the **Subscription** percentage with the minus and plus buttons.
3. Choose **Blocked once used up**, **Pay as you go** or **Must buy a package**.
4. Tap **Save**.

**Good to know**

- Until you choose, whoever joins by themselves starts at 100% with bookings blocked once the entitlement is used. In a space that books no places they start without a plan.
- Set the percentage to 0 and it reads **No plan**: new members then pay no monthly fee.
- A person you add yourself starts without a plan unless you choose one in the form.
- A member's own subscription is set later, on the member's page.

**See also:** [A member's subscription](help:user.members.subscription)

<!-- anchor: user.workspace.settings.calendar -->
### Set up the calendars

**Audience:** Owner · Administrator with the permission

A studio plans in steps of five minutes, an office books by the half day. Say once how the calendars of your business look and when they ask. It holds for the Calendar, the timetable, the appointments and the classes to book.

**Steps**

1. Open [Workspace](app:/workspace-settings), tap **Business** → **Settings values** and go to **Bookings**.
2. Choose the **Hours shown** and the **Days of a week**, and what the Calendar opens with: **First view on a computer** and **First view on a phone**.
3. Set **Step when moving** and **Length of a new entry** to the minutes your business works in.
4. Under **What a colour stands for**, choose whether a colour means the class, the person or the room.

**Good to know**

- **Ask before moving** starts at **When it concerns others**: your own booking moves at once, the booking of somebody else after a question. **Undo** takes a move back.
- With **Change entries on the calendar itself** off, an entry is opened to be changed, and nothing moves by hand.
- **Room for each hour** can show more of the day at once. On a computer, Ctrl and the mouse wheel make the hours larger or smaller for yourself.

**See also:** [Day, week, month and list in the Calendar](help:user.reserve.calendar-views) · [Timetable](help:user.sessions.timetable)

<!-- anchor: user.workspace.settings.wording -->
### Wording

**Audience:** Owner · Administrator with the permission

You want the app to use your words: another name for a seat, for a status on the plan, for a tab.

<p><img src="images/user-workspace-settings-wording.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=appearance), open **Appearance & wording** and tap **Wording**.
2. Find a word with **Search a word**, or tap **Changed only** to see what you renamed.
3. Tap the pencil beside it and type your word, per language.

**Good to know**

- The product's word stays shown beneath yours, so you see what you replace.
- **Reset** removes your word instead of copying the product's. The term then follows the product when its wording changes.
- Terms are grouped by where they appear: **Legend**, **The space**, **Navigation**, **Booking**, and **Sessions** while your business gives sessions.
- **Sessions** holds what you give and who gives it. Your business kind brings its own words for them: a studio's practitioners are teachers; a practice gives appointments with therapists; a salon gives appointments with stylists. A word you type replaces your kind's word. Under each word, **Word of your kind of business** marks your kind's word and **Product default** the product's.

**See also:** [Colours](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.colours -->
### Colours

**Audience:** Owner · Administrator with the permission

You want the app to wear your colour. Pick one and the app derives its light and dark themes from it.

<p><img src="images/user-workspace-settings-colours--colours.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=appearance), open **Appearance & wording** and tap **Colours**. The row is there while **Workspace colours** is on in the features.
2. Tap one of the colours, or type a code such as #0F766E into **Colour**.
3. Check **What it looks like**, in **Light** and **Dark**.
4. Tap **Save**. **Product colours** removes yours.

**Good to know**

- The app keeps its own contrast. If a colour would be unreadable somewhere, it is refused and the screen names the pair.
- Under **Room colours** you can add up to eight colours of your own for the rooms on the plan.
- The DesKilo mark, the colours of the seat states and the strip that says whether a space is real or a test are never restyled.

**See also:** [Pattern](help:user.workspace.settings.pattern) · [Icon of the business](help:user.workspace.settings.branding)

<!-- anchor: user.workspace.settings.pattern -->
### Pattern

**Audience:** Owner · Administrator with the permission

You want your space easy to tell apart from the others a person belongs to.

<p><img src="images/user-workspace-settings-colours--pattern.en.jpg" width="280"></p>

**Steps**

1. Open [Colours](app:/settings/colours).
2. Under **Pattern**, tap **Plain**, **Stripes**, **Dots**, **Grid** or **Waves**.

**Good to know**

- The pattern draws your colour on this space's chip and while the space opens. In Me, each business stands in one of a few fixed colours instead, so that a person can tell their dates apart.
- It saves as soon as you tap it.

**See also:** [Colours](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.branding -->
### Icon of the business

**Audience:** Owner · Administrator with the permission

You want people to see at a glance which business is meant. Each business has one icon: its picture, or one or two letters on a colour, or, while nothing is chosen, the first letters of its name.

<p><img src="images/user-workspace-settings-branding.en.jpg" width="280"></p>

**Steps**

1. Open [Workspace](app:/workspace-settings?section=business), section **Business**, and tap **Icon of the business**. The step **Name, country and time zone** of the [setup guide](help:user.start.questionnaire) has the same line, and [Colours](app:/settings/colours) has the same choice further down.
2. For a picture, go to **Picture**, tap **Choose an image** and take a logo or a photo.
3. **Set the square** opens. Drag the picture or move it with the arrow keys, and change the **Size of the picture**, until the square holds what matters. For a wide logo, switch on **Show the whole picture, with space beside it**. Below you see the icon in three sizes, in **Light** and in **Dark**. Tap **Use this picture**.
4. For letters, type one or two under **Letters**, tap a colour, then **Save**.
5. **Remove** takes the picture or the letters away again. **Done** closes the form.

<p><img src="images/user-workspace-settings-branding-square.en.jpg" width="280"></p>

**Good to know**

- The picture goes before the letters, and the letters go before the first letters of the name. You can choose both: once the picture is removed, your letters are back.
- The icon stands beside the name in [My places](app:/me/spaces), where you change from one business to another, in messages, and at bookings, dates and classes. The menu also shows the picture under the name of the business. It never replaces the DesKilo logo.
- A business is always a square with round corners, a person is a circle. The icon helps to tell businesses apart; it proves nothing about who a business is.
- Two businesses never have the same letters on the same colour: the app then asks for others. Whoever does not belong to the business sees only the first letters of its name. A photo's own details, such as where it was taken, are not kept.

**See also:** [Colours](help:user.workspace.settings.colours) · [My places](help:user.me.home)

<!-- anchor: user.workspace.settings.desk-transparency -->
### Desk transparency

**Audience:** Owner · Administrator with the permission

You drew the plan over a photograph and want the room to show through the furniture.

<p><img src="images/user-workspace-settings-appearance--desk-transparency.en.jpg" width="280"></p>

**Steps**

1. In [Workspace](app:/workspace-settings?section=appearance), open **Appearance & wording**.
2. Drag the **Desk transparency** slider. The value shows as **Opacity**.
3. Tap **Save**.

**Good to know**

- Lower the opacity so a level's background photo shows through the tables.
- Turn it up to 100% when the places matter more than the room.

**See also:** [Draw rooms, desks and seats](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.clock -->
### Set the date and time of a test business

**Audience:** Owner

You choose the day a test business stands on, to see a month end or a reminder without waiting for it. A real business always has real time.

1. Switch on **Date and time of a test business** in the features.
2. Open **Workspace**, **Business**, **Date and time of this test business**.
3. Pick a date and a time, or press **Next day** or **Start of next month**.
4. Read what will happen, then press **Set this date**. The days in between are run one after the other, each with its jobs.
5. If a day stops, repair the cause and press **Try the day again**.
6. Press **Back to real time** when you are done. Bills and bookings keep the date they have.

Everybody in the business sees the date at the top of each page. A business that ever had a chosen date stays a test business. The owner also goes back to real time from there. Invoices, orders, online payments and bookings say when they were really made, and the list of changes says who changed the date.

**See also:** [Draw rooms, desks and seats](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.move -->
### Move a business to another server

**Audience:** Owner

You let your business move to another DesKilo server from the settings of the business. The operators of the two servers do the rest.

1. Switch on **Businesses on other servers** in the features.
2. Open **Workspace**, **Business**, **Move to another server**.
3. Press **Enter the line of the new server**, paste the whole line and press **Check the server**. The app asks the server at that address who it is.
4. Read the name, the address and the country. Press **Agree** and confirm with your second factor.

**Good to know**

- A business with members is not moved yet.
- The page names what you connect again on the new server: payment account, electronic invoices, tills, boards and more. A line turns to **Connected again** by itself.
- Before the start it says how many invoices, reminders and recurring entries the first run makes.
- When a payment provider still reports a payment to the old server, it stands there under **Arrived late**. The new server books it by itself. You compare refunds and chargebacks by hand.
- **Partners on other servers** says for each business you are connected with whether the old server told it where you are now. **Not reached** means: tell them yourself.
- Keys do not move. On the new server choose **Make the invitation** beside each partner and send it over a contact they know. When both have agreed, open orders go on by themselves.
- Nothing moves when you agree. Until the old server lets the business go, you can agree to another place, and the business can go on where it is.
- After the last step nobody can write on the old server.
- The code opens the copy once. The app shows it on this page only and keeps it nowhere on your device.

On the new server the same page shows the owner **Who has come**: who confirmed with their code, who took their place without one, and who has not come yet.

**See also:** [Who does what](Setup-Guide#move-a-business-to-another-server)

<!-- anchor: user.workspace.moved -->
### When your business has moved

**Audience:** Everyone

A business can move to another DesKilo server. When you open it here afterwards, a page tells you first where it is now and since when. Nothing can be changed here any more; what you see is the state of that day.

1. Press **Show my code**. The page shows a code that is yours alone. Copy it, or write it down.
2. Press **Go there** and sign in on the new server, or press **Copy the address** and enter it by hand.
3. On the new server open **I was a member before** and type the code.
4. Press **Get my data** to download what is stored about you here.
5. Press **See the business as it was** to look at it. You can read, not change.

The owner also finds the way to **Move to another server** there.

When the owner agrees that the old records are deleted, the page names the day. Go to the new server before that day: afterwards your code does not work any more.

<!-- anchor: user.workspace.old-records -->
### Old records on this server

**Audience:** Owner

Your business has moved, and its old records are still on the old server. You decide whether they are deleted. Without your yes they stay.

1. On the old server open **What needs you** and press the line about the old records. It comes some days before the server asks you.
2. If the page offers a file, press **Save the file** or **I do not need it**. The file holds what only the old server knows: who read which record, and payments that came late.
3. Read what goes and what stays. The page names the server beside your business. Press **Yes, delete them** or **No, keep them**.
4. For a yes, type the name of the business and confirm with your second factor.

**Good to know**

- The operator of the server sets after how many days you are asked. At first it is 30.
- The old records are deleted seven days after your yes, during the night. Until then **Take my yes back** keeps them.
- After a no they stay, and you are asked again later.
- What is deleted cannot be brought back. The old server keeps the name of the business, where it is now and the day it moved. Partners there keep the orders they share with you.
- Once the deletion begins, the codes of the old server do not work any more. Before you say yes, look on the new server who has not come yet.

**See also:** [When your business has moved](#when-your-business-has-moved)

<!-- anchor: user.workspace.member-before -->
### I was a member before

**Audience:** Everyone

Your business came to this server from another one. With the code of the old server you take your place in it again, with your bookings and documents.

1. On the page on which you enter an invitation, press **I was a member before**.
2. Type the code. Spaces, hyphens, small and large letters do not matter.
3. Press **Confirm**, then **Open**.

If you still had to be admitted before the move, you go on waiting here. After ten wrong codes in an hour you have to wait an hour. A paused membership has no code: ask the owner.

**If the business gave you a code itself,** type it in the same place. It is good for seven days. With it you are a member again, but your stars, favourites and other personal things wait: type your code of the old server here as well, and they come too.

If a page says that the business has ended this membership and you think that is a mistake, ask the business.

<!-- anchor: user.workspace.settings.public-page -->
### Public workspace page

**Audience:** Owner

You want people outside your space to find it and see what it offers.

Choose **Facilities** and **Accessibility** only for facts you can confirm. Leaving a choice unchecked publishes no information about that fact; it does not mean the business is inaccessible. **Opening hours** follow the configured weekdays, working hours and timezone for a business with bookable places. Use **Edit availability** to change them. Until those hours are configured, the page says **Not published**. A business without bookable places can write a regular-hours note in its own timezone. These are regular hours, not a promise of live availability or a list of closures. Saving another field keeps these facts; clearing a choice removes it from the published list.

<p><img src="images/user-workspace-settings-public-page.en.jpg" width="280"></p>

**Steps**

1. Open [Public workspace page](app:/settings/public-page), or tap it in **Workspace**, under **Business**.
2. Switch on **Visible in the public directory**.
3. Choose the kind of host, and complete **Description**, **Public address**, **Public email**, **Public phone** and **Website**.
4. Tap **Save and preview the external view**.

**Good to know**

- Fields marked **From workspace information** follow the workspace's own details. **Use workspace information** puts them back after you changed them.
- **Reset all public data to workspace information** replaces every field that has a workspace counterpart.
- Administrators can choose for themselves whether they are shown as public administrators.
- The page of a test business is marked **Test** for every visitor. While the real side is published too, Discover lists only the real one; the page of the test side still opens by its address.

**See also:** [Discover and the public network](help:user.collaborate.discover)

<!-- anchor: user.roles.matrix -->
### The role matrix

**Audience:** Owner · Co-owner

You want to decide which permissions each role holds. **Roles** shows one card per role with a tick for every permission it holds.

[Interactive example](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=en-access) · Sam can teach a class without seeing the studio’s accounts. Compare the teaching role with Sam’s separate freelance workspace.

<p><img src="images/user-roles-matrix.en.jpg" width="280"></p>

**Steps**

1. Open [Roles](app:/roles).
2. On the card of a role, tick or untick a permission such as **Manage roles & permissions**, **Manage members**, **Edit workspace settings** or **Issue invoices & match payments**.

**Good to know**

- Everyone has exactly one base role: User, Administrator, Co-owner or Owner. Other roles add to it and never take anything away.
- The owner always holds every permission, so that card is locked. A co-owner may hold less.
- Anyone who may not manage roles sees the matrix read-only, with **Your role** highlighted.
- A permission is checked by the server in every place, so unticking it removes it everywhere at once.
- The **Roles** entry shows when the **Role management** feature is on.

**See also:** [Roles this space defines](help:user.roles.space) · [Co-owners](help:user.roles.co-owners)

<!-- anchor: user.roles.space -->
### Roles this space defines

**Audience:** Owner · Co-owner

You want roles that fit your space, such as a host or an accountant, on top of the basic ones.

<p><img src="images/user-roles-space.en.jpg" width="280"></p>

**Steps**

1. In [Roles](app:/roles), tap **The roles this space defines**, or open [Roles this space defines](app:/settings/roles-of-this-space). This screen appears when the **Roles this space defines** feature is on.
2. Tap **Add a role**.
3. Give the role a name, then choose **What it adds**.
4. Tap **Save the role**.
5. To give it to a member, open the member's page, find **Roles** and tap **Add a role**.

**Good to know**

- Each role adds permissions to what its holders can already do. None takes anything away, and the owner always keeps every permission.
- A role you no longer want can be put aside with **In use** switched off.
- The role's key never changes: the people who hold it point at it.
- Nobody can give a role to themselves. A role that manages roles can only be given by the owner.

**See also:** [The role matrix](help:user.roles.matrix)

<!-- anchor: user.roles.co-owners -->
### Co-owners

**Audience:** Owner

You want the space to survive if you ever step away.

**Steps**

1. Open [Members & plans](app:/members) and choose the member.
2. Under **Co-ownership**, choose an active co-owner or a successor.
3. To hand over now, choose **Promote to owner now**.

**Good to know**

- An active co-owner has the owner's permissions now. A successor, shown as **Successor**, waits and becomes owner when activated or when the owner leaves.
- If the last owner leaves, the best co-owner becomes owner automatically, active before successor.
- Co-owners are part of the **Co-owners** feature.

**See also:** [Co-ownership](help:user.members.co-ownership) · [The role matrix](help:user.roles.matrix)

<!-- anchor: user.kiosk.mode -->
### Kiosk mode: A wall tablet for check-in

**Audience:** Owner · Administrator

You want a tablet by the door where people check in with a badge.

**Steps**

1. Create an account for the tablet, join the workspace with it and, in [Members & plans](app:/members), use **Make kiosk device** on that member.
2. Make sure **Kiosk mode** is on in [Features](app:/features).
3. On the tablet, open the app. It asks **Start kiosk mode?**. Tap **Start kiosk mode**.
4. A member taps a seat, or **This level**, and presents a badge: a card, or a printed QR code.

**Good to know**

- Kiosk mode never starts by itself. **Not now — open the app normally** opens the app as usual, which is handy for setup.
- In kiosk mode the tablet only shows the plan. To leave it you restart the tablet. To make the account a normal member again, use **Kiosk device** under **Settings** on the device or **Revert kiosk to member** in **Members & plans**.
- The sheet that opens names the rule it follows. On a closed day the kiosk says **The workspace is closed today** up front.
- The badge is the confirmation: it identifies the member, carries out the action and the screen clears for the next person. A seat held by someone else shows who holds it and points you to the app.
- Nobody finds the choices of the person before. After a minute without a touch the open sheet asks **Are you still there?** and closes 15 seconds later (both times are yours to set, in the setup step [Kiosk and badges](app:/setup/step/kiosk)); **I need more time** keeps it open longer. It books from the time that is on the clock, however long it has been open, and after a badge that was not recognized everything chosen is still there.
- Where the business decides about whole spaces, a level booked at the tablet waits for that decision, as in the app. The tablet then says **Booked. The business still decides about it.**
- Badges come with their own features, **RFID / NFC badges** and QR badges, both under **Kiosk mode**.
- A wall tablet cannot be shown here: the kiosk only starts on a device marked as one.
- With **Classes and appointments** on, the tablet also checks people in to their session. A business with places keeps its plan and gets **Session check-in** in the corner; a studio without places shows the door check-in alone. The person presents their badge and is checked in to their place in the session open for check-in now. An unknown or withdrawn badge, a person with nothing open now, and a tablet that is no longer a kiosk device are each refused by name. If the answer does not arrive, presenting the badge again is safe: nobody is checked in twice.

**See also:** [NFC badge check-in](help:user.badges.nfc) · [Space QR codes (PDF)](help:user.workspace.export.space-qr)

<!-- anchor: user.badges.nfc -->
### NFC badge check-in

**Audience:** Owner · Administrator

You want members to check in by tapping a card, with no phone.

<p><img src="images/user-badges-nfc.en.jpg" width="280"></p>

**Steps**

1. Open [RFID / NFC badges](app:/nfc-config).
2. Switch on **Enable NFC badge check-in**.
3. Read the **This device** line: it says whether this device can read cards.
4. Give each member a card in [Members & plans](app:/members): open the member's badges, tap **Register card**, then hold the card to the back of the device.

**Good to know**

- You need an Android device with NFC. iPads have no NFC, and QR badges still work there.
- The badge manager also lets you issue a **New badge**, **Revoke** one, and **Save as PDF** for printing. A revoked badge can be deleted for good.
- **Signs me in** is off by default: a badge that checks you in does not log you in until the member chooses to.
- Each member can also make their own badge in their personal settings.
- Badge sign-in security: failed PIN attempts across all cards of the workspace share a ceiling, 50 by default during the badge lockout window (15 minutes by default). Workspace settings → Security lets an owner tighten the ceiling to 1–50. Reaching it pauses badge sign-in until attempts leave that window and sends the owners an alert in Events. Other workspaces keep working.
- When you manage a member’s badges, a notice asks for a PIN refresh if its recorded length is below the current minimum or its length is unknown because it was set before length tracking. Older PINs keep working until their owner changes them; the badge manager never reveals the PIN or its hash.

**See also:** [A wall tablet for check-in](help:user.kiosk.mode)


<!-- anchor: user.documents.add -->
### Add a document to the library

**Audience:** Owner · Administrator

You want to gather your statutes, guides, statements and minutes in one place for the members who need them. The library holds links, not files.

<p><img src="images/user-documents-add.en.jpg" width="280"></p>

**Steps**

1. Open [Documents](app:/documents) and tap the plus button.
2. Fill in **Title** and **Link (https://…)**.
3. Choose **Stored on**, **Category** and **Visible to**.
4. Tap **Save**.

**Good to know**

- The library needs the **Document library** feature, and the permission to manage it.
- Remove a document with its bin: it asks **Remove document?** first.
- Members who may open the library see the documents they are allowed to, grouped by category.

**See also:** [Document title](help:user.documents.title) · [Link](help:user.documents.url) · [Visible to](help:user.documents.role)

<!-- anchor: user.documents.title -->
### Document title

**Audience:** Owner · Administrator

You want members to recognise a document at a glance.

**Steps**

1. In the add-a-document form, type the **Title**.

**Good to know**

- A document needs a title and an https:// link, or **Save** is refused.
- Write it for the reader, as it is the line they see in the library.

**See also:** [Add a document to the library](help:user.documents.add)

<!-- anchor: user.documents.url -->
### Link

**Audience:** Owner · Administrator

You want the document to open where it already lives.

**Steps**

1. Paste the share link from your drive into **Link (https://…)**.

**Good to know**

- DesKilo stores the link, not the file. Access rights stay managed where the document is.
- The link must begin with https://.

**See also:** [Stored on](help:user.documents.provider)

<!-- anchor: user.documents.provider -->
### Stored on

**Audience:** Owner · Administrator

You want members to see where the document is kept.

**Steps**

1. Choose **Stored on**: Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud or **Link**.

**Good to know**

- It is a label with an icon. Nothing is fetched for you.

**See also:** [Link](help:user.documents.url)

<!-- anchor: user.documents.category -->
### Category

**Audience:** Owner · Administrator

You want the library to read like a tidy shelf.

**Steps**

1. Choose a **Category**: **Statutes & legal**, **Guides & manuals**, **Financial statements**, **Meeting minutes** or **Other documents**.

**Good to know**

- The library groups documents under these headings, and only shows a heading that has a document.

**See also:** [Visible to](help:user.documents.role)

<!-- anchor: user.documents.role -->
### Visible to

**Audience:** Owner · Administrator

You want some documents for everyone and some for the board only.

**Steps**

1. Choose **Visible to**: **Every member**, **Admins and owners** or **Owners only**.

**Good to know**

- The server enforces it. A member who may not see a document does not receive it at all.

**See also:** [Add a document to the library](help:user.documents.add)

<!-- anchor: user.workspace.export.space-xml -->
### Export the space (XML)

**Audience:** Owner · Administrator with the permission

You want a file with the floor plan and settings, to keep as a backup, to reuse or to move to another space.

<p><img src="images/user-workspace-settings-tools--tools.en.jpg" width="280"></p>

**Steps**

1. Open [Workspace](app:/workspace-settings?section=tools) and go to **Templates & data**.
2. Tap **Export workspace (XML)**.

**Good to know**

- It carries settings and the floor plan. It never holds members, bookings or money data, nor the invite code or payment credentials.
- With **Configuration in the space file** on, the file also carries tariffs, VAT rates, rules, roles, your own units, your activities, services and passes, and the rooms for classes. A teacher, a customer, a sold pass and a counter never travel, and a price keeps its currency: a space that counts in another one gives its own.
- The lists you set up travel as well: item groups and variants, expense categories, customer groups, payment terms, charges, guest passes and the prices of places. Item codes, recipes, reports and everything of the till stay, and so does a price agreed for one teacher.
- The file is saved on your device.

**See also:** [Import the space (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.space-import -->
### Import the space (XML)

**Audience:** Owner · Administrator with the permission

You want to apply an exported file to a space.

**Steps**

1. In [Workspace](app:/workspace-settings?section=tools), under **Templates & data**, tap **Import workspace (XML)**.
2. Choose the file and read the preview: levels, offices, desks, seats and configuration.
3. Tap **Replace and import**.

**Good to know**

- It replaces the current floor plan and overwrites the settings. This cannot be undone.
- What this space has under the same name stays as it is, and so does what was changed here. The preview names each row that stays out and why, and afterwards **Not applied** names them again, with **Set up** next to what you complete here. A template applied to a space answers in the same way, and lists the classes that still need a teacher under **Still to be done here**.
- Once a space has bookings, only the configuration is applied. The floor plan is kept, and the app says so.
- A file that is not readable, or not from DesKilo, is refused with a clear message.
- When the file carries a configuration and **Configuration in the space file** is off in this space, the app asks first: **Switch it on and apply** applies it, **Import without the configuration** imports the rest, and the preview then reads “Configuration: not applied.” Only somebody who may change the configuration is offered to switch it on.

**See also:** [Export the space (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library -->
### Workspace library

**Audience:** Owner · Co-owner · Administrator with the permission

You want to start from a configuration somebody has prepared, or keep your own under a name. The library shows both, and you can look into each one before you take anything.

**Steps**

1. Switch on **Workspace library** in [Features](app:/features).
2. Open [Workspace](app:/workspace-settings?section=tools), go to **Templates & data** and tap **Workspace library**.
3. Under **Start from the library** you find what comes with the app and what others offer you. Under **Your templates** you find what you saved.
4. Tap **See what is in it** on a card. You read what the configuration brings, and **All settings** lists every single one.

**Good to know**

- A card says how many floors, desks and seats come along, or **Without a floor plan**. Below that you read a description and who may see it.
- Looking changes nothing in your workspace.
- Whoever may open the settings of the workspace sees the library. Only an owner or an active co-owner saves, takes and shares.

**See also:** [Save this space as a template](help:user.workspace.export.library-save) · [Take a configuration from the library](help:user.workspace.export.library-take) · [Share a configuration](help:user.workspace.export.library-share)

<!-- anchor: user.workspace.export.library-save -->
### Save this space as a template

**Audience:** Owner · Co-owner

You want to keep the way your workspace is set up, for a second house or for somebody who starts.

**Steps**

1. In the [library](app:/library), tap **Save as template**.
2. Enter a **Template name**.
3. Under **What travels**, untick the parts that are to stay with you.
4. Read what stands under **Never published**, and the names that go with the plan.
5. Choose under **Who may see it**, then tap **Save**.

**Good to know**

- Your prices travel. A workspace that counts in another currency does not take them.
- Persons never travel, nor what they booked or bought, nor who teaches a class. Your address, tax and legal numbers, bank details, sites, document designs and links to your documents stay as well. **Invitation texts** travel only when you tick them.
- When a text names a person or holds an address, a number or an account, nothing is saved. The app says where it stands: take it out there, then save again.
- Saving again under the same name makes the next version, in place of the one before. Who may see it stays the same, unless you change it under **Who may see it**.

**See also:** [Share a configuration](help:user.workspace.export.library-share) · [Export the space (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library-take -->
### Take a configuration from the library

**Audience:** Owner · Co-owner

You want to use a prepared configuration without losing what you have. A preview shows every part first, and you decide.

**Steps**

1. In the [library](app:/library), tap **Preview changes** on the card.
2. Read the state of each part: **New**, **Changes what you have**, **Already the same** or **Needs attention**.
3. Tick what you want. What is new is ticked already. What would change something you have is not, and neither is a part you changed here: it says **Customized here**.
4. Tap the button that counts your changes. For prices and roles the app asks once more.

**Good to know**

- What you made yourself under the same name stays as it is, and the preview names it.
- When you renamed or removed something an earlier version brought, the preview names it under “Renamed or removed here”. Tick that part and it arrives again, beside what you have.
- A function you use is never switched off. What the configuration has on comes on.
- Above the button the app says what stays out: prices in another currency, and tax rates of another country. The things themselves arrive; choose their tax rate afterwards.
- What arrives without a price stays switched off until you set one. Afterwards **Not applied** names what stayed out, and **Still to be done here** what is left to do.
- When a newer version is there, the card says so and names the version you use. **See what is new** opens the same preview: nothing is updated by itself. A place that has another name in the new version arrives beside the old one.

**See also:** [Workspace library](help:user.workspace.export.library) · [Import the space (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.library-share -->
### Share a configuration

**Audience:** Owner · Co-owner

You want somebody else to work the way you do: a person, a business you are linked with, or all houses of your organisation.

**Steps**

1. In the [library](app:/library), open the menu of the configuration under **Your templates** and choose **People I invite**. The app shows what it carries and asks you to confirm.
2. Open the menu again and tap **Share…**.
3. Enter an **E-mail address** and tap **Invite**, tap a business under **Linked businesses**, or switch on “All houses of” with the name of your organisation.
4. To take it back, tap the cross beside the name, or switch the houses off.

**Good to know**

- With **Only me** nobody else reads it, even when names stand in the list. The sheet says so and offers to open it. With **Everyone (the library)** everyone who signs in here can read it.
- An invited person reads it after signing in with that address. In a linked business and in the houses, whoever configures them reads it. An owner or an active co-owner takes it there.
- When the link ends or a house leaves the organisation, the access ends at once. What was taken before stays.
- What others took is their own copy. When you save a new version, their library tells them, and they decide.

**See also:** [Save this space as a template](help:user.workspace.export.library-save) · [Organisation](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.export.config-pdf -->
### Export the configuration (PDF)

**Audience:** Owner · Administrator with the permission

You want a document of every parameter, to read, sign or give to an accountant.

<p><img src="images/user-workspace-export-reports.en.jpg" width="280"></p>

**Steps**

1. Open [Reports](app:/reports?section=documents) and choose **Workspace documents**.
2. Tap **Export configuration (PDF)**.

**Good to know**

- It is a complete snapshot of settings, members and the floor plan. It is a record, not a backup: only the XML can be imported back.

**See also:** [Export the space (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.workspace-report -->
### Workspace report

**Audience:** Owner · Administrator with the permission

You want the space as a document: its places, prices and rules.

**Steps**

1. Open [Reports](app:/reports?section=documents) and choose **Workspace documents**.
2. Tap **Workspace report**.

**Good to know**

- It is made by the report editor's workspace template, so its look follows the design you chose.

**See also:** [Export the configuration (PDF)](help:user.workspace.export.config-pdf)

<!-- anchor: user.workspace.export.space-qr -->
### Space QR codes (PDF)

**Audience:** Owner · Administrator with the permission

You want a QR card on every seat, desk, office and floor, so people book or check in by scanning it.

**Steps**

1. Open [Reports](app:/reports?section=documents) and choose **Workspace documents**.
2. Tap **Space QR codes (PDF)**.
3. Choose **Card size**, **QR code size** and the **Information on the card**, then tap **Save**.
4. Print, cut and stick each card on its place.

**Good to know**

- It needs the **Space QR codes** feature.
- Scanning a card opens the same sheet the kiosk shows.

**See also:** [A wall tablet for check-in](help:user.kiosk.mode)

<!-- anchor: user.workspace.export.excel -->
### Export the data (Excel)

**Audience:** Owner · Administrator with the permission

You want your figures in a spreadsheet for your own analysis.

**Steps**

1. Open [Reports](app:/reports?section=documents) and choose **Workspace documents**.
2. Tap **Export data (Excel)**.

**Good to know**

- It arrives as one ZIP: a workbook with a tab for bookings, payments, invoices, members and the floor plan, a manifest that counts the rows, and the space's stored files.
- The original of every e-invoice you received is in the folder **e-invoices-received** of the ZIP, unchanged, as XML or PDF. If one could not be read, the file **manifest.json** names it and says why.
- It needs the **Data export (Excel)** feature and the permission to export data. It is an export only: nothing reads it back.

**See also:** [Export the space (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.sites -->
### Sites

**Audience:** Owner · Administrator

You run more than one address, and want each level and member to belong to the right one.

**Steps**

1. Switch on **Sites** in [Features](app:/features).
2. Open [Sites](app:/settings/sites) and tap **Add a site**.
3. Fill in **Site name**, **Street and number**, **Postal code**, **City** and **Country**. The form starts with the address of your business: change it to the site's own. Only the name is required.
4. Save, then choose the levels that belong to it. **From when?** asks the day the level moves on; it starts with today.

**Good to know**

- **Sites** needs no places: a studio or a shop with a second address switches it on as well. Only a business with places has levels to choose.
- The default site carries the workspace's address. A member's home site is the address on their documents.
- A level stays at its site when two running leases would then cover the same place. First give the place a last day in one of the leases: see [The places a lease covers](help:user.money.purchases.lease.places).
- What was before that day stays with the old site: its costs and its bookings. **Earlier sites** under the level names each one with its days.
- A level moves today or on a day that is over, never into a closed period of the books. The refusal names the first open day.
- **Known since** means that the site before that day was not recorded. Costs of an earlier day are shown at the first site that is known.
- **Delete this site** sends its levels and members back to the default site.
- A site that is its own legal entity can carry its own registration and VAT number.
