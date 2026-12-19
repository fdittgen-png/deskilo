// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 -- the Demo's returning clients of the reference studio: the people on today's rosters, under the
// same ids, so a walk-in of someone already booked is checked in on their own place; each with when the practitioner
// last had them, on the Demo's calendar. The sessions' in-memory clients answer the search and book through the Demo's
// appointments (demo_sessions.dart).
import '../demo_clock.dart' show demoAt, demoDateOf;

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
