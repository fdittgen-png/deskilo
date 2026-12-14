// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- Master data › Timetable while the sessions are on: with no class offered the sheet says where to offer
// one; at the desk a class is put on the week with its practitioner, room, day and time, its duration and places taken from
// the service, and the page says how many sessions it made; on a phone a sheet saved with nothing chosen names what is
// missing and stores nothing; a change from an old revision is refused in its words and nothing is stored; the weeks ahead
// are changed from the page.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart' show guardProblems;

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The page, with [classes] services offered as a class that Ana gives in Studio 1.
Future<(InMemorySessionTimetable, List<String>)> _pump(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
  List<String> classes = const [],
  List<TimetableEntry> entries = const [],
  Map<String, Set<DateTime>> booked = const {},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  final ids = <String>[];
  for (final name in classes) {
    final made = await money.commercialTerms.createService(
      'ws-1',
      name: name,
      priceCents: 1500,
      details: const ServiceDetails(durationMinutes: 60),
    );
    await money.commercialTerms.updateService(
      made.id,
      const ServiceChange(
        session: ServiceSessionFacts(
          offeredAs: ServiceOffer.klass,
          usualCapacity: 12,
        ),
      ),
    );
    ids.add(made.id);
  }
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      'ws-1': const [SessionRoom(id: 'room-1', name: 'Studio 1', capacity: 14)],
    },
    practitioners: {
      'ws-1': [
        SessionPractitioner(
          id: 'ana',
          displayName: 'Ana',
          serviceIds: {...ids},
        ),
      ],
    },
  );
  final timetable = InMemorySessionTimetable(
    today: () => DateTime(2026, 3, 2),
    location: () => tz.UTC,
    entries: {'ws-1': entries},
    booked: booked,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          sessionResources: resources,
          sessionTimetable: timetable,
        ),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet(),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/timetable'),
  );
  await tester.pumpAndSettle();
  return (timetable, ids);
}

void main() {
  testWidgets('with no class offered, the sheet says where to offer one', (
    tester,
  ) async {
    await _pump(tester);
    expect(_key('session-timetable-none'), findsOneWidget);
    await tester.tap(_key('session-timetable-add'));
    await tester.pumpAndSettle();
    expect(_key('session-timetable-no-classes'), findsOneWidget);
  });

  testWidgets(
    'at the desk a class is put on the week, and the page says how many sessions it made',
    (tester) async {
      final (timetable, ids) = await _pump(tester, classes: ['Yoga']);
      await tester.tap(_key('session-timetable-add'));
      await tester.pumpAndSettle();
      await _tap(tester, _key('session-timetable-service-${ids.single}'));
      await _tap(tester, _key('session-timetable-practitioner-ana'));
      await _tap(tester, _key('session-timetable-room-room-1'));
      await _tap(tester, _key('session-timetable-day-2'));
      await _tap(tester, _key('session-timetable-save'));

      final entry = (await timetable.entries('ws-1')).single;
      expect(entry.serviceId, ids.single);
      expect(entry.weekday, 2);
      expect(
        entry.durationMinutes,
        60,
        reason: 'the duration comes from the service',
      );
      expect(entry.capacity, 12, reason: 'the places from its usual capacity');
      expect(find.textContaining('Saved:'), findsOneWidget);
      expect(_key('session-timetable-entry-${entry.id}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '#4797: a From that cannot be read or is empty, and an Until that cannot be read, are refused under their fields',
    (tester) async {
      final (timetable, ids) = await _pump(tester, classes: ['Yoga']);
      Finder text(String field) =>
          find.descendant(of: _key('session-timetable-$field'), matching: find.byType(EditableText));
      await _tap(tester, _key('session-timetable-add'));
      await _tap(tester, _key('session-timetable-service-${ids.single}'));
      await _tap(tester, _key('session-timetable-practitioner-ana'));
      await _tap(tester, _key('session-timetable-room-room-1'));

      await tester.enterText(text('from'), '13/31/2026');
      await _tap(tester, _key('session-timetable-save'));
      expect(find.text('This date does not exist.'), findsOneWidget, reason: 'month 13 under From');
      expect(await timetable.entries('ws-1'), isEmpty);

      await tester.enterText(text('from'), '');
      await _tap(tester, _key('session-timetable-save'));
      expect(find.text('Enter a date.'), findsOneWidget, reason: 'an empty From');
      expect(await timetable.entries('ws-1'), isEmpty);

      await tester.enterText(text('from'), '1/5/2027');
      await tester.enterText(text('until'), '2/31/2027');
      await _tap(tester, _key('session-timetable-save'));
      expect(find.text('This date does not exist.'), findsOneWidget, reason: '31 February under Until');
      expect(await timetable.entries('ws-1'), isEmpty, reason: 'never saved without its end');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'on a phone, a sheet saved with nothing chosen names what is missing and stores nothing',
    (tester) async {
      final (timetable, _) = await _pump(
        tester,
        size: const Size(390, 844),
        classes: ['Yoga'],
      );
      await tester.tap(_key('session-timetable-add'));
      await tester.pumpAndSettle();
      await _tap(tester, _key('session-timetable-save'));
      expect(find.text('Choose a class.'), findsWidgets);
      expect(await timetable.entries('ws-1'), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a change from an old revision is refused in its words and nothing is stored',
    (tester) async {
      final (timetable, ids) = await _pump(tester, classes: ['Yoga']);
      final saved = await timetable.saveEntry(
        'ws-1',
        TimetableEntryDraft(
          serviceId: ids.single,
          practitionerId: 'ana',
          roomId: 'room-1',
          weekday: 2,
          startMinute: 600,
          durationMinutes: 60,
          capacity: 12,
          validFrom: DateTime(2026, 3, 2),
        ),
      );
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).last))
          .invalidate(sessionTimetableProvider('ws-1'));
      await tester.pumpAndSettle();
      await _tap(tester, _key('session-timetable-open-${saved.entryId}'));
      // meanwhile someone else changes it
      final held = (await timetable.entries('ws-1')).single;
      await timetable.saveEntry(
        'ws-1',
        held.draft,
        id: held.id,
        expectedRevision: held.revision,
      );
      await _tap(tester, _key('session-timetable-day-3'));
      await _tap(tester, _key('session-timetable-save'));
      expect(find.textContaining('was changed meanwhile'), findsWidgets);
      expect(
        (await timetable.entries('ws-1')).single.weekday,
        2,
        reason: 'nothing is stored',
      );
    },
  );

  testWidgets('the weeks ahead are changed from the page', (tester) async {
    final (timetable, _) = await _pump(tester);
    expect(find.text('Sessions are made 8 weeks ahead'), findsOneWidget);
    await _tap(tester, _key('session-timetable-weeks'));
    await tester.enterText(_key('session-timetable-weeks-field'), '4');
    await _tap(tester, _key('session-timetable-weeks-save'));
    expect(await timetable.weeksAhead('ws-1'), 4);
    expect(find.text('Sessions are made 4 weeks ahead'), findsOneWidget);
  });

  // #4709 -- the week board at the desk
  TimetableEntry entry(String id, String service, int weekday, int start) => TimetableEntry(
    id: id,
    serviceId: service,
    practitionerId: 'ana',
    roomId: 'room-1',
    weekday: weekday,
    startMinute: start,
    durationMinutes: 60,
    capacity: 12,
    validFrom: DateTime(2026, 3, 2),
  );

  testWidgets('#4709 at 1440 the week is a board: seven days side by side, each class a card in its day', (tester) async {
    final (_, _) = await _pump(tester, entries: [entry('e-mon', 'yoga', 1, 9 * 60), entry('e-wed', 'yoga', 3, 18 * 60)]);
    final columns = [for (var d = 1; d <= 7; d++) tester.getRect(_key('session-timetable-column-$d'))];
    for (var i = 1; i < 7; i++) {
      expect(columns[i].top, columns[0].top, reason: 'the days stand in one row');
    }
    expect(columns.last.right, lessThanOrEqualTo(1440), reason: 'the seven fit the window');
    expect(find.descendant(of: _key('session-timetable-column-1'), matching: _key('session-timetable-entry-e-mon')),
        findsOneWidget);
    expect(find.descendant(of: _key('session-timetable-column-3'), matching: _key('session-timetable-entry-e-wed')),
        findsOneWidget);
    expect(_key('session-timetable-board-scroll'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing, reason: 'the add is in the header at the desk');
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4709 Add on a day opens the sheet on that day, after its last class', (tester) async {
    final (timetable, ids) = await _pump(tester, classes: ['Yoga'], entries: [entry('e-wed', 'yoga', 3, 18 * 60)]);
    await _tap(tester, _key('session-timetable-add-day-3'));
    await _tap(tester, _key('session-timetable-service-${ids.single}'));
    await _tap(tester, _key('session-timetable-practitioner-ana'));
    await _tap(tester, _key('session-timetable-room-room-1'));
    await _tap(tester, _key('session-timetable-save'));
    final made = (await timetable.entries('ws-1')).where((e) => e.id != 'e-wed').single;
    expect(made.weekday, 3);
    expect(made.startMinute, 19 * 60, reason: 'it starts when the day\'s last class ends');
  });

  testWidgets('#4709 at 1200 the board scrolls sideways; at 390 the classes are the list by day', (tester) async {
    await _pump(tester, size: const Size(1200, 900), entries: [entry('e-sun', 'yoga', 7, 9 * 60)]);
    expect(_key('session-timetable-board-scroll'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4709 on a phone the classes are the list by day, added from the floating button', (tester) async {
    await _pump(tester, size: const Size(390, 844), entries: [entry('e-sun', 'yoga', 7, 9 * 60)]);
    expect(_key('session-timetable-column-7'), findsNothing);
    expect(_key('session-timetable-entry-e-sun'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // #3631 -- an entry somebody booked sessions of: its sheet says, before the save, that they keep their time and place
  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    testWidgets('at ${size.width.toInt()} the sheet of a booked entry says its booked sessions ahead keep their time and place',
        (tester) async {
      await _pump(
        tester,
        size: size,
        entries: [entry('e-tue', 'yoga', 2, 10 * 60), entry('e-wed', 'yoga', 3, 18 * 60)],
        // today is Monday 2 March: the Tuesday before it is past and is not counted
        booked: {
          'e-tue': {DateTime(2026, 2, 24), DateTime(2026, 3, 3), DateTime(2026, 3, 10)},
        },
      );
      await _tap(tester, _key('session-timetable-open-e-tue'));
      expect(_key('session-timetable-booked-kept'), findsOneWidget);
      expect(find.text('2 booked sessions ahead keep their time and place.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the sheet of an entry nobody booked says nothing about booked sessions', (tester) async {
    await _pump(
      tester,
      entries: [entry('e-tue', 'yoga', 2, 10 * 60), entry('e-wed', 'yoga', 3, 18 * 60)],
      booked: {
        'e-tue': {DateTime(2026, 3, 3)},
      },
    );
    await _tap(tester, _key('session-timetable-open-e-wed'));
    expect(_key('session-timetable-booked-kept'), findsNothing);
  });

  testWidgets('#4803 Add on an empty day starts the class when the business\'s working day starts', (tester) async {
    final (timetable, ids) = await _pump(tester, classes: ['Yoga'], entries: [entry('e-wed', 'yoga', 3, 18 * 60)]);
    await _tap(tester, _key('session-timetable-add-day-2'));
    await _tap(tester, _key('session-timetable-service-${ids.single}'));
    await _tap(tester, _key('session-timetable-practitioner-ana'));
    await _tap(tester, _key('session-timetable-room-room-1'));
    await _tap(tester, _key('session-timetable-save'));
    final made = (await timetable.entries('ws-1')).where((e) => e.id != 'e-wed').single;
    final hours = ProviderScope.containerOf(tester.element(find.byType(Scaffold).last))
            .read(readyWorkspaceContextProvider)
            ?.calendar
            .workHours ??
        WorkHours.defaults;
    expect((made.weekday, made.startMinute), (2, hours.startMinutes), reason: 'the working hours, not a fixed hour');
  });

  testWidgets('#4951 each Retire names its class: two of one day apart by their time, and each retires its own', (tester) async {
    final semantics = tester.ensureSemantics();
    final (timetable, _) = await _pump(tester, entries: [entry('e-mon', 'yoga', 1, 9 * 60), entry('e-mon2', 'yoga', 1, 18 * 60)]);
    String said(String id) => tester.getSemantics(_key('session-timetable-retire-$id')).label;
    expect(said('e-mon'), matches(RegExp(r'^Retire: Monday, 09:00 – 10:00, Ana, Studio 1$')));
    expect(said('e-mon2'), matches(RegExp(r'^Retire: Monday, 18:00 – 19:00, Ana, Studio 1$')));
    expect(find.bySemanticsLabel('Retire'), findsNothing, reason: 'no Retire without its class');
    await _tap(tester, _key('session-timetable-retire-e-mon2'));
    final held = {for (final e in await timetable.entries('ws-1')) e.id: e.retired};
    expect(held, {'e-mon': false, 'e-mon2': true});
    semantics.dispose();
  });

  for (final width in const [390.0, 768.0, 1024.0, 1440.0, 1920.0]) {
    testWidgets('#4709 at ${width.toInt()}: nothing overflows, every control is named and big enough', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        size: Size(width, 900),
        entries: [
          entry('e-mon', 'yoga', 1, 9 * 60),
          entry('e-mon2', 'yoga', 1, 18 * 60),
          entry('e-fri', 'yoga', 5, 12 * 60),
        ],
      );
      final problems = guardProblems(tester, width: width);
      semantics.dispose();
      expect(problems, isEmpty);
    });
  }

  for (final language in const ['en', 'de']) {
    testWidgets('#4818 in $language a French business\'s timetable reads 24-hour times', (tester) async {
      tester.platformDispatcher.localesTestValue = [Locale(language)];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await _pump(tester, entries: [entry('e-mon', 'yoga', 1, 9 * 60)]);
      expect(find.textContaining('09:00 – 10:00'), findsWidgets);
      expect(find.textContaining('AM'), findsNothing);
    });
  }

  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    for (final width in const [390.0, 1440.0]) {
      testWidgets('#4709 in $language at ${width.toInt()}, text at 1.3: nothing overflows', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher
          ..localesTestValue = [Locale(language)]
          ..textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, size: Size(width, 900), entries: [entry('e-mon', 'yoga', 1, 9 * 60), entry('e-sat', 'yoga', 6, 18 * 60)]);
        final problems = guardProblems(tester, width: width);
        semantics.dispose();
        expect(problems, isEmpty);
      });
    }
  }
}
