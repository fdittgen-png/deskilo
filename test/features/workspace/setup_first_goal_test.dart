// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first goal of a business and the way to it: which goal its kind has,
// what the guide opens next while the goal is not reached, and the app's own
// table where a server names no goal.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/domain/business_shape.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_first_goal.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/setup_steps_for_kind.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every function on.
final _all = WorkspaceFeature.values.toSet();

/// A step of the answer; [value] left out as an older server leaves it out.
Map<String, Object?> _step(
  String step,
  String state, {
  String? value,
  List<String> blockedBy = const [],
  bool required = true,
}) => {
  'step': step,
  'milestone': 'bookable',
  'required': required,
  'state': state,
  'value': ?value,
  'route': '/setup/step/$step',
  'blocked_by': blockedBy,
};

/// The answer of a server with [steps] and, when given, the first [goal].
SetupStatus _answer(List<Map<String, Object?>> steps, {Map<String, Object?>? goal}) => SetupStatus.fromJson({
  'steps': steps,
  'milestones': [
    {'milestone': 'bookable', 'applies': true, 'required': 3, 'ready': 1, 'reached': false},
  ],
  'first_goal': ?goal,
});

/// The first goal as the server words it.
Map<String, Object?> _goal(String goal, List<String> steps, {bool reached = false}) => {
  'goal': goal,
  'steps': steps,
  'done': 0,
  'reached': reached,
};

/// Settings in which the business said it is a [kind].
SettingsSet _said(String kind) {
  final d = SettingDefinition(
    key: businessKindKey,
    type: SettingType.text,
    defaultValue: 'coworking',
    group: 'business',
    scopes: {SettingScope.workspace},
  );
  return SettingsSet({d.key: d}, {d.key: kind}, origins: {d.key: SettingOrigin.workspace});
}

void main() {
  final everything = _answer([
    for (final goal in SetupGoal.values)
      for (final id in goal.steps) _step(id.wire, 'needs_configuration'),
  ]);

  test('each kind has its own first goal; without one, a place booked', () {
    expect(
      {
        for (final k in [...KnownBusinessKind.values, null]) k?.code: setupGoalFor(k, everything, features: _all)?.goal,
      },
      {
        'coworking': SetupGoal.placeBooking,
        'studio': SetupGoal.classBooking,
        'practice': SetupGoal.appointment,
        'salon': SetupGoal.appointment,
        'freelancer': SetupGoal.invoice,
        'shop': SetupGoal.invoice,
        'service': SetupGoal.invoice,
        'association': SetupGoal.membershipFee,
        null: SetupGoal.placeBooking,
      },
    );
  });

  test('a goal none of whose steps applies gives way to the next one', () {
    final noSessions = _answer([
      _step('session_services', 'not_applicable'),
      _step('session_timetable', 'not_applicable'),
      _step('legal_identity', 'ready', value: 'set'),
      _step('payment_methods', 'needs_configuration', value: 'missing'),
    ]);
    final goal = setupGoalFor(KnownBusinessKind.studio, noSessions, features: _all);
    expect(goal?.goal, SetupGoal.invoice);
    expect(goal?.done, 1);
    expect(setupGoalFor(KnownBusinessKind.shop, _answer([_step('basics', 'ready')]), features: _all), isNull);
  });

  test('a goal whose function is off gives way to the next one', () {
    SetupGoal? without(KnownBusinessKind? kind, Set<WorkspaceFeature> off) =>
        setupGoalFor(kind, everything, features: _all.difference(off))?.goal;
    expect(without(KnownBusinessKind.association, {WorkspaceFeature.subscriptionInvoices}), SetupGoal.invoice);
    expect(without(KnownBusinessKind.practice, {WorkspaceFeature.sessionAppointments}), SetupGoal.classBooking);
    expect(without(null, {WorkspaceFeature.placeBooking}), SetupGoal.classBooking);
    expect(without(KnownBusinessKind.shop, {WorkspaceFeature.invoicing}), isNull);
  });

  test('next is the first step before the goal that nobody has set', () {
    final steps = [
      _step('hours', 'needs_configuration', value: 'missing'),
      _step('places', 'ready', value: 'set'),
      _step('pricing', 'ready', value: 'usual'),
    ];
    final open = _answer(steps, goal: _goal('place_booking', ['places', 'pricing']));
    expect(open.firstGoal?.done, 1);
    expect(open.nextStep?.step, 'pricing', reason: 'the usual fees are nobody\'s yet');
    final reached = _answer(steps, goal: _goal('place_booking', ['places', 'pricing'], reached: true));
    expect(reached.nextStep?.step, 'hours', reason: 'the goal is reached: as before');
    expect(_answer(steps).nextStep?.step, 'hours', reason: 'no goal: as before');
  });

  test('a step that waits for another leads to that one', () {
    final status = _answer([
      _step('hours', 'needs_configuration'),
      _step('session_services', 'ready', value: 'set'),
      _step('session_practitioners', 'needs_configuration'),
      _step('session_timetable', 'blocked', blockedBy: ['session_practitioners']),
    ], goal: _goal('class_booking', ['session_services', 'session_timetable']));
    expect(status.nextStep?.step, 'session_practitioners');
  });

  test('a circle of waiting steps and a step set aside leave the rest as it was', () {
    final circle = _answer([
      _step('hours', 'needs_configuration'),
      _step('places', 'blocked', blockedBy: ['pricing']),
      _step('pricing', 'blocked', blockedBy: ['places']),
    ], goal: _goal('place_booking', ['places', 'pricing']));
    expect(circle.nextStep?.step, 'hours');
    final later = _answer([
      _step('hours', 'needs_configuration'),
      _step('invite', 'deferred', value: 'missing', required: false),
    ], goal: _goal('membership_fee', ['invite']));
    expect(later.nextStep?.step, 'hours');
  });

  test('a goal or a step this app does not know is left out', () {
    final steps = [_step('places', 'needs_configuration')];
    expect(_answer(steps, goal: _goal('moon_landing', ['places'])).firstGoal, isNull);
    expect(_answer(steps, goal: _goal('invoice', ['later_step'])).firstGoal, isNull);
    expect(_answer(steps, goal: _goal('invoice', ['later_step', 'places'])).firstGoal?.steps, hasLength(1));
  });

  test('the goal keeps its steps through observed times, and loses those a kind has not', () {
    final status = _answer([
      _step('places', 'needs_configuration'),
      _step('pricing', 'needs_configuration'),
    ], goal: _goal('place_booking', ['places', 'pricing']));
    expect(status.withObserved({'places': (low: 7, high: 9)}).firstGoal?.steps.first.observed?.low, 7);
    expect(status.withoutSteps({'places'}).firstGoal?.steps.single.step, 'pricing');
    expect(status.withoutSteps({'places', 'pricing'}).firstGoal, isNull);
  });

  test('where the server names no goal, the app takes the one of the kind the business said', () async {
    final container = ProviderContainer(
      overrides: [
        localSetupRepositoryProvider.overrideWithValue(FakeLocalSetupRepository(status: everything)),
        currentSettingsProvider.overrideWith((ref) async => _said(KnownBusinessKind.practice.code)),
        enabledFeaturesSyncProvider.overrideWithValue(_all),
        businessShapeProvider.overrideWithValue(
          BusinessShape.of(features: const {}, kindKeepsPlacesOff: false, kinds: const []),
        ),
      ],
    );
    addTearDown(container.dispose);
    final seen = container.listen(visibleSetupStatusProvider('ws-1'), (_, _) {});
    await container.read(currentSettingsProvider.future);
    await container.read(workspaceSetupStatusProvider('ws-1').future);
    await container.pump();
    expect(seen.read().value?.firstGoal?.goal, SetupGoal.appointment);
    expect(seen.read().value?.nextStep?.step, 'session_services');
  });
}
