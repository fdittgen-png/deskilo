// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One date of a class in the planner, in the Demo: it is led by other people and given back to the timetable, its places
// are set to those booked with a sentence that closes it, fewer are refused with the number before anything is planned,
// and a moved date stays moved when its places change. The people booked are asked about for a new lead, not for other
// places or other people beside the lead. Where one person leads a class, and from a server that knows no leaders, the
// form offers the practitioner as before.
import 'package:deskilo/app/desk_planner/desk_planner_date_form.dart';
import 'package:deskilo/app/desk_planner/desk_planner_page.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/desk_calendar.dart';
import '../../ux/experience_guards.dart' show guardProblems;

const _ws = 'ws-1';
const _tuesday = 'demo-timetable-yoga-tuesday';
const _thursday = 'demo-timetable-yoga-thursday';
const _ines = SessionLeader('demo-practitioner-ines');
const _tom = SessionLeader('demo-practitioner-tom', role: LeaderRole.organiser);

/// The day [offset] days after the Monday a week after the Demo's "now".
DateTime _day(int offset) {
  final d = DateTime.parse(demoToday()).add(const Duration(days: 7));
  return DateTime(d.year, d.month, d.day - (d.weekday - 1) + offset);
}

DateTime _dateOf(String entry) => _day(entry == _tuesday ? 1 : 3);

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Finder _key(String k) => find.byKey(ValueKey('planner-$k'));
Finder _places() => find.descendant(of: _key('session-places'), matching: find.byType(EditableText));

ProviderContainer _scope(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

InMemorySessionTimetable _timetable(WidgetTester tester) =>
    _scope(tester).read(sessionTimetableRepositoryProvider) as InMemorySessionTimetable;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

/// The planner's week, with [change] on [entry]'s date already.
Future<void> _week(WidgetTester tester, {String entry = _tuesday, DateChange? change}) async {
  await pumpDeskCalendar(tester, size: const Size(1440, 1000), query: '?board=sessions&day=${_iso(_day(0))}');
  await _settle(tester);
  if (change != null) await _given(tester, entry, change);
}

/// [change] kept on [entry]'s date, and the week read again.
Future<void> _given(WidgetTester tester, String entry, DateChange change) async {
  final all = await _timetable(tester).entries(_ws);
  await _timetable(tester).saveDate(
    _ws,
    entry,
    expectedRevision: all.firstWhere((e) => e.id == entry).revision,
    recurrenceDate: _dateOf(entry),
    change: change,
  );
  ProviderScope.containerOf(tester.element(find.byType(DeskPlannerPage)))
    ..invalidate(sessionTimetableProvider(_ws))
    ..invalidate(sessionPlanWeekProvider);
  await _settle(tester);
}

/// The form of [entry]'s date.
Future<void> _open(WidgetTester tester, [String entry = _tuesday]) =>
    _tap(tester, find.byKey(ValueKey('planner-session-$entry@${_iso(_dateOf(entry))}')));

Future<void> _write(WidgetTester tester, String places) async {
  await tester.enterText(_places(), places);
  await _settle(tester);
}

/// The only change of the draft.
Future<DatePlanned> _planned(WidgetTester tester) async {
  await _tap(tester, _key('session-add'));
  final draft = await _scope(tester).read(sessionChangeSetPortProvider).draft(_ws);
  return draft!.changes.single as DatePlanned;
}

void main() {
  testWidgets('one date is led by more people, and given back to the timetable', (tester) async {
    await _week(tester);
    await _open(tester);
    expect(find.text('Teachers and organisers'), findsOneWidget);
    expect(_key('session-leader-demo-practitioner-ines-leads'), findsOneWidget);
    expect(_key('session-leaders-back'), findsNothing);
    await _tap(tester, _key('session-practitioner-demo-practitioner-tom'));
    expect(_key('session-leaders-back'), findsOneWidget);
    await _tap(tester, _key('session-leaders-back'));
    expect(_key('session-leader-demo-practitioner-tom'), findsNothing);
    expect(_key('session-leaders-back'), findsNothing);
    await _tap(tester, _key('session-practitioner-demo-practitioner-tom'));
    final change = (await _planned(tester)).change!;
    expect(change, isA<DateRestaffed>());
    expect(change.own!.leaders, const [_ines, _tom]);
    expect(find.textContaining('other teachers or organisers'), findsOneWidget, reason: 'the draft says what changes');
  });

  testWidgets('a date with leaders and places of its own goes back to the timetable whole', (tester) async {
    await _week(
      tester,
      change: DateRestaffed(
        practitionerId: _ines.practitionerId,
        own: const DateOwn(leaders: [_ines, _tom], capacity: 9),
      ),
    );
    await _open(tester);
    expect(_key('session-leader-demo-practitioner-tom'), findsOneWidget);
    expect(tester.widget<EditableText>(_places()).controller.text, '9');
    await _tap(tester, _key('session-leaders-back'));
    await _tap(tester, _key('session-places-back'));
    expect(tester.widget<EditableText>(_places()).controller.text, '12');
    expect((await _planned(tester)).change, isNull);
  });

  testWidgets('places set to those booked say that nobody else can book, and ask nothing about the people', (tester) async {
    await _week(tester);
    _timetable(tester).placesBooked = (_, _) => 5;
    await _open(tester, _thursday);
    expect(find.text('5 places are booked.'), findsOneWidget);
    expect(_key('session-booked'), findsNothing);
    await _write(tester, '5');
    expect(_key('session-places-full'), findsOneWidget);
    await _write(tester, '6');
    expect(_key('session-places-full'), findsNothing);
    await _write(tester, '5');
    await _tap(tester, _key('session-practitioner-demo-practitioner-tom'));
    expect(_key('session-booked'), findsNothing, reason: 'the lead, the day and the room stay');
    final planned = await _planned(tester);
    expect((planned.change!.own!.capacity, planned.booked), (5, BookedAnswer.keep));
    expect(_key('booked-0'), findsNothing, reason: 'the draft does not ask either');
  });

  testWidgets('fewer places than booked are refused with the number before anything is planned', (tester) async {
    await _week(tester);
    _timetable(tester).placesBooked = (_, _) => 5;
    await _open(tester, _thursday);
    await _write(tester, '4');
    await _tap(tester, _key('session-add'));
    expect(find.textContaining('5 places are already booked'), findsWidgets);
    expect(await _scope(tester).read(sessionChangeSetPortProvider).draft(_ws), isNull);
    await _write(tester, '0');
    await _tap(tester, _key('session-add'));
    expect(find.textContaining('1000'), findsWidgets);
    await _write(tester, '8');
    final planned = await _planned(tester);
    expect(planned.change, isA<DatePlacesSet>());
  });

  testWidgets('another day of a booked date asks what becomes of its people, one person fewer beside the lead does not', (tester) async {
    await _week(
      tester,
      entry: _thursday,
      change: DateRestaffed(practitionerId: _ines.practitionerId, own: const DateOwn(leaders: [_ines, _tom])),
    );
    await _open(tester, _thursday);
    expect(_key('session-booked'), findsNothing);
    await _tap(tester, _key('session-leader-demo-practitioner-tom-out'));
    expect(_key('session-booked'), findsNothing);
    await _tap(tester, _key('session-day-${_day(4).day}'));
    expect(_key('session-booked'), findsOneWidget);
    await _tap(tester, _key('session-day-${_day(3).day}'));
    expect(_key('session-booked'), findsNothing);
  });

  testWidgets('a moved date stays moved when its places change', (tester) async {
    await _week(tester, change: DateMoved(date: _day(2), startMinute: 10 * 60));
    await _open(tester);
    await _write(tester, '8');
    final change = (await _planned(tester)).change! as DateMoved;
    expect((_iso(change.date), change.startMinute, change.own!.capacity), (_iso(_day(2)), 10 * 60, 8));
  });

  testWidgets('nothing changed plans nothing', (tester) async {
    await _week(tester);
    await _open(tester);
    await _tap(tester, _key('session-add'));
    expect(await _scope(tester).read(sessionChangeSetPortProvider).draft(_ws), isNull);
  });

  testWidgets('where one person leads a class the form offers the practitioner, and still the places', (tester) async {
    await _week(tester);
    _timetable(tester).maxLeaders = (_) => 1;
    await _open(tester);
    expect(find.text('Teachers and organisers'), findsNothing);
    expect(tester.widget<ChoiceChip>(_key('session-practitioner-demo-practitioner-ines')).selected, isTrue);
    await _write(tester, '8');
    expect((await _planned(tester)).change, isA<DatePlacesSet>());
  });

  testWidgets('on a phone with large text the form holds', (tester) async {
    await pumpDeskCalendar(tester, size: const Size(390, 844), query: '?board=sessions&day=${_iso(_day(1))}');
    await _settle(tester);
    await _tap(
      tester,
      find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('planner-day-session-'),
      ).first,
    );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _settle(tester);
    await _tap(tester, _key('session-practitioner-demo-practitioner-tom'));
    expect(_key('session-leader-demo-practitioner-tom'), findsOneWidget);
    expect(guardProblems(tester, width: 390), isEmpty);
    await Scrollable.ensureVisible(tester.element(_key('session-places')), alignment: 0.5);
    await _settle(tester);
    expect(guardProblems(tester, width: 390), isEmpty);
  });

  group('the fields alone', () {
    final date = DateTime(2026, 3, 10);
    final entry = TimetableEntry(
      id: 'e',
      serviceId: 'yoga',
      practitionerId: 'ana',
      weekday: DateTime.tuesday,
      startMinute: 570,
      durationMinutes: 60,
      capacity: 12,
      validFrom: DateTime(2026, 3, 3),
    );
    final session = PlannedSession(
      id: 's',
      serviceId: 'yoga',
      serviceName: 'Yoga',
      practitionerId: 'ana',
      startsAt: DateTime(2026, 3, 10, 9, 30),
      endsAt: DateTime(2026, 3, 10, 10, 30),
      capacity: 12,
      entryId: 'e',
      recurrenceDate: date,
    );
    final PlannerWeek week = (
      days: [date],
      rooms: const [],
      practitioners: const [
        SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {'yoga'}),
        SessionPractitioner(id: 'ben', displayName: 'Ben', serviceIds: {'yoga'}),
      ],
      source: PlanColumnSource.practitioners,
      minuteOf: (at) => at.hour * 60 + at.minute,
      dateOf: (at) => DateTime(at.year, at.month, at.day),
    );

    /// The fields of [session]'s date, with [read] as what the server says of who leads it.
    Future<PlannerDateForm> pumpFields(WidgetTester tester, PlannedSession session, EntryLeaders? read) async {
      final form = PlannerDateForm.of(session, entry, week);
      addTearDown(form.fields.dispose);
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) =>
                  PlannerDateFields(workspaceId: _ws, form: form, week: week, refresh: () => setState(() {})),
            ),
          ),
        ),
        overrides: [
          ...standardTestOverrides(),
          sessionEntryLeadersProvider.overrideWith((ref, _) async => read),
        ],
      );
      await tester.pumpAndSettle();
      return form;
    }

    testWidgets('an older server is offered the practitioner alone, and no places', (tester) async {
      final form = await pumpFields(tester, session, null);
      expect(_key('session-places'), findsNothing);
      expect(find.text('Teachers and organisers'), findsNothing);
      await tester.tap(_key('session-practitioner-ben'));
      await tester.pumpAndSettle();
      expect(form.statement()!.change!.toPayload(), {'kind': 'restaffed', 'practitioner_id': 'ben', 'room_id': null});
    });

    testWidgets('a new lead asks what becomes of the people booked; the people beside the lead do not', (tester) async {
      final booked = PlannedSession(
        id: 's',
        serviceId: 'yoga',
        serviceName: 'Yoga',
        practitionerId: 'ana',
        startsAt: session.startsAt,
        endsAt: session.endsAt,
        capacity: 12,
        entryId: 'e',
        recurrenceDate: date,
        booked: 2,
      );
      const ana = SessionLeader('ana');
      await pumpFields(
        tester,
        booked,
        const EntryLeaders(
          leaders: [ana],
          capacity: 12,
          maxLeaders: 6,
          date: DateLeaders(leaders: [ana], capacity: 12, booked: 2),
        ),
      );
      await _tap(tester, _key('session-practitioner-ben'));
      expect(_key('session-leader-ben'), findsOneWidget);
      expect(_key('session-booked'), findsNothing);
      await _tap(tester, _key('session-leader-ben-up'));
      expect(_key('session-booked'), findsOneWidget);
    });
  });
}
