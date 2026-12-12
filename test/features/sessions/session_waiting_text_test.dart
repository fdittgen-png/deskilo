// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4804 -- where a person stands on a class's waiting list, as the booking page says it: their number when it is known,
// and never "number 0" when it is not, on the page and as they join the list.
import 'package:deskilo/features/sessions/presentation/session_booking_screen.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();

void main() {
  test('a known position is said with its number', () {
    expect(sessionWaitingText(_en, 3), _en.sessionBookingWaitingAt(3));
    expect(
      sessionWaitingText(_en, 3, joined: true),
      _en.sessionBookingJoined(3),
    );
  });

  test('an unknown position, or 0, is said without a number', () {
    for (final unknown in [null, 0]) {
      expect(
        sessionWaitingText(_en, unknown),
        _en.sessionBookingWaitingUnnumbered,
      );
      expect(
        sessionWaitingText(_en, unknown, joined: true),
        _en.sessionBookingJoinedUnnumbered,
      );
      expect(sessionWaitingText(_en, unknown), isNot(contains('0')));
    }
  });
}
