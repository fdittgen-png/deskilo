# schedule_board_core

The model under a schedule board, in pure Dart: no Flutter, no server, no words, no clock of its own. The host brings
those; the package only computes, so every rule is tested in milliseconds.

| Part | What it does |
|---|---|
| `Day`, `DayRange` | Calendar days as whole numbers: a day more is never an hour off when the clocks change. |
| `BoardZone` | The clock on the wall of the business. The host supplies it; `UtcZone` is for tests. |
| `BoardItem`, `Placement`, `BoardResource` | What stands where, and what the person may do to it. |
| `packColumns`, `packRows` | One packing for overlaps: side by side among hours, one under another among days. |
| `OpenHours`, `freeSpans` | When a business, a room or a person can be booked, and what is left of it. |
| `BoardPeriod`, `BoardForm`, `BoardOptions` | Which days, in which form, and what a business sets once. |
| `PlacementMath` | A hand's movement as a new placement, on a step, in wall time. |
| `BoardChange`, `BoardRule`, `judge` | One change as a value with its inverse, and the conditions it is held against. |
| `EditSession` | Take up, propose, let go; shown at once, put back when refused, undone and redone. |
| `inTurn` | A host's changes one after the other, where each builds on what the one before it left. |
| `PlanDraft`, `Plan` | Tasks, links and working days in; the days, the slack and the critical path out. |
| `eventsOf`, `writeICalendar` | What a board shows as one RFC 5545 file for Apple Calendar, the iPhone, Outlook and Google. |

```dart
final session = EditSession<Booking>(
  apply: (change) async => await server.move(change) ? Applied(undo: change.inverse) : const Refused(words: 'Just taken'),
  facts: () => BoardFacts(items: items, hours: hours, zone: zone, now: DateTime.now()),
  rules: [withinRights, notInThePast, withinOpenHours, oneAtATime],
);
session
  ..begin(item.placement, item: item)
  ..propose(item.placement.copyWith(resourceId: 'studio-b'));
await session.commit();
```

A line break in `BoardItem.detail` parts what a list may show side by side. A placement without a length is a moment.

## Version and format

Package 0.1.0, not published. The only format it writes is iCalendar (RFC 5545): one `VCALENDAR` with a `VEVENT` for each
entry, times in UTC, lines folded at 75 octets.

## Dependencies and licence

Runtime: none. Dev: `lints`, `test` (BSD-3-Clause). No Flutter, no `package:deskilo`. The package carries the repository
licence (AGPL-3.0-or-later, see the root `LICENSE` and `LICENSE-EXCEPTIONS.md`).

## Independent evidence

Resolves, analyzes and tests without the app, in this directory:

```
dart pub get && dart analyze --fatal-infos && dart test
```

Host obligations: bring the clock of the business (`BoardZone`), the present moment and the words. To publish the package,
copy the folder; nothing in it knows the app it was written in.
