// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar of classes on a day some of them have begun: before it publishes it says which class of today stays as it is,
// with its day and hour, and after it what the server left; one date is not put to an hour that is over, and a refusal
// names the class that began meanwhile. It is Wednesday 13 May 2026, half past one in the afternoon in Paris.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/providers/session_plan_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/board_finders.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/screens/business_calendar.dart';

const _ws = 'ws-1';
final _paris = workspaceLocationOf('Europe/Paris');
final _now = tz.TZDateTime(_paris, 2026, 5, 13, 13, 30);

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await press(tester, target);
}

typedef _Studio = ({InMemorySessionTimetable timetable, InMemorySessionChangeSets drafts, TimetableSessionPlan plan});

/// Yoga on Wednesdays at 08:00, given this morning, and Pilates at 20:00; [planned] waits in the draft.
Future<_Studio> _pump(
  WidgetTester tester, {
  List<PlanChange> Function(TimetableEntry yoga, TimetableEntry pilates)? planned,
  Size size = const Size(1280, 1100),
  String day = '2026-05-13',
}) async {
  final money = DemoMoney();
  final ids = <String>[];
  for (final name in const ['Yoga', 'Pilates']) {
    final made = await money.commercialTerms.createService(
      _ws,
      name: name,
      priceCents: 1500,
      details: const ServiceDetails(durationMinutes: 60),
    );
    await money.commercialTerms.updateService(
      made,
      const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12)),
    );
    ids.add(made.id);
  }
  TimetableEntry entry(String id, String service, int hour) => TimetableEntry(
    id: id,
    serviceId: service,
    practitionerId: 'ana',
    roomId: 'studio',
    weekday: DateTime.wednesday,
    startMinute: hour * 60,
    durationMinutes: 60,
    capacity: 12,
    validFrom: DateTime(2026, 5, 6),
  );
  final yoga = entry('yoga', ids.first, 8), pilates = entry('pilates', ids.last, 20);
  final timetable = InMemorySessionTimetable(
    today: () => DateTime(2026, 5, 13),
    location: () => _paris,
    entries: {
      _ws: [yoga, pilates],
    },
    now: () => _now,
  )..maxLeaders = (_) => 1;
  final drafts = InMemorySessionChangeSets(timetable);
  final plan = TimetableSessionPlan(
    timetable: timetable,
    location: () => _paris,
    dateChanges: timetable.dateChangesOf,
    standing: timetable.standingOf,
    serviceName: (_, id) async => id == ids.first ? 'Yoga' : 'Pilates',
  );
  if (planned != null) await drafts.save(_ws, planned(yoga, pilates));
  await pumpBusinessCalendar(
    tester,
    size: size,
    query: '?board=sessions&view=week&day=$day',
    flags: const {'sessions': true},
    money: money,
    sessionTimetable: timetable,
    sessionResources: InMemorySessionResources(
      offered: (_, _) async => true,
      rooms: {
        _ws: const [SessionRoom(id: 'studio', name: 'Studio', capacity: 14)],
      },
      practitioners: {
        _ws: [
          SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {...ids}),
        ],
      },
    ),
    clock: FixedClock(_now.toUtc()),
    overrides: [
      sessionPlanReaderProvider.overrideWithValue(plan),
      sessionChangeSetPortProvider.overrideWithValue(drafts),
      roomBookedSpansProvider.overrideWith((ref, _) async => const []),
    ],
  );
  return (timetable: timetable, drafts: drafts, plan: plan);
}

/// The hours Yoga is given at on the Wednesdays of May to come, today's among them.
Future<List<int>> _hours(_Studio studio, String id) async => [
  for (final s in await studio.plan.sessions(_ws, from: DateTime.utc(2026, 5, 13), to: DateTime.utc(2026, 5, 28)))
    if (s.entryId == id) tz.TZDateTime.from(s.startsAt, _paris).hour,
];

EntryPlanned _at(TimetableEntry entry, int hour) => EntryPlanned(
  entry.draft.copyWith(
    slot: (
      weekday: entry.weekday,
      startMinute: hour * 60,
      durationMinutes: entry.durationMinutes,
      practitionerId: entry.practitionerId,
      roomId: entry.roomId,
    ),
  ),
  entryId: entry.id,
  expectedRevision: entry.revision,
);

const _begun = 'The class on Wed, May 13 at 08:00 has begun and stays as it is.';
const _over = 'The class on Wed, May 13 at 20:00 stays as it is: its new hour is over.';

void main() {
  for (final size in const [Size(390, 844), Size(1280, 1100)]) {
    testWidgets('at ${size.width.round()} Publish says first which class of today stays, whatever week is shown', (
      tester,
    ) async {
      final studio = await _pump(
        tester,
        size: size,
        day: '2026-05-27',
        planned: (yoga, pilates) => [_at(yoga, 19), _at(pilates, 9)],
      );
      await _tap(tester, _key('planner-publish'));
      expect(find.text(_begun), findsOneWidget);
      expect(find.text(_over), findsOneWidget);
      expect((await studio.drafts.draft(_ws))?.changes, hasLength(2), reason: 'nothing is published yet');

      await _tap(tester, _key('planner-review-publish'));
      expect(await studio.drafts.draft(_ws), isNull);
      expect(find.text('Yoga: $_begun'), findsOneWidget);
      expect(find.text('Pilates: $_over'), findsOneWidget);
      expect(await _hours(studio, 'yoga'), [8, 19, 19]);
      expect(await _hours(studio, 'pilates'), [20, 9, 9]);
    });
  }

  testWidgets('a draft that touches no class of today is published at once', (tester) async {
    final studio = await _pump(tester, planned: (_, pilates) => [_at(pilates, 21)]);
    await _tap(tester, _key('planner-publish'));
    expect(_key('planner-review-publish'), findsNothing);
    expect(await _hours(studio, 'pilates'), [21, 21, 21]);
  });

  testWidgets('one date of a class that began meanwhile is refused in plain words and can be taken out', (tester) async {
    final studio = await _pump(
      tester,
      planned: (yoga, _) => [
        DatePlanned(
          entryId: yoga.id,
          expectedRevision: yoga.revision,
          recurrenceDate: DateTime(2026, 5, 13),
          change: DateMoved(date: DateTime(2026, 5, 13), startMinute: 21 * 60),
        ),
      ],
    );
    await _tap(tester, _key('planner-publish'));
    expect(find.text('This class has begun. It stays as it is.'), findsOneWidget, reason: 'the review says it before');
    await _tap(tester, _key('planner-review-publish'));
    expect(find.text('This class has begun. It stays as it is.'), findsOneWidget, reason: 'and so does the refusal');
    await _tap(tester, _key('planner-conflict-remove'));
    expect((await studio.drafts.draft(_ws))?.changes ?? const [], isEmpty);
    expect(await _hours(studio, 'yoga'), [8, 8, 8]);
  });

  testWidgets('the form of a date does not take an hour that is over for this date, and says it of every week', (
    tester,
  ) async {
    final studio = await _pump(tester);
    await press(tester, boardItem('pilates@2026-05-13'));
    await _tap(tester, _key('planner-session-starts'));
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).hitTestable().first, '09');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _tap(tester, _key('planner-session-add'));
    expect(find.text('That hour is over. Choose one still to come.'), findsWidgets);
    expect(await studio.drafts.draft(_ws), isNull);

    await _tap(tester, _key('planner-session-weekly'));
    expect(find.text(_over), findsOneWidget);
    await _tap(tester, _key('planner-session-add'));
    expect((await studio.drafts.draft(_ws))!.changes.single, isA<EntryPlanned>());
  });
}
