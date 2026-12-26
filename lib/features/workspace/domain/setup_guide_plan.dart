// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup guide shows, from the one status it reads: the first goal with
// the step to do next, what can wait until later, and what is done. The list
// and the page beside it on a wide window read the same plan. Pure Dart.
import 'setup_status.dart';

/// The setup guide of one business, as its page lists it.
class SetupGuidePlan {
  const SetupGuidePlan._({
    required this.goal,
    required this.next,
    required this.repairs,
    required this.beside,
    required this.later,
    required this.done,
  });

  /// The plan of a business whose guide stands at [status].
  factory SetupGuidePlan.of(SetupStatus status) {
    final first = status.firstGoal;
    final goal = first == null || first.reached ? null : first;
    final repair = goal == null ? null : status.repairStep;
    final next = goal == null ? null : repair ?? _nextOf(goal, status);
    final ofGoal = {...?goal?.steps.map((s) => s.step), ?next?.step};
    final others = [
      for (final s in status.steps)
        if (s.state != SetupStepState.notApplicable && !ofGoal.contains(s.step)) s,
    ];
    final open = others.where((s) => !s.settled);
    return SetupGuidePlan._(
      goal: goal,
      next: next,
      repairs: repair == null ? null : status.stepOfMissing,
      beside: goal == null ? status.nextStep : next,
      later: [...open.where((s) => s.required), ...open.where((s) => !s.required)],
      done: [...others.where((s) => s.settled)],
    );
  }

  /// The first goal while it is ahead; null once it is reached and for a
  /// business without one.
  final SetupFirstGoal? goal;

  /// The step to do now for [goal]: one of its steps, or the step one of them
  /// waits for; before them the one that repairs what [goal] lacks. Null when
  /// all of them are settled and without a goal.
  final SetupStepStatus? next;

  /// The step that repairs what [goal] lacks, while [next] is on the way to it.
  final SetupStepStatus? repairs;

  /// The step a wide window opens beside the list: [next], or without a goal
  /// the next one of the whole guide.
  final SetupStepStatus? beside;

  /// The steps that can wait, the required ones first, else in the guide's order.
  final List<SetupStepStatus> later;

  /// The settled steps, without those of [goal]: they stand under its heading.
  final List<SetupStepStatus> done;

  /// Whether nothing stands before [goal] any more.
  bool get ready => goal != null && next == null;

  /// The steps of [goal] beside the one to do now.
  List<SetupStepStatus> get othersOfGoal => [
    for (final s in goal?.steps ?? const <SetupStepStatus>[])
      if (s.step != next?.step) s,
  ];

  /// The steps of [goal] nobody has settled yet, in its order.
  List<SetupStepStatus> get openOfGoal => [
    for (final s in goal?.steps ?? const <SetupStepStatus>[])
      if (!s.settled) s,
  ];

  /// The step that waits for [next], one of [goal]'s or [repairs]; null when
  /// [next] is itself the one.
  SetupStepStatus? get waitsForNext {
    final now = next;
    if (repairs case final step?) return step.step == now?.step ? null : step;
    if (now == null || goal!.steps.any((s) => s.step == now.step)) return null;
    return goal!.steps.where((s) => !s.settled).firstOrNull;
  }

  /// Where the way goes on from the page of [step]: the other step of the
  /// goal, or null, which is back to the guide.
  SetupStepStatus? after(String step) {
    if (next case final now? when now.step != step) return now;
    return othersOfGoal.where((s) => s.step != step && !s.settled && s.blockedBy.every((b) => b == step)).firstOrNull;
  }

  /// The step of [goal] to do now. The status names it, except for one that
  /// was once set aside or waits for the operator: that one is shown all the
  /// same, so a goal with an open step always has a next one.
  static SetupStepStatus? _nextOf(SetupFirstGoal goal, SetupStatus status) {
    final open = [
      for (final s in goal.steps)
        if (!s.settled) s,
    ];
    if (open.isEmpty) return null;
    final named = status.nextStep;
    final leads = named != null && open.any((s) => s.step == named.step || _waits(s, named.step, status));
    return leads ? named : open.first;
  }

  /// Whether [step] waits for the step [id], directly or through another.
  static bool _waits(SetupStepStatus step, String id, SetupStatus status) {
    final seen = <String>{};
    final look = [...step.blockedBy];
    while (look.isNotEmpty) {
      final at = look.removeLast();
      if (at == id) return true;
      if (!seen.add(at)) continue;
      look.addAll([
        for (final s in status.steps)
          if (s.step == at) ...s.blockedBy,
      ]);
    }
    return false;
  }
}
