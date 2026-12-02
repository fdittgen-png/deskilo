// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the booking fields a recording names are the attempt's payload
// keys, plus the time the sheet reports.

import 'package:deskilo/features/task_recorder/application/booking_observation.dart';
import 'package:deskilo/features/task_recorder/domain/booking_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the payload keys are the named fields, and time is the other', () {
    final keys = bookingAttemptPayload(
      forSomeoneElse: false,
      series: false,
      checkIn: false,
    ).keys.toSet();
    expect({for (final f in BookingField.values) f.wire}, {...keys, 'time'});
  });

  test('a field this app does not know points at no control', () {
    expect(BookingField.fromWire('colour'), isNull);
    expect(BookingField.fromWire(null), isNull);
    expect(BookingField.fromWire('check_in')?.anchor, 'booking-check-in-now');
  });
}
