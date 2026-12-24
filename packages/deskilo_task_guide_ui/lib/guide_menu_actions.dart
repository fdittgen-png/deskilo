// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_recording/guide_run.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';

import 'guide_bubble_menu.dart';
import 'guide_pane.dart';
import 'src/guide_progress.dart';

/// What the circle's menu offers while [pane] is folded away: the pane's own
/// actions, under the same conditions as its buttons, and [onUnfold], which
/// opens the pane again.
List<GuideBubbleAction> guideMenuActions(
  GuidePane pane, {
  required VoidCallback onUnfold,
}) {
  final GuidePane(:run, :words, :entry) = pane;
  final step = run.current;
  final running = run.state == GuideRunState.running;
  final waiting =
      step != null && run.statusOf(step.id) == GuideStepStatus.waiting;
  return [
    GuideBubbleAction(
      id: 'open',
      icon: Icons.open_in_full,
      label: words.restore(
        guideStepNumber(run),
        run.guide.steps.length,
      ),
      perform: onUnfold,
    ),
    if (run.state == GuideRunState.paused && pane.canResume)
      GuideBubbleAction(
        id: 'resume',
        icon: Icons.play_arrow,
        label: words.resume,
        perform: pane.onResume,
      ),
    if (running && step != null && !pane.blocked)
      GuideBubbleAction(
        id: 'show-me',
        icon: Icons.near_me_outlined,
        label: words.showMe,
        perform: () => pane.onOpenStep(step),
      ),
    if (running && step != null && !pane.blocked && entry != null)
      GuideBubbleAction(
        id: 'go-to-page',
        icon: Icons.open_in_new,
        label: words.page(entry),
        perform: () => pane.onOpenStep(step),
      ),
    if (running && step != null && step.kind != GuideStepKind.perform)
      GuideBubbleAction(
        id: 'done',
        icon: Icons.check,
        label: words.done,
        perform: pane.onDone,
      ),
    if (running && step != null && !waiting)
      GuideBubbleAction(
        id: 'skip',
        icon: Icons.skip_next,
        label: words.skip(step),
        perform: pane.onSkip,
      ),
    if (running && guideStepIndex(run) > 0 && !waiting)
      GuideBubbleAction(
        id: 'back',
        icon: Icons.undo,
        label: words.back,
        perform: pane.onBack,
      ),
    GuideBubbleAction(
      id: 'stop',
      icon: Icons.stop_circle_outlined,
      label: words.stop,
      perform: pane.onStop,
    ),
  ];
}
