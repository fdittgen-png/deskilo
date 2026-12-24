// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4993 -- class_feed_v1's answer read where the row is read: one typed ClassFeed for the directory.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'class_feed.dart';
import 'session_booking.dart';
import 'session_leaders.dart' show sessionLeadersOf;

const _context = 'class_feed_v1';

/// The directory page [raw] (class_feed_v1), typed.
ClassFeed classFeedFromJson(Object? raw) {
  final row = JsonReader.of(raw, context: _context);
  return ClassFeed(
    enabled: row.boolOr('enabled', fallback: false),
    configure: row.boolOr('configure', fallback: false),
    teachers: row.objects('teachers', _teacher),
    items: row.objects('items', _listing),
  );
}

ClassTeacherOptIn _teacher(JsonReader t) => ClassTeacherOptIn(
  id: t.string('id'),
  workspace: t.string('workspace'),
  name: t.stringOr('name'),
  enabled: t.boolOr('enabled', fallback: false),
);

ClassListing _listing(JsonReader c) => ClassListing(
  id: c.string('id'),
  workspace: c.string('workspace'),
  service: c.string('service'),
  name: c.stringOrNull('name'),
  teacher: c.stringOrNull('teacher'),
  start: c.dateTime('start'),
  end: c.dateTime('end'),
  capacity: c.intOrNull('capacity') ?? 0,
  left: c.integer('left'),
  price: c.intOrNull('price') ?? 0,
  currency: c.stringOrNull('currency'),
  public: c.boolOr('public', fallback: false),
  audience: ClassAudience.of(c.stringOrNull('audience')),
  state: SessionBookingState.of(c.stringOrNull('state')),
  booking: c.stringOrNull('booking'),
  deadline: c.dateTimeOrNull('deadline'),
  serviceId: c.stringOrNull('service_id'),
  level: c.stringOrNull('level'),
  practitioner: c.stringOrNull('practitioner'),
  timeZone: c.stringOrNull('time_zone'),
  leaders: sessionLeadersOf(c),
);
