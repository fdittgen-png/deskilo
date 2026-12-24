# deskilo_task_guide_ui

What a running task guide shows, as Flutter widgets for any host. Internal,
`publish_to: none`. The guide itself, its steps and its state machine are in
`deskilo_task_recording`; nothing here knows an application.

## What is in the package

- `GuidePane` (`guide_pane.dart`): the step, what stands in its way, the
  buttons, and the list of all steps.
- `GuideBubble` and `GuideBubbleMenu` (`guide_bubble.dart`,
  `guide_bubble_menu.dart`): the circle the pane folds into, and its menu.
- `guideMenuActions` (`guide_menu_actions.dart`): what that menu offers, read
  from the pane, so that both always offer the same.
- `GuideAttention` (`guide_attention.dart`): the ring, the arrow and the flash
  that lead the eye to one control.
- `GuideWords` (`guide_words.dart`): every sentence the widgets show or read
  out, as a question to the host.

Not in the package: every sentence, the search for a control on the page, the
navigation, and the decision what a button does.

## Host adapter obligations

A host that shows these widgets must:

1. Implement `GuideWords` in the language of its reader.
2. Hand `GuidePane` the `GuideRun`, the page of each step (`pageOf`), the page
   the step's button opens (`entry`), and one callback for each thing the
   reader may do. The pane changes nothing itself.
3. Place the layer above its navigator, give the pane an `Overlay` for its
   tooltips, and keep `GuideAttention` out of the way of taps
   (`IgnorePointer`).
4. Say whether anything may move (`GuideAttention.motion`): the reader's own
   setting for reduced motion counts.

Colours and text styles come from the host's `Theme`; the few distances and
corners are in `lib/src/guide_sizes.dart`.

## Dependencies and licence

Runtime: Flutter and `deskilo_task_recording`. No state management, no router,
no `package:deskilo`; `test/independence_test.dart` pins this. The package is
part of the repository and carries its licence (AGPL-3.0-or-later, see the root
`LICENSE` and `LICENSE-EXCEPTIONS.md`); every source file has the SPDX line.

## Independent evidence

The package resolves and tests without the app. CI runs `flutter test` in this
directory (`.github/workflows/quality.yml`, step "Tests of the task guide UI
package").
