# Journeys — what a person came to do, and what it costs

*#1247, absorbing #1300's journey map.* A member's path should be five
steps and an administrator's a list of decisions. This table is what the
app costs today, measured in `test/ux/tap_budget_test.dart`. Every budget
there asserts the journey **arrived**, since a tap count over a path that
does not finish measures nothing. A budget may only go down; raising one
needs a sentence in the pull request saying what the person got in
exchange.

Taps are deliberate touches. Scrolling and typing are not counted: they
are costs, but not decisions. A redesign should not "win" by replacing
three taps with one long scroll.

| journey | entry | primary decision | primary CTA | secondary actions | exit state | taps |
|---|---|---|---|---|---|---|
| app open → booking confirmed | Reserve hub (launch) | which seat, for the default window | **Reserve** on the booking sheet | change window, repeat, book for someone | reservation made | **2** |
| app open → pending decision resolved | alerts face via the bell | accept or decline | **Accept** on the pinned request | decline, open the request | request confirmed | **1** |
| … with the events bell off (association) | launch | accept or decline | Calendar badge → **Accept** | — | request confirmed | **2** |
| app open → invoice explained | launch | which invoice | the invoice row | pay, download, share | lines and total on screen | **3** |
| app open → a workspace setting changed | launch | which setting | Settings → Availability → the day | hours, granularity, closures | opening days saved | **3** |
| onboarding → usable workspace | onboarding | the space's name | **Use the suggested settings** → confirm → **Create workspace** | where (country, currency, pair), start from (template) | shell with a bookable room | **2** (+ the name) |
| Me → a class booked with what I hold (#3634) | Me › Discover | which class (filters: class, practitioner, level) | **Classes** → **Book** | add to my calendar | booked; the business, its time zone and the free cancellation said | **2** |
| Me → a class cancelled (#3634) | Me › Discover | which booking | **Classes** → **Cancel booking** → confirm | keep the place | place given back | **3** |
| Me → a class needing a pass not held (#3634) | Me › Discover | — | **Classes** → **Book** | — | refused in words; nothing booked (a first purchase is not offered in Me yet) | **2** |

## What the numbers do not show yet

The decision budget measures the path **once you know where to look**.
ADR 0023 (proposed) is the administrator's real cost: finding out that
something needs deciding.

**What needs you** (`/attention`, `docs/ux/DECISION_SURFACE.md`) now
answers that for every kind of work the inventory lists, not only the
decisions on events: money that leaves, a person waiting, work that waits
(stock), a month that closes, and setup that is not doing what it says,
each behind its own feature and permission. Where the business switched
the decision surface on, the finding is free of a visit:

| where | what it shows | taps to the work |
|---|---|---|
| the menu entry **What needs you** | no count (see `docs/ux/DECISION_SURFACE.md`) | the entry, then the line (**2** at the desk, where the menu stays open) |
| the Overview's **Needs attention** | the first five lines and **All (n)** | the line (**1**) from the Overview |
| the page **What needs you** | a summary, then a heading per kind with its count and its lines | the line (**1**) |

These paths are not budgets yet: `test/ux/tap_budget_test.dart` is
unchanged by the surface, and a budget for *app open → the list of what
needs me* is added there, with its row above, when it is measured from
launch without the bell's hint.

## How to add a journey

1. Add a `testWidgets` to `tap_budget_test.dart` that boots the app, counts
   with `Taps`, and asserts the exit state.
2. Add the row above with its measured number.
3. Keep the budget at what it costs today; lower it in the PR that makes
   the path shorter.
