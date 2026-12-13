# The Me design language

Status: adopted 2026-12-11 by the owner for the Me redesign (desktop first, with the phone form of each surface). It supersedes the Me rows of #4795 §1.6 and the look of #3545's "first five minutes" brief. It does not supersede #3545's product truths, which are restated in §2.
Scope: `lib/features/me/presentation/**`, the personal shell, and the routes under `/me` and `/p/:id`, including Discover as it is seen from Me.
Mockups: [`docs/design/me/`](me/). They are a starting point and inspiration, not a specification: where a built screen and a mockup differ, the five words below decide. The implementation slices are in #4921.

---

## 1. Why Me has a language of its own

The workspaces are where a business is run. A business needs dense records, tables, totals and a single worded action per page, and #4795 gives it exactly that: a calm, hairline, desk-like look.

Me is the opposite end. It belongs to **one person** across every business they are connected to, and it is often the first screen a new person sees. Its questions are human ones:

- *what is next for me?*
- *what needs me?*
- *where do I belong?*
- *who sees me?*

The workspace's language answers "how is this business doing?". Me answers "how is my day?". It should feel like a well-made personal app, alive and quick to work in. It should not feel like a back-office.

Both languages share a floor: the same platform, ARB strings in five languages, accessibility rules, state semantics and window classes. Above that floor they differ on purpose. Section 9 lists every difference and the reason for it.

## 2. Product truths (kept from #3545 and ME_SPACE.md)

1. **Me is neutral to the business kind.** It speaks of a *place* and a *business*, never of a desk, a seat or a class as a category. The words of an item come composed by its business.
2. **Money is per currency, each amount with its business, never summed** across currencies.
3. **A failed source is said beside the results that did load.** Me never shows a blank screen, and a failed read never looks empty. Each source has its own state: loading, empty, stale (the last good data, kept only where allowed and marked as stale), offline, denied, retry. A missing answer is never shown as zero.
4. **One obvious next step per surface.**
5. **Private by default, and visibly so.** Wherever the person's own data is shown to others, Me says who can see it.
6. **Me has no feature switches.** Each person hides the functions they do not use (#4758).

## 3. Five words, and the principles that follow from them

The owner set Me's character in five words: **modern, smooth, young, fun, intuitive**. Me is centred on the person, not on a business. Every choice in this file is checked against these words; when two choices both fit the rules, the one that fits the words better wins.

| Word | What it means in Me | What it rules out |
|---|---|---|
| **Modern** | Floating, rounded surfaces on a soft tinted canvas; one bold accent gradient; generous space; large, confident type for what matters. | Hairline tables, grey toolbars, dense forms on a first screen. |
| **Smooth** | Every change of place moves: the selection pill glides, a card grows into its page, a sheet slides from where it was asked for. Nothing jumps, nothing reloads in front of the person. | Hard cuts between destinations, spinners where a skeleton fits, layout shifts while reading. |
| **Young** | A friendly voice that speaks to the person by their first name ("Hey Ada"); short words; icons that are rounded and filled when chosen. | Back-office vocabulary, all-caps labels, formal sentences. |
| **Fun** | Small rewards: a little overshoot on the selection, a pop on a chosen icon, a moment when "Nothing needs you". Colour for each business, so a day looks like the person's life. | Decoration that loops or moves while the person reads; jokes in error messages. |
| **Intuitive** | One obvious next step per surface; touch the thing itself; every gesture also has a button and a key; the person's avatar opens everything about them. | Hidden gestures without an equivalent, modes, settings pages as the way to do a task. |

| # | Principle | What it means on screen |
|---|---|---|
| P1 | **The person first, businesses as sources** | Me opens on the person: their avatar and their name head the dock and the phone header, and content is organised by *time* (today, next, this week) and by *need* (needs you), never by business module. Each business appears as a coloured **source chip**: its own hue, its initial and its name. |
| P2 | **Touch the thing itself** | Direct manipulation everywhere it is safe: drag to create or move a meeting, drag a place into a group, swipe a Needs-you card on the phone, hover to peek. Every gesture has a keyboard and a menu equivalent. |
| P3 | **Smooth and alive, never busy** | Motion explains where things come from and go to. The selection glides with a small overshoot, a card expands into its page, a dismissed item flies to where it went. Nothing loops, nothing moves while the person reads, and reduced motion removes it all without loss. |
| P4 | **Quick to work** | A command bar (⌘K / Ctrl K) reaches any place, person, date or action. Single-key shortcuts work in lists. Optimistic updates come with an Undo. On the desktop no task needs more than two clicks from Today. |
| P5 | **Fun at the right moments** | Small rewards when something is done: the Needs-you stack emptying, a meeting accepted, a first place joined. These moments are short and never in the way, and nothing celebrates by force. Liveliness (illustrations, the coloured "Up next" card) is for orienting and discovering; the rows where the person works stay quiet. |
| P6 | **Depth shows focus** | Me uses soft elevation (§5.4). What is in front is what you are working on: the dock and the phone bar float, the peek floats above the canvas, and the canvas stays calm. |
| P7 | **Honest and calm with money** | Amounts are tabular figures in pills, one per currency, and a due amount never turns into a shout. Red appears only for *overdue*, never for *to pay*. *To pay* and *to receive* each have a tint **and** a direction arrow with a label. One eye hides amounts on every summary and attention surface at once (kept per device); opening a single document shows that document. A currency whose source did not answer says *Unavailable*, which is different from *Nothing due*. |
| P8 | **A friendly voice** | Me speaks to the person, in the second person, with their first name where it helps ("Hey Ada", "Nothing needs you right now"). Sentences are short; the words come from the app's ARB strings in five languages. |

## 4. Layout: dock, canvas, peek

```
desktop ≥ 1200                                 840–1199                 < 840 (phone)
┌──────┬─────────────────────────┬─────────┐   ┌────┬──────────────┐   ┌──────────────┐
│ dock │ canvas (max 1120)       │ peek    │   │rail│ canvas       │   │ header       │
│ 232  │ greeting · ⌘K · New     │ 380     │   │ 80 │ ⌘K · New     │   │ canvas       │
│      │ stream / grid / board   │ (≥1440: │   │    │ peek=overlay │   │ peek = sheet │
│ me ⓐ │                         │ pinned) │   │ ⓐ  │              │   │ bottom bar 5 │
└──────┴─────────────────────────┴─────────┘   └────┴──────────────┘   └──────────────┘
```

- **The dock** is the desktop navigation. It is a floating, rounded column inset 12 px from the window's edges. It opens on **the person**: their avatar in the accent-gradient ring and a greeting by their first name, which is also the door to the avatar menu. Below come the five destinations, the selected one on a soft pill that glides to the next. From 1200 it shows labels (232 px wide). From 840 to 1199 it is an 80 px rail with labels shown on hover and on focus.
- **The canvas** holds the destination's content, centred, at most 1120 px wide. It is not one of #4795's page measures: Me composes its own measure because its pages are streams and boards, not records.
- **The peek** is a panel that opens beside the canvas when an item is selected (an invoice, a meeting, a place or a thread) without leaving the page. From 1440 it is pinned to the right edge, 380 px wide. From 840 to 1439 it floats over the canvas. On the phone it is a bottom sheet that opens to full height. A peek has an address (`?peek=<type>:<id>`), so Back closes it and a link can open it.
- **On the phone** the header carries the destination's name and the person's avatar, and a floating, rounded bar carries the five destinations, with the same gliding pill. The "New" action sits in the header as a worded pill, so Me has no floating action button on the phone either.

### Destinations

| Destination | Route | Holds |
|---|---|---|
| **Today** | `/me` | Greeting, Needs you, Next up, money at a glance, my places strip |
| **Calendar** | `/me/calendar` | Week, month and agenda views across every business, with meetings and the feed |
| **Places** | `/me/spaces` | Every place I belong to: groups, sort, search, requests and visits |
| **Messages** | `/me/messages` | Conversations, requests and starred messages |
| **Discover** | `/me/discover` | The directory: a map and a list, a place's card, joining |
| *avatar menu* | `/me/account`, `/me/data`, `/me/formats`, `/me/account/connections` | My profile and **Who sees me**, my data and privacy, formats, connected installations, the functions shown, sign out |

> **Owner decision, 11 Dec:** Calendar is a destination, and "My data" and the account settings are in the avatar menu.

## 5. Tokens

Every value in Me comes from these tokens: `MeTokens`, which extends today's `PersonalTheme` and `PersonalShellMetrics` and does not replace them. `me_tokens_test` keeps literals out of `lib/features/me/presentation`. No new font asset is added (F-Droid and the web size budget): Me uses the platform font with its own scale and tabular figures.

### 5.1 Colour

**Roles.** The primary action of a surface is an **ink pill** (the text colour as the fill, the surface as its label). The **accent** marks selection, focus and liveliness: the dock's pill, today's date, the person's ring. Each business keeps its source hue. No colour carries a meaning alone.

Each pair below was measured with the WCAG formula. The *fg/bg* columns give the contrast ratio.

| Token | Light | Dark | Use | Contrast |
|---|---|---|---|---|
| `canvas` | `#F6F5FB` | `#0E0F1A` | behind everything | — |
| `surface` | `#FFFFFF` | `#171A2B` | cards, dock, peek | — |
| `subtle` | `#EFEDF8` | `#20243A` | a selected row, the dock's hover, chips | — |
| `text` | `#191A2E` | `#F2F2FA` | text | 17.1 / 15.5 on surface |
| `secondaryText` | `#5B5E78` | `#B9BCD6` | secondary text | 6.3 / 9.2 on surface, ≥5.4 on subtle |
| `accent` | `#6D3FE0` | `#B9A3FF` | Me's own colour: focus, the selected destination, the primary action | 6.1 / 8.0 on surface |
| `accent2` | `#3454D1` | `#A9BCFF` | the second stop of the accent gradient; links | 6.3 / 9.3 on surface |
| `onAccent` | `#FFFFFF` | `#1A1240` | text on accent or on the gradient | ≥6.1 / ≥8.1 at both stops |
| `accentTint` | `#EFE9FF` | `#2C2452` | selected destination, highlighted day | accent on it: 5.2 / 6.6 |
| `interactiveBorder` | `#7D7F98` | `#8A8DAA` | an input's or control's edge | 3.9 / 5.3 on surface (≥3:1) |
| `decorativeBorder` | `#E4E2F0` | `#2C3150` | card hairline in the light theme only | decorative |
| `raisedInPeek` | `#F6F5FB` | `#2A2F4A` | a box inside the peek (for example "How to pay"), which must stand out from the peek's own `e2` tone | text on it ≥4.5 in both themes, in `MeTokens.pairs` |
| `success`, `warning`, `danger`, `info` and their tints | unchanged from `PersonalTheme` | unchanged | states | already measured in `PersonalTheme.pairs` |

**The accent gradient** (`accent` → `accent2`, 135°). `onAccent` text is measured against *both* stops and against any decorative shape drawn on the band: decorative circles are at most 12 % `onAccent`, and each pair is in `MeTokens.pairs`. The gradient is reserved for three things: the greeting band on Today, the primary action button, and the avatar ring of the person themself. Anywhere else it would become decoration.

**Source hues** identify a business wherever Me shows it. The colour is assigned stably from the business id (`hash(id) mod 8`). It is never the only carrier of meaning: a source chip always shows the business's initial and name.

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

Measured: in the light theme each hue reaches ≥5.0:1 against the surface, and white text on it reaches the same. In the dark theme each hue reaches ≥7.4:1 against the surface, and `#0E0F1A` text on it reaches ≥8.2:1. **Collisions.** With more than eight businesses, two can share a hue, and two can share an initial (Leipzig and London). When two businesses with the same hue *or* the same initial are on screen together, the chip of the one later in the list shows two letters ("Le", "Lo") and a 2 px `text` ring. The full name always follows the chip, so nothing relies on the hue. When a business has its own brand colour, Me does **not** use it: a brand colour has no contrast guarantee, and Me is the person's space, not the business's.

### 5.2 Type

Platform font. Figures in amounts, times and counts are tabular (`FontFeature.tabularFigures()`).

| Token | Size / line | Weight | Tracking | Use |
|---|---|---|---|---|
| `display` | 40 / 48 (phone 30 / 36) | 800 | −1.0 | the greeting |
| `headline` | 28 / 34 (phone 22 / 28) | 700 | −0.5 | a destination's title |
| `title` | 18 / 24 | 700 | −0.2 | card titles, the peek's title |
| `body` | 15 / 22 | 400 | 0 | text |
| `bodyStrong` | 15 / 22 | 600 | 0 | the item's main line |
| `label` | 13 / 18 | 600 | +0.1 | chips, buttons, section labels |
| `caption` | 12 / 16 | 500 | +0.2 | times, sources, hints |
| `amount` | 17 / 22 | 700, tabular | 0 | money pills |

The ramp scales with the person's text scale up to 2.0. At 1.3 and above, the dock collapses to the rail and the peek floats over the canvas.

### 5.3 Spacing and shape

- **Spacing** is a 4-point scale: `s1 4 · s2 8 · s3 12 · s4 16 · s5 20 · s6 24 · s8 32 · s10 40 · s14 56`. Canvas gutters are 40 on desktop, 24 at medium and 16 on the phone. The gap between cards is 16, and 12 on the phone.
- **Radius**: `control 12 · card 20 · panel 28 · pill 999`. The dock and the peek take `panel`.
- **Targets**: every control's *hit area* is at least 48 × 48 dp on touch, even when it is drawn smaller (the phone's "New" pill is drawn 32 px tall inside a 48 dp hit area). With a mouse a row may be drawn at 40 px, and its hit area still stays 48.

### 5.4 Elevation

| Level | Light | Dark | Use |
|---|---|---|---|
| `e0` | none, hairline `decorativeBorder` | none, `surface` on `canvas` | cards at rest |
| `e1` | `0 1 2 rgba(25,26,46,.06), 0 4 12 rgba(25,26,46,.06)` | `surface` + 1 px `#FFFFFF0F` top edge | hovered card, the dock |
| `e2` | `0 8 24 rgba(25,26,46,.10)` | `subtle` surface, no shadow | the peek, a dragged item |
| `e3` | `0 16 40 rgba(25,26,46,.16)` | `subtle` + scrim `#000000A6` | command bar, dialogs |

In the dark theme, depth is shown by a tone, never by a shadow. No backdrop blur is used anywhere, because blur is expensive on the web (§10.2).

### 5.5 Motion

| Token | Duration | Curve | Use |
|---|---|---|---|
| `tap` | 90 ms | `easeOut` | press, toggle, a chip's selection |
| `quick` | 150 ms | `easeOutCubic` | hover elevation, a tooltip, a menu |
| `standard` | 240 ms | `easeInOutCubicEmphasized` | the peek opening, a view switch, an expanding card |
| `emphasis` | 360 ms | spring (stiffness 380, damping 32) | a card flying to where it went, the Needs-you stack settling |
| `stagger` | 30 ms per item, at most 6 items | — | the first appearance of a stream |
| `celebrate` | 600 ms, once | `easeOut` | the moments of P5 |
| `playful` | with `standard` or `quick` | `easeOutBack` (a small overshoot) | the selection pill gliding, a chosen icon popping (×1.12) |

Each token goes through `motionDuration(context, …)` (`lib/core/ui/motion.dart`). Under reduced motion, every duration is 0, a fly becomes an instant change, and `celebrate` shows a static tick. Only `transform` and `opacity` are animated, never layout size during a scroll.

## 6. Components (the Me kit, `lib/features/me/presentation/kit/`)

| Component | What it is | Notes |
|---|---|---|
| `MeScaffold` | Dock or rail or bar, canvas and peek, chosen by `WindowClass` and text scale | the one place breakpoints are read in Me |
| `MeDock` | The destinations, the avatar and the ⌘K hint | the selected destination is an `accentTint` pill with an `accent` icon. On an avatar-menu page (Who sees me, My data, formats, connections) the avatar row is the selected item, with the same pill. |
| `MeHeader` | The greeting (`display`), the date, the "New" pill and the ⌘K field | on Today the greeting sits on the gradient band |
| `MeCommandBar` | Search and act: places, people, dates, actions (new meeting, find a place, who sees me) | `e3`; arrows, Enter, Esc; results grouped and labelled |
| `MeSourceChip` | A business's initial in its hue, then its name | `label`; when space is tight it shows only the initial dot, with the name as a tooltip and a semantics label |
| `MeItemCard` | A personal item: its source, title, time or amount, and one action | the generic renderer of ME_SPACE.md §4; an unknown type still renders |
| `MeNeedsYouStack` | The items in an `action` state, as a short stack of cards | desktop: a column of up to five cards, with "All (n)" opening the peek list; phone: swipe right to do the main action, left to snooze, both with Undo |
| `MeNextUp` | A time rail of what comes next (today, then the next days) | a "now" marker; the next item is expanded |
| `MeMoneyPills` | One pill per currency: the amount due, the business count, and overdue in `danger` | never one total across currencies |
| `MePlaceTile` | A place: cover, source hue band, name, role, last used, notifications | desktop grid of 3–4; drag into a group; rating on hover |
| `MeCalendarWeek` | A week grid of every business's dates | drag on empty time to draw a meeting; drag a meeting of mine to move it; others' items are read-only |
| `MeThreadList` / `MeThread` | Conversations and a thread | desktop two-pane, phone stacked |
| `MeAudienceDial` | "Who sees me" for one part of the profile: a segmented choice of four audiences | the live public card beside it updates as it changes |
| `MePublicCard` | The person as others see them, for a chosen viewer | flips between "a member of my places" and "anyone signed in" |
| `MePeek` | The side panel or sheet that shows one item | address `?peek=` and Esc to close |
| `MeNotice` | One source failed, or a partial list | sits above the loaded results and never replaces them |
| `MeEmpty` | An empty state: a drawn mark, one sentence and one action | each destination has its own words |
| `MeSkeleton` | A placeholder for a card, shown after 300 ms | its shimmer is static under reduced motion |
| `MeSuggestion` | An inline offer the content makes possible, for example "Make it a meeting" under a message that names a day and time | one tonal button and a dismiss; never more than one per thread view |
| `MeFreeCheck` | In the meeting form: "Free in every business", or the clash it found, read from the person's own calendar | names the clashing item only to its owner; guests' clashes show as "busy" |
| `MeToast` | A confirmation with Undo, bottom-centre | 6 s, paused on hover and on focus |

The workspace kit is not used inside Me pages: no `RecordsTable`, no `KitCard`, no `pageBar`. Shared infrastructure is: `AsyncReadBody`'s state semantics, `WindowClass`, the form kit inside tasks such as the meeting form, and `showTask` where Me opens a form.

## 7. Interaction patterns

### 7.1 Navigation
- The dock or bar switches destinations, and each destination keeps its scroll position and selection when you come back.
- Selecting an item opens the peek, and the canvas stays where it was. "Open in its business" in the peek is the only path from Me into a workspace, and it names the business.
- ⌘K / Ctrl K opens the command bar on any Me page, and `/` focuses search in Places and Discover.

### 7.2 Direct manipulation
| Gesture | Where | Keyboard / menu equivalent |
|---|---|---|
| Drag on empty time | Calendar week | `n` then type the time; "New meeting" |
| Drag a meeting of mine | Calendar | in the peek, "Change the meeting" |
| Drag a place onto a group | Places | `m` "Move to group…" in the row menu |
| Swipe a Needs-you card (phone) | Today | its buttons; `e` do, `s` snooze |
| Hover a card (desktop) | everywhere | focus shows the same lift and actions |
| Right click or long press | any item | the same row menu |

Every drag shows where it will land before it is dropped, and Esc cancels it.

### 7.3 Feedback
- **Optimistic, with Undo.** Accept, decline, snooze, move and hide act at once and offer Undo for 6 s. A failure rolls the change back and says why, beside the item.
- **Progress** appears only after 300 ms, as a skeleton in the item's own shape and never as a page spinner.
- **Done moments (P5)**, each at most once per session:
  - the Needs-you stack emptied: "Nothing needs you", with a short burst of the source hues;
  - a meeting accepted by every guest: the avatars join;
  - a first place joined: its tile lands in Places.

### 7.4 Empty and loading states
- An empty state shows its mark, one sentence and one action. Examples: Today with no place shows "Find a place near you", Calendar with nothing on shows "New meeting", Messages with nothing shows "Write to someone at one of my places".
- **Partial** state: the `MeNotice` names the business that did not answer, followed by everything that did load (#3545 truth 3).

### 7.5 Keyboard
| Key | Action |
|---|---|
| ⌘K / Ctrl K | command bar |
| `g` then `t` · `c` · `p` · `m` · `d` | go to Today · Calendar · Places · Messages · Discover |
| `j` / `k`, ↑ / ↓ | next or previous item in a list |
| Enter | open the peek · Esc closes it |
| `n` | new (a meeting in Calendar, a message in Messages) |
| `e` · `s` · `x` | do the main action · snooze · decline, in Needs you and in invitations |
| `?` | the shortcut sheet |

Single-key shortcuts are off while a text field has focus, and can be turned off with the Me functions (#4758).

## 8. The surfaces

The mockups in [`docs/design/me/`](me/) show each surface on the desktop (1440) and on the phone (390).

1. **Today.** Greeting band with the date and the person's next item. Needs you on the left, Next up in the middle, money pills and my places on the right. The peek is pinned at 1440.
2. **Calendar.** A week grid with source-coloured items. Meetings are drawn by dragging. A mini month and the business filter sit on the left, and the peek holds the item or the new meeting. On the phone it is an agenda list with a day strip.
3. **Places.** A tile grid by group (Favorites, my groups, Other), with sort, search and the Active / Requests and visits / Past filter. On the phone it is a list with a hold to move.
4. **Messages.** Two panes: conversations and the thread. The thread's header shows the person and the businesses we share, as source chips.
5. **Who sees me.** The parts of the profile, each with its `MeAudienceDial`. The live `MePublicCard` sits on the right and switches between viewers.
6. **Discover from Me.** A map and a list side by side. A place's card opens in the peek with **Ask to join** or **Write to the hosts**.

## 9. Where Me diverges from the workspace language (#4795), and why

| #4795 (workspaces) | Me | Why |
|---|---|---|
| Page measures `reading` / `form` / `work` / `framed` declared by the route | The `shell` measure (#4795 slice 9): its routes declare it, the frame adds nothing, and Me composes its own canvas (max 1120) plus the peek | Me pages are streams and boards about one person. A records measure would leave the desk half empty or stretch a card across 1760 px. |
| Records pages use `RecordsTable` | No tables. Streams, tiles, a calendar, threads | A person has dozens of items, not thousands, and what matters is when and what next, not columns. |
| `KitCard`: hairline, no shadow | Soft elevation `e0`–`e3` in the light theme, tonal depth in the dark | Depth marks focus (P6). Me has fewer objects on screen, so depth stays legible. |
| `ColorScheme` with status and seat palettes | `MeTokens`: an accent violet, a gradient for three uses, eight source hues | Me's subject is the person, and businesses are sources told apart by hue (P1). |
| `TextTheme` roles at the desk density | A larger ramp (`display` 40) with tabular amounts | A personal app greets and leads; the desk lists. |
| One worded page action in `pageBar`, the rest in "More" | A "New" pill in the header plus the command bar; actions on the items themselves | Me's actions belong to items (accept, pay, open), not to the page. |
| `showTask` dialog or side panel for every form | The **peek** for viewing; `showTask` only for forms (a meeting, a group) | Looking at an item must not feel like opening a form. |
| Motion: `AppMotion.viewSwitch`, `loadingFadeIn` | The Me motion set (§5.5), with springs and a celebrate moment | P3 and P5. Each token still collapses under reduced motion. |
| A drawer or sidebar of modules | The dock with five destinations and an avatar | Me has five places, not forty modules. |
| No floating action button, and a `BottomActionBar` on the phone | No floating action button either; on the phone, "New" sits in the header | The same reason as #4492: a worded action, never an icon alone. |

What Me **keeps** from #4795: `WindowClass` as the only definition of width, `AsyncReadBody`'s state semantics (loading, failure, refusal, empty), ARB ×5, keys on every control, the form kit inside forms, and 48 dp targets.

## 10. Accessibility and performance

### 10.1 Accessibility
- **Contrast.** Every text pair is at least 4.5:1, and every control edge, focus ring and source hue is at least 3:1, in both themes. The pairs live in one table (`MeTokens.pairs`) that a test measures, as `PersonalTheme.pairs` does today.
- **Colour never alone.** A source is a hue *with* its initial and name, and overdue is red *with* the word "Overdue".
- **Focus.** A 2 px `accent` ring with a 2 px offset, on every interactive element, visible in both themes. The focus order follows the reading order: dock, header, canvas, then peek. Opening the peek moves focus into it, and closing it returns focus to the item.
- **Semantics.** Every card is one semantics node with a sentence label, for example "Invoice from Atelier du Marché, 120 euros, due Friday". Drag targets announce where an item will land.
- **Reduced motion and text scale.** Reduced motion is honoured everywhere. Every surface works at text scale 1.0, 1.3 and 2.0 without clipping.
- **Shortcuts** never take a key a screen reader needs. Single-key shortcuts can be turned off.

### 10.2 Performance (web first, then desktop)
- **Frame budget**: 16.7 ms on 60 Hz. Scrolling Today, Places or a calendar week drops no more than 1 frame in 120 on the reference laptop with the profile web build.
- **First paint**: the Today skeleton within 300 ms of the shell, and the first real item within 1.5 s after sign-in on the Demo.
- **Cheap effects only.** No `BackdropFilter`, no `ShaderMask` on lists, at most one shadow per card, and gradients only on the three uses of §5.1. Animations change `transform` and `opacity` only.
- **Lists** are built lazily (`ListView.builder` / slivers), and covers load at their drawn size.

## 11. How it is held (ratchets and tests)

| Guard | Holds |
|---|---|
| `me_tokens_test` (exists) | No literal colour, size, radius or duration in Me presentation. Its ceiling falls to 0 by the last slice. |
| `me_contrast_test` (new) | `MeTokens.pairs` and the source hues at the ratios of §5.1 |
| `me_experience_test` (exists, extended) | Each surface at 390 and 1440 (plus 320 and 1280, already there), light and dark, text scale 1.0 and 1.3. No overflow, named 48 dp targets, at most one filled action on the phone, the empty state's action, the partial state's notice beside its results, and no sum across currencies. |
| `me_motion_test` (new) | Every Me animation goes through a §5.5 token, and with reduced motion each duration is 0 |
| `me_keyboard_test` (new) | Every §7.5 shortcut reaches its target, and focus returns after the peek closes |
| `me_kit_only_test` (new) | Me presentation imports no workspace kit part (`records_table`, `kit_card`, `page_bar`) |
| web frame check | A profile build of the Demo, Today scrolled for 2 s, frames over budget ≤ 1 in 120, recorded in the slice's evidence |
