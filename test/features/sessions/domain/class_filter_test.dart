// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- the class filters: an open filter keeps every class, a chosen one keeps its own and leaves out a class with
// no value for it; the choices are each key once, in the order of their words, and a row naming none offers nothing.
// "Add to my calendar" writes a file only for a class the person is booked into: never a waiting place, an offer, a
// cancelled booking or an unknown state.
import 'package:deskilo/features/sessions/domain/class_calendar_file.dart';
import 'package:deskilo/features/sessions/domain/class_feed.dart';
import 'package:deskilo/features/sessions/domain/class_filter.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter_test/flutter_test.dart';

ClassListing _class(SessionBookingState state, {String? booking = 'b1'}) => ClassListing(
  id: 'c1',
  workspace: 'ws-1',
  service: 'Yoga, gentle',
  name: 'Studio Lumière',
  start: DateTime.utc(2026, 12, 14, 9),
  end: DateTime.utc(2026, 12, 14, 10),
  capacity: 12,
  left: 3,
  state: state,
  booking: booking,
);

void main() {
  test('an open filter keeps all; a chosen one keeps its own and leaves out a class naming none', () {
    expect(ClassFilter.none.keeps(service: 's1'), isTrue);
    expect(ClassFilter.none.active, isFalse);

    final yoga = ClassFilter.none.withService('s1').withLevel('Beginner');
    expect(yoga.active, isTrue);
    expect(yoga.keeps(service: 's1', level: 'Beginner'), isTrue);
    expect(yoga.keeps(service: 's1', level: 'Advanced'), isFalse);
    expect(yoga.keeps(service: 's1'), isFalse, reason: 'a class with no level is not a beginner class');
    expect(yoga.withLevel(null).keeps(service: 's1'), isTrue);
    expect(ClassFilter.none.withPractitioner('p1').keeps(practitioners: ['p2']), isFalse);
  });

  test('the choices are each key once, in the order of their words; a row naming none offers nothing', () {
    final rows = [('s2', 'yoga'), ('s1', 'Barre'), ('s2', 'yoga'), ('', 'nameless'), ('s3', '')];
    final choices = classFilterChoices(rows, (r) => (key: r.$1, label: r.$2));
    expect(choices, [(key: 's1', label: 'Barre'), (key: 's2', label: 'yoga')]);
  });

  test('a booked class is a calendar file of one confirmed event at the business; no other state is', () {
    final file = classCalendarFile(_class(SessionBookingState.booked), now: DateTime.utc(2026, 12, 13))!;
    expect(file.fileName, matches(RegExp(r'^deskilo-20261214-[0-9a-f]{8}\.ics$')));
    expect(file.text, contains('DTSTART:20261214T090000Z\r\n'));
    expect(file.text, contains('DTEND:20261214T100000Z\r\n'));
    expect(file.text, contains(r'SUMMARY:Yoga\, gentle'));
    expect(file.text, contains('LOCATION:Studio Lumière'));
    expect(file.text, contains('STATUS:CONFIRMED'));
    expect(file.text, isNot(contains('b1')), reason: 'the UID digests the booking, never names it');
    expect(classCalendarFile(_class(SessionBookingState.booked), now: DateTime.utc(2026, 12, 12))!.fileName, file.fileName,
        reason: 'a reimport lands on the same event');

    for (final state in [
      SessionBookingState.waiting,
      SessionBookingState.offered,
      SessionBookingState.cancelled,
      SessionBookingState.held,
      SessionBookingState.unknown,
    ]) {
      expect(classCalendarFile(_class(state), now: DateTime.utc(2026, 12, 13)), isNull, reason: '$state is no confirmed booking');
    }
    expect(classCalendarFile(_class(SessionBookingState.booked, booking: null), now: DateTime.utc(2026, 12, 13)), isNull);
  });
}
