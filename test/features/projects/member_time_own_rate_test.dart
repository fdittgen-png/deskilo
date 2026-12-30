// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Time that was refused because the hour of the person has no rate: whoever invoices the work sets it there, and what was
// typed or timed is saved with the same press as before. Everybody else reads the sentence that names who to ask.
import 'package:deskilo/core/demo/data/demo_project_team.dart';
import 'package:deskilo/features/projects/domain/time_draft.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/projects/providers/time_draft_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'member_time_alone_fixture.dart';
import 'projects_fixture.dart';

/// A door with the person on the team, without a rate.
KeepingDoor _unrated() => KeepingDoor(projects: [project()], entries: [place(null)]);

/// Opens the form of new time, fills it and saves: it is refused for the rate that is missing.
Future<void> _refused(WidgetTester tester) async {
  await press(tester, 'member-time-add');
  await fillTime(tester);
  await press(tester, 'member-time-save');
}

/// Expects the open form to hold what [fillTime] typed.
void _typedStays() {
  expect(find.text('1:30'), findsOneWidget);
  expect(find.text('Drew the plan'), findsOneWidget);
}

/// The time the [door] keeps.
Iterable<ProjectRow> _times(KeepingDoor door) => door.entries.where((e) => e['kind'] == 'Time');

/// The drafts of the timer on the page.
TimeDrafts _timer(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(k('member-timer'))).read(timeDraftsProvider(ws)).requireValue.drafts;

void main() {
  testWidgets('the rate is set where it was missed, and the same press saves what was typed', (tester) async {
    final door = _unrated();
    await pumpTime(tester, door);
    await _refused(tester);
    expect(find.text(en.memberTimeNoRateOwn), findsOneWidget);
    expect(find.text(en.memberTimeNoRate), findsNothing);
    await press(tester, 'member-time-set-rate');
    await saveRate(tester, '');
    expect(find.text(en.projectsRequired), findsOneWidget, reason: 'here a rate is needed');
    await saveRate(tester, '95.00');
    expect(door.callsOf('rate').single.$2, {'project': 'p-1', 'id': 't-1', 'sell': '95.00'});
    expect(find.text(en.memberTimeNoRateOwn), findsNothing);
    _typedStays();
    await press(tester, 'member-time-save');
    expect(_times(door).single['label'], 'Drew the plan');
    expect(k('member-time-save'), findsNothing);
  });

  testWidgets('left without a rate the sentence and its button stay, with what was typed', (tester) async {
    final door = _unrated();
    await pumpTime(tester, door);
    await _refused(tester);
    await press(tester, 'member-time-set-rate');
    Navigator.of(tester.element(k('project-team-rate-field'))).pop(false);
    await settle(tester);
    expect(find.text(en.memberTimeNoRateOwn), findsOneWidget);
    expect(k('member-time-set-rate'), findsOneWidget);
    _typedStays();
  });

  testWidgets('a project closed meanwhile and a team that cannot be read are said, and nothing is lost', (tester) async {
    final door = _unrated();
    await pumpTime(tester, door);
    await _refused(tester);
    door.failures['entries'] = Exception('SocketException: Connection reset by peer');
    await press(tester, 'member-time-set-rate');
    expect(k('project-team-rate-field'), findsNothing);
    expect(k('member-time-set-rate'), findsOneWidget, reason: 'it can be tried again');
    _typedStays();
    door
      ..failures.clear()
      ..close('p-1');
    await press(tester, 'member-time-set-rate');
    await saveRate(tester, '95.00');
    expect(find.text(en.projectsClosedNow), findsOneWidget);
    expect(find.text('95.00'), findsOneWidget);
    Navigator.of(tester.element(k('project-team-rate-field'))).pop(false);
    await settle(tester);
    _typedStays();
  });

  testWidgets('a rate set elsewhere meanwhile stands in the form, and the time goes through', (tester) async {
    final door = _unrated();
    await pumpTime(tester, door);
    await _refused(tester);
    door.entries.first['sell'] = 80;
    await press(tester, 'member-time-set-rate');
    expect(find.descendant(of: k('project-team-rate-field'), matching: find.text('80')), findsOneWidget);
    Navigator.of(tester.element(k('project-team-rate-field'))).pop(false);
    await settle(tester);
    _typedStays();
    await press(tester, 'member-time-save');
    expect(_times(door), hasLength(1));
  });

  testWidgets('another refusal after the rate keeps what was typed', (tester) async {
    final door = _unrated();
    await pumpTime(tester, door);
    await _refused(tester);
    await press(tester, 'member-time-set-rate');
    await saveRate(tester, '95.00');
    door.failures['add'] = demoProjectRefused('project', 'closed');
    await press(tester, 'member-time-save');
    expect(find.text(en.memberTimeClosed), findsOneWidget);
    expect(k('member-time-set-rate'), findsNothing);
    _typedStays();
  });

  testWidgets('what was timed waits for its rate, and the timer that runs is not stopped by it', (tester) async {
    final door = _unrated();
    await pumpTime(tester, door);
    await press(tester, 'member-timer-start');
    await press(tester, 'member-timer-stop');
    await press(tester, 'member-timer-finish-${_timer(tester).unsaved.single.id}');
    await tester.enterText(find.descendant(of: k('member-time-label'), matching: find.byType(EditableText)), 'Timed it');
    await press(tester, 'member-time-save');
    expect(find.text(en.memberTimeNoRateOwn), findsWidgets);
    Navigator.of(tester.element(k('member-time-save'))).pop(false);
    await settle(tester);
    await press(tester, 'member-timer-start');
    final before = _timer(tester);
    final running = before.running!.id, waiting = before.unsaved.single;
    expect(waiting.refusal, en.memberTimeNoRateOwn);
    await press(tester, 'member-timer-set-rate-${waiting.id}');
    await saveRate(tester, '95.00');
    final after = _timer(tester);
    expect(after.unsaved.single.label, 'Timed it');
    expect(after.running!.id, running);
    expect((after.unsaved.single.id, after.unsaved.single.refusal), (waiting.id, null));
    expect(find.text(en.memberTimeNoRateOwn), findsNothing);
    await press(tester, 'member-timer-finish-${waiting.id}');
    await press(tester, 'member-time-save');
    expect(_times(door).single['id'], waiting.id);
    expect(_timer(tester).running!.id, running);
    await press(tester, 'member-timer-stop');
  });

  testWidgets('a member who may not invoice is told whom to ask, and sets nothing', (tester) async {
    await pumpTime(tester, _unrated(), permissions: const {WorkspacePermission.recordProjectTime});
    await _refused(tester);
    expect(find.text(en.memberTimeNoRate), findsOneWidget);
    expect(k('member-time-set-rate'), findsNothing);
    _typedStays();
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('it fits ${width.toInt()} px in large text', (tester) async {
      await pumpTime(tester, _unrated(), size: Size(width, 900), text: 2);
      await _refused(tester);
      expect(k('member-time-set-rate'), findsOneWidget);
      await press(tester, 'member-time-set-rate');
      expect(tester.takeException(), isNull);
      expect(k('project-team-rate-field'), findsOneWidget);
    });
  }
}
