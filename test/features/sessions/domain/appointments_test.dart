// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- a refused appointment time names the next free times in its detail (1176): read from a map or from JSON
// text; any other detail names none. The answer of a booking carries the booking and the session made for it.
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const next = '{"reason": "taken", "next": [{"practitioner_id": "p-1", "starts_at": "2026-12-15T09:30:00Z", '
      '"ends_at": "2026-12-15T10:30:00Z"}]}';

  test('the next free times of a refusal, from JSON text or a map', () {
    final times = nextFreeTimesOf(next);
    expect(times.single.practitionerId, 'p-1');
    expect(times.single.startsAt, DateTime.utc(2026, 12, 15, 9, 30));
    expect(
      nextFreeTimesOf({'next': [{'practitioner_id': 'p-2', 'starts_at': '2026-12-15T11:00:00Z', 'ends_at': '2026-12-15T12:00:00Z'}]})
          .single
          .practitionerId,
      'p-2',
    );
  });

  test('a detail that names none, or is no JSON, gives none', () {
    expect(nextFreeTimesOf('{"reason": "full"}'), isEmpty);
    expect(nextFreeTimesOf('{not json'), isEmpty);
    expect(nextFreeTimesOf(null), isEmpty);
    expect(nextFreeTimesOf('taken'), isEmpty);
  });

  test('the answer of a booked appointment', () {
    final a = AppointmentAnswer.fromJson(const {
      'booking_id': 'b-1', 'state': 'booked', 'session_id': 's-1', 'practitioner_id': 'p-1',
      'starts_at': '2026-12-15T09:00:00Z', 'ends_at': '2026-12-15T10:00:00Z', 'replayed': true,
    });
    expect(a.booking.state, SessionBookingState.booked);
    expect(a.booking.replayed, isTrue);
    expect(a.sessionId, 's-1');
  });

  test('the answer of an appointment held for its deposit names the invoice and until when it is held', () {
    final a = AppointmentAnswer.fromJson(const {
      'booking_id': 'b-2', 'state': 'held', 'held_until': '2026-12-15T08:30:00Z', 'session_id': 's-2',
      'practitioner_id': 'p-1', 'starts_at': '2026-12-15T09:00:00Z', 'ends_at': '2026-12-15T10:00:00Z',
      'deposit': {'deposit_id': 'd-1', 'invoice_id': 'i-1', 'number': 'F-1', 'amount_minor': 1500, 'currency': 'EUR'},
    });
    expect(a.booking.state, SessionBookingState.held);
    expect(a.booking.heldUntil, DateTime.utc(2026, 12, 15, 8, 30));
    expect((a.booking.deposit!.invoiceId, a.booking.deposit!.number, a.booking.deposit!.amountMinor), ('i-1', 'F-1', 1500));
  });

  test('an appointment without a deposit holds nothing', () {
    final a = SessionBookingAnswer.fromJson(const {'booking_id': 'b-3', 'state': 'booked'});
    expect(a.heldUntil, isNull);
    expect(a.deposit, isNull);
  });
}
