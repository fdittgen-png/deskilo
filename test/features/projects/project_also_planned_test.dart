// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The word beside the hour of an event: what the person has on the projects then already. It counts what overlaps, not
// what touches, names the first and says how many more there are, and holds nobody up.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/projects/domain/also_planned.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// Today at [hour] on the clock of the business, which is in Berlin.
DateTime _at(int hour, [int minute = 0]) => DateTime.utc(2026, DateTime.december, 12, hour - 1, minute);

/// Work of Mia at [hour] for [minutes].
ProjectRow _work(String id, String label, DateTime at, int minutes) => {
  ...entry(id, 'Event', label: label, atTime: at.toIso8601String()),
  'day': '2026-12-12',
  'minutes': minutes,
  'worker': 'm-1',
  'done_on': null,
};

/// A dated event of the domain at [at] for [minutes].
ProjectEntry _dated(String id, DateTime at, int minutes) => ProjectEntry(
  id: id,
  project: 'p-1',
  kind: ProjectKind.event,
  label: id,
  day: '2026-12-12',
  minutes: minutes,
  atTime: at,
);

const _mia = Member(
  id: 'm-1',
  workspaceId: 'ws-1',
  userId: 'u-1',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

/// Opens the form of an event over [door] and chooses nine o'clock for it.
Future<void> _nineOClock(WidgetTester tester, FakeProjectDoor door) async {
  await pumpProjects(
    tester,
    door,
    clock: FixedClock(DateTime.utc(2026, 12, 12, 10)),
    more: [
      myMemberProvider.overrideWith((ref) async => _mia),
      workspaceMembersProvider.overrideWith((ref) async => const [_mia]),
    ],
  );
  await tester.tap(find.byKey(const ValueKey('projects-schedule-event')));
  await settle(tester);
  await tester.enterText(
    find.descendant(of: find.byKey(const ValueKey('project-field-minutes')), matching: find.byType(TextField)),
    '1 h',
  );
  final at = find.byKey(const ValueKey('project-field-at'));
  await tester.ensureVisible(at);
  await settle(tester);
  await tester.tap(at);
  await settle(tester);
  await tester.tap(find.text('OK'));
  await settle(tester);
}

void main() {
  test('two that overlap are said, two that only touch are not, and the first one with how many more', () {
    final entries = [_dated('late', _at(14), 60), _dated('early', _at(13), 120), _dated('other', _at(16), 30)];
    expect(alsoPlanned(entries, start: _at(15), minutes: 60), isNull, reason: 'they only touch');
    final found = alsoPlanned(entries, start: _at(13, 30), minutes: 60);
    expect(found?.first.id, 'early');
    expect(found?.more, 1);
    expect(alsoPlanned(entries, start: _at(16), minutes: 0)?.first.id, 'other', reason: 'without a length: the moment');
  });

  testWidgets('the hour of an event says what the person has then', (tester) async {
    await _nineOClock(tester, FakeProjectDoor(entries: [_work('e-1', 'Site visit', _at(8, 30), 120)]));
    expect(find.text('Also planned: Site visit, 08:30 to 10:30'), findsOneWidget);
  });

  testWidgets('several are the first and how many more; what only touches is not said', (tester) async {
    await _nineOClock(
      tester,
      FakeProjectDoor(
        entries: [
          _work('e-1', 'Site visit', _at(8, 30), 120),
          _work('e-2', 'Call', _at(9), 15),
          _work('e-3', 'Tests', _at(9, 30), 60),
          _work('e-4', 'Lunch talk', _at(10), 60),
        ],
      ),
    );
    expect(find.text('Also planned: Site visit, 08:30 to 10:30, and 2 more'), findsOneWidget);
  });

  testWidgets('work that cannot be read says nothing and blocks nothing', (tester) async {
    await _nineOClock(tester, FakeProjectDoor(entries: const [])..failures['dated'] = Exception('down'));
    expect(find.byKey(const ValueKey('project-also-planned')), findsNothing);
    expect(find.byKey(const ValueKey('project-field-at')), findsOneWidget);
  });
}
