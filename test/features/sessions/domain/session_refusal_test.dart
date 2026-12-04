// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 -- a refused booking command read from its code and detail, whatever shape the detail takes.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/session_booking_refusal.dart';
import 'package:deskilo/features/sessions/domain/session_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the code names the kind and the detail its reason, as JSON text or a map', () {
    final full = SessionRefusal.of(DkCode.dko08, '{"reason": "full"}');
    expect(full.kind, SessionRefusalKind.booking);
    expect(full.reason, SessionBookingRefusal.full);
    expect(full.full, isTrue);
    expect(SessionRefusal.of(DkCode.dko08, {'reason': 'clash'}).reason, SessionBookingRefusal.clash);
    expect(SessionRefusal.of(DkCode.dko09, '{"reason": "unknown"}').kind, SessionRefusalKind.cancel);
    expect(SessionRefusal.of(DkCode.dko10, null).kind, SessionRefusalKind.requestReused);
  });

  test('a wrong-typed detail names no reason, and is never thrown', () {
    for (final details in <Object?>['not json', '[1, 2]', '{"reason": 7}', 42, null, {'reason': null}]) {
      final r = SessionRefusal.of(DkCode.dko08, details);
      expect(r.reason, SessionBookingRefusal.notBookable, reason: '$details');
      expect(r.full, isFalse);
    }
  });

  test('an unknown code or reason is named, not guessed', () {
    expect(SessionRefusal.of('not-a-code', '{"reason": "full"}').kind, SessionRefusalKind.other);
    expect(SessionRefusal.of('not-a-code', '{"reason": "full"}').full, isFalse);
    expect(SessionRefusal.of(null, null).kind, SessionRefusalKind.other);
    expect(SessionRefusal.of(DkCode.dko08, '{"reason": "next_year"}').reason, SessionBookingRefusal.notBookable);
  });
}
