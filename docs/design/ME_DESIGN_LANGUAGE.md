# The Me design language

Status: adopted 2026-12-11 by the owner for the Me redesign (#4921) and rewritten 2026-12-25 (#5540) from the calendar of Me, which the owner named as the look and feel of the whole space: **modern, intuitive, efficient, beautiful, and the same on every page**. It supersedes the Me rows of #4795 §1.6. It does not supersede #3545's product truths, which are restated in §2.
Scope: every page a person reads in Me: `lib/features/me/presentation/**`, the personal shell, the routes under `/me`, and what other features hand in there (messages, Discover, finances, reservations, classes, visits, the account). A page belongs to this language because it is *shown in Me*, not because of the folder its code lives in.
Pictures: [`docs/design/me/`](me/) shows each page as it is built, on the desktop (1440) and on the phone (390).

**How to use it.** Building a page of Me: take the frame of §4, fill it with the parts of §6, and compare it with the calendar. If the page needs something the kit does not have, the kit grows first and every page gets it. A page never draws a head, a filter, an entry, a banner or an empty answer of its own.

---

## 1. Why Me has a language of its own

DesKilo says of itself: *"Independent businesses. Connected people."* The workspaces are the first half of that sentence. A business needs dense records, tables, totals and a single worded action per page, and #4795 gives it exactly that: a calm, hairline, desk-like look.

Me is the second half. It belongs to **one person** across every business they are connected to, and it is often the first screen a new person sees. Its questions are human ones: *what is next for me? what needs me? where do I belong? who sees me?*

The philosophy decides how Me looks:

| DesKilo's promise (README, wiki) | What it means on a page of Me |
|---|---|
| *Each person has one calendar, and each business controls access to its own records.* | Everything of a person stands on **one** page in the order of time, and the edge of every entry says which business it comes from. |
| *Me gathers what each business lets that person see and never merges two businesses' records, rights or amounts.* | Businesses share a list, never a line: an entry has one colour, one business, one currency. Narrowing to a business leaves only its entries. |
| *Businesses stay separate. People are connected.* | A colour stands for a business, a face for a person. The two are never exchanged. |
| *Me has no feature switches. Each person hides what they do not use.* | The page is the person's. It never explains what a business has switched off. |
| *Who sees me: one audience per part.* | Where something of the person can be seen by others, the page says by whom, beside it. |

Both languages share a floor: the same platform, ARB strings in five languages, accessibility rules, state semantics and window classes. Above that floor they differ on purpose. Section 9 lists every difference and the reason for it.

## 2. Product truths (kept from #3545 and ME_SPACE.md)

1. **Me is neutral to the business kind.** It speaks of a *place* and a *business*, never of a desk, a seat or a class as a category, and never of a "space" or a "workspace". The words of an item come composed by its business.
2. **Money is per currency, each amount with its business, never summed** across currencies.
3. **A failed source is said beside the results that did load.** Me never shows a blank screen, and a failed read never looks empty. Each source has its own state: loading, empty, stale (the last good data, kept only where allowed and marked as stale), offline, denied, retry. A missing answer is never shown as zero.
4. **One obvious next step per page.**
5. **Private by default, and visibly so.** Wherever the person's own data is shown to others, Me says who can see it. On a phone, amounts and previews wait until they are asked for.
6. **Me has no feature switches.** Each person hides the functions they do not use (#4758).

## 3. The words, and the principles that follow from them

The owner set Me's character on 11 December in five words: **modern, smooth, young, fun, intuitive**. On 24 December the calendar became the measure, with **modern, intuitive, efficient, beautiful** and *homogeneous*. The two lists agree; the calendar shows how they are meant. When two choices both fit the rules, the one that looks and works more like the calendar wins.

| Word | What it means in Me | What it rules out |
|---|---|---|
| **Homogeneous** | Every page has the same head, the same lines under it, the same entries, the same panel. Who knows the calendar knows Messages. | A page with its own tools, its own filters, its own cards. |
| **Modern** | White, rounded surfaces on a soft tinted canvas; generous room; one strong type size for the page's name and quiet type for the rest. | Hairline tables, grey toolbars, dense forms on a first screen. |
| **Intuitive** | One obvious next step per page; touch the thing itself; every gesture also has a button and a key; the same act in the same place. | Hidden gestures without an equivalent, modes, a settings page as the way to do a task. |
| **Efficient** | A page answers its question before the first tap. The next act is one tap away, the rest two. Nothing reloads in front of the person. | Two doors to one thing, a page that only leads to another page, a question that could have been an Undo. |
| **Beautiful** | Colour comes from the person's businesses, not from decoration: a day looks like the person's life. The rest is white, ink and one accent. | Pictures without a message, a second accent, frames around frames. |
| **Smooth, young, fun** | What opens glides in from where it was asked for; a friendly voice in short words ("Hey Ada", "Nothing needs you"); faces instead of names alone. | Anything that moves while the person reads; jokes in an error; formal sentences. |

| # | Principle | What it means on screen |
|---|---|---|
| P1 | **The person first, businesses as sources** | The person's avatar heads the dock and the phone's header. Content is ordered by *time* and by *need*, never by business module. A business is a colour with its name. |
| P2 | **Touch the thing itself** | A tap on an entry opens what it is about. Dragging moves a meeting or a place. Every gesture has a keyboard and a menu equivalent. |
| P3 | **Smooth and alive, never busy** | Motion explains where things come from and go to. Nothing loops, and reduced motion removes it all without loss. |
| P4 | **Quick to work** | The next act stands on the entry; what is rarer stands in the panel; what is rarest behind ⋮. ⌘K / Ctrl K reaches any place, person, date or act. |
| P5 | **Quiet until it matters** | One filled button per page. Red only for *overdue* and for what went wrong, never for *to pay*. Everything that needs no answer is said quietly. |
| P6 | **Depth shows focus** | The canvas is flat. White lies on it where something is being worked on: the open conversation, the sums of what is ticked, the panel at the side. |
| P7 | **Honest and calm with money** | Tabular figures, one sum per currency, a sign and a word beside every colour. One eye hides the amounts of a page at once; opening a single document shows that document. A currency whose source did not answer says so, which is different from *nothing due*. |
| P8 | **A friendly voice** | Me speaks to the person directly, in short sentences, in five languages. A refusal says what happened, why, and what can be done. |

## 4. Layout: dock, page, panel

```
desk ≥ 1200                                    840–1199                 < 840 (phone, small tablet)
┌──────┬──────────────────────────┐            ┌────┬──────────────┐    ┌──────────────┐
│ dock │ page (at most 1120)      │            │rail│ page         │    │ page         │
│ 232  │                 ┌──────┐ │            │ 88 │      ┌─────┐ │    │              │
│      │                 │panel │ │            │    │      │panel│ │    ├──────────────┤
│      │                 │ 380  │ │            │    │      │ 380 │ │    │ sheet        │
│      │                 └──────┘ │            │    │      └─────┘ │    │  (from below)│
└──────┴──────────────────────────┘            └────┴──────────────┘    └── bar of 5 ──┘
```

### The page: the calendar's grammar

Every page is a `MePage`, and every page is read in the same order:

```
Calendar                                    ⌕ Search   [ + New ]  ⋮     1  its name, and its tools
( Day )( Week )( Month )( Agenda )                 ‹  May 11 – 17  ›     2  its views, and what holds
( All businesses )( ● Atelier )( ● Kontorhaus )( ● Studio )              3  the businesses, in their colours
! Studio Lotus could not be read.                          Try again     4  what a person has to know first
Today                                                                    5  the things, under days or kinds
09:00  ▌ Desk P2                                        ( Check in )
18:00  ▌ Atelier du Marché · Seat
```

1. **The head**: the page's name, what is said quietly under it, the search, the tools, ⋮. On a phone the menu stands before the name and the person's avatar at the end. A page over another one has its way back at the start instead.
2. **The views** (`MeChoice`): Day/Week/Month, All/Unread, Outstanding/Paid. On a phone, views that have no room are one button with a menu. What holds for the page (the period, the order) stands at the end of this line.
3. **The businesses** (`MeBusinessLine`): *All businesses*, then each business by name, always in that order and always in its colour. One business: no line.
4. **What has to be known first** (`MeNotice`): a business that did not answer. It is never scrolled away.
5. **The things** (`MeEntry`) under headings (`MeHeading`): days, or the kinds of what needs the person.

A line that is not needed is left out; none is moved. A thin line under the head says that the page is being read again; the page itself stays.

### The panel

What opens over a page opens in the same place: at the desk as a white panel at the end edge, 380 wide, with the page in sight beside it; below 840 as a sheet from below. The content is a `MeSheet` and never decides which. A form that needs the room is 480 wide.

The page under a panel keeps its colours and stays readable: a light veil says that it waits, and a tap on it closes the panel. What is opened **from** a panel covers that panel exactly, as wide as it and without a second veil; ×, Esc and the way back lead to what was underneath.

A dialog in the middle, no wider than 480, asks **one** thing: a question with its two answers ("Cancel this reservation?"), or one name (a group's). A choice from a list, a form, a search and a flow of steps open in the panel. A setting that a business's page asks for in a dialog is written once as a `SettingsDialog`, which is a dialog there and a panel in Me.

A page that is a list *and* the thing chosen from it (Messages, My finances) has a white `MePanel` as its second part from 840. On a phone the second part is a page of its own, or stands under the list.

### Destinations

| Destination | Route | Holds |
|---|---|---|
| **Today** | `/me` | What needs me, what comes next, my money, my places |
| **Calendar** | `/me/calendar` | Every date with a business and every meeting: day, week, month, list |
| **Places** | `/me/spaces` | Every place I belong to: groups, order, search, requests |
| **Messages** | `/me/messages` | Conversations with people and with businesses, requests, starred messages |
| **Discover** | `/me/discover` | Places and classes to find: a list and a map |
| *avatar menu* | `/me/account` and its pages, `/me/data` | My profile and **Who sees me**, preferences, connected installations, privacy; my finances, reservations and personal information |

> **Owner decision, 11 Dec:** Calendar is a destination, and "My data" and the account settings are in the avatar menu.

**The dock** is a floating, rounded column 12 px from the window's edges. It opens on the person: their avatar in the accent ring, with a greeting from 1200. The selected destination lies on a soft pill that glides to the next. Below 840 the same five destinations stand in a floating bar; a person who prefers it, or whose text is too large for the bar, has them in the menu.

## 5. Tokens

Every value in Me comes from `MeTokens`, `MeSpace`, `MeRadius`, `MeLayout`, `MeElevation` and `MeMotion` (`lib/core/ui/me_kit/me_tokens.dart`). `me_tokens_test` keeps literals out of `lib/features/me/presentation`. No font asset is added (F-Droid and the web size budget): Me uses the platform font with its own weights and tabular figures.

### 5.1 Colour

Colour has four jobs in Me, and each has one source:

| Job | Colour | Never |
|---|---|---|
| **which business** | its hue, on the edge of its entries, on its chip, on its pin on the map | on a person; as the only sign: the name stands beside it |
| **what is chosen, what can be done** | the accent | for decoration |
| **what state** | success, warning, danger with a sign and a word | danger for something merely due |
| **what belongs to no business** | the accent: a meeting, a conversation between two people | a business's hue |

The calendar's block carries this in one shape: the hue at 20 % over the surface, a 4 px band of the full hue at its start, a 1 px line at 35 %. What is only asked for breathes at 6 % with an hourglass; what is called off is struck through. In a list the ground is left out and the 4 px bar stays.

| Token | Light | Dark | Use | Contrast |
|---|---|---|---|---|
| `canvas` | `#F6F5FB` | `#0E0F1A` | behind everything | — |
| `surface` | `#FFFFFF` | `#171A2B` | panels, the dock, chips, fields | — |
| `subtle` | `#EFEDF8` | `#20243A` | the track of a progress line, the dock's hover | — |
| `text` | `#191A2E` | `#F2F2FA` | text | 17.1 / 15.5 on surface |
| `secondaryText` | `#5B5E78` | `#B9BCD6` | secondary text | 6.3 / 9.2 on surface, ≥5.4 on subtle |
| `accent` | `#6D3FE0` | `#B9A3FF` | what is chosen, the filled button, focus | 6.1 / 8.0 on surface |
| `accent2` | `#3454D1` | `#A9BCFF` | the second stop of the avatar's ring | 6.3 / 9.3 on surface |
| `onAccent` | `#FFFFFF` | `#1A1240` | text on accent or on the gradient | ≥6.1 / ≥8.1 at both stops |
| `accentTint` | `#EFE9FF` | `#2C2452` | a chosen chip, a tonal button, a highlighted day | accent on it: 5.2 / 6.6 |
| `interactiveBorder` | `#7D7F98` | `#8A8DAA` | the edge of a field, a chip, an outlined button | 3.9 / 5.3 on surface (≥3:1) |
| `decorativeBorder` | `#E4E2F0` | `#2C3150` | a hairline that carries nothing | decorative |
| `raisedInPeek` | `#F6F5FB` | `#2A2F4A` | a box inside a panel | text on it ≥4.5 in both themes |
| `success`, `warning`, `danger`, `info` and their tints | as in `PersonalTheme` | as there | states | measured there |

**The accent gradient** (`accent` → `accent2`, 135°) is reserved for one thing: the ring of the person's own avatar. The one card a page leads with (`MeCard(hero: true)`, "Up next") is filled with the accent.

**Source hues** identify a business wherever Me shows it. The colour is assigned stably from the business's id, so it is the same on every page and every device, also where the business is named with its installation.

| # | Light | Dark |
|---|---|---|
| 0 | `#3454D1` | `#8FA6FF` |
| 1 | `#0F7B6C` | `#5FD3C1` |
| 2 | `#B4540A` | `#F0A85E` |
| 3 | `#C2185B` | `#F48FB1` |
| 4 | `#6D3FE0` | `#B9A3FF` |
| 5 | `#2E7D32` | `#81C784` |
| 6 | `#8D5A00` | `#E0B654` |
| 7 | `#00737D` | `#5FD4E0` |

Measured: in the light theme each hue reaches ≥5.0:1 against the surface, and white text on it reaches the same. In the dark theme each hue reaches ≥7.4:1 against the surface, and `#0E0F1A` text on it reaches ≥8.2:1. With more than eight businesses two can share a hue, which is why the name always stands beside it. A business's own brand colour is **not** used: it has no contrast guarantee, and Me is the person's space, not the business's. A business that holds test data wears the colour and the sign of test data instead of a hue, and says so ("· DEV").

### 5.2 Type

Platform font; figures in amounts, times and counts are tabular. Me uses the roles of the text theme with three weights (`meDisplay` 800, `meSelected` 700, `meResting` 500):

| Role | Use |
|---|---|
| `headlineSmall` · display | the page's name, the greeting on Today |
| `titleLarge` · display | the name of a page over another one, the name in a panel, a sum |
| `titleMedium` · selected | an amount, the summary of what is ticked |
| `bodyLarge` | the title of an entry (selected while it is unread), a fact in a panel |
| `bodyMedium` | what a notice says |
| `bodySmall` · secondary | the lines under a title, what is said quietly |
| `labelLarge` · selected | the heading of a day or a kind (today's in the accent) |
| `labelLarge` | the hour of an entry, chips, buttons |
| `labelMedium` | the words on a block of the calendar |

The ramp scales with the person's text size. The hours' column widens with its words, columns of entries become one where their words need the room, and above 1.5 the dock gives way to the bar or the menu. Nothing is cut off.

### 5.3 Spacing and shape

- **Spacing** is a 4-point scale: `s1 4 · s2 8 · s3 12 · s4 16 · s5 20 · s6 24 · s8 32 · s10 40 · s14 56`.
- **Radius**: `entry 8` (a date, a conversation, a message) · `control 12` (a field, a menu) · `card 20` · `panel 28` (the dock, the panel, a dialog) · `pill` (buttons, chips).
- **Sizes** (`MeLayout`): the head 64 high, an entry at least 56, a face 40, the hours' column 48 (wider for a 12-hour clock, and the same for all entries of a page), the panel 380, a dialog at most 480, the page at most 1120.
- **Targets**: every control is reached within 48 × 48, even where it is drawn smaller (`TapRoom`, `TapField`).

### 5.4 Elevation

| Level | Light | Dark | Use |
|---|---|---|---|
| `e0` | none | none | the page, its entries, a white part beside a list |
| `e1` | `0 1 2 rgba(25,26,46,.06), 0 4 12 rgba(25,26,46,.06)` | a tone | the dock, the phone's bar |
| `e2` | `0 8 24 rgba(25,26,46,.10)` | a tone | a dragged thing, what floats over the end of a phone's list |
| `e3` | `0 16 40 rgba(25,26,46,.16)` | a tone | the panel, the command bar, dialogs |

In the dark theme, depth is shown by a tone, never by a shadow. No backdrop blur is used anywhere (§10.2). A panel at the side lays the light veil (`MeTokens.veil`, 12 %) over the page; a dialog and a sheet from below ask for an answer first and dim it as the platform does.

### 5.5 Motion

| Token | Duration | Curve | Use |
|---|---|---|---|
| `quick` | 150 ms | with `playful` | hover, a thing chosen |
| `standard` | 240 ms | `easeInOutCubicEmphasized` | the panel gliding in, a chip coming into sight, a change of view |
| `stagger` | 30 ms per item, at most 6 items | with `standard` | the first appearance of a list |
| `playful` | with `standard` or `quick` | `easeOutBack` (a small overshoot) | the pill of the dock gliding, a chosen icon |

Each token goes through `motionDuration(context, …)` (`lib/core/ui/motion.dart`). Under reduced motion every duration is 0 and nothing is lost. Only transform and opacity are animated, never layout size during a scroll.

### 5.6 How every control looks

It is said once, in the theme the Me layer wears (`meThemeFrom`, `me_theme.dart`), so a page written for a business and shown in Me too is drawn like Me's own pages. A page never styles a control.

| Control | In Me |
|---|---|
| Filled button | a pill in the accent; **one per page**, for its next step |
| Tonal button | a pill in the accent's tint: the act on an entry (*Check in*, *Accept*) |
| Outlined button | a pill with an edge: the second act beside the first |
| Text button | the accent's words: an act inside a line |
| Icon button | no frame, quiet, drawn 40 and reached within 48; a tooltip names it |
| Chip | a white pill with an edge; chosen: the accent's tint, edge and words. No tick: the colour, the weight and the semantics say it |
| Field | a frame on white, radius 12, its label on the edge; focused: the accent, 2 px. A search is a filled pill |
| Menu | white, radius 12, opens where it was asked for; an entry that does something has its sign, one that chooses has the tick at what holds; the first entry has the focus, Esc closes it, the arrows walk it |
| Dialog | white, radius 28, at most 480: a question and its two answers, or one name (§4) |
| Badge | the accent, a number |
| Progress | a thin line under the head while something is read again; a sign that fades in where nothing has been read yet, so a quick answer never flashes |
| Snack bar | radius 12, for what was done and can be undone |

## 6. Components (the Me kit, `lib/core/ui/me_kit/`)

The kit lives in `core` because every feature that hands a page to Me builds it from here. "In Me" means that the theme carries `MeTokens`: shared parts (`showAppSheet`, `showTask`, `EmptyState`, `InlineBanner`, `SectionedPage`, `RowSign`) ask for that and draw themselves in this language, so a business page and Me can share a form without sharing a look.

**The page**

| Part | What it is |
|---|---|
| `MePage`, `MePageScope` | the frame of §4: name, tools, narrowing, notices, the thin line of reading; what the shell lends to the head |
| `BoardTool` | a tool of the head. `primary` is the one filled button, `beside` is outlined and keeps its words where all fit, `menu` stands behind ⋮ |
| `MeSearch` | a field beside the name, or a sign that opens one. On a page that is there to look for something it leads |
| `MeNarrowing`, `MeChoice`, `MeBusinessLine`, `MeChipLine` | the lines under the head: the views, the businesses, other chips. The chosen chip is kept in sight |
| `MeHolds` | a quiet button that says what holds: a period, an order |
| `MePanel` | the white part beside a list |

**What stands on it**

| Part | What it is |
|---|---|
| `MeEntry` | one thing: when it is (or a face, or a sign), the bar of its business, its title, its lines, one button. The whole line is the target of the tap, and one sentence for a screen reader |
| `MeStanding`, `MeStandingWords` | how it stands: settled, here, waiting, past, over; a sign and a word |
| `MeLineAct`, `MeLineProblem` | an act inside a line; what went wrong with this entry, with *Try again* |
| `MeHeading`, `MeFold` | the heading of a day or a kind; one that puts its list away |
| `MeSections` | a page of settings: each part under its heading with what it is for, its rows on the page and not in a card |
| `MeColumns`, `MeReadingColumn` | entries beside each other where they have room; text no wider than it is read |
| `MeCard`, `MeSum`, `MeCardLabel`, `MeAllClear` | a white card; one amount in the block of its state; "all is well" |
| `MeFace` | a person, a group, a business, a sign: always 40 round or square, always at the start |
| `MeSourceChip`, `MeChips` | a chip, with the hue of a business or a sign |
| `MeDial` | one answer among a few, as chips: who sees this part of me |

**What opens, and what is said**

| Part | What it is |
|---|---|
| `MePeek`, `MeSheet`, `MeSidePanel` | the panel of §4 and what stands in it: whom it is about, ×, its lines, its act at the end |
| `MeFact` | one line of a panel after its sign: when, where, who |
| `MeMenu`, `MeMenuButton`, `MeChoiceSheet`, `SheetChoices` | a menu at its button; a choice with a title in the panel; a few ways to do one thing, as rows |
| `MeNotice` | what a person has to know before they read on, and what can be done about it |
| `MeNothing` | nothing here: one sentence and the one thing that can be done |
| `MeDock`, `MeDrawer`, `MeCommandBar` | the destinations, the phone's menu, ⌘K |

The workspace kit is not used inside Me: no `RecordsTable`, no `KitCard`, no `pageBar`. Shared infrastructure is: `AsyncReadBody`'s state semantics, `WindowClass`, the form fields, `showTask`.

## 7. Interaction patterns

### 7.1 Navigation
- The dock, the bar or the menu switches destinations, and each destination keeps its place in the list, its narrowing and its drafts when you come back.
- **A tap on an entry opens what it is about**: a conversation, a document, a date, a place. It never does something. What is done has a button.
- Me leads into a business in one way only: the entry or the panel names the business and opens its page there, in the business's own look.
- A page over another page has its way back at the start of the head. So has a page opened by a link outside Me's shell, with nothing below it: it leads to the page above it in the address, else to Me. Esc closes what opened last.
- A row that leads to another page ends in a chevron, and one that leaves the app in the sign for that. A row that shows its value and is changed in the panel has neither: the chevron says "another page" and nothing else.

### 7.2 Direct manipulation
| Gesture | Where | Keyboard / menu equivalent |
|---|---|---|
| Drag on empty time | Calendar | *New meeting* |
| Drag a meeting of mine | Calendar | in the panel, *Change the meeting* |
| Drag a place onto a group (held first on a phone) | Places | ⋯ › *Move to a group* |
| Swipe a message | Messages | the message's menu, *Reply* |
| Right click or long press | an entry with a menu | its ⋯, shown on hover and on focus |

Every drag shows where it will land before it is dropped, and Esc cancels it.

### 7.3 Where an act stands, and what it answers
- **On the entry** stands the one act the person came for: *Check in*, *Pay*, *Accept*, *Take the place*. **In the panel** stand the others, the undoing one last (*Cancel reservation*). **Behind ⋮** stand the page's rare tools.
- What only the person sees is done at once and offers *Undo* (put aside, hide, pin). What others see, or what costs money, is asked first, and the question names the thing: "Cancel P2 on Wednesday?".
- A failure is said where the act was made, on the entry or in the panel, with its cause and the way to do it again. The rest of the page stays as it was.
- While an act is on its way its button is closed. Nothing is sent twice.
- What was done is said in a notice at the foot of the page. It stands above the bar of acts and moves up when such a bar comes in: it never lies over a button.

### 7.4 Empty, being read, failed
- **Nothing here** (`MeNothing`): a sign, one sentence, one act. A list that is only empty because it is narrowed says that, and offers to show everything.
- **Being read**: a sign that fades in, so a quick answer never flashes; the thin line under the head when something is read again. What was read before stays in sight.
- **A business did not answer** (`MeNotice`): its name, what happened, *Try again*. Everything that did load stands under it (§2, truth 3).

### 7.5 Keyboard
| Key | Action |
|---|---|
| ⌘K / Ctrl K | command bar |
| `g` then `t` · `c` · `p` · `m` · `d` | go to Today · Calendar · Places · Messages · Discover |
| `j` / `k` | next or previous item in a list |
| Enter | open the item · Esc closes what opened |
| `e` · `s` · `x` | do the main act · put aside · decline, on an item that needs me |
| arrows, Esc | walk and close a menu |
| `?` | the sheet of keys |

Single-key shortcuts are off while a text field has focus, and each person can turn them off.

## 8. The pages

Each picture shows the desk (1440) on the left and the phone (390) on the right, with the Demo's people and businesses.

1. **Today** ([picture](me/today.png)). The page's name is the greeting. Left, what comes next and my places; right, in white, what needs me and my money. *Join* and *Create* stand behind ⋮.
2. **Calendar** ([picture](me/calendar.png)). The reference. Every date in its business's colour, meetings in the accent; a date opens in the panel, a meeting is written there. It shows where a person has to be, what falls due and what they work on; requests and the decisions on them, said in words, join it only when it is narrowed to *Alerts & messages*.
3. **Places** ([picture](me/places.png)). An entry per place: my role there, how much waits, and its one act; heart, review, group, order and leaving behind ⋯. The houses of an organisation stand together under its name, and the places of a linked server under that server's.
4. **Messages** ([picture](me/messages.png)). Requests first, then Pinned, Today, Yesterday, Earlier; people have faces, businesses their colour. The conversation stands in the white part beside the list.
5. **Discover** ([picture](me/discover.png)). The search leads. List and map show the same places in the same colours; a place opens in the panel, *Open* keeps the answers behind it.
6. **My data** ([picture](me/my-data.png)). My finances, reservations and personal information as three views of one page. Pay stands on each invoice; what is ticked is summed up in the white part.
7. **The account and Who sees me** ([picture](me/account.png)). One question per part of the profile, answered with chips; beside it, how others see me. Preferences, connected installations, privacy and personal information open inside Me.

The drafts this language began with (December 11) are kept beside the pictures as `*.svg`. Where a draft and a picture differ, the picture is right.

## 9. Where Me diverges from the workspace language (#4795), and why

| #4795 (workspaces) | Me | Why |
|---|---|---|
| Page measures `reading` / `form` / `work` / `framed` declared by the route | The `shell` measure: the frame adds nothing, `MePage` composes its own (at most 1120) | A records measure would leave the desk half empty or stretch an entry across 1760 px. |
| Records pages use `RecordsTable` | No tables. Entries under days and kinds, at every width | A person has dozens of things, not thousands, and what matters is when and what next, not columns. |
| `KitCard`: hairline, no shadow | White on a tinted canvas, elevation only for what floats | Depth marks focus (P6). |
| `ColorScheme` with status and seat palettes | `MeTokens`: one accent, eight source hues | Me's subject is the person, and businesses are sources told apart by hue (P1). |
| One worded page action in `pageBar`, the rest in "More" | One filled button in the head, the rest beside it or behind ⋮; acts on the entries themselves | Me's acts belong to things (accept, pay, open), not to the page. |
| `showTask` as a dialog, a side panel or a page by its size | The same panel for looking and for writing | Who learned where a date opens knows where a form opens. |
| Records are filtered by columns and saved views | Narrowed by view and by business, always in the same two lines | The question is "which of my businesses?", not "which field?". |
| A drawer or sidebar of modules | The dock with five destinations and an avatar | Me has five places, not forty modules. |
| Words of the business kind (desk, seat, class) | Place, business, and the words the business sends along | Truth 1. |

What Me **keeps** from #4795: `WindowClass` as the only definition of width, `AsyncReadBody`'s state semantics (loading, failure, refusal, empty), ARB ×5, keys on every control, the form fields, 48 dp targets, no floating action button.

## 10. Accessibility and performance

### 10.1 Accessibility
- **Contrast.** Every text pair is at least 4.5:1, and every control edge, focus ring and source hue is at least 3:1, in both themes. The pairs live in one table (`MeTokens.textPairs`, `.componentPairs`) that a test measures.
- **Colour never alone.** A source is a hue *with* its name, a state a colour *with* its sign and word.
- **Focus** is visible on every control and follows the reading order: dock, head, narrowing, list, panel. Opening the panel or a menu moves the focus into it, and closing returns it.
- **Semantics.** An entry is one node with a sentence for its label; its button and the acts in its lines are nodes of their own. Headings are headings. Drag targets say where a thing will land.
- **Reduced motion and text size.** Every page works at 1.0, 1.3 and 2.0 without clipping and without motion.
- **Private values** that are hidden are not built at all: not in a tooltip, not in the semantics, not in a selection.

### 10.2 Performance (web first, then desktop)
- **Frame budget**: 16.7 ms on 60 Hz.
- **Cheap effects only.** No `BackdropFilter`, no `ShaderMask` on lists, at most one shadow per surface, a gradient only on the avatar's ring. Animations change transform and opacity only.
- **Lists** are built lazily where they can be long, and covers load at their drawn size.
- **Pages are read while they are shown.** A destination that is not in sight does not poll.

## 11. How it is held

| Guard | Holds |
|---|---|
| `me_kit_only_test` | What is shown in Me is built from the Me kit: no table, no card, no bar of the workspace kit, in Me's own files and in the files other features hand in |
| `me_scaffold_table_test` | Every page of Me stands in the table of the experience guards |
| `me_experience_test` | Each page in each of its states at 320, 390, 1280 and 1440, light and dark, text 1.0 and 1.3: no overflow, named 48 dp targets, at most one filled button on the phone, the empty state's act, the notice beside the results, no sum across currencies |
| `me_tokens_test` (lint and core) | No literal colour, size, radius or duration in Me; the pairs of §5.1 at their ratios |
| `me_wording_test` | Place and business in five languages, never space or workspace |
| `me_motion_test` | Every duration of §5.5 is 0 under reduced motion |
| `me_keyboard_test` | Every key of §7.5 reaches its target, and the focus returns after the panel closes |
| `test/core/ui/me_kit/` | The parts of §6: what each says, how it is reached, how it behaves where the room or the text changes |
