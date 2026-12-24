# schedule_board

One set of widgets for everything that has a time: calendar, timetable, room board, agenda and project chart. The model is
`schedule_board_core`; this package draws it and gives it a hand.

```dart
BoardScope(
  zone: businessZone,
  words: (context) => MyWords(context),
  child: Column(children: [
    BoardToolbar<Booking>(controller: controller, editing: editing),
    Expanded(child: ScheduleBoard<Booking>(
      controller: controller,
      items: items,
      resources: rooms,
      hours: openHours,
      options: const BoardOptions(step: 30, shown: (from: 480, to: 1200)),
      editing: editing, // leave out for a board that is only read
      onOpen: (item) => openBooking(item.data),
    )),
  ]),
)
```

`PlanChart` is the project chart: bars, milestones, links and the path that decides the end, planned again with every step
of the hand.

## What a person can do

| | Mouse | Touch | Keyboard | Screen reader |
|---|---|---|---|---|
| Open | click | tap | Enter | activate |
| Move | drag | hold, then drag | Space, arrows, Enter | "Move later", "Move earlier" |
| Longer, shorter | drag an end | hold, then drag a knob | Space, Shift and arrows, Enter | "Make longer", "Make shorter" |
| New | drag over free time, or click it | hold and drag, or tap it | arrows to free time, Enter | activate "Free" |
| Remove | in the item | in the item | Delete | "Remove" |
| Undo, redo | the notice, the toolbar | the notice | Ctrl+Z, Ctrl+Y | the notice |
| Other days | the arrows | swipe | PageUp, PageDown, T | the arrows |
| Another period or form | the toolbar | the toolbar | D, W, M, A | the toolbar |
| Closer | Ctrl and the wheel | | | |

A project: carry a bar along its row to another day, pull an end, or carry it onto another task to start after that one.

A board is one Tab stop. The keyboard begins at the earliest item that is not over yet, goes back to the item it left for
a window, and stays on the board while the days or the form change. Past the last item an arrow goes on to the next days;
only Tab leaves the board. D opens the day the keyboard is at. Where a screen reader is, the keyboard is, and the other
way round.

## Parts

- `BoardController` holds where a board looks. Load the items of its `weeks`, write what it shows to an address if you like.
  `BoardController.everyWeek` stands for every week alike: weekdays without a date, for a timetable.
- `BoardEditing` wraps an `EditSession`: `apply` tells your server and answers `Applied`, `Refused` or `Declined`. Wrap it
  in `inTurn` where each change builds on what the one before it left.
- `BoardScope` gives the clock, the present moment and the words, English until you override `BoardWords`.
- `BoardLook` is a `ThemeExtension` with sizes and the colour of a tone. Everything else follows the ambient `ColorScheme`.
  A bar (in a month, over the days of a room, above the hours) is one line high for a mouse; set `barExtent` to 50 where
  a finger is used. `motion` is how long a movement takes: at zero, or on a device that asks for less motion, everything
  stands at once.
- Two pieces for what you put beside a board: `Growing` for a part that grows or shrinks, at the board's own pace, and
  `WordsAndButton` for a line whose button stands at its end, or below it where the words would get too little room.
- `BoardToolbar` is one line at every width: it measures itself and says its choices in words, then as signs, then in
  menus. Your own buttons go into `trailing`, which is told how much room is left.

## What stands on a board

- Until `items` are read, or when they could not be, say `complete: false`. The days, the hours and the names stand all the
  same, nothing moves when the items come, and nothing is called empty that is only unknown. Give the `resources` as soon
  as you have them: where the days need the room, the names take no more of it than the longest one.
- An item with hours stands among the hours, one for whole days or for a single moment in a strip above them. The strip
  keeps to a few lines and says how many more there are.
- A line break in `BoardItem.detail` parts it. The list puts the parts side by side where there is room, else below each
  other. `sign` puts your own mark before a title, `action` one button at the end of a line.
- What was moved says where it stands now: the day, the time and, where that is another one, the name of the row.
- An item that waits or was called off says so with a sign and a word. `BoardItem.statusWords` says it in your own:
  "Waiting for a decision" instead of "Not confirmed yet".
- A day your `OpenHours` close for a reason says it wherever the day stands; `BoardWords.closedOn` has the words. A weekday
  that is always closed is only shaded.
- Rows can stand for more than one thing, rooms or teachers: name the choices in `BoardToolbar.rows`, read
  `controller.rows`, and give the resources for it.
- A weekday left out of `BoardOptions.weekdays` comes back while something stands on it, so nothing is ever hidden.
- `BoardOptions.creates: false` lets items be moved where nothing new is made by hand.
- A change made in a form of your own is told to the board with `session.made(undo)` and is taken back like any other.
  `session.forget()` ends that, once a change has been told to others.

Under 600 pixels a board is a phone's: a strip of days above the day, a month of dots with the day's list below. Text of
any size, right-to-left, reduced motion, dark and high-contrast themes are followed.

## Version and format

Package 0.1.0, not published. It has no serialized format; calendar files are written by `schedule_board_core`.

## Dependencies and licence

Runtime: Flutter and `schedule_board_core`, nothing else. Dev: `flutter_lints` (BSD-3-Clause). No `package:deskilo`. The
package carries the repository licence (AGPL-3.0-or-later, see the root `LICENSE` and `LICENSE-EXCEPTIONS.md`).

## Independent evidence

Resolves, analyzes and tests without the app, in this directory:

```
flutter pub get && flutter analyze && flutter test
```

Host obligations: load and store the items, decide every rule that needs a server, and bring the words. To publish the
package, copy the folder and `schedule_board_core`; nothing in it knows the app it was written in.
