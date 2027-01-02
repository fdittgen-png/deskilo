// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an appointment owes at the desk: the page of one cancelled late reads what it costs, and the Demo lets an
// appointment owe its price once it was attended, missed or cancelled late, settled once.
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/features/sessions/data/in_memory_open_places.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_payments.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_settlement.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';

final _start = DateTime.utc(2027, 1, 4, 9);

/// A late cancellation as the server's roster tells it.
Map<String, Object?> _rosterJson() => {
  'session_id': 'a1',
  'starts_at': _start.toIso8601String(),
  'ends_at': _start.add(const Duration(hours: 1)).toIso8601String(),
  'state': 'cancelled',
  'service': 'Brushing',
  'practitioner': 'Ana',
  'capacity': 1,
  'places': <Object?>[],
  'cancelled_owed': [
    {'booking_id': 'b1', 'member_id': 'm1', 'person': 'Dora', 'open_minor': 3000, 'currency': 'EUR', 'paid_by': null,
     'pass_held': false},
  ],
};

void main() {
  test('the page of an appointment cancelled late reads what it costs', () {
    final roster = SessionRoster.fromJson(_rosterJson());
    expect(roster.courseOwed.single.person, 'Dora');
    expect(roster.courseOwed.single.lateAppointment, isTrue);
    expect(roster.openPayments.single.openMinor, 3000);
  });

  test('it is counted among the open places, invoiced once, and then no longer open', () async {
    final roster = InMemorySessionRoster(
      sessions: [SessionRoster.fromJson(_rosterJson())],
      mine: const {},
      now: () => _start,
      payments: InMemoryPlacePayments(currency: 'EUR', prices: const {'a1': 3000}),
    );
    final open = InMemoryOpenPlaces(roster);
    expect((await open.open('w')).single.openMinor, 3000);
    final settlement = InMemoryPlaceSettlement(roster);
    final paid = await settlement.settle('w', requestId: 'r1', bookingId: 'b1', how: SettleHow.invoice);
    expect(paid.kind, PlacePaidKind.invoice);
    final again = await settlement.settle('w', requestId: 'r2', bookingId: 'b1', how: SettleHow.invoice);
    expect(again.number, paid.number, reason: 'a second press makes no second invoice');
    expect(await open.open('w'), isEmpty);
  });

  test('in the Demo an appointment owes its price once it is marked, never while it is booked or a deposit collects it', () {
    final book = DemoSessionBooking(() => _start, priceOf: (_) => 3000);
    final session = BookableSession(
      id: 'a1', serviceId: 's1', serviceName: 'Brushing', practitionerId: 'p1', startsAt: _start,
      endsAt: _start.add(const Duration(hours: 1)), capacity: 1, appointment: true,
    );
    book.put(session);
    int? owed(RosterPlaceState state) {
      book.keepPlaces(SessionRoster.fromJson(_rosterJson()).withPlaces([
        RosterPlace(bookingId: 'b1', memberId: 'm1', person: 'Dora', state: state),
      ]));
      return book.placesOf(session, currency: 'EUR', nameOf: (id) => id).single.payment?.openMinor;
    }

    expect(owed(RosterPlaceState.booked), isNull);
    expect(owed(RosterPlaceState.attended), 3000);
    expect(owed(RosterPlaceState.noShow), 3000);
    book.depositCollects = (_) => true;
    expect(owed(RosterPlaceState.attended), isNull);
  });
}
