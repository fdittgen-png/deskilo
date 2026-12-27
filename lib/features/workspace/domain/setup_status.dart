// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2869 (ADR 0047 §4–§6) — the setup status as the app reads it from
// `workspace_setup_status` (0539): every step with its state, and the four
// outcome milestones. The hub shows the one next action for the next
// milestone first, then what that milestone still needs, then what waits,
// what was set aside, what more the space could use, and what is done.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'known_business_kind.dart';
import 'setup_first_goal.dart';
import 'setup_goal_answer.dart';
import 'workspace_feature.dart';

export 'setup_first_goal.dart' show SetupFirstGoal, SetupGoal, SetupGoalChoices, SetupGoalOff, setupGoalSettingKey;
export 'setup_goal_answer.dart';

/// A step's state, as the server words it.
enum SetupStepState {
  ready,
  needsConfiguration,
  blocked,
  needsOperator,
  notApplicable,
  deferred,
  unknown;

  static SetupStepState fromJson(Object? value) => switch (value) {
    'ready' => ready,
    'needs_configuration' => needsConfiguration,
    'blocked' => blocked,
    'needs_operator' => needsOperator,
    'not_applicable' => notApplicable,
    'deferred' => deferred,
    _ => unknown,
  };
}

/// What stands behind a step that applies: nothing yet, what every new business
/// starts with, or what a person set or chose to keep.
enum SetupStepValue {
  missing,
  usual,
  set;

  /// The value the server names; null when it names none, as a server from
  /// before the values does, or one this app does not know.
  static SetupStepValue? fromJson(Object? value) => switch (value) {
    'missing' => missing,
    'usual' => usual,
    'set' => set,
    _ => null,
  };
}

/// One step and where it stands.
class SetupStepStatus {
  const SetupStepStatus({
    required this.step,
    required this.milestone,
    required this.required,
    required this.state,
    required this.route,
    this.value,
    this.blockedBy = const [],
    this.manual = false,
  });

  final String step;
  final String milestone;
  final bool required;
  final SetupStepState state;

  /// Whether a person has set what the step is about; null for a step that
  /// does not apply and from a server that does not say it.
  final SetupStepValue? value;

  /// The in-app screen where it is done.
  final String route;

  /// The steps it waits for.
  final List<String> blockedBy;

  /// A step the server cannot verify: the owner marks it done.
  final bool manual;

  /// Whether the step counts as done: a person set it or keeps its usual
  /// value. Where the server does not say that, a ready step counts.
  bool get settled => value == null
      ? state == SetupStepState.ready
      : value == SetupStepValue.set;

  bool get open =>
      state == SetupStepState.needsConfiguration ||
      state == SetupStepState.blocked ||
      state == SetupStepState.needsOperator;
}

/// A milestone and how far the space is from it.
class SetupMilestoneStatus {
  const SetupMilestoneStatus({
    required this.milestone,
    required this.applies,
    required this.required,
    required this.ready,
    required this.reached,
  });

  final String milestone;
  final bool applies;
  final int required;
  final int ready;
  final bool reached;
}

/// The whole answer.
class SetupStatus {
  const SetupStatus({
    this.steps = const [],
    this.milestones = const [],
    this.firstGoal,
    this.goalChoices = const SetupGoalChoices(),
  });

  final List<SetupStepStatus> steps;
  final List<SetupMilestoneStatus> milestones;

  /// The first thing this business wants to have done, with the steps before
  /// it; null when none fits, when the owner wants none, and from a server
  /// that does not say it.
  final SetupFirstGoal? firstGoal;

  /// What the owner can choose as [firstGoal], and whether they did.
  final SetupGoalChoices goalChoices;

  static SetupStatus fromJson(Object? json) {
    final r = JsonReader.orEmpty(json, context: 'workspace_setup_status');
    final steps = [
      for (final raw in r.list('steps'))
        if (raw is Map) _step(JsonReader.of(raw, context: 'setup step')),
    ];
    return SetupStatus(
      steps: steps,
      firstGoal: _firstGoal(r.raw('first_goal'), steps),
      goalChoices: _goalChoices(r.raw('first_goal')),
      milestones: [
        for (final raw in r.list('milestones'))
          if (raw is Map)
            _milestone(JsonReader.of(raw, context: 'setup milestone')),
      ],
    );
  }

  static SetupStepStatus _step(JsonReader s) {
    final route = s.stringOr('route');
    return SetupStepStatus(
      step: s.stringOr('step'),
      milestone: s.stringOr('milestone'),
      required: s.boolOr('required', fallback: false),
      state: SetupStepState.fromJson(s.stringOrNull('state')),
      value: SetupStepValue.fromJson(s.stringOrNull('value')),
      // Only an in-app route is followed.
      route: route.startsWith('/') ? route : '/workspace-settings',
      blockedBy: s.strings('blocked_by'),
      manual: s.boolOr('manual', fallback: false),
    );
  }

  /// The first goal of the answer, its steps taken from [steps]; null for a
  /// goal this app does not know and for one without a step it knows.
  static SetupFirstGoal? _firstGoal(
    Object? json,
    List<SetupStepStatus> steps,
  ) {
    if (json is! Map) return null;
    final r = JsonReader.of(json, context: 'setup first goal');
    final goal = SetupGoal.fromCode(r.stringOrNull('goal'));
    if (goal == null) return null;
    final ids = r.strings('steps');
    final known = [
      // in the goal's own order, which is not the guide's
      for (final id in ids)
        for (final s in steps)
          if (s.step == id) s,
    ];
    if (known.isEmpty && ids.isNotEmpty) return null;
    return SetupFirstGoal(
      goal: goal,
      steps: known,
      reached: r.boolOr('reached', fallback: false),
      can: SetupGoalAnswer.fromJson(r.raw('can')),
    ).withStepsOf(steps);
  }

  /// What there is to choose from in the answer about the first goal; a goal this app does not know is left out.
  static SetupGoalChoices _goalChoices(Object? json) {
    if (json is! Map) return const SetupGoalChoices();
    final r = JsonReader.of(json, context: 'setup goal choices');
    final chosen = r.boolOr('chosen', fallback: false);
    return SetupGoalChoices(
      goals: [for (final code in r.strings('choices')) ?SetupGoal.fromCode(code)],
      chosen: chosen,
      none: chosen && r.stringOrNull('goal') == null,
      next: SetupGoal.fromCode(r.stringOrNull('next')),
    );
  }

  static SetupMilestoneStatus _milestone(JsonReader m) => SetupMilestoneStatus(
    milestone: m.stringOr('milestone'),
    applies: m.boolOr('applies', fallback: false),
    required: m.intOrNull('required') ?? 0,
    ready: m.intOrNull('ready') ?? 0,
    reached: m.boolOr('reached', fallback: false),
  );

  /// The first milestone this space has chosen and not reached; null when
  /// every one it chose is reached.
  SetupMilestoneStatus? get nextMilestone {
    for (final m in milestones) {
      if (m.applies && !m.reached) return m;
    }
    return null;
  }

  /// Whether the setup is done: the space chose at least one milestone and
  /// reached every one it chose. An answer without milestones says nothing.
  bool get finished => nextMilestone == null && milestones.any((m) => m.applies);

  /// #3076 — the goal the space chose: the last milestone the status marks
  /// as applying, derived, never stored; null when none applies.
  SetupMilestoneStatus? get goal {
    for (final m in milestones.reversed) {
      if (m.applies) return m;
    }
    return null;
  }

  int _rank(String milestone) =>
      milestones.indexWhere((m) => m.milestone == milestone);

  bool _forNext(SetupStepStatus s) {
    final next = nextMilestone;
    return next != null && _rank(s.milestone) <= _rank(next.milestone);
  }

  /// What the next milestone still needs, in guide order.
  List<SetupStepStatus> get toDo => [
    for (final s in steps)
      if (s.required &&
          _forNext(s) &&
          (s.open || s.state == SetupStepState.unknown))
        s,
  ];

  /// The step that repairs what [firstGoal] lacks; null when nothing is
  /// missing, and for a piece no step of this business repairs.
  SetupStepStatus? get stepOfMissing => switch (firstGoal?.can) {
    SetupGoalLacks(:final piece) => steps.where((s) => s.step == piece.step?.wire).firstOrNull,
    _ => null,
  };

  /// Where the owner repairs what [firstGoal] lacks: [stepOfMissing], or the
  /// step that one waits for.
  SetupStepStatus? get repairStep => switch (stepOfMissing) {
    final step? => _openFirst(step),
    null => null,
  };

  /// The step that leads to [firstGoal]: [repairStep], then the first of its steps nobody has
  /// set yet. Null once the goal is reached or its steps are set; a step the
  /// owner set aside for later is left alone.
  SetupStepStatus? get _nextForGoal {
    final goal = firstGoal;
    if (goal == null || goal.reached) return null;
    if (repairStep case final repairs?) return repairs;
    for (final s in goal.steps) {
      if (s.settled || s.state == SetupStepState.deferred) continue;
      if (_openFirst(s) case final open?) return open;
    }
    return null;
  }

  /// [step] when the owner can act on it now; when it waits for another step,
  /// the one it waits for, however far back. Null when that is nothing the
  /// owner can do.
  SetupStepStatus? _openFirst(SetupStepStatus step) {
    final seen = <String>{};
    SetupStepStatus? at = step;
    while (at != null && at.state == SetupStepState.blocked) {
      // A server's list could name a circle; the guide must still open.
      if (!seen.add(at.step)) return null;
      final waitsFor = at.blockedBy.firstOrNull;
      at = steps.where((s) => s.step == waitsFor).firstOrNull;
    }
    return switch (at?.state) {
      SetupStepState.needsConfiguration || SetupStepState.ready => at,
      _ => null,
    };
  }

  /// The one next action: what the first goal still needs, else the first of
  /// [toDo] the owner can act on now, else the first of a later milestone,
  /// else the first optional step.
  SetupStepStatus? get nextStep {
    if (_nextForGoal case final step?) return step;
    for (final s in toDo) {
      if (s.state == SetupStepState.needsConfiguration) return s;
    }
    return [...later, ...optional].firstOrNull;
  }

  /// Steps that wait for another step or for the operator, outside [toDo].
  List<SetupStepStatus> get waiting => [
    for (final s in steps)
      if (!toDo.contains(s) &&
          (s.state == SetupStepState.blocked ||
              s.state == SetupStepState.needsOperator ||
              s.state == SetupStepState.unknown))
        s,
  ];

  List<SetupStepStatus> get deferred => [
    for (final s in steps)
      if (s.state == SetupStepState.deferred) s,
  ];

  /// What a later milestone needs, still open.
  List<SetupStepStatus> get later => [
    for (final s in steps)
      if (s.required &&
          !toDo.contains(s) &&
          s.state == SetupStepState.needsConfiguration)
        s,
  ];

  /// What more the space could use: open steps no milestone waits for.
  List<SetupStepStatus> get optional => [
    for (final s in steps)
      if (!s.required && s.state == SetupStepState.needsConfiguration) s,
  ];

  /// This status with the first goal of a business whose main kind is
  /// [kindCode] (null: it has not said one) with [features], from the app's
  /// own table. [reached] names the goals known to have happened. With a
  /// [wish], the stored choice, what there is to choose from is told as well;
  /// without one it stays what it was.
  SetupStatus withGoalOfKind(
    String? kindCode, {
    required Set<WorkspaceFeature> features,
    Set<SetupGoal> reached = const {},
    String? wish,
  }) {
    final kind = KnownBusinessKind.fromCode(kindCode);
    final (first, choices) = wish == null
        ? (setupGoalFor(kind, this, features: features, reached: reached), goalChoices)
        : setupGoalWished(kind, this, wish: wish, features: features, reached: reached);
    return SetupStatus(steps: steps, milestones: milestones, goalChoices: choices, firstGoal: first);
  }

  /// #2869 — steps outside the levels the owner chose. The server marks a
  /// step `not_applicable` only when its feature is off (0539), so these
  /// are not in the plan: no milestone counts them and no group above
  /// lists them. The guide offers them, folded, under "Add more to your
  /// space", and every counter of the plan stays what it was.
  List<SetupStepStatus> get addable => [
    for (final s in steps)
      if (s.state == SetupStepState.notApplicable) s,
  ];

  List<SetupStepStatus> get done => [
    for (final s in steps)
      if (s.state == SetupStepState.ready) s,
  ];
}
