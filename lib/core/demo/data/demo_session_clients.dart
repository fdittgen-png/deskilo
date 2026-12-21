// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 -- the Demo's returning clients of the reference studio: the people on today's rosters, under the
// same ids, so a walk-in of someone already booked is checked in on their own place; each with when the practitioner
// last had them, on the Demo's calendar. The sessions' in-memory clients answer the search and book through the Demo's
// appointments (demo_sessions.dart). The same clients are the desk's customers table, each with what they hold, their
// late cancellations and their no-shows.
import '../demo_clock.dart' show demoAt, demoDateOf;
import '../demo_names.dart';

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
/// session with the practitioner (at 10:00, that many days ago).
List<T> demoReturningClients<T>(
  DateTime now,
  T Function({required String memberId, required String name, DateTime? lastWithMe}) make,
) {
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
/// last visit, what each holds (a pass with sessions left, a membership to the month's end, a pass awaiting payment, a
/// pass frozen this week) and their late cancellations and no-shows, each made by [customer] and [holding].
List<C> demoDeskCustomers<C, H>(
  DateTime now,
  C Function({
    required String memberId,
    required String name,
    DateTime? lastVisit,
    List<H>? holdings,
    int? lateCancellations,
    int? noShows,
  }) customer,
  H Function({required String name, bool pending, int? sessionsLeft, DateTime? validUntil, DateTime? frozenUntil})
      holding,
) {
  final today = demoDateOf(now);
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  final tenClasses = DemoNames.of(DemoName.tenClassCard);
  final held = <String, List<H>>{
    'demo-roster-member-camille': [holding(name: tenClasses, sessionsLeft: 7, validUntil: day(157))],
    'demo-roster-member-hugo': [
      holding(name: 'Deux cours par semaine', validUntil: DateTime(today.year, today.month + 1, 0)),
    ],
    'demo-roster-member-louis': [holding(name: tenClasses, pending: true, sessionsLeft: 10, validUntil: day(180))],
    'demo-roster-member-nina': [holding(name: tenClasses, sessionsLeft: 3, validUntil: day(60), frozenUntil: day(4))],
  };
  // late cancellations and no-shows: Hugo cancelled late once, Jade did not come twice
  const missed = <String, (int, int)>{'demo-roster-member-hugo': (1, 0), 'demo-roster-member-jade': (0, 2)};
  return demoReturningClients(
    now,
    ({required memberId, required name, lastWithMe}) => customer(
      memberId: memberId,
      name: name,
      lastVisit: lastWithMe,
      holdings: held[memberId] ?? const [],
      lateCancellations: missed[memberId]?.$1 ?? 0,
      noShows: missed[memberId]?.$2 ?? 0,
    ),
  );
}
