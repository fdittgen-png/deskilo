// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's calendar, as the second manual test saw it:
//  * #4847 — at the desk the week groups its places by level: one "First
//    floor", the Meeting room Chiara booked under it, the level Reserve
//    offers it on;
//  * #4848 — on a 390 px phone `/calendar?view=alerts` opens the Alerts view,
//    also when the calendar was already open on another view, and the view
//    switch names the view in whole words.
import 'package:deskilo/app/desk_calendar/desk_grid_rows.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/desk_calendar.dart';

/// The headers of the grid's place column, top to bottom, with the places
/// under each.
Map<String, List<String>> _groups(WidgetTester tester) {
  final out = <String, List<String>>{};
  final headers = <String>[];
  for (final name in tester.widgetList<DeskPlaceName>(
    find.byType(DeskPlaceName, skipOffstage: false),
  )) {
    final header = name.entry.header;
    if (header != null) {
      headers.add(header);
      out.putIfAbsent(header, () => []);
    } else if (headers.isNotEmpty) {
      out[headers.last]!.add(name.entry.place!.id);
    }
  }
  expect(headers.toSet().length, headers.length, reason: 'a level is one group: $headers');
  return out;
}

void main() {
  testWidgets('#4847 at the desk the Meeting room stands under the one First '
      'floor, a level Reserve offers', (tester) async {
    await pumpDeskCalendar(tester, query: '?view=week&day=${demoToday()}');
    final groups = _groups(tester);
    expect(groups['First floor'], contains(DemoSpace.meetingRoom));
    // The Demo's own container: what the grid read, Reserve reads too.
    final demo = ProviderScope.containerOf(tester.element(find.byType(DeskPlaceName).first));
    final levels = demo.read(levelsProvider).requireValue;
    final level = demo.read(targetLevelsProvider).requireValue[DemoSpace.meetingRoom];
    expect(levels.map((l) => l.id), contains(level));
    expect(levels.firstWhere((l) => l.id == level).name, 'First floor');
  });

  testWidgets('#4848 at 390 the address opens Alerts, also over an open '
      'calendar, and the switch says the view whole', (tester) async {
    await pumpDeskCalendar(tester, size: const Size(390, 844));
    expect(find.byKey(const ValueKey('calendar-alerts-view')), findsNothing);

    await goTo(tester, '/calendar?view=alerts');
    expect(find.byKey(const ValueKey('calendar-alerts-view')), findsOneWidget);
    final name = find.byKey(const ValueKey('calendar-view-name'));
    expect(tester.widget<Text>(name).data, 'Alerts');
    expect(
      tester.renderObject<RenderParagraph>(
        find.descendant(of: name, matching: find.byType(RichText)),
      ).didExceedMaxLines,
      isFalse,
    );

    await goTo(tester, '/reserve');
    await goTo(tester, '/calendar?view=month');
    expect(find.byKey(const ValueKey('calendar-alerts-view')), findsNothing);
    expect(tester.widget<Text>(name).data, 'Month');
  });
}
