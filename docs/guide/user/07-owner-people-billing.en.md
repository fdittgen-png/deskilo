<!-- anchor: user.people.overview -->
## Members, plans and billing

This chapter is for owners and billing administrators. It follows the money from the person to the price list: who is in your space and on which plan, how each plan is priced, what else you sell, how members pay you, and the costs you pay yourself.

In this chapter:
- [Members & plans](help:user.members.list): the list, the member page and everything you can set for one person
- [Billing](help:user.money.billing.fee-bands): fee bands, subscription levels, day packages and the invoice schedule
- [Services and accessories](help:user.money.services.overview): the extras you sell
- [Payment instructions and online payments](help:user.money.payments.methods): how members pay you
- [Scheduled expenses](help:user.money.expenses.schedule): costs that come back on their own

<!-- anchor: user.members.list -->
### Members & plans

**Audience:** Administrator · Owner

You want to see who is in your space, on which plan, and open anyone to change their settings.

<p><img src="images/user-members-list.en.jpg" width="280"></p>

**Steps**

1. Open [Members & plans](app:/members) from the menu.
2. Read each row: the name, the plan share (or **No subscription**), the role, and a status when it is not the usual one: **Pending**, **Paused** or **Exited**.
3. Tap a row to open that person's [member page](help:user.members.page).

**Good to know**

- When people have a full plan that nobody chose, a line above the list says how many they are and what these plans cost a month. **See them** names them; **Take these plans away** ends the plans. Months already invoiced stay as they are.
- When charges or payments of a person without an account were never booked, a card above the list says how many, for whom and the amount. **Book them** books exactly that amount; **Drop them** books nothing. What one of your validation rules leaves to somebody else stays, and a message says whom it waits for. If something changed since you opened the page, nothing is booked and the card shows the new amount.
- A row also shows **max** and **at once** chips when you set a [reservation limit](help:user.members.reservation-limit) or more than one [simultaneous reservation](help:user.members.simultaneous).
- No e-mail address stands in the list; you find a person by their address and read it on their page. On a computer, **Columns** above the table adds the e-mail column, for you alone.
- A wall tablet signed in as a kiosk is marked **Device**, and a company you run as a managed profile **Company**. The **People**, **Devices** and **Companies** filters above the list show one kind at a time.
- Depending on the features switched on, the top bar (icon buttons with tooltips) offers **Notify all admins**, **Add a managed profile** and, for owners, **Invite a member** and **Billing**.
- Administrators reach this screen too; the controls that change money or roles stay with the owner.

**See also:** [Invite a member](help:user.members.invite) · [Billing](help:user.money.billing.fee-bands)

<!-- anchor: user.members.invite -->
### Invite a member

**Audience:** Owner

You want someone to join your space.

**Steps**

1. In [Members & plans](app:/members), tap **Invite a member**.
2. Share the workspace ID or its QR code, as described in [The workspace ID](help:user.workspace.code).
3. When the person asks to join, their row appears as **Pending**. Open it and choose **Approve membership** or **Reject membership**.

**Good to know**

- Rejecting lets you add a short comment.
- Until you decide, the person has no access to the space.

**See also:** [Pending and paused members](help:user.members.pending) · [Add a managed profile](help:user.members.managed)

<!-- anchor: user.members.managed -->
### Add a managed profile

**Audience:** Administrator · Owner

Someone has no account yet, but you want to book, invoice and manage for them. You create a profile, run it yourself, and hand it over when the person joins.

<p><img src="images/user-members-managed.en.jpg" width="280"></p>

**Steps**

1. In [Members & plans](app:/members), tap **Add a managed profile**.
2. Fill in the person's identity and save. The member page then carries a **Managed** chip. In a space that books places, **Plan** says what the person starts with: **No plan**, unless you choose a level with its price a month. If the person may be here already, the form says so: [Who is here already](help:user.members.already-here).
3. To correct the details later, open the member page and choose **Edit identity**.
4. When the person is ready, choose **Hand over to the person**. It creates a personal code bound to this profile.
5. Changed your mind before the code was used? Choose **Revoke handover**.

**Good to know**

- If your space asks for approval of plan changes, a plan you choose here waits for it too: the person has no plan until it is accepted.
- Whoever uses the code takes the profile over, with its reservations, invoices and subscription, once you approve the membership.
- Nobody can send a message to a managed member, because no one would read it.
- The feature must be switched on in [Features](help:user.features.switch).

**See also:** [The member page](help:user.members.page)

<!-- anchor: user.members.already-here -->
### Who is here already

**Audience:** Administrator · Owner

You add a person or a company your business may know already. The form says so before you save, so that nobody stands in your lists twice.

**Steps**

1. Fill in the form of a new billing customer, managed profile, client, practitioner or supplier. Each time you leave a field, DesKilo compares what you entered with the records of your business.
2. Read the line below the field. It says who is here already, and as what: “Sophie Martin is here already: customer since March 2026, 3 invoices”. **Probably the same** stands above it when the VAT number, the registration number or the e-mail address agrees; **Could be the same** when the phone number agrees, or the name and the postal code.
3. If it is the same, choose **Take this one**. You go on with the record that is here instead of making a second one. If the person is here in another role, you add the role that is missing to them.
4. If it is not, choose **It is somebody else**. The line disappears, and once you save, DesKilo remembers that the two are not the same.

**Good to know**

- Nothing is joined: neither button puts two records together. To join two records that exist already, see [Two records of one person](help:user.members.two-records).
- When only the name agrees, the line is small and asks nothing, because many people share a name. Take the record if it is the right one, or simply go on.
- The line never stops you: you can save without an answer.
- A company the person may work for, or a person who may be a contact of the company, is only named.
- The lines of [a file you bring](help:user.money.from-file) are compared in the same way, and each one says who is here already.

**See also:** [Billing customers](help:user.money.customers.billing) · [Add a managed profile](help:user.members.managed) · [Practitioners](help:user.sessions.practitioners)

<!-- anchor: user.members.page -->
### The member page

**Audience:** Administrator · Owner

You want everything about one person on a single page: who they are, what they booked, how to reach them, what they owe, and every setting you can change.

<p><img src="images/user-members-page--top.en.jpg" width="280"></p>

**Steps**

1. Tap a member in [Members & plans](app:/members).
2. Read the top of the page: **Right now** shows the next bookings, then come the contact details and the money position.
3. Use the buttons under the name for a quick action. Depending on features and your rights you will see some of **Messages**, **E-mail**, **Add a service** or **Send the financial agreement**.
4. Jump to **Manage** to change the person's settings, grouped as **Membership**, **Booking rules**, **Billing** and **Badges & access**.

**Good to know**

- Every setting row shows its current value, so you rarely need to open it to know the answer.
- Your own page is shorter: nobody can grant themselves rights.
- If the page is not switched on for your space, the same actions appear in a list when you tap the row.
- **Roles here** shows what the person is to your business and lets you add a role; see [Roles here](help:user.members.roles-here). When a member leaves, those who manage members are told which roles stay without them.
- **Here twice?** joins two records of the same person or company; see [Two records of one person](help:user.members.two-records).

**See also:** [The member's actions](help:user.members.actions) · [Roles and co-owners](help:user.roles.matrix)

<!-- anchor: user.members.roles-here -->
### Roles here

**Audience:** Administrator · Owner

One person can be several things to your business: a member, a customer, a teacher, an employee, a supplier. You want to see them together, add one without typing the name again, and end one without touching the others.

**Steps**

1. Open the [member page](help:user.members.page), or the record of a [billing customer](help:user.money.customers.billing), and find **Roles here**. Each role has a line, with its dates where they are known; tap a line with an arrow to open the record.
2. To give the person one more role, choose it under **Add a role**. The form you know opens, already filled in and linked to the person.
3. To end a role, go where it always ended. Before it ends, the task lists the roles that stay, and for a teacher how many classes are still ahead.
4. Tick a role in that list to end it today as well. The boxes start empty: what you do not tick stays as it is.

**Good to know**

- You see only the roles you have the right to read. **Add a role** offers only what is missing, switched on and yours to give.
- A role gives no access to the space and no right in the app.
- A teacher and an employee are members first: these two are offered on the page of an active member.
- If a role you ticked cannot be ended, it is named and you can try again. What already ended stays ended.
- When a member leaves, their teacher record stays, no longer linked to them.

**See also:** [End a membership](help:user.members.leaving) · [Employment and employees](help:user.members.employment)

<!-- anchor: user.members.two-records -->
### Two records of one person

**Audience:** Administrator · Owner

The same person or company stands in your lists twice, for instance as a member and as a billing customer. You want one record that shows everything, without changing any document.

**Steps**

1. Open one of the two: its [member page](help:user.members.page), or its record among the [billing customers](help:user.money.customers.billing). Under **Here twice?**, choose **Join with another record**.
2. Choose the second record. You can search members, former members and billing customers; those who share a word of the name come first.
3. Read **Where the two differ**. Name, company, address, country, VAT number, registration number, e-mail address, phone number and payment method are compared. What you have no right to read is named, but not shown.
4. Choose under **Which record stays?**. That record keeps its own details. The other one goes into it and keeps its details too: nothing in it is deleted. A VAT or registration number that the record that stays does not have is taken over from the other one. If the record that stays has a sign-in and no billing details, the number stays where it is: only that person fills in their profile. Separating takes it out again, unless it was changed since.
5. Read **What happens**, then choose **Join**. The record that stays opens, with a line for the one that was joined into it.

**What moves.** What lies ahead goes to the record that stays: coming classes, courses with classes ahead, passes with sessions left, running subscriptions, booked places, drafts of invoices, quotes and orders, and also contact persons, further addresses and item codes.

**What stays with its old record.** Issued invoices, payments, passes that are used up and past classes stay where they were written. You see them together with those of the record that stays, and its open amount counts both. An issued invoice is never rewritten: it keeps its number, its name and its address. A payment can settle an invoice of either record, but [Regroup invoices into one](help:user.invoicing.settlement) takes the invoices of one record at a time.

**When it is refused.** The page gives every reason. If it works the other way round, it says so.

- You chose the same record twice, or one that stands for no person or company: choose another. If one is already joined, choose the record it went into, or separate it first.
- Both have a sign-in of their own, one of the two teaches here, or one is employed here: the two stay apart.
- The record that goes has the sign-in or is a member: let that record stay. A membership can also be ended first.
- The record that goes holds a role with rights: take away the role first.
- One is your own record, has client records you may not read, or has details you do not see: ask somebody who may do it.
- The VAT numbers or the registration numbers differ: correct the wrong one on its record.
- One is a person and the other a company: if they are the same, enter the company on both records or on neither.
- Both are linked to a business in DesKilo: end one of the two links first.
- Both are booked in the same class, or a booked place does not fit with the bookings of the record that stays: cancel one of the two; a place can also be moved.
- Something of the record that goes is still open: an order, a quote that was sent or accepted, charges on no invoice, a request that waits for a decision, a payment under way or a room hired for a day ahead. Finish it first.
- Something must be kept unchanged by law: that hold has to end first.
- The app has no words for the reason: update it and look again.

**Separating again.** On the record that stays, choose **Separate again** in the line of the joining. The other one becomes a record of its own again, and what moved goes back to it. What you added to the record that stays since then remains there. If something that moved was used or changed, for instance a pass, the two stay joined and the page names it.

**Good to know**

- You need **Billing customers** switched on and the rights **Manage members** and **Manage billing customers**. Whoever only manages members sees the joinings, but cannot change them.
- No sign-in, role or access passes to the other record. If somebody had [access to the invoices](help:user.money.customers.access) of the record that goes, that access ends, and separating does not bring it back.
- The joined record is no longer offered in lists and searches. An old link to it says that it was joined, and **Go to that record** opens the one that stays.
- An e-mail about an old invoice, such as a reminder, goes to the e-mail address of the record that stays, if it has one.

**See also:** [Roles here](help:user.members.roles-here) · [Billing customers](help:user.money.customers.billing) · [End a membership](help:user.members.leaving)

<!-- anchor: user.members.actions -->
### The member's actions

**Audience:** Administrator · Owner

You want to know which setting lives where, and who may change it.

<p><img src="images/user-members-actions--membership.en.jpg" width="280"></p>

**Steps**

1. Open a [member page](help:user.members.page) and go to **Manage**.
2. In **Membership**, choose **Pause membership** or **Reactivate membership**, set [Co-ownership](help:user.members.co-ownership), choose **Make kiosk device**, or choose **End membership** (see [End a membership](help:user.members.leaving)).
3. In **Booking rules**, set the [Reservation limit](help:user.members.reservation-limit), the [Simultaneous reservations](help:user.members.simultaneous) and the [VAT treatment](help:user.members.vat-treatment); the **Whole-space bookings** switch appears when the feature is on.
4. In **Billing**, set the [Subscription](help:user.members.subscription), [When days run out](help:user.members.overage-policy) and [Price negotiation](help:user.members.negotiation).
5. In **Badges & access**, open **Badges** to issue or revoke the person's badges.

**Good to know**

- Whoever holds the right to manage members pauses a membership, takes it up again and changes the subscription. If your business has such a change confirmed, it waits until somebody has decided on it. What happens when the days run out and co-ownership belong to the owner. Administrators set the booking limits.
- An owner's membership is not paused: the owner hands the business over first. An owner's or a co-owner's account does not become a kiosk device.
- Who waits to be let in is let in by the join decision. Somebody who left and is taken back is let in by it too: where your business confirms who joins, they wait among the requests, and the one who asked does not decide alone. Once let in, they have what a new member has. If the request is declined, their record stays as it was.
- You can never change your own limits or co-ownership.
- Only active members offer most of these rows.

**See also:** [Booking rules](help:user.members.reservation-limit) · [Billing group](help:user.members.subscription)

<!-- anchor: user.members.pending -->
### Pending and paused members

**Audience:** Administrator · Owner

A newcomer waits for your decision, or a member takes a break, and you want the space to treat them accordingly.

<p><img src="images/user-members-pending--membership.en.jpg" width="280"></p>

**Steps**

1. Open the member whose row says **Pending**.
2. Under **Membership**, choose **Approve membership** to let the person in, or **Reject membership** to refuse.
3. To put an active member on hold, open their page and choose **Pause membership**.
4. To bring them back, choose **Reactivate membership**.

**Good to know**

- The decision on a new member can also be taken through the validation rules, as described in [Validation rules](help:user.validation.overview).
- Pausing is for owners and keeps all history.
- A member who left shows **Exited**, and cannot be paused.
- A pause and a share change count in whole months, from the first month whose first day is on or after their date; nothing is prorated. A month already invoiced keeps what its invoice says; a change counts from the first month not yet invoiced. A month paused on its first day owes no subscription fee and includes no half-days; a pause starting on the 15th leaves that month charged in full and frees the next. A member's **Plan** tab lists the scheduled changes with the months they charge and free, and the first statement a share change shows on. When you change a plan, choose **As soon as possible** or **From the first of a month**; a pause takes the day it starts and, if known, the day the member is **Active again on**. Before you apply, the task says what the change means in money and how many bookings fall in the freed months; a date that cannot be taken is refused with the earliest one.
- A pause is told to the member with its first day and the day the membership is active again, and stands in their own finances. A planned pause that is called off or cannot begin on its day is told as well. Changing the plan of one person shows their name, the present plan and the new one, each with its price.

**See also:** [Invite a member](help:user.members.invite)

<!-- anchor: user.members.leaving -->
### End a membership

**Audience:** Administrator · Owner

Somebody leaves your space. You end their membership and decide whether you go on invoicing them.

**Steps**

1. Open the [member page](help:user.members.page), go to **Manage** and choose **End membership**. You need the right to manage members.
2. Read what ends and what stays. The membership ends today: the person can no longer open the space, use a badge here or make a booking, and a change of plan or a pause that was planned is dropped. Issued invoices and open amounts stay as they are; bookings already made stay until somebody cancels them.
3. Under **Still a customer?**, choose **Yes, keep as a customer** to go on invoicing the person on the same record, or **No, not a customer any more**. Yes is proposed when an invoice is still open or an order is still running, and the reason stands below the question.
4. Choose **End membership**.

**Good to know**

- **The last month is still invoiced.** Whoever leaves is invoiced for the month of their last day: the plan they had on the first day of that month, for the whole month, and the use as booked. Somebody who leaves on the first of a month owes that month; somebody who was paused on the first owes the use alone. Later months are not invoiced. Once the month is over, the person stands in [Invoice the month](help:user.invoicing.month) until it is invoiced; if details are missing, the list says so.
- Before that, the task names the other roles the person keeps; see [Roles here](help:user.members.roles-here).
- The question is asked when **Billing customers** is switched on and you may manage both the members and the billing customers. Whoever is a customer already stays one, and the task says so. A customer has no access to the space and can book nothing.
- Where your space wants a validator to confirm it, the person stays a member until that is decided. The choice waits with the request; if the request is refused, it is dropped.
- You can decide later: on the page of the person who left, choose **Keep as a customer**, or **Bring back as a customer** when their record was archived. The membership stays ended. This is not offered once the person's data were erased.
- Nobody ends their own membership here, and an owner hands the space over first.

**See also:** [Billing customers](help:user.money.customers.billing) · [Pending and paused members](help:user.members.pending)

<!-- anchor: user.members.subscription -->
### A member's subscription

**Audience:** Owner

You want to set which share of the month's days a member is entitled to. The share picks the fee band, and the band sets the monthly price.

<p><img src="images/user-members-subscription.en.jpg" width="280"></p>

**Steps**

1. Open the member page, go to **Billing** and tap **Subscription**.
2. Pick **No subscription**, one of the levels you offer, or type a number in **Custom (1–100)**.
3. Tap a level to apply it, or **Save** for a custom value.

**Good to know**

- The levels offered are the ones you chose in [Subscription levels](help:user.money.billing.levels).
- As owner you can always type a custom value.
- **No subscription** is for visitors who buy carnets. It cannot be combined with pay-as-you-go: choose a block or a package first.

**See also:** [Fee bands](help:user.money.billing.fee-bands) · [When days run out](help:user.members.overage-policy)

<!-- anchor: user.members.overage-policy -->
### When days run out

**Audience:** Owner

You want to decide what happens when a member has used their whole monthly allowance.

<p><img src="images/user-members-overage-policy.en.jpg" width="280"></p>

**Steps**

1. Open the member page, go to **Billing** and tap **When days run out**.
2. Choose **Block further booking**, **Charge overage (pay-as-you-go)** or **Require buying a package**.

**Good to know**

- Pay-as-you-go is greyed out for a member without a subscription, because it would let them book for free.
- The overage price comes from the [fee band](help:user.money.billing.band-overage); the packages come from [Day packages](help:user.money.billing.packages).

**See also:** [A member's subscription](help:user.members.subscription)

<!-- anchor: user.members.reservation-limit -->
### Reservation limit

**Audience:** Administrator · Owner

You want to cap how many open reservations one member can hold in total.

<p><img src="images/user-members-reservation-limit.en.jpg" width="280"></p>

**Steps**

1. Open the member page, go to **Booking rules** and tap **Reservation limit**.
2. Tap **No limit**, a preset (1, 2, 3, 5 or 10), or type a number in **Custom (1–100)**.
3. Tap **Save** for a custom number.

**Good to know**

- It counts all open reservations, whenever they fall. It is a different thing from [simultaneous reservations](help:user.members.simultaneous), which counts overlaps.
- The list shows **max** and the number beside the member.
- You cannot set your own limit.

**See also:** [Booking limits](help:user.workspace.availability.limits)

<!-- anchor: user.members.simultaneous -->
### Simultaneous reservations

**Audience:** Administrator · Owner

You want to allow one member to hold bookings that overlap in time, for example two places at once.

<p><img src="images/user-members-simultaneous.en.jpg" width="280"></p>

**Steps**

1. Open the member page, go to **Booking rules** and tap **Simultaneous reservations**.
2. Pick **Workspace default**, or a number: 1, 2, 3 or 5.

**Good to know**

- **Workspace default** follows the number set in [Availability](help:user.workspace.availability.policies); one means one place at a time.
- It is not the same as the [reservation limit](help:user.members.reservation-limit), which counts all open bookings.
- You cannot set your own.

**See also:** [Booking policies](help:user.workspace.availability.policies)

<!-- anchor: user.members.vat-treatment -->
### VAT treatment

**Audience:** Administrator · Owner

You want to tell the app who this member is for VAT, so their invoices carry the right tax.

<p><img src="images/user-members-vat-treatment.en.jpg" width="280"></p>

**Steps**

1. Open the member page, go to **Booking rules** and tap **VAT treatment**.
2. Pick **Automatic**, **Domestic VAT**, **Reverse charge**, **Outside the EU** or **Exempt buyer**.
3. For **Exempt buyer**, type the **Exemption reason (printed on the invoice)**.
4. Tap **Save**.

**Good to know**

- **Automatic** applies the place of supply: a desk, an office or a room carries your VAT for every customer; only a general service (see [Place of supply of a service](#place-of-supply-of-a-service)) is reverse-charged for a business in another EU country, or outside the scope for a business outside the EU. A consumer pays your VAT wherever they live. The dialog shows what the chosen treatment does to each kind of line.
- **Reverse charge** is meant only for a member who buys services not connected with the premises: it applies to every line.
- The same group offers **Customer capacity** (**Business**, **Consumer** or **Not stated**), which decides which payment clauses an invoice prints. It needs the permission to issue invoices.
- **Reverse charge**, **Outside the EU** and **Exempt buyer** are recorded, but the invoices of such members cannot be issued in the app yet: they are issued outside the app with your accountant.
- The **VAT by counterparty** feature must be on for the VAT treatment row, which administrators and owners see; the rates are set in [VAT rates](help:user.money.vat.rates).

**See also:** [VAT regime](help:user.money.vat.regime)

<!-- anchor: user.members.negotiation -->
### Price negotiation

**Audience:** Billing administrator · Owner

You agreed a price with a member that differs from your tariff, and you want it recorded as a deal rather than typed over the tariff.

<p><img src="images/user-members-negotiation.en.jpg" width="280"></p>

**Steps**

1. Open the member page, go to **Billing** and tap **Price negotiation**.
2. Read the table: the first row is the **Monthly fee**, with what the member pays now and the new price beside it. **Add a service** brings a row for a service or a package, and **Add** one for **Overage per half-day** or **Discount on supplements**. Change only the prices that differ; **Occupation** stands above the table.
3. Add a **Note** if useful.
4. Tap **Propose for validation**.

**Good to know**

- A row equal to the tariff proposes nothing. What a deal holds today comes back as rows, with the tariff beside it. The new monthly fee stands above the button.
- The deal waits for validation before it applies, as described in [Validation rules](help:user.validation.overview).
- One deal holds for a whole month: the one confirmed last among those that had begun by the first of that month. A later deal takes over from its own first month, with its occupation; the months before keep theirs. The statement and the invoice of a month charge the same.
- While a proposed price waits, the member's prices say what was proposed, since when and **Waiting for:** with the names. **Withdraw** takes your own proposal back. If you are the owner and nobody else can decide, **Decide it yourself** settles it, and it is recorded.
- Once active, the member sees it on their money page, with **Who can see this**. People who may only view negotiations see it as **Read only**.

**See also:** [Fee bands](help:user.money.billing.fee-bands)

<!-- anchor: user.members.co-ownership -->
### Co-ownership

**Audience:** Owner

You want someone to share ownership with you, or to take over if you leave.

<p><img src="images/user-members-co-ownership.en.jpg" width="280"></p>

**Steps**

1. Open the member page, go to **Membership** and tap **Co-ownership**.
2. Choose **No co-ownership**, **Active co-owner**, or **Successor**.
3. To make a co-owner a full owner right away, choose **Promote to owner now**.

**Good to know**

- An active co-owner has owner permissions now, and takes over automatically if you leave.
- A successor becomes owner when promoted or when the owner leaves.
- The row shows **Co-owner** or **Successor** in the members list.
- It needs the **Co-owners** feature to be on, and you cannot change your own co-ownership.

**See also:** [The role matrix](help:user.roles.matrix)

<!-- anchor: user.money.billing.fee-bands -->
### Fee bands

**Audience:** Owner · Billing administrator

You want to price your plans: what a month costs for each share of the days, and what an extra half-day costs.

**Without places**, the page asks for one amount instead: **Monthly fee**, what a member pays each month. There are no shares and no subscription levels. **Day packages** and the price of an extra half-day are there only where places are booked. A business that already has several bands keeps its table.

<p><img src="images/user-money-billing-fee-bands--bands.en.jpg" width="280"></p>

**Steps**

1. Open [Billing](app:/billing) from the menu.
2. Under **Fee bands**, the table shows each band's range, monthly fee and overage. Tap a band to set its **To %**, **Monthly fee** and **Overage** beside the table, then tap **Apply**.
3. Tap **Add band** to split the last band. To remove a band, open it and tap **Remove band**.
4. If you charge VAT, choose the **VAT rate** the tariff is taxed at. It is saved with the page. A business that is not registered for VAT is asked for no rate anywhere.
5. Tap **Save** to store the bands.

**Good to know**

- Each row starts where the previous one ends, and the last one always ends at 100%. If the bands do not add up, the screen says "Bands must increase and end at 100%."
- Prices are gross: VAT is included, when your space charges it.
- Removing a band merges its range into the one before.

**See also:** [A member's subscription](help:user.members.subscription) · [Subscription levels](help:user.money.billing.levels)

<!-- anchor: user.money.billing.band-to -->
#### Up to %

The top of the band, from 1 to 100. The next band starts where this one ends, so a percentage always falls into exactly one band. The last band is fixed at 100.

<!-- anchor: user.money.billing.band-fee -->
#### Monthly fee

What a month in this band costs. When you charge VAT the row shows the VAT share included.

<!-- anchor: user.money.billing.band-overage -->
#### Overage

The price of one half-day beyond the allowance, for members whose policy is pay-as-you-go.

<!-- anchor: user.money.billing.levels -->
### Subscription levels

**Audience:** Owner · Billing administrator

You want to choose which percentages you offer when you give someone a plan.

<p><img src="images/user-money-billing-fee-bands--levels.en.jpg" width="280"></p>

**Steps**

1. In [Billing](app:/billing), find **Subscription levels**.
2. The table lists the suggested levels (25%, 50%, 75%, 100%) and your own. Tap a suggested level to offer it or not, then tap **Apply**.
3. To add your own, tap **Add level**, type a number in **Level (1–100)** and tap **Add level** again.
4. Tap **Save**.

**Good to know**

- A business without places, where everybody pays the same, has no levels: it sets one [Monthly fee](help:user.money.billing.fee-bands).
- The levels you pick are the ones offered in a member's [Subscription](help:user.members.subscription).
- To remove a level you added, open it and tap **Remove level**.

**See also:** [Fee bands](help:user.money.billing.fee-bands)

<!-- anchor: user.money.billing.level-value -->
#### Level value

One percentage from 1 to 100: the share of the month's days that the plan includes.

<!-- anchor: user.money.billing.custom-level -->
#### Allow a negotiated value

The switch **Allow negotiated custom value** is saved with the levels. As owner you can always type a custom percentage in a member's **Subscription**, whatever this switch says.

<!-- anchor: user.money.billing.packages -->
### Day packages

**Audience:** Owner · Billing administrator

You want to sell blocks of days to members who run out of their allowance.

<p><img src="images/user-money-billing-fee-bands--packages.en.jpg" width="280"></p>

**Steps**

1. In [Billing](app:/billing), find **Day packages**. The table shows each package's days, price and VAT rate, and a switch. Tap a package to correct it beside the table.
2. Switch a package off to stop selling it, or on to sell it again.
3. To create a package, follow [New package](help:user.money.billing.package-new).

**Good to know**

- **Day packages** is there only where places are booked.
- Members whose policy is **Require buying a package** buy these when their days run out.
- A package that has been sold keeps its price, days and rate. To change them, switch it off and add a new one.

**See also:** [When days run out](help:user.members.overage-policy)

<!-- anchor: user.money.billing.package-new -->
### New package

**Audience:** Owner · Billing administrator

You want to add a block of days to your price list.

<p><img src="images/user-money-billing-fee-bands--new.en.jpg" width="280"></p>

**Steps**

1. In [Billing](app:/billing), under **Day packages**, tap **Add package**. Type the name, the days and the price.
2. If you charge VAT, choose its **VAT rate**.
3. Tap **Add package** to add it.

**Good to know**

- The package is for sale as soon as it appears, switched on.
- Where the carnets feature is on, a **Carnets** table sits below. Tap a carnet to correct it, or add one in the same way.
- To sell a carnet, open the member's page and tap **Sell a carnet**. Choose it from the list, which shows its price with VAT and how long it is valid; the button names the amount before you tap it.

**See also:** [Day packages](help:user.money.billing.packages)

<!-- anchor: user.money.billing.package-name -->
#### Package name

What members see when they buy, and what the invoice line says.

<!-- anchor: user.money.billing.package-days -->
#### Package days

How many days the package grants, one or more.

<!-- anchor: user.money.billing.package-price -->
#### Package price

The price of the whole package, gross. The row shows the days, the price and, when VAT applies, the VAT included.

<!-- anchor: user.money.billing.schedule -->
### Invoice schedule

**Audience:** Owner · Billing administrator

You want to choose when the two automatic invoices go out: the subscription before the month, and the month's consumption after it.


**Steps**

1. Open [Workspace](app:/workspace-settings?section=payments) and the **Payments & billing** group.
2. Tap **Invoice schedule**.
3. Under **Subscription, in advance**, switch **Issue automatically** on or off and pick **Days before the month starts**. The line below tells you the resulting date.
4. Under **The month just finished**, switch **Issue automatically** on or off. Switch on **Also when there is nothing to pay** to send a document reading zero.
5. Tap **Save**.

**Good to know**

- Each half needs its feature switched on in [Features](help:user.features.switch): "Subscription invoices" and "End-of-month invoices".
- The subscription invoice can therefore name a month that has not started yet.
- The invoices come at night, by themselves. A night on which the run did not take place is made up while the month lasts. Nothing is issued for the months before it: invoice those yourself in [The Invoicing screen](help:user.invoicing.hub).
- Below the days you read when the last run was, how many invoices it issued and how many it could not. Tap that number, or **Show the reasons**, to see for whom and why. The day is the one your business had, also in a test business on a chosen date. The next run tries again.
- The same list names planned expenses that were not entered and runs that failed. You see planned expenses only when you may see the expenses.

**See also:** [Reminder rules](help:user.money.reminders.rules) · [Fee bands](help:user.money.billing.fee-bands)

<!-- anchor: user.money.services.overview -->
### A service

**Audience:** Owner · Billing administrator

You sell something that is not a seat: a locker, printing, coffee. You list it once and add it to a member's month in a tap.

<p><img src="images/user-money-services-overview.en.jpg" width="280"></p>

**Steps**

1. Open [Services](app:/services) from the menu.
2. Tap a service to edit it, or the plus button to create **New service**.
3. Fill in the [Name](help:user.money.services.name), the [Price](help:user.money.services.price) and, when you charge VAT, the **VAT rate**.
4. Tap **Save**.

**Good to know**

- A service is never deleted, only deactivated, because invoices refer to it.
- When somebody else changed the same field of a service while you had it open, nothing is overwritten: the form says under the field what is stored now and what you saw, and you take that value or keep yours.
- A service that comes from a stock shows how many are left, or **Out of stock**.
- To record one for a member, use **Add a service** on their page. Choose the service and the quantity; the button names the amount. The month is the current one; **Another month** lets you go back.
- When the month is billed already, the form says so before you save: “January is billed already. This goes onto the bill for February.” The entry keeps the day it was taken on, and that day stands on the bill.
- **Show on our public page**: the public page, its card in Discover and the search by service carry the first 12 public services, in the order of the services list (category, then name). The list says how many services are public and marks the ones the page does not show.
- **Terms for comparison**: once a service is public, say what its price is per, what it offers, for how many, who may take it and the fees on top. Visitors compare its price with another place's only when every one of these is stated, in the same currency; a term left at **Not stated** shows the service on its own, never ranked.

**See also:** [Accessories](help:user.money.accessories) · [The member page](help:user.members.page)

<!-- anchor: user.money.services.name -->
#### Service name

What the invoice line says. Rename it and only new documents change.

<!-- anchor: user.money.services.price -->
#### Service price

The price of one unit, gross: the member pays exactly this, and VAT is part of it. The **VAT rate** only decides how much of it is tax.

<!-- anchor: user.money.services.supply -->
#### Place of supply of a service

Where the VAT on this service is due. **Connected with the premises**, the default in a business that books places, keeps your VAT for every customer: a desk, an office, a room and whatever is used on the premises are taxed where the building stands. Choose **General service (not connected with the premises)** only for what is not tied to the building, such as mail handling or a virtual office: for a business in another EU country that line is then reverse-charged, and for a business outside the EU it is outside the scope; a consumer still pays your VAT. Each charge keeps the choice it was recorded with. A business that books no places starts a new service as a general service instead, a default you confirm: each choice in the list says how it is taxed. An existing service keeps its class when you switch place booking on or off. The field shows when you charge VAT and the **Place of supply per service** feature is on, or when your business books no places. It stands behind **More**, whose line says the present choice.

<!-- anchor: user.money.services.active -->
#### Active

When editing a service, the **Active** switch decides whether it can still be sold. Switch it off for something discontinued; the list greys it and writes **Inactive**.

<!-- anchor: user.money.services.session -->
#### Offered as a session

With the **Classes and appointments** feature on, **Offered as** says whether the service is **A class**, **An appointment** or **A course**, or **Not a session**. The kind of business sets which comes first: a **Studio** lists **A class** first, a **Practice** or a **Salon** **An appointment**. A session has a duration, and **Usual capacity** is between 1 and 1000. **Level**, **Kind of room** and **Given online** are optional. A way of offering this version does not know shows as **Offered in another way** and is kept as it is. A new service starts with that way; choose another in the list. **Level** and **Kind of room** are chosen from those in use, with **New level** and **New kind** at the end of the list; **Any room** asks for no kind. When no room in use has the kind, the service says so, in the list and in its form, with **Choose a room kind**: an appointment cannot be booked then, a class can still be planned without a room.

A class of the timetable costs what its service costs, VAT included: a session pass, a membership or a trial pays for the place. A new price applies to the classes still to come that nobody booked; a booked one keeps the price it was booked at. A class at 0 is free, and a session of a course has no price of its own. Whoever books reads this price beside the class, with its VAT rate, or that their pass covers it. The places still unpaid stand in **What needs you** for whoever manages the billing.

**Usual capacity** and **Kind of room** fill in new entries of the timetable; the times planned already keep what they were planned with. When you change one of the two, a sheet says how many times still to come keep the old places or room. If you may manage the services, one press brings them along, all or none: with other places alone nobody is told, with another room the people booked move along and are told. A time with more places taken than the class has now is named with its day and hour, and stays as it is.

With the **Classes on request** feature on, a class or a course also has a **Way to join**: **As the business sets it** (the setting Classes: way to join, **Book a place** unless you change it), **Book a place**, or **On request**. On request, a person sends a request and whoever books for anyone accepts or declines it; an accepted request books the place with the class's rules checked again, and a request holds no place while it waits. An appointment is always booked. The settings say when requests close before the start (24 hours unless you change it), how long a request's message may be, who decides (the practitioner too, for their own sessions, if you wish) and what accepting does when the class is full.

<!-- anchor: user.money.services.promotion -->
#### Promotion

With the **Promotional prices** feature on, a service or an item may carry a **Promotional price**, with a **First day** and a **Last day**, both optional: an empty one is no limit on that side. While your business's own date is within them, the till charges the promotional price, a quote or an invoice line picked from the catalogue takes it, and a price tag shows it with the regular price above it, struck through. A discount at the till is taken off the promotional price. The promotional price is above zero and below the regular price, and the last day is on or after the first; a regular price lowered below it is refused. A receipt or an invoice keeps the price it charged: a correction refunds that price, the promotion over or not. Empty the promotional price to end a promotion.

<!-- anchor: user.money.accessories -->
### Accessories

**Audience:** Administrator · Owner

You rent equipment with a place, such as a monitor or a chair, and charge a supplement for each half-day.

<p><img src="images/user-money-accessories-edit.en.jpg" width="280"></p>

**Steps**

1. Open [Accessories](app:/accessories) from the menu.
2. Tap an accessory, or the plus button for **New accessory**.
3. Fill in **Name** and **Supplement per half-day**; choose the **VAT rate** if your space charges VAT.
4. Switch **Active** off to stop offering it, then tap **Save**.

**Good to know**

- The list shows each supplement as an amount "per half-day", or **No supplement**.
- The supplement is charged for each half-day the place is used: a whole day costs it twice.
- Like services, accessories are deactivated, never deleted.
- The feature must be on in [Features](help:user.features.switch).

**See also:** [A service](help:user.money.services.overview)

<!-- anchor: user.money.payments.methods -->
### Payment methods and instructions

**Audience:** Owner · Billing administrator

You want members to know how to pay you by transfer or wallet, without you sending the details each time.

<p><img src="images/user-money-payments-methods.en.jpg" width="280"></p>

**Steps**

1. Open [Payment instructions](app:/payment-methods) from the menu.
2. Fill what applies: **IBAN**, **Bank name**, **Account number**, the bank code, **BIC / SWIFT**.
3. Add the wallets you accept: **PayPal.me link or handle**, **Wero phone number**, **Lydia phone number or username**, **Wisetag or Wise payment link**.
4. Add a **Payment reference hint** if members should quote something.
5. Tap **Save**.

**Good to know**

- Members see these details on an unpaid statement. Leave everything empty to show nothing.
- The bank code field is named after your country: sort code, routing number, or bank code.
- This is manual payment. To let members pay by card inside the app, see [The payment provider](help:user.money.payments.provider).

**See also:** [Provider credentials](help:user.money.payments.credentials)

<!-- anchor: user.money.payments.provider -->
### The payment provider

**Audience:** Owner

You want members to pay an outstanding bill online, into your own provider account.

<p><img src="images/user-money-payments-provider.en.jpg" width="280"></p>

**Steps**

1. Switch on the online payments feature in [Features](help:user.features.switch).
2. Open [Online payments](app:/payment-config) from the menu.
3. Find the provider you use: **PayPal**, **Credit card (Stripe)**, **Mollie — iDEAL, Bancontact…** or **Wero (via Mollie)**.
4. Fill its keys, as described in [Provider credentials](help:user.money.payments.credentials), and tap **Save**.
5. Check that the card says **Configured**.

**Good to know**

- Each provider is a separate card with a status chip, **Configured** or **Not configured**.
- Wero is paid through Mollie: enter the same Mollie API key and return URL on the Wero card as on the Mollie card.
- Providers charge their own fees. The manual transfer route stays free.
- **Remove** clears a provider.

**See also:** [Payment methods](help:user.money.payments.methods)

<!-- anchor: user.money.payments.credentials -->
#### Provider credentials

The keys come from the provider's own dashboard: **Client ID**, **Secret**, **Environment**, **Webhook ID** and **Return URL** for PayPal; **Secret key**, **Webhook signing secret** and **Return URL** for Stripe; **API key** and **Return URL** for Mollie and Wero. Keep test and live keys apart: all keys you enter must belong to the same mode.

A real workspace takes payments with live keys only: with test keys, a member's online payment is refused. For Stripe, the webhook endpoint also listens to **charge.dispute.created** and **charge.refunded**: a payment the provider reverses (a refund or a dispute) is then marked reversed, and you correct the member's balance. Choose **refund.created**, **refund.updated**, **refund.failed**, **charge.dispute.updated**, **charge.dispute.closed**, **charge.dispute.funds_withdrawn** and **charge.dispute.funds_reinstated** as well: each refund and each dispute is then kept with its own amount, and a payment stands again when its refund failed or its dispute was won. An endpoint that sends only the first two goes on working. The overview says how many of them nobody has explained yet: see [Refunds, disputes and fees](help:user.money.payments.reported).

An installation that only rehearses payments can set `DESKILO_ALLOW_TEST_PAYMENTS=true` in the environment of its functions, so that orders open under test keys and test-mode events are processed; it must never be set on an installation that takes real payments.

Secrets are stored on the server and never shown again. A saved one reads **Set — leave blank to keep**; type a new value to replace it.

<!-- anchor: user.money.payments.reported -->
### Refunds, disputes and fees

**Audience:** Billing administrator · Owner

A payment provider reported something about an online payment afterwards. You want to see how much of the payment is still there.

<p><img src="images/user-money-payments-reported.en.jpg" width="280"></p>

**Steps**

1. Open [Payments received](app:/money/payments). **Say what these were** lists what nobody has explained yet.
2. Tap **All refunds, disputes and fees** to see every payment the provider reported on, and tap one.
3. Read what was paid, each report with its day and its amount, and what is left.
4. Tap **Say what it was**, as described in [Say what a refund or a dispute was](help:user.money.payments.say-what).

**Good to know**

- A **Refund** is money the provider gave back to the customer. A **Dispute at the bank** means the customer asked the bank for the money back: until the bank decides, the amount counts as gone.
- A refund that failed or a dispute that was won changes nothing: the payment stands.
- **A fee of the payment provider** is your cost. It does not lessen what the customer paid.
- If the provider did not report an amount, the page says that what is left is not known.

**See also:** [Say what a refund or a dispute was](help:user.money.payments.say-what) · [The payment provider](help:user.money.payments.provider)

<!-- anchor: user.money.payments.say-what -->
### Say what a refund or a dispute was

**Audience:** Billing administrator · Owner

You want the next person who opens the payment to know why the money went back.

<p><img src="images/user-money-payments-say-what.en.jpg" width="280"></p>

**Steps**

1. On the page of the payment, tap **Say what it was**.
2. Choose **A credit note**, **A refund recorded here**, **A fee of the payment provider** or **Something else, in your own words**.
3. Answer **Does the customer owe this money again?** For a fee, this is not asked.
4. Tap **Save**.

**Good to know**

- **Yes, the customer owes it again** does nothing by itself: no booking, no invoice, no message. To ask for the money again, tap **Write a new invoice** on the page of the payment; a text for the line stands ready beside it.
- You can tap **Change the answer** at any time. Earlier answers stay readable.
- If the money comes back and is taken again later, you are asked again. If you lose a dispute that you have already explained, your answer stays: check then whether it is still right.
- Customers see the refunds and disputes of their own payments and what is left, never your answer.

**See also:** [Refunds, disputes and fees](help:user.money.payments.reported)

<!-- anchor: user.money.expenses.schedule -->
### Scheduled expenses

**Audience:** Member · Administrator · Owner

You pay for something that comes back, such as internet or electricity. You describe it once and the app presents each due date to you.

<p><img src="images/user-money-expenses-schedule.en.jpg" width="280"></p>

**Steps**

1. Open [Money](app:/money) and the **Payments** face.
2. Tap **Scheduled expenses**. Existing schedules show their amount, rule, state and next date.
3. Tap **Schedule a recurring expense** and fill in the form, as described in [What](help:user.money.expenses.what) and the fields after it.
4. Tap **Schedule it**.

**Good to know**

- A new schedule is **Awaiting validation** until the validators confirm it, then **Active**. It can also end **Rejected** or **Ended**.
- Each due date is then presented to you before it counts: confirm it at the validated amount, or at another amount with an explanation, which is validated again.
- Tap **End this schedule** to stop one. Finished ones are listed under **Ended and rejected**.
- If you may capture supplier bills, the form asks **Who pays**. **I advance it and am paid back** is the schedule described here. **The business pays the supplier** makes a contract of the business instead, which nobody validates and whose bills are approved: see [Recurring costs](help:user.money.purchases.recurring).
- The feature must be on in [Features](help:user.features.switch).

**See also:** [Validation rules](help:user.validation.overview)

<!-- anchor: user.money.expenses.what -->
#### What

<p><img src="images/user-money-expenses-what.en.jpg" width="280"></p>

The name each occurrence carries, for example Internet. Write it as you want to read it later. **Amount** is what one occurrence costs, and **Description** is optional text for whoever validates.

<!-- anchor: user.money.expenses.amount -->
#### Amount

What one occurrence costs, in your workspace currency. A different amount at confirmation needs an explanation and is validated again.

<!-- anchor: user.money.expenses.description -->
#### Description

Optional text for the validators, such as a contract number or a supplier reference.

<!-- anchor: user.money.expenses.starts-on -->
#### First occurrence

The date the first one falls due. Every later date counts from here.

<!-- anchor: user.money.expenses.every -->
#### Every

The interval, a number and a unit: days, weeks, months or years. Every 1 month reads "monthly".

<!-- anchor: user.money.expenses.times -->
#### Number of times

The field **Repetitions (empty = until the end date)**: how many occurrences to raise.

<!-- anchor: user.money.expenses.ends-on -->
#### Until

**Until (optional)** is the date after which nothing more is raised. With both a number and a date, the series stops at whichever comes first. With neither, it runs until you end it.
