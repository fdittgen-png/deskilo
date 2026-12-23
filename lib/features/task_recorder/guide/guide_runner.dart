// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2593 - the guide state machine (#1867) lives in
// packages/deskilo_task_recording; the host binds it to its own catalogue.
import 'package:deskilo_task_recording/guide_run.dart' as core;
import 'package:deskilo_task_recording/task_guide.dart' show GuideStep;

import '../domain/action_registry.dart';

export 'package:deskilo_task_recording/guide_run.dart' hide GuideRun;

/// The core state machine, defaulting to Deskilo's catalogue.
class GuideRun extends core.GuideRun {
  GuideRun(super.guide, {super.registry = recorderRegistry});

  /// A tap on a control without a listed name, or a generic step without a
  /// target, happens in many places: it says nothing about a later step.
  @override
  bool identifies(GuideStep step) =>
      step.target != uiUnkeyed &&
      (step.target != null || !(step.action ?? '').startsWith('ui.'));
}
