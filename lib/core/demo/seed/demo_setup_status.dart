// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The demo's setup status (ADR 0047 §9), by the server's own rules
// (`workspace_setup_status`, 0539, with the acknowledgements of 0545) over
// the shared step catalogue: a step applies when its feature is effective
// (`feature_effective`: on, with every feature it requires on), is
// ready when the space holds what its evidence names (a manual step when
// the owner marked it done), waits for a step it depends on, and an
// optional step the owner set aside reads deferred. A milestone is reached
// when its required steps and those of the milestones before it are. What
// each demo space holds is read from its fixture
// (`data/demo_setup_repository.dart`).
import '../../../features/workspace/domain/known_business_kind.dart';
import '../../../features/workspace/domain/setup_first_goal.dart';
import '../../../features/workspace/domain/setup_status.dart';
import '../../../features/workspace/domain/setup_steps.dart';
import '../../../features/workspace/domain/workspace_feature.dart';

/// The status of a demo space whose features are [flags], whose [ready]
/// steps hold their evidence, and whose [acknowledged] steps the owner set
/// aside or marked done. [country] is the space's: a feature its country
/// does not offer is not effective there (`feature_available_in`, 0486).
/// [kind] is the space's main kind, whose first goal the guide leads to, and
/// [reached] the goals that have happened in it.
SetupStatus demoSetupStatus(
  Map<String, Object?> flags, {
  required Set<String> ready,
  Set<String> acknowledged = const {},
  String? country,
  KnownBusinessKind? kind,
  Set<SetupGoal> reached = const {},
}) {
  final effective = effectiveFeatures(
    resolveEnabledFeatures(flags),
    country: country,
  );
  bool applies(SetupStep s) =>
      (s.feature == null || effective.contains(s.feature)) &&
      (s.alsoNeeds == null || effective.contains(s.alsoNeeds));
  bool done(SetupStep s) => s.evidence == 'manual'
      ? acknowledged.contains(s.id)
      : ready.contains(s.id);
  final byId = {for (final s in setupSteps) s.id: s};
  final steps = [
    for (final s in setupSteps)
      _stepStatus(
        s,
        applies: applies(s),
        done: done(s),
        acknowledged: acknowledged.contains(s.id),
        blockedBy: [
          for (final d in s.dependsOn)
            if (applies(byId[d]!) && !done(byId[d]!)) d,
        ],
      ),
  ];
  final status = SetupStatus(
    steps: steps,
    milestones: [
      for (final (rank, m) in SetupMilestone.values.indexed)
        _milestoneStatus(m, [
          for (final s in steps)
            if (SetupMilestone.values.byName(s.milestone).index <= rank) s,
        ]),
    ],
  );
  return status.withFirstGoal(setupGoalFor(kind, status, reached: reached));
}

SetupStepStatus _stepStatus(
  SetupStep s, {
  required bool applies,
  required bool done,
  required bool acknowledged,
  required List<String> blockedBy,
}) {
  // An approval rule nobody can satisfy holds requests forever: required
  // until it is fixed (0399).
  final required = s.required || (s.id == 'approvals' && !done);
  return SetupStepStatus(
    step: s.id,
    milestone: s.milestone.name,
    required: required,
    route: s.route,
    blockedBy: blockedBy,
    manual: s.evidence == 'manual',
    estimateMinutes: s.estimateMinutes,
    // The owner of a demo space set it up: what the space holds is set, never
    // only the start of a new business.
    value: !applies
        ? null
        : done
        ? SetupStepValue.set
        : SetupStepValue.missing,
    state: !applies
        ? SetupStepState.notApplicable
        : done
        ? SetupStepState.ready
        : blockedBy.isNotEmpty
        ? SetupStepState.blocked
        : !required && acknowledged
        ? SetupStepState.deferred
        : s.actor == SetupActor.operator
        ? SetupStepState.needsOperator
        : SetupStepState.needsConfiguration,
  );
}

/// [m] over [upTo], the steps of it and of the milestones before it.
SetupMilestoneStatus _milestoneStatus(
  SetupMilestone m,
  List<SetupStepStatus> upTo,
) {
  final required = [
    for (final s in upTo)
      if (s.required && s.state != SetupStepState.notApplicable) s,
  ];
  return SetupMilestoneStatus(
    milestone: m.name,
    applies: upTo.any(
      (s) => s.milestone == m.name && s.state != SetupStepState.notApplicable,
    ),
    required: required.length,
    ready: required.where((s) => s.state == SetupStepState.ready).length,
    reached: required.every((s) => s.state == SetupStepState.ready),
  );
}
