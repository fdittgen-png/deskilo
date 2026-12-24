# deskilo_task_guide_ui

What a running task guide shows, as Flutter widgets for any host. Internal,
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
- `GuideSessionState` and `GuidePauseReason` (`guide_session_state.dart`): what
  a session says of the guide that is open.

Not in the package: every sentence, the host's router and its session, and the
rule whether a person may follow a guide.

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

Colours and text styles come from the host's `Theme`; the few distances and
corners are in `lib/src/guide_sizes.dart`. `test/invented_app.dart` is a whole
host of two pages.

## Dependencies and licence

Runtime: Flutter and `deskilo_task_recording`. No state management, no router,
no `package:deskilo`; `test/independence_test.dart` pins this. The package is
part of the repository and carries its licence (AGPL-3.0-or-later, see the root
`LICENSE` and `LICENSE-EXCEPTIONS.md`); every source file has the SPDX line.

## Independent evidence

The package resolves and tests without the app. CI runs `flutter test` in this
directory (`.github/workflows/quality.yml`, step "Tests of the task guide UI
package").
