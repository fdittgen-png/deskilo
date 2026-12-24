// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's calendar, as the second manual test saw it:
//  * #4847 — the week groups its places by level: one "First floor", the
//    Meeting room Chiara booked under it, the level Reserve offers it on;
//  * #4848 — on a 390 px phone `/calendar?view=alerts` opens the Alerts,
//    also when the calendar was already open on another view, and every tab
//    is named in whole words.
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../helpers/screens/desk_calendar.dart';

final _places = find.byType(ScheduleBoard<Reservation>);

/// The levels the board's rows stand under, top to bottom, with the places under each.
Map<String, List<String>> _groups(WidgetTester tester) {
  final out = <String, List<String>>{};
  String? current;
  for (final place in tester.widget<ScheduleBoard<Reservation>>(_places).resources) {
    final level = place.group;
    if (level != current) expect(out, isNot(contains(level)), reason: 'a level is one group');
    (out[current = level] ??= []).add(place.id);
  }
  return out;
}

void main() {
  testWidgets('#4847 the Meeting room stands under the one First floor, a level Reserve offers', (tester) async {
    await pumpDeskCalendar(tester, query: '?board=places&view=week&day=${demoToday()}');
    expect(_groups(tester)['First floor'], contains(DemoSpace.meetingRoom));
    // The Demo's own container: what the board read, Reserve reads too.
    final demo = ProviderScope.containerOf(tester.element(_places));
    final levels = demo.read(levelsProvider).requireValue;
    final level = demo.read(targetLevelsProvider).requireValue[DemoSpace.meetingRoom];
    expect(levels.map((l) => l.id), contains(level));
    expect(levels.firstWhere((l) => l.id == level).name, 'First floor');
  });

  testWidgets('#4848 at 390 the address opens Alerts, also over an open calendar, and every tab says its name whole', (
    tester,
  ) async {
    await pumpDeskCalendar(tester, size: const Size(390, 844));
    final alerts = find.byKey(const ValueKey('calendar-alerts-view'));
    expect(alerts, findsNothing);

    await goTo(tester, '/calendar?view=alerts');
    expect(alerts, findsOneWidget);
    for (final name in tester.renderObjectList<RenderParagraph>(
      find.descendant(of: find.byKey(const ValueKey('calendar-tabs')), matching: find.byType(RichText)),
    )) {
      expect(name.didExceedMaxLines, isFalse, reason: name.text.toPlainText());
    }

    await goTo(tester, '/reserve');
    await goTo(tester, '/calendar?board=mine&view=month');
    expect(alerts, findsNothing);
    expect(find.byKey(const ValueKey('my-calendar')), findsOneWidget);
  });
}
