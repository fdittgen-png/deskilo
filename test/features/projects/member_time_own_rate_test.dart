// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Time on a project where the hour of the person has no rate: it is taken in as not billable, and the form says so before it
// is saved. Whoever invoices the work can set the rate there; what was typed or timed stays through all of it.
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

/// Somebody who records time and may not invoice.
const _member = {WorkspacePermission.recordProjectTime};

/// A door with the person on the team at [rate], without one where none is given; [before] is a server of before.
KeepingDoor _door({num? rate, bool before = false}) =>
    KeepingDoor(projects: [project()], entries: [place(rate)], before: before);

/// Opens the form of new time and fills it.
Future<void> _typed(WidgetTester tester) async {
  await press(tester, 'member-time-add');
  await fillTime(tester);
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

/// Leaves the form that holds the field or button [name].
Future<void> _leave(WidgetTester tester, String name) async {
  Navigator.of(tester.element(k(name))).pop(false);
  await settle(tester);
}

void main() {
  testWidgets('a member without a rate reads that the time is not billable, and it is taken in', (tester) async {
    final door = _door();
    await pumpTime(tester, door, permissions: _member);
    await _typed(tester);
    expect(find.text(en.memberTimeNotBillable), findsOneWidget);
    expect(k('member-time-set-rate'), findsNothing, reason: 'whoever may not invoice sets no rate');
    await press(tester, 'member-time-save');
    expect(k('member-time-save'), findsNothing);
    expect((_times(door).single['label'], _times(door).single['billable']), ('Drew the plan', false));
    expect(door.callsOf('add').single.$2.keys, isNot(contains('billable')), reason: 'the server decides it');
  });

  testWidgets('with a rate nothing is said of it', (tester) async {
    await pumpTime(tester, _door(rate: 95));
    await _typed(tester);
    expect(find.text(en.memberTimeNotBillable), findsNothing);
    expect(k('member-time-set-rate'), findsNothing);
  });

  testWidgets('it is said once a project without a rate is chosen, and not of another one', (tester) async {
    final door = KeepingDoor(
      projects: [project(), {...project(), 'id': 'p-2', 'title': 'Second house'}],
      entries: [place(95), place(null, id: 't-2', project: 'p-2')],
    );
    await pumpTime(tester, door);
    await _typed(tester);
    expect(find.text(en.memberTimeNotBillable), findsNothing);
    Future<void> choose(String title) async {
      await press(tester, 'member-time-project');
      await tester.tap(find.text(title).last);
      await settle(tester);
    }

    await choose('Second house');
    expect(find.text(en.memberTimeNotBillable), findsOneWidget);
    await choose('${project()['title']}');
    expect(find.text(en.memberTimeNotBillable), findsNothing);
    _typedStays();
  });

  testWidgets('the rate is set beside the line before saving, and what was typed is saved with it', (tester) async {
    final door = _door();
    await pumpTime(tester, door);
    await _typed(tester);
    await press(tester, 'member-time-set-rate');
    await saveRate(tester, '');
    expect(find.text(en.projectsRequired), findsOneWidget, reason: 'here a rate is needed');
    await saveRate(tester, '95.00');
    expect(door.callsOf('rate').single.$2, {'project': 'p-1', 'id': 't-1', 'sell': '95.00'});
    expect(door.callsOf('add'), isEmpty);
    expect(find.text(en.memberTimeNotBillable), findsNothing);
    _typedStays();
    await press(tester, 'member-time-save');
    expect((_times(door).single['label'], _times(door).single['billable']), ('Drew the plan', null));
    expect(k('member-time-save'), findsNothing);
  });

  testWidgets('left without a rate the line and its button stay, and the time is saved without one', (tester) async {
    final door = _door();
    await pumpTime(tester, door);
    await _typed(tester);
    await press(tester, 'member-time-set-rate');
    await _leave(tester, 'project-team-rate-field');
    expect(find.text(en.memberTimeNotBillable), findsOneWidget);
    expect(k('member-time-set-rate'), findsOneWidget);
    _typedStays();
    await press(tester, 'member-time-save');
    expect(_times(door).single['billable'], isFalse);
  });

  testWidgets('two presses at once ask for the rate once', (tester) async {
    await pumpTime(tester, _door());
    await _typed(tester);
    await tester.ensureVisible(k('member-time-set-rate'));
    await tester.tap(k('member-time-set-rate'));
    await tester.tap(k('member-time-set-rate'), warnIfMissed: false);
    await settle(tester);
    expect(k('project-team-rate-field'), findsOneWidget);
  });

  testWidgets('a project closed meanwhile and a team that cannot be read are said, and nothing is lost', (tester) async {
    final door = _door();
    await pumpTime(tester, door);
    await _typed(tester);
    door.failures['entries'] = Exception('SocketException: Connection reset by peer');
    await press(tester, 'member-time-set-rate');
    expect(k('project-team-rate-field'), findsNothing);
    expect(k('member-time-rate-problem'), findsOneWidget);
    expect(k('member-time-set-rate'), findsOneWidget, reason: 'it can be tried again');
    _typedStays();
    door
      ..failures.clear()
      ..close('p-1');
    await press(tester, 'member-time-set-rate');
    expect(k('member-time-rate-problem'), findsNothing);
    await saveRate(tester, '95.00');
    expect(find.text(en.projectsClosedNow), findsOneWidget);
    expect(find.text('95.00'), findsOneWidget);
    await _leave(tester, 'project-team-rate-field');
    _typedStays();
  });

  testWidgets('a rate set elsewhere meanwhile stands in the form, and the time goes through', (tester) async {
    final door = _door();
    await pumpTime(tester, door);
    await _typed(tester);
    door.entries.first['sell'] = 80;
    await press(tester, 'member-time-set-rate');
    expect(find.descendant(of: k('project-team-rate-field'), matching: find.text('80')), findsOneWidget);
    await _leave(tester, 'project-team-rate-field');
    _typedStays();
    await press(tester, 'member-time-save');
    expect(_times(door), hasLength(1));
  });

  testWidgets('a refusal after the rate keeps what was typed', (tester) async {
    final door = _door();
    await pumpTime(tester, door);
    await _typed(tester);
    await press(tester, 'member-time-set-rate');
    await saveRate(tester, '95.00');
    door.failures['add'] = demoProjectRefused('project', 'closed');
    await press(tester, 'member-time-save');
    expect(find.text(en.memberTimeClosed), findsOneWidget);
    _typedStays();
  });

  testWidgets('the words of the timer say it too, and set the rate', (tester) async {
    final door = _door();
    await pumpTime(tester, door);
    await press(tester, 'member-timer-start');
    await press(tester, 'member-timer-describe');
    expect(find.text(en.memberTimeNotBillable), findsOneWidget);
    await press(tester, 'member-time-set-rate');
    await saveRate(tester, '95.00');
    expect(find.text(en.memberTimeNotBillable), findsNothing);
    await _leave(tester, 'member-timer-described');
    await press(tester, 'member-timer-stop');
  });

  testWidgets('a time a server of before refused stays on the device and is simply saved again', (tester) async {
    final door = _door();
    await pumpTime(tester, door);
    await press(tester, 'member-timer-start');
    await press(tester, 'member-timer-stop');
    final id = _timer(tester).unsaved.single.id;
    door.failures['add'] = demoProjectRefused('team', 'no_rate');
    await press(tester, 'member-timer-finish-$id');
    await tester.enterText(find.descendant(of: k('member-time-label'), matching: find.byType(EditableText)), 'Timed it');
    await press(tester, 'member-time-save');
    await _leave(tester, 'member-time-save');
    expect(_timer(tester).unsaved.single.refusal, en.memberTimeNoRate);
    expect(k('member-timer-set-rate-$id'), findsNothing);
    door.failures.clear();
    await press(tester, 'member-timer-finish-$id');
    await tester.enterText(find.descendant(of: k('member-time-label'), matching: find.byType(EditableText)), 'Timed it');
    await press(tester, 'member-time-save');
    expect((_times(door).single['id'], _times(door).single['billable']), (id, false));
    expect(k('member-timer'), findsNothing, reason: 'nothing waits any more');
  });

  for (final (who, permissions) in [
    ('a member', _member),
    ('who invoices the work', {..._member, WorkspacePermission.issueInvoices}),
  ]) {
    testWidgets('a server of before refuses it: $who reads why, and what was typed stays', (tester) async {
      await pumpTime(tester, _door(before: true), permissions: permissions);
      await _typed(tester);
      expect(find.text(en.memberTimeNotBillable), findsNothing, reason: 'that server does not say it');
      await press(tester, 'member-time-save');
      expect(find.text(en.memberTimeNoRate), findsOneWidget);
      _typedStays();
    });
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('it fits ${width.toInt()} px in large text', (tester) async {
      await pumpTime(tester, _door(), size: Size(width, 900), text: 2);
      await _typed(tester);
      expect(find.text(en.memberTimeNotBillable), findsOneWidget);
      await press(tester, 'member-time-set-rate');
      expect(tester.takeException(), isNull);
      expect(k('project-team-rate-field'), findsOneWidget);
    });
  }
}
