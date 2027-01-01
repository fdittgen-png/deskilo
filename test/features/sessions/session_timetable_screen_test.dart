// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Master data › Timetable, on the board of a week that stands for every week: a class is added by its form, by a tap or by
// drawing its hours; carried to another day, hour, room or teacher it is saved at once and Undo takes it back, never over
// somebody else's change; what cannot be is refused while it is still in the hand; classes of a single date stay on the
// calendar, and what is no longer given is kept aside. The form names what is missing, and an old revision is refused.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/board_finders.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart' show guardProblems;

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await press(tester, finder);
}

TimetableEntry _entry(
  String id,
  String service,
  int weekday,
  int start, {
  String teacher = 'ana',
  String room = 'room-1',
  int minutes = 60,
  DateTime? from,
  DateTime? until,
  bool retired = false,
}) => TimetableEntry(
  id: id,
  serviceId: service,
  practitionerId: teacher,
  roomId: room,
  weekday: weekday,
  startMinute: start,
  durationMinutes: minutes,
  capacity: 12,
  validFrom: from ?? DateTime(2026, 3, 2),
  validUntil: until,
  retired: retired,
);

/// The page on Monday 2 March 2026. [classes] are offered; Ana gives them all, Ben the first one only; Studio 1 holds 14
/// people and the cabin one. [entries] makes the timetable from the classes' ids. With [now] the classes are those of the
/// business's clock at that instant.
Future<(InMemorySessionTimetable, List<String>)> _pump(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
  List<String> classes = const ['Yoga', 'Pilates'],
  List<TimetableEntry> Function(List<String> ids)? entries,
  Map<String, Set<DateTime>> booked = const {},
  DateTime? now,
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
      details: const ServiceDetails(durationMinutes: 45),
    );
    await money.commercialTerms.updateService(
      made,
      const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12)),
    );
    ids.add(made.id);
  }
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      'ws-1': const [
        SessionRoom(id: 'room-1', name: 'Studio 1', capacity: 14),
        SessionRoom(id: 'cabin', name: 'Cabin'),
      ],
    },
    practitioners: {
      'ws-1': [
        SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {...ids}),
        SessionPractitioner(id: 'ben', displayName: 'Ben', serviceIds: {...ids.take(1)}),
      ],
    },
  );
  final timetable = InMemorySessionTimetable(
    today: () => now == null ? DateTime(2026, 3, 2) : DateTime(now.year, now.month, now.day),
    location: () => now == null ? tz.UTC : workspaceLocationOf('Europe/Paris'),
    now: now == null ? null : () => now,
    entries: {'ws-1': entries?.call(ids) ?? const []},
    booked: booked,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, sessionResources: resources, sessionTimetable: timetable, clock: now == null ? null : FixedClock(now)),
        if (now != null)
          sessionPlanReaderProvider.overrideWithValue(TimetableSessionPlan(
            timetable: timetable,
            location: () => workspaceLocationOf('Europe/Paris'),
            serviceName: (_, id) async => id,
            dateChanges: timetable.dateChangesOf,
            standing: timetable.standingOf,
          )),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/timetable'));
  await tester.pumpAndSettle();
  return (timetable, ids);
}

Future<TimetableEntry> _stored(InMemorySessionTimetable timetable, String id) async =>
    (await timetable.entries('ws-1')).singleWhere((entry) => entry.id == id);

ScheduleBoard<TimetableEntry> _board(WidgetTester tester) =>
    tester.widget<ScheduleBoard<TimetableEntry>>(find.byType(ScheduleBoard<TimetableEntry>));

/// From one day to the next, and from one hour to the next.
double _day(WidgetTester tester) =>
    tester.getCenter(find.text('Wednesday')).dx - tester.getCenter(find.text('Tuesday')).dx;
double _hour(WidgetTester tester) =>
    tester.getCenter(find.text('11:00').first).dy - tester.getCenter(find.text('10:00').first).dy;

Future<void> _choose(WidgetTester tester, String service, {String teacher = 'ana'}) async {
  await _tap(tester, _key('session-timetable-service-$service'));
  await _tap(tester, _key('session-timetable-practitioner-$teacher'));
}

void main() {
  group('the board', () {
    testWidgets('a class carried to another day and hour is saved at once, and Undo takes it back', (tester) async {
      final (timetable, _) = await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 2, 600)]);
      await carry(tester, boardEntry('Yoga'), Offset(_day(tester), _hour(tester)));
      var stored = await _stored(timetable, 'yoga');
      expect((stored.weekday, stored.startMinute, stored.durationMinutes), (3, 660, 60));
      expect(boardEntryWords(tester, 'Yoga'), startsWith('Yoga, Wednesday, 11:00–12:00'));
      await press(tester, find.text('Undo'));
      stored = await _stored(timetable, 'yoga');
      expect((stored.weekday, stored.startMinute), (2, 600));
    });

    testWidgets('two steps are taken back one after the other', (tester) async {
      final (timetable, _) = await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 2, 600)]);
      await carry(tester, boardEntry('Yoga'), Offset(_day(tester), 0));
      await carry(tester, boardEntry('Yoga'), Offset(_day(tester), 0));
      expect((await _stored(timetable, 'yoga')).weekday, 4);
      for (final weekday in const [3, 2]) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
        await tester.pumpAndSettle();
        expect((await _stored(timetable, 'yoga')).weekday, weekday);
      }
    });

    testWidgets('what somebody else changed meanwhile is not overwritten', (tester) async {
      final (timetable, _) = await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 2, 600)]);
      await carry(tester, boardEntry('Yoga'), Offset(_day(tester), 0));
      final held = await _stored(timetable, 'yoga');
      await timetable.saveEntry(
        'ws-1',
        _entry('yoga', held.serviceId, held.weekday, 720).draft,
        id: held.id,
        expectedRevision: held.revision,
      );
      await press(tester, find.text('Undo'));
      expect(find.textContaining('was changed meanwhile'), findsWidgets);
      final stored = await _stored(timetable, 'yoga');
      expect((stored.weekday, stored.startMinute), (3, 720));
    });

    testWidgets('a teacher is not given two classes at once, not even one of a single date', (tester) async {
      final (timetable, _) = await _pump(
        tester,
        entries: (ids) => [
          _entry('yoga', ids.first, 2, 600),
          _entry('pilates', ids.last, 3, 600),
          _entry('once', ids.last, 4, 600, from: DateTime(2026, 5, 21), until: DateTime(2026, 5, 21)),
        ],
      );
      await carry(tester, boardEntry('Yoga'), Offset(_day(tester), 0));
      expect(find.text('Taken: Pilates'), findsOneWidget);
      await carry(tester, boardEntry('Yoga'), Offset(2 * _day(tester), 0));
      expect(find.textContaining('Taken: Pilates ('), findsOneWidget, reason: 'the date says which one');
      expect((await _stored(timetable, 'yoga')).weekday, 2);
    });

    testWidgets('by room and by teacher a class goes where it fits', (tester) async {
      final (timetable, _) = await _pump(
        tester,
        entries: (ids) => [_entry('yoga', ids.first, 2, 600), _entry('pilates', ids.last, 4, 600)],
      );
      double row(String name) => tester.getCenter(find.text(name).first).dy;
      await press(tester, find.byTooltip('By room'));
      await carry(tester, boardEntry('Yoga'), Offset(0, row('Cabin') - row('Studio 1')));
      expect(find.text('The room holds 1 person: no more places than that.'), findsOneWidget);
      expect((await _stored(timetable, 'yoga')).roomId, 'room-1');

      await press(tester, find.byTooltip('By practitioner'));
      await carry(tester, boardEntry('Pilates'), Offset(0, row('Ben') - row('Ana')));
      expect(find.text('Ben does not give Pilates'), findsOneWidget);
      await carry(tester, boardEntry('Yoga'), Offset(0, row('Ben') - row('Ana')));
      final stored = await _stored(timetable, 'yoga');
      expect((stored.practitionerId, stored.roomId, stored.weekday), ('ben', 'room-1', 2));
    });

    testWidgets('a class led by two and given to another teacher comes back with both', (tester) async {
      const ana = SessionLeader('ana'), ben = SessionLeader('ben', role: LeaderRole.organiser);
      final (timetable, _) = await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 2, 600)]);
      final yoga = await _stored(timetable, 'yoga');
      await timetable.saveEntry(
        'ws-1',
        yoga.draft.copyWith(leaders: const [ana, ben]),
        id: 'yoga',
        expectedRevision: yoga.revision,
      );
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).last))
          .invalidate(sessionTimetableProvider('ws-1'));
      await tester.pumpAndSettle();
      expect(boardEntryWords(tester, 'Yoga'), contains('Ana and Ben'));
      await press(tester, find.byTooltip('By practitioner'));
      expect(boardEntryWords(tester, 'Yoga'), contains('with Ben'));

      double row(String name) => tester.getCenter(find.text(name).first).dy;
      await carry(tester, boardEntry('Yoga'), Offset(0, row('Ben') - row('Ana')));
      expect((await _stored(timetable, 'yoga')).leaders, const [SessionLeader('ben')]);
      await press(tester, find.text('Undo'));
      expect((await _stored(timetable, 'yoga')).leaders, const [ana, ben]);
    });

    testWidgets('hours drawn on a free day open the form of a class then, of that length', (tester) async {
      final (timetable, ids) = await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 2, 600)]);
      final from = Offset(tester.getCenter(find.text('Friday')).dx, tester.getCenter(find.text('10:00').first).dy);
      final hand = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      for (var i = 0; i < 6; i++) {
        await hand.moveBy(Offset(0, _hour(tester) / 4));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await hand.up();
      await tester.pumpAndSettle();
      await _choose(tester, ids.last);
      await _tap(tester, _key('session-timetable-room-room-1'));
      await _tap(tester, _key('session-timetable-save'));
      final made = (await timetable.entries('ws-1')).singleWhere((entry) => entry.id != 'yoga');
      expect((made.weekday, made.serviceId), (5, ids.last));
      expect(made.startMinute, closeTo(600, 15));
      expect(made.durationMinutes, closeTo(90, 15));
    });

    testWidgets('a tap leaves the length to the class that is chosen', (tester) async {
      final (timetable, ids) = await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 2, 600)]);
      await tester.tapAt(
        Offset(tester.getCenter(find.text('Friday')).dx, tester.getCenter(find.text('10:00').first).dy + 4),
      );
      await tester.pumpAndSettle();
      await _choose(tester, ids.last);
      await _tap(tester, _key('session-timetable-room-room-1'));
      await _tap(tester, _key('session-timetable-save'));
      final made = (await timetable.entries('ws-1')).singleWhere((entry) => entry.id != 'yoga');
      expect((made.weekday, made.startMinute, made.durationMinutes), (5, 600, 45));
    });

    testWidgets('classes of a single date and those no longer given are not among the weekly ones', (tester) async {
      final (timetable, _) = await _pump(
        tester,
        entries: (ids) => [
          _entry('yoga', ids.first, 2, 600, from: DateTime(2026, 6)),
          _entry('once', ids.last, 3, 600, from: DateTime(2026, 3, 4), until: DateTime(2026, 3, 4)),
          _entry('ended', ids.last, 4, 600, from: DateTime(2025, 9), until: DateTime(2026, 2, 28)),
          _entry('retired', ids.last, 5, 600, retired: true),
        ],
      );
      expect([for (final item in _board(tester).items) item.id], ['yoga']);
      expect(boardEntryWords(tester, 'Yoga'), contains('from '), reason: 'it has not begun');
      await pressBoardTool(tester, 'former');
      expect(_key('session-timetable-former-ended'), findsOneWidget);
      expect(_key('session-timetable-restore-ended'), findsNothing, reason: 'its last day is changed in its form');
      expect(_key('session-timetable-former-once'), findsNothing);
      await press(tester, _key('session-timetable-restore-retired'));
      expect((await _stored(timetable, 'retired')).retired, isFalse);
      await press(tester, _key('session-timetable-former-close'));
      expect([for (final item in _board(tester).items) item.id], ['yoga', 'retired']);
    });

    testWidgets('the list names each class it retires, and Undo brings it back', (tester) async {
      final (timetable, _) = await _pump(
        tester,
        entries: (ids) => [_entry('early', ids.first, 1, 540), _entry('late', ids.first, 1, 1080)],
      );
      await press(tester, find.byTooltip('List'));
      expect(find.byTooltip('Retire: Yoga, Monday, 09:00–10:00, Ana, Studio 1'), findsOneWidget);
      expect(find.byTooltip('Retire: Yoga, Monday, 18:00–19:00, Ana, Studio 1'), findsOneWidget);
      await press(tester, _key('session-timetable-retire-late'));
      expect(((await _stored(timetable, 'early')).retired, (await _stored(timetable, 'late')).retired), (false, true));
      await press(tester, find.text('Undo'));
      expect((await _stored(timetable, 'late')).retired, isFalse);
    });

    testWidgets('on a phone a day at a time, and a new class goes on the day shown after its last one', (tester) async {
      final (timetable, ids) = await _pump(
        tester,
        size: const Size(390, 844),
        entries: (ids) => [_entry('yoga', ids.first, 1, 1080)],
      );
      expect(boardEntry('Yoga'), findsOneWidget);
      expect(find.byTooltip('Today'), findsNothing, reason: 'a week that stands for every week has no today');
      await pressBoardTool(tester, 'new');
      await _choose(tester, ids.last);
      await _tap(tester, _key('session-timetable-room-room-1'));
      await _tap(tester, _key('session-timetable-save'));
      final made = (await timetable.entries('ws-1')).singleWhere((entry) => entry.id != 'yoga');
      expect((made.weekday, made.startMinute), (1, 1140));
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a day without a class it starts when the working day starts', (tester) async {
      final (timetable, ids) = await _pump(tester, size: const Size(390, 844));
      await pressBoardTool(tester, 'new');
      await _choose(tester, ids.last);
      await _tap(tester, _key('session-timetable-room-room-1'));
      await _tap(tester, _key('session-timetable-save'));
      final hours =
          ProviderScope.containerOf(tester.element(find.byType(Scaffold).last))
              .read(readyWorkspaceContextProvider)
              ?.calendar
              .workHours ??
          WorkHours.defaults;
      expect((await timetable.entries('ws-1')).single.startMinute, hours.startMinutes);
    });
  });

  group('the form', () {
    testWidgets('with no class offered, the fields of a new one are open', (tester) async {
      await _pump(tester, classes: const []);
      expect(_key('session-timetable-none'), findsOneWidget);
      await pressBoardTool(tester, 'new');
      expect(_key('session-timetable-new-class'), findsOneWidget);
    });

    testWidgets('the clock is asked behind More only, and nobody without hours is outside them', (tester) async {
      final (timetable, ids) = await _pump(tester);
      await pressBoardTool(tester, 'new');
      await _choose(tester, ids.first);
      await _tap(tester, _key('session-timetable-room-room-1'));
      expect(_key('session-timetable-outside-hours'), findsNothing, reason: 'Ana has no weekly hours recorded');
      expect(_key('session-timetable-dst'), findsNothing);
      expect(find.descendant(of: _key('session-timetable-starts'), matching: find.text('Start time')), findsOneWidget);
      await _tap(tester, _key('session-timetable-more'));
      await _tap(tester, _key('session-timetable-dst-later'));
      await _tap(tester, _key('session-timetable-save'));
      expect((await timetable.entries('ws-1')).single.dstPolicy.name, 'later');
    });

    testWidgets('a class is put on the week, and the page says how many sessions it made', (tester) async {
      final (timetable, ids) = await _pump(tester);
      await pressBoardTool(tester, 'new');
      await _choose(tester, ids.first);
      await _tap(tester, _key('session-timetable-room-room-1'));
      await _tap(tester, _key('session-timetable-day-2'));
      await _tap(tester, _key('session-timetable-save'));
      final entry = (await timetable.entries('ws-1')).single;
      expect((entry.serviceId, entry.weekday), (ids.first, 2));
      expect((entry.durationMinutes, entry.capacity), (45, 12), reason: 'from the service');
      expect(find.textContaining('Saved:'), findsOneWidget);
      expect(boardEntry('Yoga'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a first day that cannot be read or is empty, and a last one that cannot be read, are refused', (
      tester,
    ) async {
      final (timetable, ids) = await _pump(tester);
      Finder text(String field) =>
          find.descendant(of: _key('session-timetable-$field'), matching: find.byType(EditableText));
      await pressBoardTool(tester, 'new');
      await _choose(tester, ids.first);
      await _tap(tester, _key('session-timetable-room-room-1'));
      Future<void> save(String from, String until, String said) async {
        await tester.enterText(text('from'), from);
        await tester.enterText(text('until'), until);
        await _tap(tester, _key('session-timetable-save'));
        expect(find.text(said), findsOneWidget);
        expect(await timetable.entries('ws-1'), isEmpty);
      }

      await save('13/31/2026', '', 'This date does not exist.');
      await save('', '', 'Enter a date.');
      await save('1/5/2027', '2/31/2027', 'This date does not exist.');
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a phone, saved with nothing chosen it names what is missing and stores nothing', (tester) async {
      final (timetable, _) = await _pump(tester, size: const Size(390, 844));
      await pressBoardTool(tester, 'new');
      await _tap(tester, _key('session-timetable-save'));
      expect(find.text('Choose a class.'), findsWidgets);
      expect(await timetable.entries('ws-1'), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a change from an old revision is refused in its words and nothing is stored', (tester) async {
      final (timetable, _) = await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 2, 600)]);
      await press(tester, boardEntry('Yoga'));
      // meanwhile someone else changes it
      final held = await _stored(timetable, 'yoga');
      await timetable.saveEntry('ws-1', held.draft, id: held.id, expectedRevision: held.revision);
      await _tap(tester, _key('session-timetable-day-3'));
      await _tap(tester, _key('session-timetable-save'));
      expect(find.textContaining('was changed meanwhile'), findsWidgets);
      expect((await _stored(timetable, 'yoga')).weekday, 2);
    });

    for (final size in const [Size(390, 844), Size(1440, 1000)]) {
      testWidgets('at ${size.width.toInt()} it says how many booked dates keep their time and place', (tester) async {
        await _pump(
          tester,
          size: size,
          entries: (ids) => [_entry('yoga', ids.first, 1, 600), _entry('pilates', ids.last, 1, 780)],
          // today is Monday 2 March: the Monday before it is past and is not counted
          booked: {
            'yoga': {DateTime(2026, 2, 23), DateTime(2026, 3, 9), DateTime(2026, 3, 16)},
          },
        );
        await press(tester, boardEntry('Yoga'));
        expect(find.text('2 booked sessions ahead keep their time and place.'), findsOneWidget);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  // Wednesday 13 May 2026, half past one in the afternoon in Paris
  final afternoon = DateTime.utc(2026, 5, 13, 11, 30);
  const begun = 'The class on Wed, May 13 at 08:00 has begun and stays as it is.';

  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    testWidgets('at ${size.width.toInt()} the form says before saving that the class of this morning stays', (tester) async {
      final (timetable, _) = await _pump(
        tester,
        size: size,
        now: afternoon,
        entries: (ids) => [_entry('yoga', ids.first, 3, 480)],
      );
      for (var day = 1; size.width < 600 && day < DateTime.wednesday; day++) {
        await press(tester, find.byTooltip('Next'));
      }
      await press(tester, boardEntry('Yoga'));
      expect(find.text(begun), findsNothing, reason: 'nothing is changed yet');
      await tester.enterText(_key('session-timetable-capacity'), '10');
      await tester.pumpAndSettle();
      expect(find.text(begun), findsOneWidget);
      await _tap(tester, _key('session-timetable-save'));
      expect((await _stored(timetable, 'yoga')).capacity, 10);
      expect(timetable.standingOf('yoga')[DateTime(2026, 5, 13)]?.entry.capacity, 12);
    });
  }

  testWidgets('a class carried by hand on the day it was given says that today\'s stays', (tester) async {
    final (timetable, _) = await _pump(tester, now: afternoon, entries: (ids) => [_entry('yoga', ids.first, 3, 480)]);
    await carry(tester, boardEntry('Yoga'), Offset(0, _hour(tester)));
    expect((await _stored(timetable, 'yoga')).startMinute, 540);
    expect(find.text(begun), findsOneWidget);
  });

  testWidgets('a new class on the week for an hour of today that is over says that today has none', (tester) async {
    final (_, ids) = await _pump(tester, now: afternoon);
    await pressBoardTool(tester, 'new');
    await _choose(tester, ids.last);
    await _tap(tester, _key('session-timetable-day-3'));
    expect(find.textContaining('No class on Wed, May 13'), findsOneWidget);
    await _tap(tester, _key('session-timetable-day-4'));
    await _tap(tester, _key('session-timetable-day-3'));
    expect(find.textContaining('No class on Wed, May 13'), findsNothing);
  });

  testWidgets('the weeks ahead are changed from the page', (tester) async {
    final (timetable, _) = await _pump(tester);
    expect(find.text('Sessions are made 8 weeks ahead'), findsOneWidget);
    await _tap(tester, _key('session-timetable-weeks'));
    await tester.enterText(_key('session-timetable-weeks-field'), '4');
    await _tap(tester, _key('session-timetable-weeks-save'));
    expect(await timetable.weeksAhead('ws-1'), 4);
    expect(find.text('Sessions are made 4 weeks ahead'), findsOneWidget);
  });

  for (final language in const ['en', 'de']) {
    testWidgets('in $language a French business\'s timetable reads 24-hour times', (tester) async {
      tester.platformDispatcher.localesTestValue = [Locale(language)];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await _pump(tester, entries: (ids) => [_entry('yoga', ids.first, 1, 540)]);
      expect(boardEntryWords(tester, 'Yoga'), contains('09:00–10:00'));
      expect(find.textContaining('AM'), findsNothing);
    });
  }

  for (final (language, width) in const [('en', 360.0), ('fr', 390.0), ('de', 768.0), ('es', 1024.0), ('it', 1440.0)]) {
    testWidgets('in $language at ${width.toInt()}, text at 1.3: nothing overflows and every control is named', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.platformDispatcher
        ..localesTestValue = [Locale(language)]
        ..textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
        tester,
        size: Size(width, 900),
        entries: (ids) => [_entry('yoga', ids.first, 1, 540), _entry('pilates', ids.last, 6, 1080)],
      );
      final problems = guardProblems(tester, width: width);
      semantics.dispose();
      expect(problems, isEmpty);
    });
  }
}
