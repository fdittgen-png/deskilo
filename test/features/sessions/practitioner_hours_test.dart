// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- a practitioner's week and its dated exceptions: a span starts before it ends and two spans of one day
// never meet (a span is half-open), an exception meets only one of its own kind; in the sheet a new span starts on the
// business's working day and on a day it opens, one line holds the days with the same hours, a
// span that meets another or an exception with no date is refused where it stands and nothing is stored, and once corrected
// the week and the exception are saved -- on a phone.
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

/// The page of the practitioners on a phone, in a business open on [openWeekdays].
Future<InMemorySessionResources> _pump(WidgetTester tester, {List<int>? openWeekdays}) async {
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
  if (openWeekdays != null) {
    final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    await app.read(workspaceRepositoryProvider).setOpenWeekdays('ws-1', openWeekdays);
    app.invalidate(workspaceContextProvider);
    await tester.pumpAndSettle();
  }
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/practitioners'),
  );
  await tester.pumpAndSettle();
  return resources;
}

/// The days chosen on the line [index] of the week, 1 Monday to 7 Sunday.
Set<int> _daysOf(WidgetTester tester, int index) => {
  for (var day = 1; day <= 7; day++)
    if (tester.widget<FilterChip>(_key('practitioner-hours-$index-day-$day')).selected) day,
};

/// Saves Tom with [hours] and opens his sheet.
Future<void> _openTom(WidgetTester tester, InMemorySessionResources resources, List<WeeklyHours> hours) async {
  final saved = await resources.savePractitioner('ws-1', PractitionerDraft(displayName: 'Tom', hours: hours));
  ProviderScope.containerOf(tester.element(find.byType(Scaffold).last)).invalidate(sessionPractitionersProvider('ws-1'));
  await tester.pumpAndSettle();
  await _tap(tester, _key('session-practitioner-open-$saved'));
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
    // the first stands on Monday, the second takes Monday beside its own day: they meet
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
      final saved = await resources.savePractitioner(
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

      await _tap(tester, _key('session-practitioner-open-$saved'));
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
    await _tap(tester, _key('practitioner-hours-0-end-of-day'));
    expect(find.text('To midnight'), findsWidgets);
    await _tap(tester, _key('session-practitioner-save'));
    expect((await resources.practitioners('ws-1')).single.hours.single.endMinute, 24 * 60);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hours start on the first day the business opens; those on a closed day say so and are saved', (tester) async {
    final resources = await _pump(tester, openWeekdays: const [2, 3, 4, 5, 6]);
    await tester.tap(_key('session-practitioner-add'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('session-practitioner-name'), 'Ana');
    await _tap(tester, _key('practitioner-hours-add'));
    expect(_daysOf(tester, 0), {2}, reason: 'the business is closed on Monday');
    expect(_key('practitioner-hours-0-note'), findsNothing);
    await _tap(tester, _key('practitioner-hours-0-day-1'));
    expect(_key('practitioner-hours-0-note'), findsOneWidget);
    expect(find.textContaining('closed on: Monday.'), findsOneWidget);
    await _tap(tester, _key('session-practitioner-save'));
    expect([for (final hours in (await resources.practitioners('ws-1')).single.hours) hours.weekday], [1, 2]);
  });

  testWidgets('one line holds several days, each saved as its own; a day with other hours gets a second line', (tester) async {
    final resources = await _pump(tester, openWeekdays: const [1, 2, 3]);
    await _openTom(tester, resources, const [
      (weekday: 1, startMinute: 540, endMinute: 720),
      (weekday: 2, startMinute: 540, endMinute: 720),
    ]);
    expect(_daysOf(tester, 0), {1, 2}, reason: 'the same hours on two days are one line');
    expect(_key('practitioner-hours-1'), findsNothing);
    // the last day is taken off the line, which then needs one
    await _tap(tester, _key('practitioner-hours-0-day-1'));
    await _tap(tester, _key('practitioner-hours-0-day-2'));
    expect(_key('practitioner-hours-0-problem'), findsNothing);
    await _tap(tester, _key('session-practitioner-save'));
    expect(_key('practitioner-hours-0-problem'), findsOneWidget);
    expect((await resources.practitioners('ws-1')).single.hours, hasLength(2), reason: 'nothing is stored');
    await _tap(tester, _key('practitioner-hours-0-day-1'));
    await _tap(tester, _key('practitioner-hours-0-day-2'));
    await _tap(tester, _key('practitioner-hours-add'));
    expect(_daysOf(tester, 1), {3}, reason: 'the next day the business opens that has no hours');
    await _tap(tester, _key('practitioner-hours-1-day-2'));
    expect(_key('practitioner-hours-0-problem'), findsOneWidget, reason: 'both lines hold Tuesday');
    await _tap(tester, _key('practitioner-hours-1-day-2'));
    await _tap(tester, _key('session-practitioner-save'));
    const work = WorkHours.defaults;
    expect((await resources.practitioners('ws-1')).single.hours, [
      (weekday: 1, startMinute: 540, endMinute: 720),
      (weekday: 2, startMinute: 540, endMinute: 720),
      (weekday: 3, startMinute: work.startMinutes, endMinute: work.endMinutes),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved hours opened and saved again are the same hours', (tester) async {
    final resources = await _pump(tester);
    final week = <WeeklyHours>[
      for (var day = 2; day <= 5; day++) ...[
        (weekday: day, startMinute: 540, endMinute: 720),
        (weekday: day, startMinute: 780, endMinute: day == 4 ? 1440 : 1080),
      ],
      (weekday: 7, startMinute: 600, endMinute: 660),
    ];
    await _openTom(tester, resources, week);
    expect(_daysOf(tester, 0), {2, 3, 4, 5});
    expect(_daysOf(tester, 1), {2, 3, 5});
    expect(_daysOf(tester, 2), {4});
    expect(_daysOf(tester, 3), {7});
    await _tap(tester, _key('session-practitioner-save'));
    expect((await resources.practitioners('ws-1')).single.hours, week);
  });
}
