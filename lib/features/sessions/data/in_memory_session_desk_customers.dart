// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk in memory, for the Demo and the tests: the answer given, as the server would scope
// it for the reader.
import '../../../core/text/collation.dart';
import '../domain/session_clients.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_roster.dart';

/// Answers the desk's customers it was given, in the server's order (by name).
class InMemoryDeskCustomers implements DeskCustomersPort {
  /// [answer] is what the reader is given: the desk's scope with every figure, or a practitioner's own clients.
  /// [bookings] are each customer's bookings by member id, the latest first.
  /// [made] are the clients made at the desk since, and [rosters] the classes whose places count: a visit from the
  /// check-in on, never from the booking.
  InMemoryDeskCustomers(this.answer, {this.bookings = const {}, this.made, this.rosters, this.sold});

  final DeskCustomers answer;
  final Map<String, List<DeskCustomerBooking>> bookings;

  final List<SessionClient> Function()? made;
  final Iterable<SessionRoster> Function()? rosters;

  /// What a customer was sold or granted since, by member id.
  final List<DeskHolding> Function(String memberId)? sold;

  /// The classes [memberId] has a place in, the latest first.
  List<(SessionRoster, RosterPlace)> _placesOf(String memberId) => [
    for (final s in rosters?.call() ?? const <SessionRoster>[])
      for (final p in s.places)
        if (p.memberId == memberId) (s, p),
  ]..sort((a, b) => b.$1.startsAt.compareTo(a.$1.startsAt));

  /// The start of the last class [memberId] was checked in to; [known] when none is later.
  DateTime? _lastVisit(String memberId, DateTime? known) {
    final came = _placesOf(memberId).where((e) => e.$2.state == RosterPlaceState.attended).firstOrNull?.$1.startsAt;
    return came == null || (known != null && known.isAfter(came)) ? known : came;
  }

  @override
  Future<DeskCustomers> read(String workspaceId) async => DeskCustomers(
    scope: answer.scope,
    complete: answer.complete,
    customers: [
      for (final c in answer.customers)
        DeskCustomer(
          memberId: c.memberId,
          name: c.name,
          hasAccount: c.hasAccount,
          lastVisit: _lastVisit(c.memberId, c.lastVisit),
          holdings: switch (c.holdings) {
            // a figure the reader is not given stays absent
            null => null,
            final held => [...held, ...?sold?.call(c.memberId)],
          },
          lateCancellations: c.lateCancellations,
          noShows: c.noShows,
        ),
      for (final c in made?.call() ?? const <SessionClient>[])
        DeskCustomer(
          memberId: c.memberId,
          name: c.name,
          lastVisit: _lastVisit(c.memberId, null),
          holdings: sold?.call(c.memberId) ?? const [],
          lateCancellations: 0,
          noShows: 0,
        ),
    ]..sort((a, b) => compareNames(a.name, b.name)),
  );

  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async =>
      bookings[memberId] ??
      [
        for (final (s, p) in _placesOf(memberId))
          DeskCustomerBooking(id: p.bookingId, startsAt: s.startsAt, service: s.service, state: p.state),
      ];
}
