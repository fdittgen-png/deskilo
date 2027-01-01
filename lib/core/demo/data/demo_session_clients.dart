// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 -- the Demo's returning clients of the reference studio: the people on today's rosters, under the
// same ids, so a walk-in of someone already booked is checked in on their own place; each with when the practitioner
// last had them, on the Demo's calendar. The sessions' in-memory clients answer the search and book through the Demo's
// appointments (demo_sessions.dart). The same clients are the desk's customers table, each with their late
// cancellations and their no-shows.
import '../demo_clock.dart' show demoAt, demoDateOf;
import '../demo_space_ids.dart';
import '../seed/demo_course_features.dart' show DeskCustomerBooking, DeskCustomers, DeskCustomersPort;
import '../seed/demo_practice_seed.dart' show demoPracticeClients;

/// The reference studio's returning clients: an id of today's rosters, a name, and how many days ago the practitioner
/// last had them (null: never).
const List<({String id, String name, int? daysAgo})> _returning = [
  (id: 'demo-roster-member-camille', name: 'Camille Roux', daysAgo: 12),
  (id: 'demo-roster-member-hugo', name: 'Hugo Lambert', daysAgo: 40),
  (id: 'demo-roster-member-jade', name: 'Jade Perrin', daysAgo: null),
  (id: 'demo-roster-member-louis', name: 'Louis Fabre', daysAgo: 5),
  (id: 'demo-roster-member-nina', name: 'Nina Garnier', daysAgo: null),
];

/// The returning clients on the Demo's day [now], each made by [make] from its id, name and the start of its last
/// session with the practitioner (at 10:00, that many days ago). The practice's are its own clients.
List<T> demoReturningClients<T>(
  DateTime now,
  T Function({required String memberId, required String name, DateTime? lastWithMe}) make, {
  String workspaceId = demoFirstSpaceId,
}) {
  if (workspaceId == demoPracticeSpaceId) {
    return [for (final c in demoPracticeClients) make(memberId: c.id, name: c.name)];
  }
  final today = demoDateOf(now);
  return [
    for (final c in _returning)
      make(
        memberId: c.id,
        name: c.name,
        lastWithMe: switch (c.daysAgo) {
          final d? => demoAt(today.year, today.month, today.day - d, 10),
          null => null,
        },
      ),
  ];
}

/// The reference studio's customers as the desk reads them on the Demo's day [now]: the returning clients, with their
/// last visit and their late cancellations and no-shows, each made by [customer]. What they hold is kept in the one
/// store the desk's tasks work on (demoHeldBy), so no holding is named here.
List<C> demoDeskCustomers<C>(
  DateTime now,
  C Function({
    required String memberId,
    required String name,
    DateTime? lastVisit,
    int? lateCancellations,
    int? noShows,
  }) customer,
) {
  // late cancellations and no-shows: Hugo cancelled late once, Jade did not come twice
  const missed = <String, (int, int)>{'demo-roster-member-hugo': (1, 0), 'demo-roster-member-jade': (0, 2)};
  return demoReturningClients(
    now,
    ({required memberId, required name, lastWithMe}) => customer(
      memberId: memberId,
      name: name,
      lastVisit: lastWithMe,
      lateCancellations: missed[memberId]?.$1 ?? 0,
      noShows: missed[memberId]?.$2 ?? 0,
    ),
  );
}

/// The desk's customers as the server lists them: whoever may be booked. Somebody who left as a member is not among them,
/// a customer of the invoices or not; what they were booked for before stays readable under their id.
class DemoBookableCustomers implements DeskCustomersPort {
  /// Over [everybody], leaving out whom [gone] names.
  const DemoBookableCustomers(this.everybody, this.gone);

  /// The same customers with those who left, for the figures of the years they were here.
  final DeskCustomersPort everybody;

  /// The ids of the members who may not be booked any more.
  final Future<Set<String>> Function() gone;

  @override
  Future<DeskCustomers> read(String workspaceId) async {
    final all = await everybody.read(workspaceId);
    final left = await gone();
    return DeskCustomers(
      scope: all.scope,
      complete: all.complete,
      customers: [for (final c in all.customers) if (!left.contains(c.memberId)) c],
    );
  }

  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) =>
      everybody.bookingsOf(workspaceId, memberId);
}
