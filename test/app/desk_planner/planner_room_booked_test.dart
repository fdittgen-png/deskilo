// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- the class planner shows when a placed room's place is booked on the floor plan: a block "Room
// booked" with its hours in that room's column, never who booked; a span of a room without a column draws nothing.
// The page passes the spans to the rooms' columns only.
import 'package:deskilo/app/desk_planner/desk_planner_grid.dart';
import 'package:deskilo/core/time/day_axis.dart';
import 'package:deskilo/features/sessions/domain/room_booked_span.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/pump_app.dart';

final _booked = find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('room-booked-'),
);

void main() {
  late tz.Location paris;
  setUpAll(() {
    tzdata.initializeTimeZones();
    paris = tz.getLocation('Europe/Paris');
  });

  Future<void> pump(
    WidgetTester tester,
    PlanColumnSource source,
    List<RoomBookedSpan> booked,
  ) {
    final day = DateTime(2030, 3, 5);
    return pumpApp(
      tester,
      DeskPlannerGrid(
        days: [day],
        axes: [
          buildDayAxis(paris, day, startMinutes: 8 * 60, endMinutes: 20 * 60),
        ],
        columns: const [
          PlanColumn(id: 'studio', name: 'Studio Lumière'),
          PlanColumn(id: 'cabine', name: 'Cabine 2'),
        ],
        source: source,
        sessions: const [],
        dayOf: (at) {
          final local = tz.TZDateTime.from(at, paris);
          return DateTime(local.year, local.month, local.day);
        },
        otherName: (_) => '',
        roomBooked: booked,
      ),
      size: const Size(1280, 900),
    );
  }

  final span = RoomBookedSpan(
    roomId: 'studio',
    startsAt: DateTime.utc(2030, 3, 5, 10),
    endsAt: DateTime.utc(2030, 3, 5, 11),
  );

  testWidgets(
    'a booked place shows in its room\'s column as Room booked, with its hours only',
    (tester) async {
      await pump(tester, PlanColumnSource.rooms, [
        span,
        RoomBookedSpan(
          roomId: 'gone',
          startsAt: span.startsAt,
          endsAt: span.endsAt,
        ),
      ]);
      expect(
        _booked,
        findsOneWidget,
        reason: 'a room without a column draws nothing',
      );
      expect(find.text('Room booked'), findsOneWidget);
      final label = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .map((s) => s.properties.label)
          .firstWhere((l) => l != null && l.startsWith('Room booked'));
      // the hours, and nothing of who booked
      expect(label, matches(RegExp(r'^Room booked, [0-9:.\sAPM]+ – [0-9:.\sAPM]+$')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('by practitioner, no room is shown booked', (tester) async {
    await pump(tester, PlanColumnSource.practitioners, [span]);
    expect(_booked, findsNothing);
  });
}
