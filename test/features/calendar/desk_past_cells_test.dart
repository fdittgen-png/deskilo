// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4842 — the calendar offered "new booking" on days already over. A cell is
// judged on the business's clock (Paris), whatever zone the device reports:
// a day whose end on that clock is not after the business's now is inert,
// and on today the stretch before now is not offered. A workspace that takes
// past bookings (no bookableFrom) keeps every cell.
import 'package:deskilo/app/desk_calendar/desk_calendar.dart';
import 'package:deskilo/app/desk_calendar/desk_day_grid.dart';
import 'package:deskilo/app/desk_calendar/desk_grid_rows.dart';
import 'package:deskilo/app/desk_calendar/desk_metrics.dart';
import 'package:deskilo/app/desk_calendar/desk_week_grid.dart';
import 'package:deskilo/core/time/day_axis.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/pump_app.dart';

const _seat = Seat(
  id: 's1',
  workspaceId: 'ws',
  deskId: 'd',
  name: 'Seat 1',
  x: 0,
  y: 0,
  orientation: SeatOrientation.n,
  chair: '',
  amenities: [],
);

const _place = DeskPlace(id: 's1', name: 'Seat 1', seat: _seat);

Key _freeDay(int day) => ValueKey('desk-free-s1-2026-5-$day');

void main() {
  late tz.Location paris;
  setUpAll(() {
    tzdata.initializeTimeZones();
    paris = tz.getLocation('Europe/Paris');
  });

  Future<void> pumpWeek(WidgetTester tester, DateTime? bookableFrom) => pumpApp(
    tester,
    Scaffold(
      body: DeskWeekGrid(
        days: [for (var d = 11; d <= 17; d++) DateTime(2026, 5, d)],
        entries: const [DeskGridEntry.place(_place)],
        bookings: const [],
        names: const {},
        selectedId: null,
        today: DateTime(2026, 5, 13),
        isOpen: (_) => true,
        dayStart: (d) => tz.TZDateTime(paris, d.year, d.month, d.day),
        onOpen: (_) {},
        onFree: (_, _) {},
        bookableFrom: bookableFrom,
      ),
    ),
    size: const Size(1400, 400),
  );

  testWidgets('the week: days over on the business clock offer no booking',
      (tester) async {
    // 00:30 in Paris on 13 May is still 12 May in a Pacific zone: the
    // business's day decides, so 12 May is over.
    await pumpWeek(tester, tz.TZDateTime(paris, 2026, 5, 13, 0, 30));
    expect(find.byKey(_freeDay(11)), findsNothing);
    expect(find.byKey(_freeDay(12)), findsNothing);
    expect(find.byKey(_freeDay(13)), findsOneWidget, reason: 'today');
    expect(find.byKey(_freeDay(14)), findsOneWidget);
  });

  testWidgets('the week: a space taking past bookings keeps every day',
      (tester) async {
    await pumpWeek(tester, null);
    expect(find.byKey(_freeDay(11)), findsOneWidget);
    expect(find.byKey(_freeDay(12)), findsOneWidget);
  });

  testWidgets('the day: the stretch before the business now is not offered',
      (tester) async {
    final axis = buildDayAxis(
      paris,
      DateTime(2026, 5, 13),
      startMinutes: 8 * 60,
      endMinutes: 18 * 60,
    );
    final chosen = <DateTime>[];
    await pumpApp(
      tester,
      Scaffold(
        body: DeskDayGrid(
          axis: axis,
          entries: const [DeskGridEntry.place(_place)],
          bookings: const [],
          names: const {},
          selectedId: null,
          zoom: 1,
          open: true,
          onOpen: (_) {},
          onFree: (_, at) => chosen.add(at),
          bookableFrom: tz.TZDateTime(paris, 2026, 5, 13, 11),
        ),
      ),
      size: const Size(1300, 400),
    );
    final ppm = deskDayScale(
      room: 1300 - DeskCalendarMetrics.placeColumn,
      minutes: axis.minutes,
    ).pixelsPerMinute;
    final row = tester.getTopLeft(find.byKey(deskRowKey('s1')));
    Future<void> tapAt(int elapsed) async {
      await tester.tapAt(Offset(row.dx + elapsed * ppm, row.dy + 20));
      await tester.pump();
    }

    await tapAt(60 + 30); // 09:30, over
    expect(chosen, isEmpty);
    await tapAt(4 * 60 + 30); // 12:30, ahead
    expect(
      chosen.map((i) => tz.TZDateTime.from(i, paris).hour),
      [12],
    );
  });
}
