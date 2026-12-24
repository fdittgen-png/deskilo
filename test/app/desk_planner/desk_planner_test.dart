// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner at the desk, in the Demo: it is the tab of the classes in `/calendar` (the reference
// business books places and plans classes, so there are tabs), draws the week's classes by room
// or by practitioner at 1280 and at 1920, and the keys move the week. The address keeps the planner's parameters apart
// from a booking's.
import 'package:deskilo/app/calendar/places_calendar.dart';
import 'package:deskilo/app/desk_planner/desk_planner.dart';
import 'package:deskilo/app/desk_planner/desk_planner_page.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/desk_calendar.dart';

/// The Demo's day a week after its "now": both of the week's Yoga classes are on or after the timetable's first day.
String _nextWeek() {
  final d = DateTime.parse(demoToday()).add(const Duration(days: 7));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

final _blocks = find.byWidgetPredicate(
  (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('planner-session-'),
);

/// The classes the week shows, by the ids of their sessions.
Set<String> _shown(WidgetTester tester) => {
  for (final w in tester.widgetList(_blocks)) (w.key! as ValueKey<String>).value.replaceFirst('planner-session-', ''),
};

/// The Yoga of the week, in the studio with Inès: the busiest room and the busiest practitioner, whom a window shows first
/// when the columns of all do not fit.
const _yoga = ['demo-timetable-yoga-tuesday', 'demo-timetable-yoga-thursday'];

Finder _tab(String name) => find.byKey(ValueKey('calendar-tab-$name'));

void main() {
  test('a view of the planner is part of its address', () {
    const path = '/calendar?board=sessions&day=2028-02-29&view=month';
    final address = DeskPlannerAddress.parse(Uri.parse(path).queryParameters, today: DateTime(2026));
    expect(address.view, PlannerView.month);
    expect(address.copyWith(view: PlannerView.agenda).location, '/calendar?board=sessions&day=2028-02-29&view=agenda');
  });

  for (final view in ['day', 'month', 'agenda']) {
    testWidgets('the planner opens the $view deep link', (tester) async {
      await pumpDeskCalendar(
        tester,
        size: const Size(1280, 900),
        query: '?board=sessions&day=${_nextWeek()}&view=$view',
      );
      final control = tester.widget<SegmentedButton<PlannerView>>(find.byKey(const ValueKey('planner-view')));
      expect(control.selected.single.name, view);
      expect(tester.takeException(), isNull);
    });
  }

  test('the address: the board, the week and the columns, and nothing of a booking', () {
    final a = DeskPlannerAddress.parse(
      {'board': 'sessions', 'day': '2026-12-08', 'cols': 'practitioners', 'res': 'b1'},
      today: DateTime(2026, 12, 5),
    );
    expect(a.day, DateTime(2026, 12, 8));
    expect(a.columns, PlanColumnSource.practitioners);
    expect(a.location, '/calendar?board=sessions&day=2026-12-08&cols=practitioners');
    expect(
      DeskPlannerAddress.parse({'day': '2026-02-30'}, today: DateTime(2026, 12, 5)).day,
      DateTime(2026, 12, 5),
    );
  });

  for (final width in [1280.0, 1920.0]) {
    testWidgets('at $width the week shows the Demo classes by room, then by practitioner', (tester) async {
      await pumpDeskCalendar(tester, size: Size(width, 1000), query: '?board=sessions&day=${_nextWeek()}');
      expect(find.byType(DeskPlannerPage), findsOneWidget);
      expect(_tab('places'), findsOneWidget, reason: 'the Demo books places and plans classes');
      expect(_shown(tester).map((id) => id.split('@').first), containsAll(_yoga));
      expect(find.text('Studio Lumière'), findsWidgets);
      expect(find.text('Cabine 2'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(find.descendant(of: find.byKey(deskPlannerColumnsKey), matching: find.text('Practitioners')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(locationOf(tester), contains('cols=practitioners'));
      expect(_shown(tester).map((id) => id.split('@').first), containsAll(_yoga));
      expect(find.text('Tom Vidal'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the keys: T the week of today, the arrows the next and the previous week', (tester) async {
    await pumpDeskCalendar(tester, size: const Size(1440, 1000), query: '?board=sessions&day=${_nextWeek()}');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    final after = DateTime.parse(_nextWeek()).add(const Duration(days: 7));
    expect(locationOf(tester), contains('day=${after.toIso8601String().substring(0, 10)}'));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.pump(const Duration(milliseconds: 300));
    expect(locationOf(tester), contains('day=${demoToday()}'));
    expect(locationOf(tester), contains('board=sessions'));
  });

  testWidgets('the tabs go from the places to the classes and back', (tester) async {
    await pumpDeskCalendar(tester, size: const Size(1440, 1000), query: '?day=${_nextWeek()}');
    expect(find.byType(PlacesCalendar), findsOneWidget);
    await tester.tap(_tab('sessions'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(DeskPlannerPage), findsOneWidget);
    expect(locationOf(tester), contains('day=${_nextWeek()}'));
    await tester.tap(_tab('places'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlacesCalendar), findsOneWidget);
  });
}
