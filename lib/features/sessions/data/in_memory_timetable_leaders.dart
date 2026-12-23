// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who leads the classes of a timetable held in memory, judged and kept as the server does (1329), with its own refusals.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_change_set.dart';
import '../domain/session_leader_refusal.dart';
import '../domain/session_leaders.dart';
import '../domain/session_resources.dart' show SessionPractitioner;
import '../domain/session_timetable.dart';

/// What the server throws for [refusal]: its code, and its reason with the number it names.
PostgrestException leaderRefused(SessionLeaderRefusal refusal) => PostgrestException(
  message: refusal.reason.wire,
  code: DkCode.dko01,
  details: jsonEncode({
    'reason': refusal.reason.wire,
    if (refusal.reason == SessionLeaderRefusalReason.tooMany) 'max': refusal.count,
    if (refusal.reason == SessionLeaderRefusalReason.placesBooked) 'booked': refusal.count,
  }),
);

/// [leaders] when the server would take them, else its refusal. Without [practitioners] everybody named is one who gives the
/// class.
List<SessionLeader> judgedLeaders(
  List<SessionLeader> leaders, {
  required List<SessionPractitioner>? practitioners,
  required String serviceId,
  required int max,
  String? lead,
}) {
  final refusal = sessionLeadersRefusal(
    leaders,
    practitioners: practitioners ??
        [for (final l in leaders) SessionPractitioner(id: l.practitionerId, displayName: '', serviceIds: {serviceId})],
    serviceId: serviceId,
    max: max,
    lead: lead,
  );
  if (refusal != null) throw leaderRefused(refusal);
  return leaders;
}

/// Who leads [entry]: the leaders it holds, or its practitioner alone.
List<SessionLeader> leadersOfEntry(TimetableEntry entry) =>
    entry.leaders.isEmpty ? [SessionLeader(entry.practitionerId)] : entry.leaders;

/// The practitioner [change] names for its date; null when it keeps the entry's.
String? _leadOfDate(DateChange? change) => change?.own?.leaders?.leadId ?? switch (change) {
  DateMoved(:final practitionerId) || DateRestaffed(:final practitionerId) => practitionerId,
  DateCancelled() || DatePlacesSet() || null => null,
};

/// What [entry]'s date says with [change]: its leaders, its places, and the [booked] ones.
DateLeaders dateLeadersOf(TimetableEntry entry, DateChange? change, {required int booked}) {
  final lead = _leadOfDate(change);
  final held = leadersOfEntry(entry);
  return DateLeaders(
    leaders: change?.own?.leaders ?? (lead == null ? held : held.ledBy(lead)),
    capacity: change?.own?.capacity ?? entry.capacity,
    kind: change?.toPayload()['kind'] as String?,
    ownLeaders: lead != null,
    ownCapacity: change?.own?.capacity != null,
    booked: booked,
  );
}

/// [change] with what the date keeps of [held]: a change that names neither leaders nor places leaves both, and a
/// practitioner named alone takes the place of the date's lead.
DateChange dateChangeKept(DateChange change, DateChange? held) {
  final before = held?.own;
  if (change.own != null || before == null || change is DateCancelled) return change;
  final lead = _leadOfDate(change);
  final own = DateOwn(
    leaders: lead == null ? before.leaders : before.leaders?.ledBy(lead),
    capacity: before.capacity,
  );
  return switch (change) {
    DateMoved() => DateMoved(
      date: change.date,
      startMinute: change.startMinute,
      practitionerId: change.practitionerId,
      roomId: change.roomId,
      own: own,
    ),
    DateRestaffed() => DateRestaffed(practitionerId: change.practitionerId, roomId: change.roomId, own: own),
    DateCancelled() || DatePlacesSet() => change,
  };
}
