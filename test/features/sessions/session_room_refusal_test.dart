// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refused room reservation says why, with the values the server names, and never throws on a detail it cannot read.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/sessions/domain/session_room_refusal.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(registerSessionRefusals);
  final l10n = AppLocalizationsEn();

  /// What a person reads for the server's [detail].
  String words(String? detail) => FeatureRefusals.wordsFor(l10n, DkCode.dko17, detail) ?? '';

  test('a taken room says by what and when', () {
    expect(words('{"by": "class", "from": "14:00", "until": "15:00", "reason": "room_taken"}'),
        'Room taken 14:00–15:00 by a class');
    expect(words('{"by": "appointment", "from": "10:00", "until": "11:00", "reason": "room_taken"}'),
        'Room taken 10:00–11:00 by an appointment');
    expect(words('{"by": "booking", "from": "09:00", "until": "12:00", "reason": "room_taken"}'),
        'Room taken 09:00–12:00 by a booking of its place');
    expect(words('{"by": "something new", "from": "09:00", "until": "12:00", "reason": "room_taken"}'),
        'Room taken 09:00–12:00 by a reservation');
  });

  test('a rule of the room says its value', () {
    expect(words('{"from": "08:00", "until": "20:00", "reason": "hours"}'),
        'This room may be reserved for one’s own work from 08:00 to 20:00');
    expect(words('{"reason": "too_late", "minutes": 120}'), 'Reserve at least 2 hours ahead');
    expect(words('{"reason": "too_late", "minutes": 90}'), 'Reserve at least 90 minutes ahead');
    expect(words('{"reason": "own_work_closed"}'), 'This room is not open to practitioners’ own work');
  });

  test('a cancelling refused for its bookings says how many people', () {
    expect(words('{"people": 3, "reason": "people_booked"}'),
        '3 people are booked — move or call off the sessions first');
    expect(words('{"people": 1, "reason": "people_booked"}'),
        '1 person is booked — move or call off the sessions first');
  });

  test('every reason has words, and an unknown or unreadable detail the general ones', () {
    for (final r in SessionRoomRefusalReason.values) {
      expect(words('{"reason": "${r.wire}"}'), isNotEmpty, reason: r.name);
    }
    for (final detail in [null, '', 'room', '[]', '{"reason": "later"}']) {
      expect(words(detail), causeUnknown(l10n, l10n.refusalSessionRoomReserveOther), reason: '$detail');
    }
  });

  test('a class on a reserved room says so, apart from a booked place', () {
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dko15, 'room_reserved'), 'The room is reserved then');
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dko15, 'room_place_booked'), isNot('The room is reserved then'));
  });

  test('a room that cannot be hired says what is missing', () {
    for (final (reason, said) in [
      ('no_hire_price', 'No hire price is set for this room, ask the business'),
      ('no_billing_customer', 'Link a billing customer first'),
      ('no_hire_service', 'The business has not chosen the service room hire is invoiced as'),
      ('service_unknown', 'This service is not on offer here'),
      ('hire_not_due', 'Nothing is owed for this reservation, or not yet'),
      ('customer_unknown', 'This customer cannot be invoiced here'),
    ]) {
      expect(words('{"reason": "$reason"}'), said);
    }
  });
}
