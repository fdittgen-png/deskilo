// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk in memory, for the Demo and the tests: the answer given, as the server would scope
// it for the reader.
import '../../../core/text/collation.dart';
import '../domain/session_clients.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_roster.dart';

/// A practitioner's own people, by member id with their names, and whether they teach a session.
typedef OwnClients = ({Map<String, String> people, bool Function(String sessionId) teaches});

/// Answers the desk's customers it was given, in the server's order (by name).
class InMemoryDeskCustomers implements DeskCustomersPort {
  /// [answer] is what the reader is given: the desk's scope with every figure, or a practitioner's own clients.
  /// [bookings] are each customer's bookings by member id, the latest first.
  /// [made] are the clients made at the desk since, and [rosters] the classes whose places count: a visit from the
  /// check-in on, never from the booking.
  /// [invoiced] are the customers of the invoices in a business who hold something or were booked.
  InMemoryDeskCustomers(this.answer, {this.bookings = const {}, this.made, this.rosters, this.sold, this.own, this.invoiced});

  final DeskCustomers answer;
  final Map<String, List<DeskCustomerBooking>> bookings;

  final List<SessionClient> Function()? made;
  final Iterable<SessionRoster> Function()? rosters;

  /// What a customer was sold or granted since, by member id.
  final List<DeskHolding> Function(String memberId)? sold;

  /// The customers a business has on record for its invoices, from their first pass or appointment on. Who was only
  /// invoiced is not among them.
  final List<SessionClient> Function(String workspaceId)? invoiced;

  /// The reader's own people in a business, null for a reader of every customer. It refuses who may read none.
  final Future<OwnClients?> Function(String workspaceId)? own;

  /// The classes [memberId] has a place in, the latest first; only those [where] accepts.
  List<(SessionRoster, RosterPlace)> _placesOf(String memberId, {bool Function(String sessionId)? where}) => [
    for (final s in rosters?.call() ?? const <SessionRoster>[])
      if (where == null || where(s.sessionId)) for (final p in s.places)
        if (p.memberId == memberId) (s, p),
  ]..sort((a, b) => b.$1.startsAt.compareTo(a.$1.startsAt));

  /// The start of the last class [memberId] was checked in to, of those [where] accepts; [known] when none is later.
  DateTime? _lastVisit(String memberId, DateTime? known, {bool Function(String sessionId)? where}) {
    final came = _placesOf(memberId, where: where).where((e) => e.$2.state == RosterPlaceState.attended).firstOrNull?.$1.startsAt;
    return came == null || (known != null && known.isAfter(came)) ? known : came;
  }

  @override
  Future<DeskCustomers> read(String workspaceId) async => switch (await own?.call(workspaceId)) {
    final mine? => _ownOf(mine),
    null => _every(workspaceId),
  };

  /// The people of [mine] with the last visit to the reader, and no figure: an absent one, never a zero.
  DeskCustomers _ownOf(OwnClients mine) {
    final known = {for (final c in answer.customers) c.memberId: c};
    // the desk's own names come first: the directory leaves somebody without an account blank for a reader like this
    final named = {
      ..._onlyBooked(),
      for (final c in made?.call() ?? const <SessionClient>[]) c.memberId: c.name,
      for (final c in answer.customers) c.memberId: c.name,
    };
    return DeskCustomers(
      scope: DeskCustomerScope.own,
      customers: [
        for (final MapEntry(key: id, value: name) in mine.people.entries)
          DeskCustomer(
            memberId: id,
            name: named[id] ?? name,
            hasAccount: known[id]?.hasAccount ?? false,
            lastVisit: _lastVisit(id, known[id]?.lastVisit, where: mine.teaches),
          ),
      ]..sort((a, b) => compareNames(a.name, b.name)),
    );
  }

  /// The people with a place on the rosters who are neither among the customers given nor made at the desk.
  Map<String, String> _onlyBooked() {
    final known = {
      for (final c in answer.customers) c.memberId,
      for (final c in made?.call() ?? const <SessionClient>[]) c.memberId,
    };
    return {
      for (final s in rosters?.call() ?? const <SessionRoster>[])
        for (final p in s.places)
          if (!known.contains(p.memberId)) p.memberId: p.person,
    };
  }

  /// The people who are neither among the customers given nor made at the desk: with a place on the rosters, or among
  /// the [invoiced] of [workspaceId].
  Map<String, String> _sinceBooked(String workspaceId) => {
    ..._onlyBooked(),
    for (final c in invoiced?.call(workspaceId) ?? const <SessionClient>[]) c.memberId: c.name,
  };

  /// Every customer of [workspaceId] with every figure.
  DeskCustomers _every(String workspaceId) => DeskCustomers(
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
      for (final MapEntry(key: id, value: name) in _sinceBooked(workspaceId).entries)
        DeskCustomer(
          memberId: id,
          name: name,
          lastVisit: _lastVisit(id, null),
          holdings: sold?.call(id) ?? const [],
          lateCancellations: 0,
          noShows: _placesOf(id).where((e) => e.$2.state == RosterPlaceState.noShow).length,
        ),
    ]..sort((a, b) => compareNames(a.name, b.name)),
  );

  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async =>
      // the rows are for whoever reads every customer
      await own?.call(workspaceId) != null
      ? const []
      : bookings[memberId] ?? [
        for (final (s, p) in _placesOf(memberId))
          DeskCustomerBooking(
            id: p.bookingId,
            sessionId: s.sessionId,
            startsAt: s.startsAt,
            service: s.service,
            state: p.state,
          ),
      ];
}
