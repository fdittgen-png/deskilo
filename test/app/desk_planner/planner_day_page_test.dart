// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner on a phone: the planner's address opens one day as a list, not the phone's calendar;
// the arrows walk the days; a tap on a class opens the desk's form, its change goes to the draft, and Publish below the
// list applies it (here: the Yoga class of next Tuesday cancelled, the others of the day still held). Only the day shown is read.
import 'package:deskilo/app/desk_planner/desk_planner_draft.dart';
import 'package:deskilo/app/desk_planner/planner_day_page.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/desk_calendar.dart';

const _ws = 'ws-1';

/// The Tuesday after the Demo's week.
DateTime _nextTuesday() {
  final d = DateTime.parse(demoToday());
  return DateTime(d.year, d.month, d.day - d.weekday + DateTime.tuesday + DateTime.daysPerWeek);
}

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The Yoga class of [day] in the day's list.
Finder _yoga(DateTime day) => find.byKey(ValueKey('planner-day-session-demo-timetable-yoga-tuesday@${_iso(day)}'));

/// Every class in the day's list.
Finder _classes() => find.byWidgetPredicate(
  (w) =>
      w is ListTile &&
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('planner-day-session-'),
);

void main() {
  testWidgets('a phone opens the marked month and drills into the chosen class day', (tester) async {
    final day = _iso(_nextTuesday());
    await pumpDeskCalendar(
      tester,
      size: const Size(390, 844),
      query: '?board=sessions&view=month&day=$day',
    );
    await _settle(tester);
    await tester.tap(find.byKey(ValueKey('calendar-cell-$day')));
    await _settle(tester);
    expect(_yoga(_nextTuesday()), findsOneWidget);
    expect(locationOf(tester), contains('view=day'));
    expect(locationOf(tester), contains('day=$day'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone opens the planner as its day, walks the days and cancels a date through the draft', (
    tester,
  ) async {
    final tuesday = _nextTuesday();
    await pumpDeskCalendar(tester, size: const Size(400, 860), query: '?board=sessions&day=${_iso(tuesday)}');
    await _settle(tester);
    expect(find.byType(PlannerDayPage), findsOneWidget, reason: 'the planner, not the phone calendar');
    expect(_classes(), findsNWidgets(3), reason: 'Tuesday: Yoga, Barre and Pilates');
    expect(find.text('Yoga'), findsOneWidget);
    // #4688 -- the class is listed at its timetable's hour on the business's clock, whatever the device's zone
    expect(
      find.descendant(of: _yoga(tuesday), matching: find.textContaining(RegExp(r'^0?9:30'))),
      findsOneWidget,
      reason: 'Yoga starts at 9:30 where it is held',
    );

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('planner-day-prev')));
      await _settle(tester);
    }
    expect(find.byKey(const ValueKey('planner-day-empty')), findsOneWidget, reason: 'Sunday has no class');
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('planner-day-next')));
      await _settle(tester);
    }

    await tester.tap(_yoga(tuesday));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('planner-session-cancel')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('planner-session-add')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-draft-count')), findsOneWidget);
    expect(_yoga(tuesday), findsOneWidget, reason: 'a draft changes nothing yet');

    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    final scope = ProviderScope.containerOf(tester.element(find.byType(PlannerDayPage)));
    expect(await scope.read(sessionChangeSetPortProvider).draft(_ws), isNull, reason: 'published');
    expect(_yoga(tuesday), findsNothing, reason: 'the date is cancelled');
    expect(_classes(), findsNWidgets(2), reason: 'the other classes of the day are held');
    expect(tester.takeException(), isNull);
  });
}
