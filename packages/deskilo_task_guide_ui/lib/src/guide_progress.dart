// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_recording/guide_run.dart';

/// Where [run] is among the guide's own steps, from 0; the number of steps
/// once none is left. Advice after a refusal counts as the step it belongs to.
int guideStepIndex(GuideRun run) {
  final steps = run.guide.steps;
  final step = run.current;
  return step == null
      ? steps.length
      : steps.indexWhere(
          (s) => s.id == step.id || s.recovery.any((r) => r.id == step.id),
        );
}

/// The number of the step [run] is at, as a reader counts.
int guideStepNumber(GuideRun run) =>
    (guideStepIndex(run) + 1).clamp(1, run.guide.steps.length);
