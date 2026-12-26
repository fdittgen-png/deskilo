// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rate of a member on a project's team: shown to who may invoice, set in a form of one field, refused at that field.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/projects/presentation/project_team_rate.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The key [name] of the page.
Finder _k(String name) => find.byKey(ValueKey(name));

/// A door with one member on the team, invoiced at [rate] an hour.
FakeProjectDoor _door(num? rate, {bool closed = false}) => FakeProjectDoor(
  projects: [
    {...project(), 'closed_on': closed ? '2026-12-01' : null},
  ],
  entries: [
    {...entry('t-1', 'Partner', label: 'Helper', sell: rate), 'worker': 'member-2'},
    {...entry('e-1', 'Event', label: 'Visit', sell: null), 'worker': 'member-2'},
  ],
);

/// Opens the team of the project over [door], with members' time on when it is [recorded].
Future<void> _team(WidgetTester tester, FakeProjectDoor door, {bool recorded = true}) async {
  await pumpProjects(
    tester,
    door,
    at: Routes.moneyProject('p-1'),
    features: {WorkspaceFeature.standaloneInvoicing, if (recorded) WorkspaceFeature.projectTime},
  );
  await settle(tester);
  await openPart(tester, en.projectsTabTeam);
  await settle(tester);
}

/// Types [rate] into the form of the member and saves.
Future<void> _set(WidgetTester tester, String rate) async {
  await tester.enterText(_k('project-team-rate-field'), rate);
  await tester.tap(_k('project-team-rate-save'));
  await settle(tester);
}

void main() {
  testWidgets('without a rate the line says what the member cannot do, and one field sets it', (tester) async {
    final door = _door(null);
    await _team(tester, door);
    expect(tester.widget<Text>(_k('project-team-rate-t-1')).data, en.projectTeamNoRateYet);
    expect(_k('project-team-rate-e-1'), findsNothing, reason: 'an event has none');
    await tester.tap(_k('project-team-rate-set-t-1'));
    await settle(tester);
    await _set(tester, '0');
    expect(door.callsOf('rate'), isEmpty, reason: 'refused before it is asked');
    final reads = door.callsOf('entries').length;
    await _set(tester, '45.5');
    expect(door.callsOf('rate').single.$2, {'project': 'p-1', 'id': 't-1', 'sell': '45.5'});
    expect(door.callsOf('entries').length, greaterThan(reads), reason: 'the team is read again');
    expect(_k('project-team-rate-field'), findsNothing);
  });

  testWidgets('a refusal stands at the field and what was typed stays; emptied, the rate is taken away', (
    tester,
  ) async {
    final door = _door(45)
      ..failures['rate'] = Refusal(
        code: DkCode.dkg11,
        message: 'too large',
        details: jsonEncode({'field': 'sell', 'reason': 'too_large'}),
      );
    await _team(tester, door);
    expect(tester.widget<Text>(_k('project-team-rate-t-1')).data, contains('45'));
    await tester.tap(_k('project-team-rate-set-t-1'));
    await settle(tester);
    await _set(tester, '99');
    expect(find.text(en.projectsTooLarge), findsOneWidget);
    expect(find.text('99'), findsOneWidget);
    door.failures.clear();
    await _set(tester, '');
    expect(door.callsOf('rate').last.$2, {'project': 'p-1', 'id': 't-1', 'sell': null});
  });

  testWidgets('the form opens on the rate that stands, with the name of the member', (tester) async {
    await _team(tester, _door(45));
    final line = find.byWidgetPredicate((w) => w is ProjectTeamRate && w.entry.id == 't-1');
    final member = tester.widget<ProjectTeamRate>(line).entry;
    unawaited(openProjectTeamRate(tester.element(line), ws, member, 'Bruno'));
    await settle(tester);
    expect(find.textContaining('Bruno'), findsWidgets);
    expect(find.descendant(of: _k('project-team-rate-field'), matching: find.text('45')), findsOneWidget);
  });

  testWidgets('without members\' time the line promises none; a closed project offers no change', (tester) async {
    await _team(tester, _door(null), recorded: false);
    expect(tester.widget<Text>(_k('project-team-rate-t-1')).data, en.projectTeamNoRate);
    expect(_k('project-team-rate-set-t-1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _team(tester, _door(45, closed: true));
    expect(_k('project-team-rate-t-1'), findsOneWidget);
    expect(_k('project-team-rate-set-t-1'), findsNothing);
  });
}
