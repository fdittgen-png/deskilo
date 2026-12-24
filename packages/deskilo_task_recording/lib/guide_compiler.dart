// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A recording becomes a DRAFT guide.
//
// What the person did becomes what the reader will do; what the server
// answered becomes what the step waits for — the command's successful
// outcomes, as an expectation. An observed refusal is NOT turned into
// proof of success: observations are dropped, and every command step
// gets a recovery instruction for the refusal a reader may meet. Of a
// refused command and its repetition only the last one is asked for. A note
// becomes an instruction the author can edit; a protected or unknown
// screen becomes a manual step that is acknowledged, never verified.
// The source recording is named by its digest and is never changed.
//
// On a generic step the control the person used
// (its recorded target — a string key, its pattern, a route pattern or a
// command's message) and the app message it showed travel with the step,
// so a reader is shown WHERE to act. An unnamed control ("unkeyed") is
// not a target: that step requires manual acknowledgement. A
// screen seam's own steps keep matching their action as before.

import 'action_catalogue.dart';
import 'page_catalogue.dart';
import 'task_guide.dart';
import 'task_recording.dart';
import 'task_recording_codec.dart';

/// The outcomes of [action] that complete a guided command step.
Set<String> successOutcomes(
  ActionSpec action, {
  required ActionRegistry registry,
}) => {
  for (final id in action.outcomes)
    if (registry.outcome(id)?.state
        case ObservationState.confirmed || ObservationState.pending)
      id,
};

/// The place in [steps] of the tap that started the command at [at]: the
/// last one before it on its page. Between them stand only what the tap
/// brought about, a field that was left or another command. Null when the
/// person did something else, or tapped nothing, just before, and when the
/// command stands in the recording in place of its tap.
int? _buttonOf(List<RecordedStep> steps, int at, ActionRegistry registry) {
  if (registry.action(steps[at].action)?.replacesPress ?? false) return null;
  for (var i = at - 1; i >= 0; i--) {
    final step = steps[i];
    if (step.kind == StepKind.observation || step.isAttempt) continue;
    switch (registry.action(step.action)?.generic) {
      case GenericAction.openWindow ||
          GenericAction.closeWindow ||
          GenericAction.commitField:
        continue;
      case GenericAction.tap when step.page == steps[at].page:
        return i;
      default:
        return null;
    }
  }
  return null;
}

/// The places in [steps] a reader need not go through: every attempt that
/// was refused and later repeated, with the taps that led to it and were
/// made again. What was corrected in between stays.
Set<int> _repeatedLater(List<RecordedStep> steps, ActionRegistry registry) {
  final refusedOps = {
    for (final s in steps)
      if (s.kind == StepKind.observation &&
          registry.outcome(s.outcome)?.state == ObservationState.refused)
        s.op,
  };
  final gone = <int>{};
  for (var at = 0; at < steps.length; at++) {
    final attempt = steps[at];
    if (!attempt.isAttempt || !refusedOps.contains(attempt.op)) continue;
    final again = steps.indexWhere(
      (s) =>
          s.isAttempt &&
          s.action == attempt.action &&
          s.target == attempt.target &&
          s.page == attempt.page,
      at + 1,
    );
    if (again < 0) continue;
    gone.add(at);
    var before = _buttonOf(steps, at, registry);
    if (before == null) continue;
    gone.add(before);
    // The way to the button (a menu, a dialog) was gone a second time too.
    var later = _buttonOf(steps, again, registry);
    while (before != null && later != null && later > at) {
      if (steps[before].target != steps[later].target) break;
      gone.add(before);
      before = _buttonOf(steps, before, registry);
      later = _buttonOf(steps, later, registry);
    }
  }
  return gone;
}

/// The control that started the command at [at] in [steps], by its name. Null
/// also when the person typed after the last tap: then a key sent the command.
String? _anchorOf(List<RecordedStep> steps, int at, ActionRegistry registry) {
  final button = _buttonOf(steps, at, registry);
  if (button == null) return null;
  bool isTyping(RecordedStep s) =>
      registry.action(s.action)?.generic == GenericAction.commitField;
  if (steps.getRange(button + 1, at).any(isTyping)) return null;
  final target = steps[button].target;
  return registry.namesControl(target) ? target : null;
}

/// The page of [step]; a recording made before steps named theirs stays on
/// the page [before] until it opens another.
String? _pageOf(
  RecordedStep step,
  String? before, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) {
  if (step.page case final page?) return page;
  if (registry.action(step.action)?.generic == GenericAction.openScreen) {
    return pages.pageOpened(step.target, step.payload.values);
  }
  return pages.pageOfSurface(step.surface) ?? before;
}

/// What the reader does for the recorded action [step] of [spec]; a command
/// waits for its success and has one advice for a refusal.
GuideStep _performStep(
  String id,
  RecordedStep step,
  ActionSpec spec, {
  required String? destination,
  required String? anchor,
  required ActionRegistry registry,
}) {
  final label = step.payload.values['label'];
  return GuideStep(
    id: id,
    kind: GuideStepKind.perform,
    destination: destination,
    action: spec.id,
    // Retain both generic control keys and registered field identifiers.
    // The player maps registered fields to their real control keys.
    target: step.target == registry.unnamedControl ? null : step.target,
    anchor: anchor,
    label: registry.isLabel(label) ? label : null,
    expectedOutcomes: spec.isCommand
        ? successOutcomes(spec, registry: registry)
        : const {},
    recovery: [
      if (spec.isCommand)
        GuideStep(
          id: '${id}r1',
          kind: GuideStepKind.instruction,
          destination: destination,
        ),
    ],
  );
}

/// Compiles [recording] into a draft guide. It may hold more steps than a
/// guide can keep ([GuideLimits.maxSteps]): the author then chooses. The
/// actions of [registry] and the [pages] of the host say what each step is.
TaskGuide compileGuide(
  TaskRecording recording, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) {
  final steps = <GuideStep>[];
  String nextId() => 'g${steps.length + 1}';
  String? destination;
  final gone = _repeatedLater(recording.steps, registry);
  for (final (at, step) in recording.steps.indexed) {
    destination = _pageOf(step, destination, registry: registry, pages: pages);
    if (gone.contains(at)) continue;
    switch (step.kind) {
      case StepKind.action:
        final spec = registry.action(step.action);
        if (spec?.generic
            case GenericAction.openWindow || GenericAction.closeWindow) {
          continue;
        }
        if (spec == null ||
            (spec.softTargets && !registry.isOneTarget(step.target))) {
          steps.add(
            GuideStep(
              id: nextId(),
              kind: GuideStepKind.manual,
              destination: destination,
            ),
          );
          continue;
        }
        steps.add(
          _performStep(
            nextId(),
            step,
            spec,
            destination: destination,
            anchor: spec.isCommand
                ? _anchorOf(recording.steps, at, registry)
                : null,
            registry: registry,
          ),
        );
      case StepKind.observation:
        // What the server answered then is not what it will answer now.
        break;
      case StepKind.annotation:
        steps.add(
          GuideStep(
            id: nextId(),
            kind: GuideStepKind.instruction,
            text: step.note,
            destination: destination,
          ),
        );
      case StepKind.excluded:
        steps.add(
          GuideStep(
            id: nextId(),
            kind: GuideStepKind.manual,
            manualCategory: step.protectedCategory,
            destination: destination,
          ),
        );
      case StepKind.unrecorded:
        steps.add(
          GuideStep(
            id: nextId(),
            kind: GuideStepKind.manual,
            destination: destination,
          ),
        );
    }
  }
  return TaskGuide(
    actionContractVersion: recording.actionContractVersion,
    title: recording.title,
    sourceDigest: recording.kind == RecordingKind.edited
        ? recording.sourceDigest
        : recordingDigest(recording),
    steps: steps,
  );
}
