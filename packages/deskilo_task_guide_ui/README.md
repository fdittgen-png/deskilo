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

## The ports

What `GuideHost` is given, and never looks up:

- `session`, a `ValueListenable<GuideSessionState>`: the guide that is open and
  why it is paused; it speaks when a reader would see something else.
- `commands`, a `GuideCommands`: visit, acknowledge, skip, back, stop, resume,
  close, and that the page of a step was opened.
- `navigator`, a `GuideNavigator`: is this page open, is there
  no record open for it, is something typed on the page on top, open it, and a
  `Listenable` that says when another page is open.
- `pages`, the `PageCatalogue` of `deskilo_task_recording`: which page a step is
  on, and which one can be opened for it.
- `names`, a `ControlNames`: the keys that are names, the patterns, and what a
  control without a name is called.
- `words`, a `GuideWords` for what the session says: every sentence that is
  shown or read out.
- `blocked`: whether another help speaks that has to be answered first.
- `motion`: whether anything may move.

What `ControlCapture` is given:

- `controller`, the `RecorderController` of `deskilo_task_recording`, asked for
  only when something happens.
- `follower`, a `ControlFollower` or null: the running guide, which hears of each
  step and each command and writes nothing down.
- `protectedNow`: whether the page on top is none of the recorder's business.
- `actions`, a `CaptureActions`: the ids under which the host's registry lists a
  tap, a field, a command, a page and a window.
- `names`, the `ControlNames` of the guide; its `ownPrefixes` tell the controls of
  the recorder and the guide, which are never noted.
- `words`, a `ControlWords`: which message of the host a text is, and the name in
  a page's bar.
- `log`, a `TaskLog`: where it is noted, by a short code (`tap_not_noted`), that
  something could not be captured. The host goes on.

What `RecordingBar` is given: the recorder's `status`, a `RecordingWords` and a
`RecordingCommands` (open, pause, resume, stop).

## Host adapter obligations

A host that shows the layer must:

1. Place `GuideHost` above its navigator, over the whole app. The pane brings
   its own `Overlay` for its tooltips, and the ring takes no tap.
2. Implement `GuideWords` in the language of its reader.
3. Make a new `GuideSessionState` only when something a person sees changed:
   the layer is built for each of them.
4. Ask the reader before typed work is lost: `GuideNavigator.open` is told
   (`ask`) that something is typed on the page, and answers false when the
   reader stays.
5. Say whether anything may move: the reader's own setting for reduced motion
   counts.
6. Keep `ControlNames` the same for as long as the layer lives, and use the
   same names in what it records.

A host that records must also:

7. Hand each pointer over its app to `ControlCapture`, put the dispatcher of its
   `guideListener` into an `Actions` around the app, and call `attach` and
   `detach` with the life of that layer.
8. Say when a page was opened (`screenOpened`), give its navigator a
   `WindowObserver`, and report each command before it runs and when it ended
   (`commandStarted`, `commandEnded`). After a command that succeeded it calls
   `typedText.saved`.
9. List in its registry every action of `CaptureActions`, and keep the values of
   fields to recordings a person started for that.
10. Place `RecordingBar` over its whole screen, above its navigator.

Colours and text styles come from the host's `Theme`; the few distances and
corners are in `lib/src/guide_sizes.dart`. `test/invented_app.dart` is a whole
host of two pages, `test/captured_shop.dart` the same with a recorder.

## Dependencies and licence

Runtime: Flutter and `deskilo_task_recording`. No state management, no router,
no `package:deskilo`; `test/independence_test.dart` pins this. The package is
part of the repository and carries its licence (AGPL-3.0-or-later, see the root
`LICENSE` and `LICENSE-EXCEPTIONS.md`); every source file has the SPDX line.

## Independent evidence

The package resolves and tests without the app. CI runs `flutter test` in this
directory (`.github/workflows/quality.yml`, step "Tests of the task guide UI
package").
