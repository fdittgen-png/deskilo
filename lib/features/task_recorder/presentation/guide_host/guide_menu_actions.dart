// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';

import '../../guide/app_guides.dart';
import '../../guide/guide_session.dart';

/// What the circle's menu offers for [run]: the pane's own actions, under the
/// same conditions as its buttons. [entry] is the page the step's button
/// opens, null where there is none.
List<GuideBubbleAction> guideMenuActions({
  required GuideWords words,
  required GuideRun run,
  required GuideSession session,
  required int mainIndex,
  required bool canResume,
  required bool blocked,
  required String? entry,
  required VoidCallback onUnfold,
  required ValueChanged<GuideStep> onOpenStep,
}) {
  final step = run.current;
  final steps = run.guide.steps;
  final running = run.state == GuideRunState.running;
  final waiting =
      step != null && run.statusOf(step.id) == GuideStepStatus.waiting;
  return [
    GuideBubbleAction(
      id: 'open',
      icon: Icons.open_in_full,
      label: words.restore(
        (mainIndex + 1).clamp(1, steps.length),
        steps.length,
      ),
      perform: onUnfold,
    ),
    if (run.state == GuideRunState.paused && canResume)
      GuideBubbleAction(
        id: 'resume',
        icon: Icons.play_arrow,
        label: words.resume,
        perform: session.resume,
      ),
    if (running && step != null && !blocked)
      GuideBubbleAction(
        id: 'show-me',
        icon: Icons.near_me_outlined,
        label: words.showMe,
        perform: () => onOpenStep(step),
      ),
    if (running && step != null && !blocked && entry != null)
      GuideBubbleAction(
        id: 'go-to-page',
        icon: Icons.open_in_new,
        label: words.page(entry),
        perform: () => onOpenStep(step),
      ),
    if (running && step != null && step.kind != GuideStepKind.perform)
      GuideBubbleAction(
        id: 'done',
        icon: Icons.check,
        label: words.done,
        perform: session.acknowledge,
      ),
    if (running && step != null && !waiting)
      GuideBubbleAction(
        id: 'skip',
        icon: Icons.skip_next,
        label: words.skip(step),
        perform: session.skip,
      ),
    if (running && mainIndex > 0 && !waiting)
      GuideBubbleAction(
        id: 'back',
        icon: Icons.undo,
        label: words.back,
        perform: session.back,
      ),
    GuideBubbleAction(
      id: 'stop',
      icon: Icons.stop_circle_outlined,
      label: words.stop,
      perform: session.stop,
    ),
  ];
}
