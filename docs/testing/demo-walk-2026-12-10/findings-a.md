# Findings A: booking, calendar, classes, people, messages, the personas

Published web app 1.0.3+4, Demo workspace (Atelier du Marché, today 13 May 2026), English interface, headless Edge on Windows (device zone UTC+1), 1440x900 unless a finding says 390x844. 10 Dec 2026.

Personas: The owner = Ada Lindqvist, A member = Bruno Kessler (role User), An administrator = Chiara Rossi, plus a fourth, "The kiosk tablet" (F-11).


Evidence folder: `shots/a/`. Code pointers are on master in the repository.

---

### F-1 fix(events): a member validates his own whole-room request
- Filed: as #4881
- Kind: bug
- State: REPRODUCED (twice: 1440x900, then again after Reset at 390x844)
- Where: `/calendar?view=alerts` (and "Decisions (2)" on the phone), persona A member
- Steps: 1. Strip: switch to **A member**. The top bar reads "2 awaiting your decision". 2. Calendar › Alerts. The feed offers **Decline / Accept** on "Whole-space reservations · created · 13 May 04:00" and on "Ada Lindqvist proposes a deal for Bruno Kessler: 50% · €80.00 · −10% …". 3. Tap **Accept** on the whole-space row.
- Expected: the seed says this is Bruno's own request for the meeting room and that "expenses and whole rooms need one admin" (`lib/core/demo/seed/demo_decision_seed.dart:77-88` and `:133-146`, policy `space_reservation`: `requiredCount: 1, adminsMayValidate: true`). The domain rule says "No self-approval (#434)" (`lib/features/events/domain/workspace_event.dart:290-294`). A member with the role User has no decision to take here.
- Actual: the row moves down as "**Confirmed** · Whole-space reservations · created · 1. **Validated by Bruno Kessler** · 13 May 10:00"; the counter drops to 1. The administrator's feed then shows the same "Validated by Bruno Kessler".
- Evidence: `member-decisions.png`, `member-accept-own.png`, `phone-member-selfapprove.png`. Probable cause, not proven: rule (a) at `workspace_event.dart:275` (`!needsAdminDecider && subjectMemberId == me.id` returns true before the self-approval test) for an event seeded without a subject.
- Existing: NEW (related: #4825 "decisions name no subject" — the row never says it is Bruno's own request)
- Not judged: Accept/Decline for Bruno on the deal proposed *for* him may be the intended consent of the subject; the guide does not say.
- Done when: a member who is the author of a request is offered no decision on it, in the Demo store and on the server alike, and a test covers the whole-room request seen by its author.

### F-2 fix(demo): a message sent in a workspace conversation is dated 27 Aug 2026
- Filed: as #4838
- Kind: value
- State: REPRODUCED (owner in `demo-conv-bruno`, member in a new thread with Chiara) + code
- Where: `/conversation/:id`, any persona
- Steps: 1. As the owner: Me › Messages › "Bruno Kessler · In Atelier du Marché". 2. Type "See you Thursday." › Send. (Or as a member: Reserve › First floor › Boardroom › **Message Chiara Rossi** › send.)
- Expected: the message is dated today, 13 May 2026, about 10:00 (the Demo clock; the seeded messages above it read "Yesterday 08:00 / 09:00", "Today 08:00").
- Actual: a day separator "**Thu, 27 Aug 2026**" and the time **14:01** (second message 14:02).
- Evidence: `owner-thread-bruno-2.png`, `member-ws-thread-chiara.png`; `lib/core/demo/data/fake_conversations.dart:279` — `createdAt: DateTime.utc(2026, 8, 27, 12, sentMessages.length)`.
- Existing: NEW
- Done when: a message sent in the Demo carries the Demo clock's now.

### F-3 fix(demo): a conversation is not shared between the personas, and a sent one leaves the sender's list
- Filed: as #4839
- Kind: doc-mismatch / bug
- State: REPRODUCED (twice, before and after Reset)
- Where: Me › Messages (`/me?tab=messages`), `/account-messages/thread`, `/conversation/:id`
- Steps: 1. As a member: Me › Messages › New conversation › Atelier du Marché › Chiara Rossi › send "Hello Chiara…". The bubble shows one tick ("Delivered"). 2. Back; open Me › Messages again. 3. Switch to An administrator (Chiara) › Me › Messages. 4. After Reset, as the owner look at Me › Messages; then as a member.
- Expected: `docs/guide/setup/09-training.en.md` Week 0, member exercise: "The message appears in the conversation with a single tick (sent); a double tick appears when the other person opens it."
- Actual:
  - The single tick is there. The second half cannot be reached: Chiara's list holds "Market day lunch" and "Noémie Garnier · Inquiry", **not** Bruno's message (unread counter 1 = the inquiry).
  - The conversation Bruno just wrote in is **not in Bruno's own list** either (only "Market day lunch"; the same after a message sent from the plan with "Message Chiara Rossi").
  - The seeded thread Ada–Bruno ("Thank you! I will bring the coffee.") is listed for the owner ("Bruno Kessler · In Atelier du Marché · 1") and absent from Bruno's list. The seeded group "Studio team" (Ada, Bruno, Chiara) is in nobody's list; its two messages only show in the Alerts feed (labelled "To all admins", see #4825).
- Evidence: `member-msg-sent.png`, dumps of the session; seed `lib/core/demo/seed/demo_people_seed.dart:210-300`.
- Existing: NEW
- Done when: in the Demo a message written by one persona is in the list of both personas, opening it as the other turns the tick into a double tick, and the guide's sentence is true as written.

### F-4 doc-mismatch(training): the administrator's exercise "answer the printer paper expense" cannot be done as the administrator
- Filed: as #4850
- Kind: doc-mismatch
- State: REPRODUCED
- Where: `/attention`, `/calendar?view=alerts`, persona An administrator
- Steps: 1. Switch to An administrator. 2. What needs you: 8 rows, five of them "Decide:" — Service, New member, Booking deletion, Whole-space reservations, Extra half-days. No "Decide: Expense". 3. Calendar › Alerts: "Waiting for a decision · **Chiara Rossi submitted** an expense of €24.50 · 5× Printer paper" without buttons.
- Expected: Week 0, *As an administrator*: "Answer a pending expense request (for example the printer paper). → The request leaves your list and its status changes for the requester."
- Actual: the administrator persona **is** the requester (Chiara Rossi), so the request is not hers to answer. Only the owner has "Decide: Expense"; as the owner, Accept works: the row becomes "Confirmed · 1. Validated by Ada Lindqvist" and the administrator sees that status afterwards. The only other expense in the Demo (Bruno's desk lamp, €89.00) is already rejected.
- Evidence: admin and owner dumps of the session, `owner-accept-expense.png`.
- Existing: NEW
- Done when: either the Demo holds a pending expense of another member that the administrator can answer, or the exercise moves to the owner's table.

### F-5 fix(attention): accepting "New member" changes nothing for the person, and "Admit 1 person asking to join" opens the whole members list
- Filed: as #4840
- Kind: bug / ux
- State: REPRODUCED once (Accept by a click by position, state read on three pages); the row click is a single label click after `wait 1500`, position matched
- Where: `/calendar?view=alerts`, `/attention`, `/members`, persona An administrator
- Steps: 1. Alerts: **Accept** on "New member · submitted · 11 May 10:00". 2. Members. 3. What needs you › "Admit 1 person asking to join".
- Expected: the accepted person becomes a member (or the row says what else is needed); the "Admit" row opens the person to admit.
- Actual: the feed says "Confirmed · New member · submitted · 1. Validated by Chiara Rossi", but **Dov Meir stays "Pending"**, the chip stays "Pending 1", and "Admit 1 person asking to join" stays in What needs you. That row opens Members **unfiltered** (8 rows, no person opened, a Back arrow). The action that really admits is **Approve membership**, far down Dov's page under Manage › Membership (it works: Dov "Active", "Pending 0", the Admit row leaves, Roles "User 3 → 4 people", overview "Active memberships 6 → 7").
- Evidence: `admin-approve-dov.png`, dumps.
- Existing: NEW; same family as #4813 / #4825 (which decision does what)
- Done when: accepting the "New member" decision admits the person (or the decision is not offered beside the membership approval), and the Admit row opens the pending person with Approve / Reject in view.

### F-6 fix(attention): the deletion request names only a date — it removes S2, not P1 (correction to #4813), and it says "checked in" for a booking never checked in
- Filed: in #4813
- Kind: bug / value
- State: REPRODUCED
- Where: `/calendar?view=alerts`, Calendar › All bookings, owner and administrator
- Steps: A. Fresh Demo, as the owner: All bookings shows Bruno Kessler **P1** 12 May 08:00–18:00 and **S2** 12 May 09:00–17:00, both "Completed". Alerts: Accept "Bruno Kessler asks to delete the booking of 2026-05-12 (never used)". B. As a member: Reserve › Parking › P1 › Reserve (today, Full day), Details › Request cancellation › Send request. C. As the administrator: Accept it.
- Expected: the request says which booking; the label describes the booking truthfully.
- Actual:
  - A: after Accept, **S2 · 12 May is gone**, P1 · 12 May stays. So the deletion is applied (seed: `reservationId: 'demo-past'`); what #4813 saw ("P1 · Di 12 still there") is the other booking of that day. The request text gives only "2026-05-12", and no message says what was removed.
  - B: the member's own request reads "Bruno Kessler asks to delete the booking of 2026-05-13 **(checked in)**" — the booking was made a minute before, state "Reserved", never checked in. The confirmation dialog speaks of "Past or checked-in bookings".
  - C: the request of a member **does** reach the deciders (differs from #4814, where the owner's own request did not), and Accept removes P1 · 13 May.
  - Raw ISO dates in the sentence ("2026-05-12", "4 extra half-days for 2026-05") beside "13 May" everywhere else.
- Evidence: dumps; `member-cancel-request.png`.
- Existing: adds to #4813 (the cause of what was seen: two bookings on the day, the request names none) and to #4814 (a member's request arrives)
- Done when: the request names place and time ("S2 · Tue 12 May · 09:00–17:00"), says "not checked in" when that is so, and the decision confirms what was removed.

### F-7 fix(reserve): the third overlapping booking is refused with "one place at a time" although the limit is 2
- Filed: as #4841
- Kind: value
- State: REPRODUCED (twice) + code
- Where: `/reserve`, persona A member, tomorrow 14 May 10:00–14:00
- Steps: 1. Bruno already holds A3 14 May 13:00–18:00. 2. Book A2 10:00–14:00: accepted ("Reserved A2 …"). 3. Book A4 10:00–14:00.
- Expected: the card on the page says "You may hold 2 bookings at a time"; Bruno's member page says "Simultaneous reservations · Workspace default (2)". The refusal should say that the limit of 2 is reached.
- Actual: red message "**You already have a booking in that period — one place at a time.**" It is gone after about 2–3 s (headless — confirm), while the green success message stays for minutes (filed apart).
- Evidence: `member-third-a4-b.png`; `lib/features/reservations/presentation/booking_error_text.dart:80` (`DkCode.dkk19 → l.bookingOnePlace`, whatever the limit).
- Existing: NEW
- Done when: the refusal names the limit in force ("You may hold 2 bookings at the same time"), and stays long enough to be read.

### F-8 fix(calendar): past days offer "new booking" and answer "the seat may have just been taken"
- Filed: as #4842
- Kind: bug
- State: REPRODUCED once (cell by label after `wait 1000`, Reserve by a click by position) + screenshot
- Where: `/calendar` Week, persona The owner
- Steps: 1. Week 11–17 May. The cells of Mon 11 and Tue 12 read "A1: free on Tue 12 May, new booking". 2. Tap that cell: the booking panel opens ("A1 · Booking for: Ada Lindqvist · Tue, 12 May 2026 · 10:00–14:00 · 22 half-days left…") with **Reserve**. 3. Reserve.
- Expected: past cells are not bookable (Reserve's date picker disables 1–12 May), or the refusal says the day is over.
- Actual: red message "**Could not reserve — the seat may have just been taken.**"; the panel closes; nothing is booked.
- Evidence: `owner-past-book.png`.
- Existing: NEW (#4815 is about a past visit's times, not this)
- Done when: past cells are inert, or the message says that the period is over.

### F-9 value(members): the half-day allowance of one member has three different figures
- Filed: as #4843
- Kind: value
- State: READ (each figure seen once; the two that disagree were on screen within minutes of each other)
- Where: booking sheet (member), member page › Profile › Billing (administrator), Alerts
- Seen:
  - Member, booking sheet for 14 May 10:00–14:00: "**9** half-days left in your allowance this month"; after booking A2: "**8** half-days left" (also shown on the sheet of parking place P1, "Booked by the day").
  - Administrator, Bruno's page at that moment: "Carnets · **6 half-days left**" and "What they hold · Membership 50% · **6 half days left**" (also two spellings: "half-days" / "half days").
  - The administrator then accepts "Bruno Kessler requests **4 extra half-days** for 2026-05" (Confirmed): the member's sheet still says **8**.
  - The Plan tab of the member page shows Share 50%, Plan fee €100.80, "Joining date Not recorded", but neither the plan's name nor its allowance; "Confirmed credits **-€0.00**".
- Expected: one figure for "left this month" on both sides, and it moves when extra half-days are granted (or the sheet says that extras are billed apart).
- Existing: NEW (near #4796, which is about saving a membership without quota)
- Done when: the booking sheet, the member page and the granted extras agree on one number, with a test on the Demo's Bruno.

### F-10 ux(reserve): "View my membership" opens Settings on "Help & about"; the membership section is below the fold and shows no plan
- Filed: as #4844
- Kind: ux / doc-mismatch
- State: REPRODUCED (link clicked as a later command of a chain; section clicked again; two screenshots)
- Where: `/reserve` card "Get started in Atelier du Marché" → `/settings`, persona A member
- Steps: 1. With a booking on the chosen day the card reads "Your booking is reserved. **Your membership shows what else is included.**" › **View my membership**. 2. On `/settings` tap **My membership** in the left list.
- Expected: the membership: plan, share, allowance left, what is included.
- Actual: `/settings` opens with "Back to Me" and **Help & about** on top (version, the author's contact, licence, PayPal, Revolut, Sign out) whichever section is chosen; the chosen section is rendered under it, below the fold at 900 px. "My membership" holds: What you can do here, My badge, My PIN, Status "No status", Payment conditions, Document library — no plan, no allowance.
- Evidence: `member-settings-landing.png`, `member-membership.png`.
- Existing: NEW (#4795 2.F lists the framed account pages, not this)
- Done when: the button opens a view that states the plan and the allowance, and a chosen settings section is shown at the top.

### F-11 doc-mismatch(demo): four personas, not three; the order and the "View as" label differ from the guide
- Filed: in #4832
- Kind: doc-mismatch
- State: REPRODUCED (the strip cycled three full times)
- Where: the Demo strip, every page
- Seen: each tap moves **The owner → A member → An administrator → The kiosk tablet → The owner**. As the kiosk tablet the app opens `/kiosk-gate` ("Start kiosk mode?"), and `/kiosk` after **Start kiosk mode**. The strip shows "Demo · 13 May 2026", an eye icon and the persona's name; the words "View as" are not on it. A persona change always returns to `/reserve` on today (from Me › Messages too).
- Expected: `docs/guide/user/01-start.en.md` `user.start.demo`: "**The owner**, **A member** or **An administrator**. Each tap on the name moves to the next one." `docs/guide/user/09-advanced.en.md` `user.advanced.demo` and `docs/guide/setup/09-training.en.md` Week 0: "Use **View as** to move between **The owner**, **An administrator** and **A member**." Neither names the kiosk tablet; the two orders differ; training speaks of "the three exercises of each person".
- Existing: NEW
- Done when: the three guide sections name the same four personas in the order of the strip, and the control is called what the screen shows.

### F-12 doc-mismatch(discover): the neighbour's page has no "Plans and prices", the hosts do not answer, and the inquiry is listed as "demo-quai"
- Filed: as #4845
- Kind: doc-mismatch / value
- State: REPRODUCED for the page and the list; READ for "no answer" (waited about 60 s, then re-opened the list)
- Where: Me › Discover (`/me?tab=discover`), Le Quai Numérique, Me › Messages, persona A member
- Expected (`user.start.demo`, Good to know): "**Discover** in Me lists the demo space and two invented neighbours … Read a page and its **Plans and prices**, ask to join or **Write to the hosts**: the demo answers … As the owner or an administrator, **Messages** holds a stranger's visit request to answer."
- Actual:
  - Discover lists at least **six** places: Atelier du Marché, Le Quai Numérique, La Fabrique des Halles, then Limmat Cowork Zurich, Cabinet Garrigue, Lindner Beratung.
  - Le Quai Numérique's page has Overview, Facilities, Accessibility, Opening hours, Additional information, Contact options — **no "Plans and prices"** (prices only as a sentence in Additional information). The button is **Send a message**; "Write to the hosts" is the title of the dialog behind it. Under the address the page prints "**demo.invalid**".
  - **Ask to join** works: "Request sent. The business will review your profile." and the button becomes "Request pending".
  - After "Send to Le Quai Numérique" the thread shows the message with one tick; **no answer** arrived. In Me › Messages the row is titled "**demo-quai** · Your inquiry to" (an identifier, and the name after "to" is missing).
  - The stranger's request is there for the owner and the administrator (Noémie Garnier, "Inquiry to Atelier du Marché") — fine. But the "Message requests" card with Dov Meir ("I applied to join last week. Could I come by on Thursday … before you decide?") is shown to **the member** as well, who decides nothing; and Members lists Dov as Pending "since 01/04/2026", six weeks before.
  - Atelier du Marché's own card says "**Eight desks** and a meeting room"; the plan has six desks (A1–A4, S1, S2).
- Evidence: `discover-quai.png`, `discover-quai-2.png`, `discover-hosts-reply.png`.
- Existing: NEW
- Done when: the guide's sentence can be followed word for word (the section and the button exist under those names, an answer arrives), the inquiry row is titled with the place's name, and the listing's figures match the plan.

### F-13 fix(i18n): two date and time conventions inside the English interface
- Filed: in #4818
- Kind: value
- State: REPRODUCED (each seen on every visit)
- Where: across my area
- Seen (workspace pages use "13 May 2026" and "10:00–14:00"):
  - Me space: strip "Demo · **May 13, 2026**" (the same strip reads "13 May 2026" in the workspace); message rows "May 13, 2026"; bubbles "May 13, 2026 · **10:01 AM**"; Discover "Mon, Tue, Wed, Thu, Fri · **8:30 AM–7:00 PM**" two cards above "Open Monday to Friday, **8:30–19:00**" on the same page.
  - Booking confirmation: "Reserved A2: **Thu, May 14 10:00 AM–2:00 PM.**" on a page that says "Thu, 14 May 2026 · 10:00–14:00".
  - Reserve › From/To: a 12-hour dial with AM / PM; the date picker heads "Wed, May 13".
  - Timetable: "9:30 AM – 10:30 AM", Classes: "09:00–10:00".
  - A booking reference in a message: "Chiara Rossi · Boardroom · May 13 10:00 AM".
  - Members list "11/05/2026", member page "Thu 14 · 10:00"; raw ISO in request sentences ("the booking of 2026-05-12", see #4813); feed rows of last year without a year ("15 Oct 00:00" for a 2025 request).
- Existing: adds to #4818 (which has the timetable only): the Me space, the confirmation message, the pickers and the reference chip
- Done when: one rule for dates and one for times in a given language and workspace, on Me pages too.

### F-14 ux(nav): a conversation sits under "Classes"; a member sent away from a page gets no word
- Filed: in #4821
- Kind: ux
- State: REPRODUCED
- Where: `/conversation/:id` (owner and member); `/roles`, `/features`, `/money/sales`, `/members/managed`, `/workspace-settings`, `/money/purchases/approvals`, `/editor` as a member
- Seen:
  - A workspace conversation shows the breadcrumb "**Classes › Bruno Kessler**" and highlights **Classes** in the menu — as the owner coming from Me › Messages, and as a member coming from the plan ("Message Chiara Rossi") without having opened Classes.
  - A member who types one of the addresses above lands on `/calendar` with **no message**, no menu item highlighted, and no page title (only "as member"; after `/features` the title still read "My account", the page before). The member's own start page is Reserve, not Calendar.
- Evidence: `owner-thread-bruno-2.png`, `member-roles-redirect.png`.
- Existing: adds to #4821 (two more cases with their routes); the silent redirect is NEW
- Done when: a conversation has its own place in the breadcrumb, and a refused address says "You do not have access to this page" before or after it moves the person.

### F-15 fix(alerts): counters and labels that disagree in What needs you, Overview and Alerts
- Filed: in #4825
- Kind: value / ux
- State: REPRODUCED for the figures (fresh Demo and after actions); READ for the console error
- Seen:
  - Fresh Demo, owner: Overview "**8** requests wait on a decision in the space." above a list of **9** rows, of which **6** are "Decide:"; indicator "Waiting for a decision **8**"; top bar "**6** awaiting your decision" with badge **7**; menu "Calendar **6**". After my decisions: "**2** requests wait…" above 3 rows with 1 "Decide:", top bar 1.
  - Alerts tab: "Alerts, **5 new**" while the header beside it says "**0 new updates** · 5 awaiting your decision".
  - One's own message in the group "Studio team" is labelled "**To all admins**" in the feed (owner: "Perfect, I will set up the screen."; administrator: "The meeting room is booked on Friday afternoon…"). The member, who is no admin, sees the same two messages as "Message from Ada Lindqvist / Chiara Rossi". The seed has a three-person group, no admin broadcast (`demo_people_seed.dart:261-290`).
  - **Decline** is an icon beside Accept, acts at once, asks for no reason and offers no undo. Words: Accept → "Confirmed · Validated by …"; Decline → "Rejected · Declined by …".
  - "Ada Lindqvist proposes a deal for Bruno Kessler: 50% · €80.00 · −10% **for Bruno Kessler**" (name twice); it stays "1/2 validations" with nobody left to give the second among the admins (owner = proposer, administrator already validated).
  - Agenda (phone and desk): "Alert: Booking deletion · submitted 02:00 · Bruno Kessler" without state beside rows that say "awaiting confirmation"; requests made at 02:00, 04:00, 05:00 in a space open 08:00–18:00.
  - Console: `pageerror: Error` when Alerts opens for a persona (seen twice).
- Existing: adds to #4825 (no reason on Decline, the label "To all admins", the counters); the 8 / 9 / 6 / 7 figures are NEW
- Done when: each counter says what it counts and equals the rows under it, and a group message is labelled with its group.

### F-16 fix(members): another member's page speaks in the second person; small value gaps in Members and Roles
- Filed: as #4846
- Kind: value
- State: READ (seen once each, administrator at 1440)
- Seen:
  - Bruno's page › Invoices, read by the administrator: headings "**MY FINANCES**", "**Your account**", "Your credit can settle open invoices…".
  - Profile: "All bookings (**9**)" opens a list with the past ones too (15 and more); the first row "Next: Thu 14 · 10:00 · A2" has no chevron, the others have; "Profile" three times one under the other (tab, anchor, heading).
  - Members: Chiara Rossi (Administrator, counted in "Can sign in 6") has no e-mail; every other person has one.
  - Roles: "Accountant · **Nobody**" while Members shows Elise Fontaine (Paused) with the role Accountant.
- Checked and right: "8 shown", plan fee total €806.40 = 201.60×3 + 100.80×2; "With an open amount 3", "Pending 1", "Paused 1"; Bruno's open €124.80 = 100.80 + 24.00 and net position −€74.40 = 50.40 − 124.80.
- Existing: NEW (#4823 covers inviting and devices/companies in the list)
- Done when: a member's page read by somebody else says "their account", and the counts name whom they leave out.

### F-17 fix(classes): the class times of #4816 are not reproduced here — the same sessions read nine hours earlier; classes on Saturday and Sunday
- Filed: in #4816
- Kind: value
- State: READ (one device)
- Where: Classes (member and owner), Calendar › Agenda, Timetable
- Seen: Classes lists Yoga flow **09:00–10:00**, Barre **12:30–13:30**, Pilates **18:00–19:00** — #4816 saw 18:00, 21:30 and 03:00 for the same three: a constant 9 h. The Demo's time of day is fixed (messages are stamped 10:01 while the device clock said 18:54), so the difference comes from the device, not from when the Demo is opened. Sessions are listed on **Sat 16 and Sun 17 May** although the space publishes "Mon–Fri · 08:00–18:00" and the calendar greys the weekend. The timetable still has only Tuesday 9:30 and 11:00 and Thursday 18:30 "Yoga" (as #4816 says). Booking a class is one tap without a confirmation or a word on the pass used; "7 places left" is replaced by "You have a place".
- Existing: adds to #4816 (the 9-hour difference between two devices points at the device zone; weekend sessions)
- Done when: as #4816, plus a test that renders the Demo's sessions under two device zones.

### F-18 fix(calendar): two level groups named "First floor"; the Meeting room is on none of Reserve's levels
- Filed: as #4847
- Kind: value
- State: READ (the Annex level was not opened on the plan)
- Seen: Calendar › Week lists the groups Ground floor (A1–A4), First floor (S1, S2, Boardroom), Parking (P1–P3), Annex, 1st floor (Studio), and a second "**First floor**" (Meeting room). Reserve's level menu and the kiosk have four levels: Ground floor, First floor, Parking, Annex, 1st floor. Bruno's whole-room request and Chiara's booking of Fri 15 are for that Meeting room.
- Existing: NEW
- Done when: every group of the calendar has a distinct name (site + level) and each bookable room can be found from Reserve.

### F-19 reactive(phone): `/calendar?view=alerts` opens the Agenda at 390 px; the view switch is cut to "Ag…"
- Filed: as #4848
- Kind: reactive(phone)
- State: REPRODUCED once + screenshot
- Where: `/calendar`, `/calendar?view=alerts`, 390x844, persona A member
- Seen: with the address `…#/calendar?view=alerts` the phone shows the **Agenda** (the first segment is selected). The four-part switch shows "Ag…" for the selected part and three icons without text. Above the first row of content: the two-line Demo strip, the bar, a tip card and "Decisions (2)" — the list starts at y ≈ 440 of 844. Neither the workspace nor Me has a bottom bar at this width (a menu button instead) — noted, not judged.
- Fine at 390: the plan (four desks, 72x48 targets, level menu, zoom), the booking flow, Decisions, a conversation.
- Evidence: `phone-alerts.png`, `phone-calendar.png`, `phone-reserve.png`, `phone-conversation.png`.
- Existing: NEW
- Done when: the address opens the view it names at any width and the selected segment shows its whole word.

### F-20 a11y(reserve): the green "Reserved …" message never leaves; small points on the booking sheet
- Filed: as #4849
- Kind: a11y / ux
- State: REPRODUCED for the message (same message on four later pages); READ for the rest
- Seen:
  - "Reserved P1: Wed, May 13 8:00 AM–6:00 PM. · Details" stayed at the bottom of Reserve, then of Calendar, All bookings and Classes for several minutes, over the last table row, until the persona changed — and still after the booking had a cancellation request. The test turns the accessibility tree on, so this is what a screen-reader user gets; confirm with a mouse only.
  - The sheet of a place booked by the day has two buttons named **Reserve** (the choice "Reserve / Check in now" and the action).
  - List view: an unnamed button "–" beside "Add to favourites" on every row.
  - A booking made a minute ago for today can only be given up by "Request cancellation" to an admin (the dialog speaks of past or checked-in bookings); no change of time or place (as #4814 says for the owner).
  - The guide's "The place turns to *Reserved*" reads "your seat" / legend "Mine" on screen.
- Evidence: `member-stale-toast.png`, `member-book-p1.png`.
- Existing: NEW for the message; the rest adds to #4814
- Done when: the confirmation closes by itself (or with a visible close) also when assistive technology is on.

---

## Checked and fine
- Week 0, member: booking a place for tomorrow on the plan (A2, 14 May 10:00–14:00) — the place shows as mine on the plan, the booking is in Calendar › Week, All bookings and Agenda, and on the member's page read by the administrator ("Next: Thu 14 · 10:00 · A2"). A message to another member shows one tick.
- Week 0, administrator: members list and a member's page — plan (share, fee, estimated next invoice), status, account (invoices, payments) are there.
- Week 0, owner: `/roles` — Owner holds every permission; Administrator lacks 17 (roles, data rights, validation policies, tariffs, supplier bills, payouts, lease, billing customers, four stock rights, document design, workspace settings, integrations, configuration, deploy to production). The people counts follow a membership approval.
- **Reset the demo**: one tap, no question asked; afterwards A2 on 14 May is free again, Dov is Pending again, the counters are back to 6 / 7, the inquiry and the join request are gone.
- Owner accepts the expense: it leaves the list, the requester sees "Confirmed · Validated by Ada Lindqvist". Owner declines a deletion: the booking stays, the member sees "Rejected · Declined by Ada Lindqvist".
- Approve membership (member page): status, chips, What needs you, Roles counts and Overview all follow.
- A reserved room tapped on the plan: "Reserved by Chiara Rossi · until 11:00" and "Message Chiara Rossi".
- Reserve list view, the level menu (4 levels), parking by the day (08:00–18:00), the date picker (past days disabled, week starts on Monday).
- Calendar Week / Month, All bookings (sorted, states Completed / Reserved / Checked in), Agenda; the week greys Saturday and Sunday.
- A member's `/invoice-register` lists only his own documents. `/pending`, `/events`, `/messages`, `/plan` redirect to the page that replaced them.
- Ask to join a neighbour: request sent, button "Request pending".

## Not reached
- `/directory`, `/profiles`, `/members/managed` (only an earlier automatic visited owner dumps exist; not walked), `/discover-availability`, the map view of Discover.
- Calendar Day view, the four filters, "New booking", the Places / Classes switch of the owner; a repeating booking; check-in and check-out; a room booking with its price; the Annex level.
- Class waiting list, cancelling a class, "What I hold", the timetable's "Add a class".
- The administrator's and the owner's phone width; Me › Home, Calendar and Profile & account tabs.
- A La Fabrique des Halles page; answering the stranger's request as the owner (Accept / Ignore / Block).
- Typing a second message in a workspace thread failed in the test tool (the field did not take the keys; seen on a screenshot) — not an app finding.
