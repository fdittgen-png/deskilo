# ADR 0056 — Everything that has a time is drawn by one board, in two packages that know no business

**Status:** accepted · **Date:** 2026-12-24 · **Refs:** #4735, #4709, #5012, #5073, #5097, #2592

## Context

A calendar was drawn eleven times: the desk calendar, the phone's calendar hub, the classic calendar behind a switched
off flag, the calendar of Me, the week planner and its day on a phone, the timetable, the appointments of the desk, the
projects of the planner, and the views by day and month in Reserve. Each had its own rule for how a minute becomes a
pixel, its own steps from one week to the next, its own month, and its own idea of a drag. None could make an entry
longer or show two entries of one hour beside each other, and only the calendar of Me could take a change back. The
project module needs a chart with milestones, links and the critical path, which would have been the twelfth.

## Decision

1. **Two packages.** `packages/schedule_board_core` is pure Dart: days, wall clocks, items, opening hours, packing,
   rules, the editing session, the plan of a project and the calendar file. `packages/schedule_board` draws it on
   Flutter and gives it a hand. Dependencies go down only: the app, the widgets, the core. Neither package imports the
   app, a state library, a server or a translation. To publish them, the two folders are copied.
2. **One surface, one hand, one keyboard.** Every form (hours, places, month, chart) is a surface of rows and columns
   that says where a time lies and which time lies at a point. Drawing, hit testing, dragging, the keyboard and the
   screen reader ask the same surface, so a new form brings no new gestures.
3. **Period and form are independent.** A day, three days, a week or a month; as hours, as places, or as a list. What a
   place stands for (rooms, teachers, projects) is the host's choice.
4. **A change is a value.** `BoardChange` holds before and after and knows its inverse. It is judged by rules
   (`BoardRule`, functions) before it is sent, shown at once, put back when the host refuses it, and undone by sending
   the inverse. The host decides what a change means; the server keeps the last word.
5. **The clock belongs to the host.** Days are whole numbers and hours are wall time, converted through `BoardZone`. No
   code adds a `Duration` to reach another day.
6. **The host brings words, colours and settings.** `BoardWords` is English until it is overridden, `BoardLook` is a
   theme extension, and everything else follows the ambient `ColorScheme`. The app's layer is `lib/core/ui/board/`: a
   page of the app uses `AppBoard` and not `ScheduleBoard`.
7. **What a person sees can be taken away.** Every board writes its entries as one RFC 5545 file. There is one writer.
   (The subscription feed of Me stays on the server: a phone asks for it without the app.)

## Consequences

- A calendar that is not a board needs a reason in review.
- A finding of accessibility or of touch is repaired once.
- The packages carry the licence of the app, AGPL-3.0-or-later with the terms in `LICENSE-EXCEPTIONS.md`, and keep it
  when they are published. A published folder then holds a copy of `LICENSE` and `LICENSE-EXCEPTIONS.md`.

## Not used

Packages from pub.dev were compared by their descriptions on 23 December 2026; none was tried. Some describe a calendar,
others a project chart. We found none that describes both and a board of rooms on one model under a free licence.
