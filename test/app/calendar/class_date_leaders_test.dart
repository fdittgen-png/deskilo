// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One date of a class in the calendar, in the Demo: it is led by other people and given back to the timetable, its places
// are set to those booked with a sentence that closes it, fewer are refused with the number before anything is planned,
// and a moved date stays moved when its places change. Who booked is spoken of for another day or a new teacher, not for
// other places or other people beside the teacher. Every week from a date, the people go with the class and the places are
// the timetable's. Where one person gives a class, the form offers the teacher and still the places.
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/screens/desk_calendar.dart';
import '../../ux/experience_guards.dart' show guardProblems;

const _ws = 'ws-1';
const _tuesday = 'demo-timetable-yoga-tuesday';
const _thursday = 'demo-timetable-yoga-thursday';
const _ines = SessionLeader('demo-practitioner-ines');
const _tom = SessionLeader('demo-practitioner-tom', role: LeaderRole.organiser);

/// Day [day] of May 2026; the week shown is that of Monday the 18th, "now" is Wednesday the 13th.
DateTime _may(int day) => DateTime(2026, 5, day);
DateTime _dateOf(String entry) => _may(entry == _tuesday ? 19 : 21);

Finder _key(String k) => find.byKey(ValueKey('planner-$k'));
Finder _places() => find.descendant(of: _key('session-places'), matching: find.byType(EditableText));
String _placesWritten(WidgetTester tester) => tester.widget<EditableText>(_places()).controller.text;

ProviderContainer _scope(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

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

/// The week of classes, with [change] on [entry]'s date already.
Future<void> _week(
  WidgetTester tester, {
  String entry = _tuesday,
  DateChange? change,
  Size size = const Size(1440, 1000),
  String view = 'week',
}) async {
  await pumpDeskCalendar(tester, size: size, query: '?board=sessions&view=$view&day=2026-05-18');
  await _settle(tester);
  if (change == null) return;
  final all = await _timetable(tester).entries(_ws);
  await _timetable(tester).saveDate(
    _ws,
    entry,
    expectedRevision: all.firstWhere((e) => e.id == entry).revision,
    recurrenceDate: _dateOf(entry),
    change: change,
  );
  _scope(tester)
    ..invalidate(sessionTimetableProvider(_ws))
    ..invalidate(sessionPlanWeekProvider);
  await _settle(tester);
}

/// The form of [entry]'s date.
Future<void> _open(WidgetTester tester, [String entry = _tuesday]) =>
    _tap(tester, boardItem('$entry@2026-05-${_dateOf(entry).day}'));

Future<void> _write(WidgetTester tester, String places) async {
  await tester.enterText(_places(), places);
  await _settle(tester);
}

/// Puts the date on day [to] of the month, where day [from] is written, in whatever order the business writes a date.
Future<void> _onDay(WidgetTester tester, int from, int to) async {
  final field = find.descendant(of: _key('session-day'), matching: find.byType(EditableText));
  final written = tester.widget<EditableText>(field).controller.text;
  expect(written, contains('$from'));
  await tester.enterText(field, written.replaceFirst('$from', '$to'));
  await _settle(tester);
}

Future<List<PlanChange>> _draft(WidgetTester tester) async =>
    (await _scope(tester).read(sessionChangeSetPortProvider).draft(_ws))?.changes ?? const [];

/// The only change of the draft, once the form is left.
Future<DatePlanned> _planned(WidgetTester tester) async {
  await _tap(tester, _key('session-add'));
  return (await _draft(tester)).single as DatePlanned;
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
    final words = tester.getSemantics(boardItem('$_tuesday@2026-05-19')).label;
    expect(words, contains('Inès Morel and Tom Vidal'), reason: 'the board names both at once');
    await _tap(tester, _key('review'));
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
    expect(_placesWritten(tester), '9');
    await _tap(tester, _key('session-leaders-back'));
    await _tap(tester, _key('session-places-back'));
    expect(_placesWritten(tester), '12');
    expect((await _planned(tester)).change, isNull);
    await _open(tester);
    expect(_placesWritten(tester), '12', reason: 'the form opens on the date as the draft leaves it');
    expect(_key('session-leader-demo-practitioner-tom'), findsNothing);
  });

  testWidgets('places set to those booked say that nobody else can book, and say nothing about the people', (
    tester,
  ) async {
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
    expect(_key('session-booked'), findsNothing, reason: 'the teacher, the day and the room stay');
    final planned = await _planned(tester);
    expect((planned.change!.own!.capacity, planned.booked), (5, BookedAnswer.keep));
    await _tap(tester, _key('review'));
    expect(_key('change-0'), findsOneWidget);
    expect(_key('booked-0'), findsNothing, reason: 'the draft does not ask either');
  });

  testWidgets('fewer places than booked are refused with the number before anything is planned', (tester) async {
    await _week(tester);
    _timetable(tester).placesBooked = (_, _) => 5;
    await _open(tester, _thursday);
    await _write(tester, '4');
    await _tap(tester, _key('session-add'));
    expect(find.textContaining('5 places are already booked'), findsWidgets);
    expect(await _draft(tester), isEmpty);
    await _write(tester, '0');
    await _tap(tester, _key('session-add'));
    expect(find.textContaining('1000'), findsWidgets);
    await _write(tester, '8');
    expect((await _planned(tester)).change, isA<DatePlacesSet>());
  });

  testWidgets('another day or a new teacher says what becomes of who booked, one person fewer beside them does not', (
    tester,
  ) async {
    await _week(
      tester,
      entry: _thursday,
      change: DateRestaffed(
        practitionerId: _ines.practitionerId,
        own: const DateOwn(leaders: [_ines, _tom]),
      ),
    );
    await _open(tester, _thursday);
    expect(_key('session-booked'), findsNothing);
    await _tap(tester, _key('session-leader-demo-practitioner-tom-out'));
    expect(_key('session-booked'), findsNothing);
    await _onDay(tester, 21, 22);
    expect(_key('session-booked'), findsOneWidget);
    await _onDay(tester, 22, 21);
    expect(_key('session-booked'), findsNothing);
  });

  testWidgets('a moved date stays moved when its places change', (tester) async {
    await _week(
      tester,
      change: DateMoved(date: _may(20), startMinute: 10 * 60),
    );
    await _open(tester);
    await _write(tester, '8');
    final change = (await _planned(tester)).change! as DateMoved;
    expect((change.date.day, change.startMinute, change.own!.capacity), (20, 10 * 60, 8));
  });

  testWidgets('nothing changed plans nothing', (tester) async {
    await _week(tester);
    await _open(tester);
    await _tap(tester, _key('session-add'));
    expect(await _draft(tester), isEmpty);
  });

  testWidgets('every week from a date, the people go with the class and the places are the timetable\'s', (
    tester,
  ) async {
    await _week(tester);
    await _open(tester);
    await _tap(tester, _key('session-practitioner-demo-practitioner-tom'));
    await _write(tester, '3');
    await _tap(tester, _key('session-weekly'));
    expect(_key('session-places'), findsNothing);
    expect(_key('session-places-weekly'), findsOneWidget);
    await _tap(tester, _key('session-add'));
    final change = (await _draft(tester)).single as EntryPlanned;
    expect((change.entryId, change.from), (_tuesday, _may(19)));
    expect(change.entry.leaders, const [_ines, _tom]);
    expect(change.entry.capacity, 12);
  });

  testWidgets('where one person gives a class the form offers the teacher, and still the places', (tester) async {
    await _week(tester);
    _timetable(tester).maxLeaders = (_) => 1;
    await _open(tester);
    expect(find.text('Teachers and organisers'), findsNothing);
    expect(tester.widget<ChoiceChip>(_key('session-practitioner-demo-practitioner-ines')).selected, isTrue);
    await _write(tester, '8');
    expect((await _planned(tester)).change, isA<DatePlacesSet>());
  });

  testWidgets('on a phone with large text the form holds', (tester) async {
    await _week(tester, size: const Size(390, 844), view: 'day');
    await _onDayStrip(tester, '19');
    await _open(tester);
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
}

/// Another day of a phone's strip.
Future<void> _onDayStrip(WidgetTester tester, String day) async {
  await tester.tap(find.text(day).first);
  await _settle(tester);
}
