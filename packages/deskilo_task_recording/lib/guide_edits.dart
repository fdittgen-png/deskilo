// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an author may do to the steps of a guide: delete, move, add a note,
// join two. Pure, so the editor only has to show it. No edit makes a step
// say or wait for something its action does not have, and none moves a step
// that stays to another page.

import 'action_catalogue.dart';
import 'guide_destination.dart';
import 'page_catalogue.dart';
import 'task_guide.dart';

/// [steps] with each page written into its step. A step without a page of its
/// own is on the page of the step before it, so taking that one away or
/// moving it would silently send the step somewhere else.
List<GuideStep> _pinnedSteps(
  List<GuideStep> steps,
  ActionRegistry registry,
  PageCatalogue pages,
) => [
  for (final step in steps)
    switch (guideStepRoute(steps, step, registry: registry, pages: pages)) {
      final page? when step.destination == null && pages.holds(page) =>
        step.copyWith(destination: page),
      _ => step,
    },
];

/// [steps] without the step [id].
List<GuideStep> withoutStep(
  List<GuideStep> steps,
  String id, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) => [
  for (final step in _pinnedSteps(steps, registry, pages))
    if (step.id != id) step,
];

/// [steps] with the step at [from] moved to [to]; unchanged at an end.
List<GuideStep> movedStep(
  List<GuideStep> steps,
  int from,
  int to, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) {
  if (to < 0 || to >= steps.length) return steps;
  final moved = _pinnedSteps(steps, registry, pages);
  return moved..insert(to, moved.removeAt(from));
}

/// [steps] with the author's [text] as a step of its own after the step at
/// [index], on the same page.
List<GuideStep> withNote(
  List<GuideStep> steps,
  int index,
  String text, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) {
  final pinned = _pinnedSteps(steps, registry, pages);
  return pinned..insert(
    index + 1,
    GuideStep(
      id: _freeId('g', [for (final s in steps) s.id]),
      kind: GuideStepKind.instruction,
      text: text,
      destination: pinned[index].destination,
    ),
  );
}

/// [command] with the author's [text] as one more advice after a refusal.
GuideStep withAdvice(GuideStep command, String text) => command.copyWith(
  recovery: [
    ...command.recovery,
    GuideStep(
      id: _freeId('${command.id}r', [for (final a in command.recovery) a.id]),
      kind: GuideStepKind.instruction,
      text: text,
      destination: command.destination,
    ),
  ],
);

/// Whether [first] and [second] can become one step: one step waits for one
/// result, and what only the person may do on a protected page stays apart.
bool canJoin(GuideStep first, GuideStep second) =>
    !(first.isCommand && second.isCommand) &&
    first.manualCategory == null &&
    second.manualCategory == null;

/// [steps] with the step at [index] and the next one as a single step that
/// says [text]. What the player waits for is kept: the command of the two,
/// else the later thing to do.
List<GuideStep> joinedSteps(
  List<GuideStep> steps,
  int index,
  String text, {
  required ActionRegistry registry,
  required PageCatalogue pages,
}) {
  final pinned = _pinnedSteps(steps, registry, pages);
  final first = pinned[index];
  final second = pinned.removeAt(index + 1);
  final performed = [second, first].where((s) => s.kind == GuideStepKind.perform);
  final kept =
      performed.where((s) => s.isCommand).firstOrNull ??
      performed.firstOrNull ??
      first;
  pinned[index] = kept.copyWith(
    text: text,
    optional: first.optional && second.optional,
  );
  return pinned;
}

/// An id of [prefix] and a number above every one in [taken].
String _freeId(String prefix, List<String> taken) {
  var last = 0;
  for (final id in taken) {
    final number = int.tryParse(id.substring(prefix.length.clamp(0, id.length)));
    if (number != null && number > last) last = number;
  }
  return '$prefix${last + 1}';
}
