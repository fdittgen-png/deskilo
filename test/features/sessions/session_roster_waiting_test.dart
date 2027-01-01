// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The roster of a class says who waits for a place (#5759): first whoever a freed one is held for, with the day and the time until
// which, then the line in its order. Without anybody waiting, on an older server and once the class is over it says nothing of it.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_classes.dart';
import '../../helpers/mock_providers.dart';

const _session = 'yin';

/// What the server answers for a full class of one place, with [waiting] where it says who waits.
Map<String, Object?> _answer({List<Map<String, Object?>>? waiting}) => {
  'session_id': _session,
  'starts_at': kTestNow.add(const Duration(days: 1)).toIso8601String(),
  'ends_at': kTestNow.add(const Duration(days: 1, hours: 1)).toIso8601String(),
  'state': 'scheduled',
  'service': 'Yin yoga',
  'practitioner': 'Ana',
  'capacity': 1,
  'places': [
    {'booking_id': 'b-dan', 'member_id': 'dan', 'person': 'Dan', 'state': 'booked'},
  ],
  'waiting': ?waiting,
};

final _line = [
  {'booking_id': 'b-cleo', 'member_id': 'cleo', 'person': 'Cleo', 'position': null,
    'offered_until': kTestNow.add(const Duration(hours: 2)).toIso8601String()},
  {'booking_id': 'b-ben', 'member_id': 'ben', 'person': 'Ben', 'position': 1, 'offered_until': null},
];

Future<InMemorySessionRoster> _pump(WidgetTester tester, Map<String, Object?> answer, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final roster = InMemorySessionRoster(sessions: [SessionRoster.fromJson(answer)], mine: const {_session}, now: () => kTestNow);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRosterOf(_session)));
  await tester.pumpAndSettle();
  return roster;
}

Finder _key(String k) => find.byKey(ValueKey(k));

List<String> _wordsOf(WidgetTester tester, String booking) => [
  for (final text in tester.widgetList<Text>(find.descendant(of: _key('roster-waiting-$booking'), matching: find.byType(Text)))) text.data!,
];

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: whoever a freed place is held for comes first, with its end, then the line', (tester) async {
      await _pump(tester, _answer(waiting: _line), size: size);
      await tester.ensureVisible(_key('roster-waiting-b-ben'));
      expect(tester.widget<Text>(_key('roster-waiting')).data, 'Waiting list');
      final cleo = _wordsOf(tester, 'b-cleo');
      expect(cleo.first, 'Cleo');
      expect(cleo.last, allOf(startsWith('A free place is held for them until '), endsWith('. Tell them if they do not use the app.')));
      expect(_wordsOf(tester, 'b-ben'), ['Ben', 'Number 1 in line']);
      expect(tester.getTopLeft(_key('roster-waiting-b-cleo')).dy, lessThan(tester.getTopLeft(_key('roster-waiting-b-ben')).dy));
      expect(_key('roster-place-b-ben'), findsNothing, reason: 'who waits has no place to check in to');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('nobody waits, or the server does not say so yet: the page says nothing of a waiting list', (tester) async {
    await _pump(tester, _answer(waiting: const []));
    expect(_key('roster-place-b-dan'), findsOneWidget);
    expect(_key('roster-waiting'), findsNothing);
    expect(SessionRoster.fromJson(_answer()).waiting, isEmpty);
  });

  testWidgets('once the class is over nobody waits for it any more', (tester) async {
    await _pump(tester, {..._answer(waiting: _line), 'state': 'completed'});
    expect(_key('roster-closed'), findsOneWidget);
    expect(_key('roster-waiting'), findsNothing);
  });

  test('a place that is taken or given up leaves the line as it was', () {
    final roster = SessionRoster.fromJson(_answer(waiting: _line));
    expect(roster.withPlaces(const []).waiting.map((w) => w.person), ['Cleo', 'Ben']);
    expect(roster.withPlaces(const [], waiting: const []).waiting, isEmpty);
  });

  test('the Demo names who waits for a full class of its timetable', () async {
    final book = demoBookOf(DemoMoney(clock: () => demoSeedNow), () => demoSeedNow);
    final rosters = DemoSessionRoster(book, sessions: const [], now: () => demoSeedNow, nameOf: (id) => 'name of $id')
      ..courses = DemoClassRosters(book, book.courses!, currency: 'EUR', nameOf: (id) => id, practitioners: const []);
    final roster = await rosters.roster('any', demoWaitedClass);
    expect(roster.waiting, isNotEmpty);
    expect(roster.waiting.first.position, 1);
    expect(roster.waiting.map((w) => w.person), everyElement(startsWith('name of ')));
  });
}
