# Desk guards

The experience guards (`test/ux/experience_guards.dart`) check a page as a person meets it. Since #3605 they also run at desk sizes, through the app's builder (frame, desk and shell in the tree).

## Sizes
- Phones: `guardWidths` (320, 390) and a wide window (1280).
- Desk: `deskGuardSizes`: 1024 × 768, 1440 × 900, 1920 × 1080.

## The rules
`deskGuardProblems(tester, kind:, size:, policy:, rowTypes:, tableTypes:)` names every rule the page on screen breaks:
- **No exception and no overflow.**
- **Text.** No body text runs wider than `bodyTextMaxWidth` (760) outside a table row.
- **Records pages.** At 1440, the table takes `recordsTableMinShare` (60 %) of the window at least.
- **Targets** are measured on hit regions (semantics), by policy:
  - `TargetPolicy.desk`: a table row may be `deskRowMinHeight` (36) high, since every row action is also reached by the keyboard and the row menu. Every other control is 48 × 48.
  - `TargetPolicy.touch`: everything is 48, rows included. Use it where the device reports touch in the desk posture.
- **Names.** Every tappable control has a name.

`keyboardProblems(tester)` checks the keyboard contract:
- Tab reaches every Tab stop exactly once in a cycle.
- A control that Tab skips (a row inside a composite) is reached by an arrow key from a Tab stop.
- Nothing is left that no key reaches.

`escapeProblems(tester, surfaces:, dirty:)` checks Escape on the top surface: a clean one closes, and a dirty one asks before discarding (one more surface on top, the first still there).

- **A switch inside a tile that is the tap target** (a `SwitchListTile`: the whole row toggles and the tile carries the name) is measured by the tile (#3860). Flutter keeps the switch's own 60 × 40 node as a child of the tile's; it is the same action, not a second target. A switch, checkbox or radio that stands alone is still measured and named; a button inside a tappable tile is still its own target.

The page kinds (`PageKind.records`, `task`, `dashboard`, `document`, `recordBesideTable`) decide which rules apply.

`PageKind.recordBesideTable` (#3860) is a record open in the pane beside its records table (`ListDetailScaffold`). The 60 % rule does not hold it (the table cannot and should not take it); its own measures do: the table keeps at least `besideTableMinWidth` (400), the pane is at most `besidePaneMaxWidth` (640), table, grip and pane fill the work area without a gap, no word of a table row is cut, and rows keep their height. Below a large window the record is a page of its own: guard it as `document`. The table gets there by priority: a `RecordColumn` declares `staysBeside`; with the pane open the table shows its staying columns (and the ones that may not be hidden), closing the pane brings the rest back, and the person's hidden columns hold. The width of a column is measured from the values loaded, never typed: a column says what its values are (`RecordColumnKind`), and a number, a date, a document's number and a state are read whole. Where the room is short, words narrow first (the row's menu says them whole), then columns go by `RecordColumn.rank`, the highest first and 0 never (a column whose cells are widgets of the list's own, such as a button, goes only where the list ranks it); where even those do not fit, the rows are cards. A test of a table therefore loads the app's font (`loadRealFonts`): in the test font every letter is a square. Each rule has a self-test that fails a planted page (`test/ux/desk_guards_test.dart`).

## Where they run
`test/ux/desk_guard_pages_test.dart`: `/invoices` (records) and the Me overview, and the records pages with a record open beside them (`/money/suppliers/<id>`, `/money/purchases/doc/<id>`), at the three desk sizes. A page joins by adding its line to a list of `test/ux/walked_routes.dart` (`deskWalkPages`, or `deskWalkMorePages` for a page with no sheet); the walk itself is `test/ux/desk_walk_kit.dart`. `deskWalkPages` runs in parts by module, one test file each (`test/ux/desk_guard_parts.dart`: `desk_guard_money_pages_test.dart`, `desk_guard_settings_pages_test.dart`, and the rest in `desk_guard_pages_test.dart`), so no process holds the whole list. A route no walk renders carries its reason in `test/lint/route_walk_coverage_test.dart` (#4077). A route given a desk measure (any but `framed`) must be opened by a desk guard or named, with the issue that will guard it, in `test/lint/desk_measure_guarded_test.dart` (#3874); that list only shrinks.

## Sheets
```
SHEET=1 ~/.claude/hooks/guarded-flutter-test.sh test/ux/desk_guard_pages_test.dart
SHEET=1 ~/.claude/hooks/guarded-flutter-test.sh test/ux/desk_guard_money_pages_test.dart
SHEET=1 ~/.claude/hooks/guarded-flutter-test.sh test/ux/desk_guard_settings_pages_test.dart
```
This writes `build/sheets/<module>/<screen>--<width>--<light|dark>.png` at 390 and 1440, in light and dark, with Roboto and the icon font loaded. Attach the sheets to the pull request; they are never committed.
