# deskilo_task_guide_ui

What a running task guide shows, as Flutter widgets for any host, and what a
person does on the host's screens, captured for a recording. Internal,
`publish_to: none`. The guide itself, its steps and its state machine are in
`deskilo_task_recording`; nothing here knows an application.

## What is in the package

- `GuideHost` (`guide_host.dart`): the layer over the app. It places the pane,
  the circle and the ring, and does what the reader asks of them.
- `GuidePane` (`guide_pane.dart`): the step, what stands in its way, the
  buttons, and the list of all steps.
- `GuideBubble` and `GuideBubbleMenu` (`guide_bubble.dart`,
  `guide_bubble_menu.dart`): the circle the pane folds into, and its menu.
- `guideMenuActions` (`guide_menu_actions.dart`): what that menu offers, read
  from the pane, so that both always offer the same.
- `GuideAttention` (`guide_attention.dart`): the ring, the arrow and the flash
  that lead the eye to one control.
- `ControlWatch` (`control_watch.dart`): where that control is. It looks only
  after a frame the app drew anyway, and searches at most twice a second.
- `ui_tree.dart`: what is read of the element tree - the controls of a name,
  the control under a pointer, the words a widget shows.
- `ControlCapture` (`control_capture.dart`): notes taps, fields, pages, windows
  and commands in the recorder, by the names and the words of the host.
- `GuideListener` (`guide_listener.dart`): tells a follower of the same work done
  by pointer, by keyboard or by a screen reader, each press once.
- `toggle_capture.dart`, `TypedText` (`typed_text.dart`) and `WindowObserver`
  (`window_observer.dart`): the on/off controls and their state, the text that is
  typed and not saved, and the dialogs, sheets and menus of a navigator.
- `RecordingBar` (`recording_bar.dart`): the sign that a task is recorded, with
  pause, resume and stop, and the notice of a recording that ended by itself.
- `GuideSessionState` and `GuidePauseReason` (`guide_session_state.dart`): what
  a session says of the guide that is open.

Not in the package: every sentence, the host's router and its session, the rule
whether a person may follow a guide, and which pages are protected.

## What a new app has to provide

`example/` is a whole app of two pages, a shelf of books, that records its own
task and follows the guide of it. It uses Flutter and the two packages, nothing
else. `example/shelf.dart` puts the ports together; each has one class or value:

| Port | What the app says with it | In the example |
|---|---|---|
| `ActionRegistry` | the actions, results and words a recording may hold | `shelfRegistry` |
| `CaptureActions` | the ids of a tap, a field, a command, a page, a window | `shelfActions` |
| `ControlNames` | which keys are names, and which controls are its own | `shelfNames` |
| `PageCatalogue` | the pages a step can stand on | `ShelfPages` |
| `GuideNavigator` | which page is open; opens another, asks before text is lost | `ShelfNavigator` |
| `GuideCommands`, `ControlFollower` | its session: the open guide, and what it hears | `ShelfSession` |
| `RecordingSink`, `RecordingWriter` | where a recording is kept | `MemoryRecordings`, `MemoryRecording` |
| `RecordingCommands` | open, pause, resume and stop, asked by the bar | `Shelf` |
| `GuideWords`, `RecordingWords`, `ControlWords` | every sentence, and the key of a text of its own | `ShelfGuideWords`, `ShelfRecordingWords`, `ShelfControlWords` |
| `TaskLog` | where a fault of the capture is noted | `SilentTaskLog`, of the core |

And it has to do this:

1. Place `GuideHost` and `RecordingBar` above its navigator, over the whole
   app, and hand `ControlCapture` each pointer, the `Actions` dispatcher and
   the life of that layer (`ShelfLayers`).
2. Say when a page was opened (`screenOpened`), after the recorder knows the
   page (`setPage`), and give the navigator a `WindowObserver`.
3. Report each command before it runs and when it ended (`commandStarted`,
   `commandEnded`), and call `typedText.saved` when it succeeded. A command
   begins after the tap that started it is noted: one `await` is enough
   (`Shelf.save`).
4. Make a new `GuideSessionState` only when a person would see something else:
   the layer is built for each of them.
5. Keep what is typed and switched only in a recording a person started for
   that. A recording without it has no step for a switch either.
6. Say what is private (`protectedNow`), whether another help speaks first
   (`blocked`) and whether anything may move (`motion`); the reader's own
   setting for reduced motion counts.

Colours and text styles come from the host's `Theme`; the few distances and
corners are in `lib/src/guide_sizes.dart`.

## Dependencies and licence

Runtime: Flutter and `deskilo_task_recording`. No state management, no router,
no `package:deskilo`; `test/independence_test.dart` pins this for the example too. The package is
part of the repository and carries its licence (AGPL-3.0-or-later, see the root
`LICENSE` and `LICENSE-EXCEPTIONS.md`); every source file has the SPDX line.

## Independent evidence

The package resolves and tests without the app. CI runs `flutter test` in this
directory (`.github/workflows/quality.yml`, step "Tests of the task guide UI
package").
