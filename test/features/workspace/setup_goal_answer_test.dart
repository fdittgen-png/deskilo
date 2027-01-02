// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the first goal can be done, as the app reads the server's answer:
// the pieces and their steps are the server's own, the step that repairs a
// missing piece comes first, and the demo answers from what its spaces hold.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/workspace/domain/setup_guide_plan.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _step(String id, String state, {List<String> waits = const []}) => {
  'step': id,
  'milestone': 'bookable',
  'required': true,
  'state': state,
  'value': state == 'ready' ? 'set' : 'missing',
  'route': '/setup/step/$id',
  'blocked_by': waits,
};

/// A studio whose timetable is not set and whose class lacks a room.
SetupStatus _studio({bool reached = false, String rooms = 'ready', String missing = 'no_room'}) => SetupStatus.fromJson({
  'first_goal': {
    'goal': 'class_booking',
    'steps': ['session_services', 'session_timetable'],
    'reached': reached,
    'can': {'state': 'missing', 'missing': missing, 'step': null},
  },
  'steps': [
    _step('places', 'needs_configuration'),
    _step('session_services', 'needs_configuration'),
    _step('session_rooms', rooms, waits: [if (rooms == 'blocked') 'places']),
    _step('session_timetable', 'needs_configuration'),
  ],
});

void main() {
  test('the pieces and the steps that repair them are the server\'s', () {
    final sql = File('supabase/schema/functions/setup_goal_missing_steps.sql').readAsStringSync();
    final server = jsonDecode(RegExp(r"'(\{.*?\})'::jsonb", dotAll: true).firstMatch(sql)!.group(1)!);
    expect({for (final p in SetupGoalPiece.values) p.code: p.step?.wire}, server);
  });

  test('the step that repairs what is missing comes first, as setup_goal_next_step has it', () {
    final settled = _studio();
    expect(settled.nextStep?.step, 'session_rooms');
    expect(SetupGuidePlan.of(settled).next?.step, 'session_rooms');
    expect(SetupGuidePlan.of(settled).waitsForNext, isNull);

    final waiting = _studio(rooms: 'blocked');
    expect(waiting.nextStep?.step, 'places');
    expect(SetupGuidePlan.of(waiting).waitsForNext?.step, 'session_rooms');

    expect(_studio(rooms: 'deferred').nextStep?.step, 'session_services', reason: 'set aside: the goal\'s own order');
    expect(_studio(missing: 'no_customer').nextStep?.step, 'session_services', reason: 'no step repairs it');
  });

  test('a piece this app does not know is an open question, and the guide still names the next step', () {
    final status = SetupStatus.fromJson({
      'first_goal': {
        'goal': 'class_booking',
        'steps': ['session_services', 'member_rights'],
        'reached': false,
        'can': {'state': 'missing', 'missing': 'a_piece_of_a_later_server', 'step': 'member_rights'},
      },
      'steps': [_step('session_services', 'ready'), _step('member_rights', 'needs_configuration')],
    });
    expect(status.firstGoal?.can, isA<SetupGoalUnchecked>());
    expect(status.nextStep?.step, 'member_rights');
  });

  test('a goal that has happened lacks nothing', () {
    final status = _studio(reached: true);
    expect(status.firstGoal?.can, isNull);
    expect(status.repairStep, isNull);
  });

  test('the demo answers from what each space holds, and only while its goal is ahead', () async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
    addTearDown(container.dispose);
    final guide = container.read(localSetupRepositoryProvider);
    final said = <String, String?>{};
    for (final space in DemoSpaceKey.values) {
      final goal = (await guide.setupStatus(space.id)).firstGoal;
      if (goal == null) continue;
      expect(goal.can == null, goal.reached, reason: space.name);
      if (goal.can case final answer?) {
        said[space.name] = switch (answer) {
          SetupGoalCan() => 'ready',
          SetupGoalLacks(:final piece) => piece.code,
          SetupGoalUnchecked() => 'unknown',
        };
      }
    }
    // every business a visitor opens is set up and has reached its goal
    expect(said, {'twin': 'no_price'});
  });
}
