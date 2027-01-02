// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first thing a business wants to have done, by what kind of business it
// is, and the few steps of the setup guide before it. The table here
// is the one table: the server's `setup_goal_table()` is generated from it,
// and a test holds the two equal. Pure Dart.
import 'dart:convert';

import '../../../core/failure/app_failure.dart' show TypedRefusal;
import 'known_business_kind.dart';
import 'setup_status.dart';
import 'setup_step_id.dart';
import 'workspace_feature.dart';

/// The setting that holds the owner's choice of the first goal: the code of a goal, 'none', or empty for the suggestion.
const setupGoalSettingKey = 'business.first_goal';

/// A first goal, with the [steps] that come before it.
enum SetupGoal {
  invoice('invoice', WorkspaceFeature.invoicing, [SetupStepId.legalIdentity, SetupStepId.paymentMethods]),
  classBooking('class_booking', WorkspaceFeature.sessions, [SetupStepId.sessionServices, SetupStepId.sessionTimetable, SetupStepId.memberRights]),
  appointment('appointment', WorkspaceFeature.sessionAppointments, [SetupStepId.sessionServices, SetupStepId.sessionPractitioners, SetupStepId.memberRights]),
  placeBooking('place_booking', WorkspaceFeature.placeBooking, [SetupStepId.places, SetupStepId.pricing, SetupStepId.memberRights]),
  membershipFee('membership_fee', WorkspaceFeature.subscriptionInvoices, [SetupStepId.pricing, SetupStepId.invite]),
  quote('quote', WorkspaceFeature.customerQuotes, [SetupStepId.legalIdentity]),
  time('time', WorkspaceFeature.projectTime, []);

  const SetupGoal(this.code, this.needs, this.steps);

  /// The goal as the server names it.
  final String code;

  /// The function the goal is about; a business without it has another goal.
  final WorkspaceFeature needs;

  /// What has to be set before the goal can be reached, in order; empty for a goal no step of the guide leads to.
  final List<SetupStepId> steps;

  /// Whether members book here, and so need the right to it.
  bool get membersBook => steps.contains(SetupStepId.memberRights);

  /// The goal [code] names; null for one this app does not know.
  static SetupGoal? fromCode(String? code) {
    for (final goal in values) {
      if (goal.code == code) return goal;
    }
    return null;
  }
}

/// The first goal of a business and how far it is from it.
class SetupFirstGoal {
  const SetupFirstGoal({required this.goal, required this.steps, required this.reached, SetupGoalAnswer? can})
    : can = reached ? null : can;

  final SetupGoal goal;

  /// The steps before the goal that apply to the business, three at most.
  final List<SetupStepStatus> steps;

  /// Whether it has happened: the invoice is issued, the class is booked.
  final bool reached;

  /// Whether it can be done now; null once it has happened, and where nobody
  /// says it: an older server, or the app's own table.
  final SetupGoalAnswer? can;

  /// How many of [steps] a person has set.
  int get done => steps.where((s) => s.settled).length;

  /// This goal with the [answer] to whether it can be done now.
  SetupFirstGoal answered(SetupGoalAnswer answer) =>
      SetupFirstGoal(goal: goal, steps: steps, reached: reached, can: answer);

  /// This goal with its steps as [among] has them; null when none is left. One without steps of its own stays, and so does
  /// one that is [kept] whatever is left: the owner's choice.
  SetupFirstGoal? withStepsOf(List<SetupStepStatus> among, {bool kept = false}) {
    final ids = {for (final s in steps) s.step};
    final left = [
      for (final id in ids)
        for (final s in among)
          if (s.step == id) s,
    ];
    if (left.isEmpty && ids.isNotEmpty && !kept) return null;
    return SetupFirstGoal(goal: goal, steps: left, reached: reached, can: can);
  }
}

/// The goals a business can choose from, and what its owner chose.
class SetupGoalChoices {
  const SetupGoalChoices({this.goals = const [], this.chosen = false, this.none = false, this.next});

  /// The goals whose function is on, the usual ones of the kind first; empty from a server that offers no choice, and then
  /// nobody is asked.
  final List<SetupGoal> goals;

  /// Whether the goal that counts is the owner's own choice; false for the one the kind suggests.
  final bool chosen;

  /// Whether the owner wants no goal in the guide any more.
  final bool none;

  /// The goal to go on with once the one that counts has happened; null before, and when every one of [goals] has.
  final SetupGoal? next;
}

/// The server took a chosen goal no longer: its function is off by now, or it knows no such goal.
class SetupGoalOff implements TypedRefusal {
  const SetupGoalOff();
}

/// The goal the guide suggests to a business of the main kind [kind] at [status]: the one that counts while the owner has
/// chosen none, else the first of the kind's own that there is to choose; null when there is none.
SetupGoal? suggestedSetupGoal(KnownBusinessKind? kind, SetupStatus status) => status.goalChoices.chosen
    ? _orderOf(kind).where(status.goalChoices.goals.contains).firstOrNull
    : status.firstGoal?.goal;

/// The goals of a business that has not said its kind, or one this app does
/// not know.
const List<SetupGoal> _usualOrder = [
  SetupGoal.placeBooking,
  SetupGoal.classBooking,
  SetupGoal.appointment,
  SetupGoal.invoice,
  SetupGoal.membershipFee,
];

/// The goals of a business of the main kind [kind], the likeliest first.
List<SetupGoal> _orderOf(KnownBusinessKind? kind) => switch (kind) {
  KnownBusinessKind.shop => const [SetupGoal.invoice],
  KnownBusinessKind.service ||
  KnownBusinessKind.freelancer => const [SetupGoal.invoice, SetupGoal.quote, SetupGoal.time],
  KnownBusinessKind.studio => const [SetupGoal.classBooking, SetupGoal.appointment, SetupGoal.invoice],
  KnownBusinessKind.practice ||
  KnownBusinessKind.salon => const [SetupGoal.appointment, SetupGoal.classBooking, SetupGoal.invoice],
  KnownBusinessKind.coworking => const [SetupGoal.placeBooking, SetupGoal.membershipFee, SetupGoal.invoice],
  KnownBusinessKind.association => const [SetupGoal.membershipFee, SetupGoal.invoice, SetupGoal.placeBooking],
  null => _usualOrder,
};

/// The first goal of a business of the main kind [kind] whose guide stands at
/// [status]: the first of the kind's goals whose function is among [features]
/// and that has a step that applies; null when none is. [reached] names the
/// goals known to have happened; a place booked is read from the guide itself.
/// A [chosen] goal whose function is on comes before the kind's own, whether a step of it applies or not.
SetupFirstGoal? setupGoalFor(
  KnownBusinessKind? kind,
  SetupStatus status, {
  required Set<WorkspaceFeature> features,
  Set<SetupGoal> reached = const {},
  SetupGoal? chosen,
}) {
  final applying = [
    for (final s in status.steps)
      if (s.state != SetupStepState.notApplicable) s,
  ];
  for (final goal in [?chosen, ..._orderOf(kind)]) {
    if (!features.contains(goal.needs)) continue;
    final steps = [
      for (final id in goal.steps)
        for (final s in applying)
          if (s.step == id.wire) s,
    ];
    if (steps.isEmpty && goal.steps.isNotEmpty && goal != chosen) continue;
    return SetupFirstGoal(goal: goal, steps: steps, reached: _hasHappened(goal, status, reached));
  }
  return null;
}

/// Whether [goal] is among [reached] or, for a place booked, whether the guide at [status] says so.
bool _hasHappened(SetupGoal goal, SetupStatus status, Set<SetupGoal> reached) =>
    reached.contains(goal) ||
    goal == SetupGoal.placeBooking &&
        status.steps.any((s) => s.step == SetupStepId.firstBooking.wire && s.state == SetupStepState.ready);

/// The first goal and what there is to choose from, as the server's `setup_first_goal()` answers it, for a business whose
/// stored choice is [wish]: the code of a goal, 'none', or empty for the suggestion of its [kind].
(SetupFirstGoal?, SetupGoalChoices) setupGoalWished(
  KnownBusinessKind? kind,
  SetupStatus status, {
  required String wish,
  required Set<WorkspaceFeature> features,
  Set<SetupGoal> reached = const {},
}) {
  final goals = [
    for (final goal in {..._orderOf(kind), ...SetupGoal.values})
      if (features.contains(goal.needs)) goal,
  ];
  if (wish == 'none') return (null, SetupGoalChoices(goals: goals, chosen: goals.isNotEmpty, none: goals.isNotEmpty));
  final chosen = goals.where((goal) => goal.code == wish).firstOrNull;
  final first = setupGoalFor(kind, status, features: features, reached: reached, chosen: chosen);
  final next = first != null && first.reached
      ? goals.where((goal) => !_hasHappened(goal, status, reached)).firstOrNull
      : null;
  return (first, SetupGoalChoices(goals: goals, chosen: chosen != null, next: next));
}

/// The server's statement of the same table, for a migration.
String setupGoalTableSql() {
  final table = {
    'steps': {
      for (final goal in SetupGoal.values) goal.code: [for (final id in goal.steps) id.wire],
    },
    'needs': {for (final goal in SetupGoal.values) goal.code: goal.needs.dbKey},
    'order': {
      for (final kind in KnownBusinessKind.values) kind.code: [for (final goal in _orderOf(kind)) goal.code],
    },
    'usual_order': [for (final goal in _usualOrder) goal.code],
    'all': [for (final goal in SetupGoal.values) goal.code],
  };
  return '''
create or replace function public.setup_goal_table()
returns jsonb language sql immutable set search_path = public as $_fn
  select $_json${jsonEncode(table)}$_json::jsonb;
$_fn;
revoke execute on function public.setup_goal_table() from public, anon, authenticated;''';
}

// The SQL dollar-quotes, kept out of interpolation.
const _fn = r'$fn$';
const _json = r'$json$';
