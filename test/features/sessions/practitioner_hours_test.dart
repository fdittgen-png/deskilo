// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- a practitioner's week and its dated exceptions: a span starts before it ends and two spans of one day
// never meet (a span is half-open), an exception meets only one of its own kind; in the sheet a new span starts on the
// business's working day, a span that meets another or an exception with no date is refused where it stands and nothing is
// stored, and once corrected the week and the exception are saved -- on a phone.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<InMemorySessionResources> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  final resources = InMemorySessionResources(
    offered: (ws, id) async => (await money.commercialTerms.fetchServices(
      ws,
      includeInactive: true,
    )).any((s) => s.id == id && s.session.offered),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, sessionResources: resources),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/practitioners'),
  );
  await tester.pumpAndSettle();
  return resources;
}

void main() {
  group('PractitionerHours', () {
    test(
      'a span ends after it starts, and two spans of one day never meet',
      () {
        expect(
          PractitionerHours.weeklyProblems([
            (weekday: 1, startMinute: 540, endMinute: 720),
            // touching is not meeting: the spans are half-open
            (weekday: 1, startMinute: 720, endMinute: 840),
            (weekday: 2, startMinute: 600, endMinute: 600),
            (weekday: 3, startMinute: 540, endMinute: 720),
            (weekday: 3, startMinute: 700, endMinute: 800),
          ]),
          {
            2: HoursProblem.endNotAfterStart,
            3: HoursProblem.overlap,
            4: HoursProblem.overlap,
          },
        );
      },
    );

    test('an exception meets only an exception of the same day and kind', () {
      final day = DateTime(2030, 12, 12);
      expect(
        PractitionerHours.exceptionProblems([
          (day: day, startMinute: 540, endMinute: 720, available: false),
          (day: day, startMinute: 600, endMinute: 660, available: true),
          (
            day: DateTime(2030, 12, 13),
            startMinute: 540,
            endMinute: 720,
            available: false,
          ),
        ]),
        isEmpty,
      );
      expect(
        PractitionerHours.exceptionProblems([
          (day: day, startMinute: 540, endMinute: 720, available: false),
          (day: day, startMinute: 600, endMinute: 660, available: false),
        ]),
        {0: HoursProblem.overlap, 1: HoursProblem.overlap},
      );
    });
  });

  testWidgets('a week that meets itself, or an exception with no date, is refused where it stands; corrected, both are '
      'saved', (tester) async {
    final resources = await _pump(tester);
    await tester.tap(_key('session-practitioner-add'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('session-practitioner-name'), 'Ana');
    expect(_key('practitioner-hours-none'), findsOneWidget);

    // two spans, each over the business's working day
    await _tap(tester, _key('practitioner-hours-add'));
    await _tap(tester, _key('practitioner-hours-add'));
    // both on Monday: they meet
    await _tap(tester, _key('practitioner-hours-0-day-1'));
    await _tap(tester, _key('practitioner-hours-1-day-1'));
    expect(_key('practitioner-hours-0-problem'), findsOneWidget);
    expect(_key('practitioner-hours-1-problem'), findsOneWidget);
    expect(
      find.text('These hours meet other hours of the same day.'),
      findsNWidgets(2),
    );

    await _tap(tester, _key('practitioner-exception-add'));
    expect(find.text('Choose the date.'), findsNothing, reason: '#4804: no error before a save is tried');
    await _tap(tester, _key('session-practitioner-save'));
    expect(find.text('Choose the date.'), findsOneWidget);
    expect(
      await resources.practitioners('ws-1'),
      isEmpty,
      reason: 'nothing is stored',
    );

    // corrected: the second span goes, the exception gets its date
    await _tap(tester, _key('practitioner-hours-1-remove'));
    expect(_key('practitioner-hours-0-problem'), findsNothing);
    await tester.enterText(_key('practitioner-exception-0-date'), '12122030');
    await tester.pumpAndSettle();
    await _tap(tester, _key('session-practitioner-save'));

    final ana = (await resources.practitioners('ws-1')).single;
    final work =
        ProviderScope.containerOf(tester.element(find.byType(Scaffold).last))
            .read(readyWorkspaceContextProvider)
            ?.calendar
            .workHours ??
        WorkHours.defaults;
    expect(ana.hours, [
      (
        weekday: DateTime.monday,
        startMinute: work.startMinutes,
        endMinute: work.endMinutes,
      ),
    ]);
    expect(ana.exceptions, [
      (
        day: DateTime(2030, 12, 12),
        startMinute: work.startMinutes,
        endMinute: work.endMinutes,
        available: false,
      ),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a practitioner\'s hours come back in the sheet and a removed exception is gone once saved',
    (tester) async {
      final resources = await _pump(tester);
      final held = await resources.savePractitioner(
        'ws-1',
        PractitionerDraft(
          displayName: 'Tom',
          hours: const [(weekday: 2, startMinute: 540, endMinute: 780)],
          exceptions: [
            (
              day: DateTime(2030, 12, 24),
              startMinute: 540,
              endMinute: 780,
              available: false,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).last))
          .invalidate(sessionPractitionersProvider('ws-1'));
      await tester.pumpAndSettle();

      await _tap(tester, _key('session-practitioner-open-${held.id}'));
      expect(_key('practitioner-hours-0'), findsOneWidget);
      expect(_key('practitioner-exception-0'), findsOneWidget);
      await _tap(tester, _key('practitioner-exception-0-remove'));
      await _tap(tester, _key('session-practitioner-save'));

      final tom = (await resources.practitioners('ws-1')).single;
      expect(tom.hours, [(weekday: 2, startMinute: 540, endMinute: 780)]);
      expect(tom.exceptions, isEmpty);
    },
  );

  // #4804 -- a span ends at midnight: the box says so, the span reads "To midnight", and it is saved ending at 24:00
  testWidgets('a span is made to end at midnight from its box, and saved so', (tester) async {
    final resources = await _pump(tester);
    await tester.tap(_key('session-practitioner-add'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('session-practitioner-name'), 'Ana');
    await _tap(tester, _key('practitioner-hours-add'));
    await _tap(tester, _key('practitioner-hours-0-day-1'));
    await _tap(tester, _key('practitioner-hours-0-end-of-day'));
    expect(find.text('To midnight'), findsWidgets);
    await _tap(tester, _key('session-practitioner-save'));
    expect((await resources.practitioners('ws-1')).single.hours.single.endMinute, 24 * 60);
    expect(tester.takeException(), isNull);
  });
}
