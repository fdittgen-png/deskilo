// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the reservations calendar's rules, apart from its screen.
import 'package:deskilo/features/calendar/presentation/screens/calendar_screen/calendar_screen_rules.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Booking = ({String member, DateTime day});

void main() {
  test('a day carries a marker for my bookings, another for other members, both when both', () {
    final bookings = <_Booking>[
      (member: 'm-me', day: DateTime(2026, 9, 3)),
      (member: 'm-ana', day: DateTime(2026, 9, 3)),
      (member: 'm-ana', day: DateTime(2026, 9, 5)),
    ];
    final days = calendarMarkerDays(bookings, me: 'm-me', memberOf: (b) => b.member, dayOf: (b) => b.day);
    expect(days.mine, {DateTime(2026, 9, 3)});
    expect(days.others, {DateTime(2026, 9, 3), DateTime(2026, 9, 5)});
  });

  test('without a member of mine, every booking is another member\'s', () {
    final days = calendarMarkerDays([(member: 'm-ana', day: DateTime(2026, 9, 3))],
        me: null, memberOf: (b) => b.member, dayOf: (b) => b.day);
    expect(days.mine, isEmpty);
    expect(days.others, {DateTime(2026, 9, 3)});
  });

  test('a month steps across the year in both directions', () {
    expect(monthAfter(DateTime(2026, 12), 1), DateTime(2027));
    expect(monthAfter(DateTime(2026), -1), DateTime(2025, 12));
  });
}
