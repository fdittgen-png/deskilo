// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sessions an absence touches, read from the rosters kept in memory: the Demo's side of what the server lists.
import '../domain/member_absences.dart';
import '../domain/session_roster.dart';
import 'in_memory_session_roster.dart';

/// Far enough ahead for every date the memory holds, where an absence has no end.
const Duration _noEnd = Duration(days: 366);

/// The scheduled sessions of [roster] led by [practitionerId] between [from] and [to], still to come. [people] says
/// whether the reader may see who is booked.
Future<List<TouchedSession>> rosterSessionsTouched(
  InMemorySessionRoster roster,
  String? practitionerId, {
  required DateTime from,
  required DateTime? to,
  required bool people,
}) async {
  if (practitionerId == null) return const [];
  final day = await roster.day('', from: from.subtract(const Duration(days: 1)), to: to ?? from.add(_noEnd), mine: false);
  return [
    for (final s in day)
      if (s.state == RosterSessionState.scheduled && s.endsAt.isAfter(roster.now()) && s.endsAt.isAfter(from))
        for (final l in s.leaders)
          if (l.practitionerId == practitionerId)
            TouchedSession(
              sessionId: s.id,
              kind: TouchedKind.lesson,
              service: s.service,
              startsAt: s.startsAt,
              endsAt: s.endsAt,
              practitionerId: practitionerId,
              teaches: l.teaches,
              otherTeacher: s.leaders.any((o) => o.teaches && o.practitionerId != practitionerId),
              booked: s.booked,
              people: people
                  ? [
                      for (final p in roster.sessionOf(s.id)?.places ?? const <RosterPlace>[]) // empty-ok: nobody booked
                        (bookingId: p.bookingId, memberId: p.memberId, person: p.person),
                    ]
                  : null,
            ),
  ];
}
