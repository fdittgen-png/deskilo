// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guides of this app: what the recording package knows about guides, bound
// once to the actions and the pages of this build, so that nobody who reads,
// makes or edits a guide has to name the two.
import 'package:deskilo_task_recording/guide_codec.dart' as core;
import 'package:deskilo_task_recording/guide_compiler.dart' as core;
import 'package:deskilo_task_recording/guide_destination.dart' as core;
import 'package:deskilo_task_recording/guide_edits.dart' as core;
import 'package:deskilo_task_recording/guide_run.dart' as core;
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:deskilo_task_recording/task_recording.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/action_registry.dart';
import '../domain/page_catalogue.dart';

export 'package:deskilo_task_recording/guide_codec.dart' hide decodeGuideText;
export 'package:deskilo_task_recording/guide_edits.dart'
    show canJoin, withAdvice;
export 'package:deskilo_task_recording/guide_run.dart' hide GuideRun;

/// One person following one guide of this app.
class GuideRun extends core.GuideRun {
  GuideRun(super.guide) : super(registry: recorderRegistry);
}

/// Reads the guide in [text]; a file that is refused is noted in the log, by
/// the kind of its fault and never by its words.
core.GuideDecodeResult decodeGuideText(
  String text, {
  GuideLimits limits = const GuideLimits(),
}) => core.decodeGuideText(
  text,
  registry: recorderRegistry,
  pages: pageCatalogue,
  limits: limits,
  onRefused: _noteRefusal,
);

/// Notes in the log that a file was refused for [issue].
void _noteRefusal(core.GuideIssue issue, Object error, StackTrace stackTrace) {
  if (issue.code == core.GuideIssueCode.notJson) {
    TraceLogger.instance.log(
      TraceLevel.debug,
      'task_recorder',
      'guide_codec: FormatException handled',
      error: error,
      stackTrace: stackTrace,
    );
    return;
  }
  TraceLogger.instance.warn(
    'recorder',
    'guide refused: ${issue.code.name}',
    stackTrace: stackTrace,
  );
}

/// The outcomes of [action] that complete a guided command step.
Set<String> successOutcomes(ActionSpec action) =>
    core.successOutcomes(action, registry: recorderRegistry);

/// Makes a draft guide of [recording].
TaskGuide compileGuide(TaskRecording recording) => core.compileGuide(
  recording,
  registry: recorderRegistry,
  pages: pageCatalogue,
);

/// The page [step] of [steps] is on; null when nothing says so.
String? guideStepRoute(List<GuideStep> steps, GuideStep step) =>
    core.guideStepRoute(
      steps,
      step,
      registry: recorderRegistry,
      pages: pageCatalogue,
    );

/// [guide] with every step's page written into it; null when one has none.
TaskGuide? linkedGuide(TaskGuide guide) => core.linkedGuide(
  guide,
  registry: recorderRegistry,
  pages: pageCatalogue,
);

/// [steps] without the step [id].
List<GuideStep> withoutStep(List<GuideStep> steps, String id) =>
    core.withoutStep(
      steps,
      id,
      registry: recorderRegistry,
      pages: pageCatalogue,
    );

/// [steps] with the step at [from] moved to [to]; unchanged at an end.
List<GuideStep> movedStep(List<GuideStep> steps, int from, int to) =>
    core.movedStep(
      steps,
      from,
      to,
      registry: recorderRegistry,
      pages: pageCatalogue,
    );

/// [steps] with the author's [text] as a step after the one at [index].
List<GuideStep> withNote(List<GuideStep> steps, int index, String text) =>
    core.withNote(
      steps,
      index,
      text,
      registry: recorderRegistry,
      pages: pageCatalogue,
    );

/// [steps] with the step at [index] and the next one joined into one that
/// says [text].
List<GuideStep> joinedSteps(List<GuideStep> steps, int index, String text) =>
    core.joinedSteps(
      steps,
      index,
      text,
      registry: recorderRegistry,
      pages: pageCatalogue,
    );
