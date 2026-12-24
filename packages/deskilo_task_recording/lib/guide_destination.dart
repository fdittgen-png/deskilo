// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which page a step of a guide is on, and which control it is done with.

import 'action_catalogue.dart';
import 'page_catalogue.dart';
import 'task_guide.dart';

/// Explicit destinations win. Older guides still resolve from their screen
/// steps. The page of one record stays its pattern; no record is guessed.
String? guideStepRoute(
  List<GuideStep> steps,
  GuideStep step, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) {
  if (step.destination case final destination?) return destination;
  if (pages.pageOfAction(step.action) case final own?) return own;
  final holder = steps.indexWhere(
    (s) => s.id == step.id || s.recovery.any((r) => r.id == step.id),
  );
  if (holder < 0) return null;
  for (var i = holder; i >= 0; i--) {
    final s = steps[i];
    if (s.destination != null) return s.destination;
    if (registry.action(s.action)?.generic == GenericAction.openScreen) {
      return pages.pageOf(s.target);
    }
    if (pages.pageOfAction(s.action) case final named?) return named;
  }
  return null;
}

/// The key of the control the reader needs for [step]: the one its action is
/// done with, else the button its recorded command was started with. Null when
/// the step happens anywhere (the host then only says it).
String? guideStepControl(GuideStep step, {required ActionRegistry registry}) {
  final spec = registry.action(step.action);
  final target = step.target;
  return spec?.control ??
      (target == null ? null : spec?.controlOf?.call(target)) ??
      step.anchor;
}

/// Resolve legacy context once, before playback. A guide with even one
/// unlinked main or recovery step is an editable draft, never a live guide.
TaskGuide? linkedGuide(
  TaskGuide guide, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) {
  GuideStep? resolve(GuideStep step) {
    final page = guideStepRoute(
      guide.steps,
      step,
      registry: registry,
      pages: pages,
    );
    if (page == null || !pages.holds(page)) return null;
    final recovery = <GuideStep>[];
    for (final child in step.recovery) {
      final resolved = resolve(child);
      if (resolved == null) return null;
      recovery.add(resolved);
    }
    return step.copyWith(destination: page, recovery: recovery);
  }

  final steps = <GuideStep>[];
  for (final step in guide.steps) {
    final resolved = resolve(step);
    if (resolved == null) return null;
    steps.add(resolved);
  }
  if (steps.isEmpty) return null;
  return TaskGuide(
    actionContractVersion: guide.actionContractVersion,
    title: guide.title,
    sourceDigest: guide.sourceDigest,
    steps: steps,
  );
}
