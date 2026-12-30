// SPDX-License-Identifier: AGPL-3.0-or-later
//
// ONE table of what bookings use in half-days (test/fixtures/half_day_cases.json): the app and the Demo answer every
// case here, the server answers the same cases in the pgTAP file written from the table
// (supabase/tests/database/1549_half_day_cases.sql, compared below).
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/money/demo_member_statement.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/reservations/domain/booking_use.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_half_day_pgtap.dart';

final _table = jsonDecode(File(halfDayFixturePath).readAsStringSync()) as Map<String, Object?>;
final _cases = (_table['cases']! as List).cast<Map<String, Object?>>();
final _zone = _table['timezone']! as String;
final _from = DateTime.parse(_table['from']! as String);

/// The working hours of the case [c], read as the app reads them from the rules of a business.
WorkHours _hoursOf(Map<String, Object?> c) {
  final [start, boundary, end] = (c['hours'] ?? _table['hours'])! as List;
  return WorkHours.fromRules({
    WorkHours.keyStart: start,
    WorkHours.keyBoundary: boundary,
    WorkHours.keyEnd: end,
  });
}

/// Whether bookings outside the working hours are free in the case [c].
bool _outsideIsFree(Map<String, Object?> c) => (c['outside'] ?? _table['outside']) == 'free';

/// The clock of the business in the case [c].
WorkspaceCalendar _calendarOf(Map<String, Object?> c) => WorkspaceCalendar(
  timezone: _zone,
  openWeekdays: const [1, 2, 3, 4, 5, 6, 7],
  workHours: _hoursOf(c),
  closures: const [],
  wholeDayCountsTwoFrom: _from,
);

/// The bookings of the case [c], each from and to an instant.
List<({DateTime start, DateTime end})> _bookingsOf(Map<String, Object?> c) {
  final calendar = _calendarOf(c);
  DateTime at(Object? text) {
    final t = DateTime.parse('${text}Z');
    return calendar.at(t.year, t.month, t.day, t.hour, t.minute);
  }

  return [
    for (final b in (c['bookings']! as List).cast<List<Object?>>()) (start: at(b[0]), end: at(b[1])),
  ];
}

void main() {
  test('the app says what the table says a booking adds, one after the other', () {
    final wrong = <String>[];
    for (final c in _cases) {
      final count = HalfDayCount(calendar: _calendarOf(c), byTheHour: false, outsideIsFree: _outsideIsFree(c));
      final held = <CountedBooking>[];
      var used = 0;
      for (final b in _bookingsOf(c)) {
        final booking = (start: b.start, end: b.end, usesHalfDays: true);
        used += count.added(booking, held);
        held.add(booking);
      }
      final want = halfDayMonths(c).values.fold(0, (sum, n) => sum + n);
      if (used != want) wrong.add('${c['id']} ${c['what']}: $used, the table says $want');
    }
    expect(wrong, isEmpty);
  });

  test('the Demo\'s statement uses what the table says, month by month', () {
    final wrong = <String>[];
    final f = DemoFixture.build(now: DateTime(2027, 2, 15, 10));
    for (final c in _cases) {
      final i = f.workspaces.workspaces.indexWhere((w) => w.id == 'ws-1');
      f.workspaces.workspaces[i] = f.workspaces.workspaces[i].copyWith(timezone: _zone, wholeDayCountsTwoFrom: _from);
      f.workspaces.workHours['ws-1'] = _hoursOf(c);
      f.workspaces.bookingPolicies['ws-1'] = BookingPolicies(
        outsideHoursMode: _outsideIsFree(c) ? OutsideHoursMode.free : OutsideHoursMode.charged,
      );
      final bookings = FakeReservationRepository()
        ..reservations.addAll([
          for (final (n, b) in _bookingsOf(c).indexed)
            Reservation(
              id: 'b$n',
              workspaceId: 'ws-1',
              memberId: 'member-2',
              seatId: 'seat-1',
              startsAt: b.start,
              endsAt: b.end,
              status: ReservationStatus.completed,
            ),
        ]);
      final source = demoStatementSource(f.workspaces, bookings, 'ws-1', actor: () => 'member-1');
      for (final MapEntry(key: month, value: want) in halfDayMonths(c).entries) {
        final used = source.usedHalfDays('member-2', month);
        if (used != want) wrong.add('${c['id']} $month ${c['what']}: $used, the table says $want');
      }
    }
    expect(wrong, isEmpty);
  });

  test('the server is asked the same table', () {
    expect(File(halfDayPgtapPath).readAsStringSync(), buildHalfDayPgtap(_table));
  });
}
