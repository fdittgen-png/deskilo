// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kinds of dated entries: each belongs to one family, money says so, and the server writes the two that lie ahead.
import 'dart:io';

import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every kind belongs to one family', () {
    for (final kind in CalendarKind.values) {
      expect(CalendarGroup.values, contains(kind.group));
    }
    expect(CalendarKind.due.isMoney, isTrue);
    expect(CalendarKind.scheduled.isMoney, isTrue);
    expect(CalendarKind.due.group, CalendarGroup.money);
    expect(CalendarKind.reminder.group, CalendarGroup.bookings);
  });

  test('migration 0145 adds the two kinds to calendar_items in place', () {
    final sql = File('supabase/migrations/0145_calendar_due_dates.sql').readAsStringSync();
    expect(sql, contains("p.proname = 'calendar_items'"));
    expect(sql, contains("'due','scheduled'"));
    expect(sql, contains("'kind', 'due'"));
    expect(sql, contains("'kind', 'scheduled'"));
    expect(sql, contains('first_after_days'));
    expect(sql, contains("o.status in ('awaiting_member','pending_validation')"));
    for (final kind in [CalendarKind.due, CalendarKind.scheduled]) {
      expect(sql, contains("'${kind.wire}'"));
    }
  });
}
