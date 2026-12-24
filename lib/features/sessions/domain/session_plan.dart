// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's read model: the sessions of a week as the desk plans them, with the room and the
// practitioner each runs with, and the columns the week is drawn in -- the rooms or the practitioners. The column source
// is a parameter, so S9's practitioner columns are this grid with another source. Read only: the draft week and its
// publication come with the change set (S7 PR 2).
import 'package:meta/meta.dart';

import 'session_leaders.dart';
import 'session_resources.dart';

/// The state of a session (1065). [unknown] answers a state this app does not know.
enum PlannedSessionState {
  draft('draft'),
  scheduled('scheduled'),
  heldForPayment('held_for_payment'),
  completed('completed'),
  cancelled('cancelled'),
  expired('expired'),
  unknown('');

  const PlannedSessionState(this.wire);

  final String wire;

  static PlannedSessionState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ?? unknown;

  /// The session does not take place.
  bool get isOff => this == cancelled || this == expired;
}

/// One session of the plan.
@immutable
class PlannedSession {
  const PlannedSession({
    required this.id,
    required this.serviceId,
    required this.serviceName,
    required this.practitionerId,
    required this.startsAt,
    required this.endsAt,
    required this.capacity,
    this.roomId,
    this.state = PlannedSessionState.scheduled,
    this.revision = 1,
    this.entryId,
    this.recurrenceDate,
    this.booked = 0,
    this.leaders = const [],
  });

  final String id;
  final String serviceId;
  final String serviceName;
  final String practitionerId;

  /// Who leads it in their order, by id; empty from a server that knows [practitionerId] alone. By practitioner the
  /// session stands in the column of its lead only: a move or an edit acts on it once.
  final List<SessionLeader> leaders;

  /// The names of its leaders by [names], the lead first.
  List<String> leaderNamesIn(Map<String, String> names) =>
      leaderNamesBy(names, leaders, practitionerId: practitionerId);

  /// The timetable entry that made it and the date it recurs on (1074); null for a session made by hand. A change to
  /// one session is a change to this date of this entry.
  final String? entryId;
  final DateTime? recurrenceDate;

  /// null: an online session.
  final String? roomId;
  final DateTime startsAt;
  final DateTime endsAt;
  final int capacity;
  final PlannedSessionState state;

  /// The revision the server holds; a change will be sent with the one read.
  final int revision;

  /// #3636 -- how many people hold a place in it (a booking not cancelled, as session_generate counts them): a change to
  /// a booked session asks what becomes of them.
  final int booked;
}

/// What the planner's columns are.
enum PlanColumnSource {
  rooms('rooms'),
  practitioners('practitioners');

  const PlanColumnSource(this.wire);

  final String wire;

  static PlanColumnSource of(String? wire) => wire == practitioners.wire ? practitioners : rooms;
}

/// One column of the plan: a room, a practitioner, or the online sessions (no [id]).
@immutable
class PlanColumn {
  const PlanColumn({required this.id, required this.name});

  /// null: the column of the sessions given online.
  final String? id;

  /// Empty for the online column: its words are the page's.
  final String name;

  bool get online => id == null;
}

/// The column [session] stands in, by [source].
String? planColumnIdOf(PlanColumnSource source, PlannedSession session) => switch (source) {
  PlanColumnSource.rooms => session.roomId,
  PlanColumnSource.practitioners => session.practitionerId,
};

/// The columns of a week by [source]: the rooms or the practitioners in use, by name, and a retired one only while a
/// session of [sessions] still names it; for rooms, the online column last when a session has no room.
List<PlanColumn> planColumnsOf(
  PlanColumnSource source, {
  required List<SessionRoom> rooms,
  required List<SessionPractitioner> practitioners,
  required List<PlannedSession> sessions,
}) {
  final named = {for (final s in sessions) planColumnIdOf(source, s)};
  final resources = switch (source) {
    PlanColumnSource.rooms => [
      for (final r in rooms) (id: r.id, name: r.name, retired: r.retired),
    ],
    PlanColumnSource.practitioners => [
      for (final p in practitioners) (id: p.id, name: p.displayName, retired: p.retired),
    ],
  };
  final known = {for (final r in resources) r.id};
  return [
    for (final r in resources)
      if (!r.retired || named.contains(r.id)) PlanColumn(id: r.id, name: r.name),
    // a session naming a resource the list does not hold still shows, under its id
    for (final id in named.whereType<String>())
      if (!known.contains(id)) PlanColumn(id: id, name: id),
    if (source == PlanColumnSource.rooms && named.contains(null)) const PlanColumn(id: null, name: ''),
  ];
}

/// Where the planner reads the sessions of a week. The Demo makes them from its timetable.
abstract interface class SessionPlanReader {
  /// The sessions of [workspaceId] starting in [from, to) (instants), drafts left out, by start.
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to});
}
