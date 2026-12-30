// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a changed class leaves alone. The usual places and the kind of room of a service only fill in new entries of the
// timetable, so planned times keep what they were planned with. This file finds those still to come, says which of them
// hold more people than the new places, and writes the changes that bring the others along, as one draft of the planner.
import 'package:meta/meta.dart';

import '../../../core/time/workspace_calendar.dart';
import 'class_plan.dart' show standOf;
import 'session_change_set.dart';
import 'session_date_statement.dart';
import 'session_leaders.dart';
import 'session_plan.dart';
import 'session_resources.dart';
import 'session_timetable.dart';

/// What was changed of the class [serviceId]: its usual places, the kind of room it needs, or both.
@immutable
class ClassChange {
  const ClassChange({required this.serviceId, this.placesBefore, this.placesNow, this.roomKindNow});

  /// The difference between what the service held and what it holds; null when neither its places nor its room changed to
  /// something planned times could follow.
  static ClassChange? between(
    String serviceId, {
    required int? placesBefore,
    required int? placesNow,
    required String roomKindBefore,
    required String roomKindNow,
  }) {
    final places = placesBefore != null && placesNow != null && placesBefore != placesNow;
    final room = _kind(roomKindNow).isNotEmpty && _kind(roomKindBefore) != _kind(roomKindNow);
    if (!places && !room) return null;
    return ClassChange(
      serviceId: serviceId,
      placesBefore: places ? placesBefore : null,
      placesNow: places ? placesNow : null,
      roomKindNow: room ? roomKindNow : null,
    );
  }

  final String serviceId;

  /// Null when the usual places are what they were.
  final int? placesBefore;
  final int? placesNow;

  /// Null when the kind of room is what it was.
  final String? roomKindNow;

  /// Whether [capacity] is the number of places from before.
  bool oldPlaces(int capacity) => placesNow != null && capacity == placesBefore;

  /// Whether [roomId] is a room of another kind than the class needs now.
  bool oldRoom(String? roomId, List<SessionRoom> rooms) =>
      roomKindNow != null && roomId != null && !roomsFor(rooms).any((r) => r.id == roomId);

  /// The rooms of the kind the class needs now, retired ones too.
  Iterable<SessionRoom> roomsFor(List<SessionRoom> rooms) => rooms.where((r) => _kind(r.kind) == _kind(roomKindNow ?? ''));
}

/// A kind of room as the server compares it.
String _kind(String kind) => kind.trim().toLowerCase();

/// The planned times of a changed class that keep the old places or room.
@immutable
class ClassLeftAlone {
  const ClassLeftAlone({this.times = const [], this.staying = const [], this.changes = const []});

  /// All of them, by start.
  final List<PlannedSession> times;

  /// Those of [times] with more bookings than the new places; they stay as they are.
  final List<PlannedSession> staying;

  /// The changes for the others, in the order they are published.
  final List<PlanChange> changes;

  /// How many times [changes] bring along.
  int get following => times.length - staying.length;
}

/// The times of [change]'s class among [sessions] that start after [now] with the old places or room, and the changes that
/// bring them along; [roomId] is the room they go to, null while none is chosen (the room then stays out of the changes).
ClassLeftAlone classLeftAlone(
  ClassChange change, {
  required List<PlannedSession> sessions,
  required List<TimetableEntry> entries,
  required List<SessionRoom> rooms,
  required WorkspaceCalendar calendar,
  required DateTime now,
  String? roomId,
}) {
  final byId = {
    for (final e in entries)
      if (!e.retired) e.id: e,
  };
  final planned = [
    for (final s in sessions)
      if (s.serviceId == change.serviceId &&
          s.state == PlannedSessionState.scheduled &&
          s.startsAt.isAfter(now) &&
          s.recurrenceDate != null &&
          byId.containsKey(s.entryId))
        s,
  ];
  bool old(PlannedSession s) => change.oldPlaces(s.capacity) || change.oldRoom(s.roomId, rooms);
  final times = planned.where(old).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  final staying = [
    for (final s in times)
      if (change.oldPlaces(s.capacity) && s.placesTaken > change.placesNow!) s,
  ];
  final left = {for (final s in staying) s.id};
  final changes = <PlanChange>[];
  for (final entry in byId.values) {
    final own = [for (final s in planned) if (s.entryId == entry.id) s];
    final follow = [for (final s in own) if (old(s) && !left.contains(s.id)) s];
    if (follow.isEmpty) continue;
    changes.addAll(_changesOf(change, entry, own, follow, rooms: rooms, calendar: calendar, roomId: roomId));
  }
  return ClassLeftAlone(times: times, staying: staying, changes: changes);
}

/// The changes of one [entry]. Moving people to another room moves every booked time of the entry that stands otherwise
/// than the entry, so those that are not to follow are first written down as they stand, and so is one that keeps the old places. Other
/// places alone tell nobody.
List<PlanChange> _changesOf(
  ClassChange change,
  TimetableEntry entry,
  List<PlannedSession> own,
  List<PlannedSession> follow, {
  required List<SessionRoom> rooms,
  required WorkspaceCalendar calendar,
  required String? roomId,
}) {
  final draft = entry.draft;
  bool toRoom(String? id) => roomId != null && change.oldRoom(id, rooms);
  final places = change.oldPlaces(entry.capacity) ? change.placesNow! : entry.capacity;
  final room = toRoom(entry.roomId) ? roomId : entry.roomId;
  final moving = follow.any((s) => toRoom(s.roomId));
  final following = {for (final s in follow) s.id};

  /// The date of [s] with [capacity] places in [at], and all else as it stands.
  DatePlanned date(PlannedSession s, {required int capacity, required String? at, BookedAnswer booked = BookedAnswer.keep}) {
    final on = s.recurrenceDate!, stand = standOf(s, calendar), usual = DateStand.of(draft, on, null);
    final lead = stand.practitionerId == usual.practitionerId ? null : stand.practitionerId;
    final places = DateOwn(capacity: capacity);
    return DatePlanned(
      entryId: entry.id,
      expectedRevision: entry.revision,
      recurrenceDate: on,
      booked: booked,
      change: !stand.sameTime(usual)
          ? DateMoved(date: stand.day, startMinute: stand.minute, practitionerId: lead, roomId: at, own: places)
          : lead != null || moving || at != usual.roomId
          ? DateRestaffed(practitionerId: lead, roomId: at, own: places)
          : DatePlacesSet(capacity),
    );
  }

  bool asEntry(PlannedSession s) =>
      s.capacity == entry.capacity && standOf(s, calendar) == DateStand.of(draft, s.recurrenceDate!, null);
  final entryChanges = places != entry.capacity || room != entry.roomId;
  return [
    for (final s in own)
      if (s.booked > 0 && !following.contains(s.id) && (moving || (entryChanges && s.capacity == entry.capacity)))
        if (entryChanges || !asEntry(s)) date(s, capacity: s.capacity, at: s.roomId),
    for (final s in follow)
      // a booked time takes its new places by itself; so does one that stands otherwise than its entry
      if (!asEntry(s) || (!moving && s.booked > 0 && places != entry.capacity))
        if (change.oldPlaces(s.capacity) || toRoom(s.roomId))
          date(
            s,
            capacity: change.oldPlaces(s.capacity) ? change.placesNow! : s.capacity,
            at: toRoom(s.roomId) ? roomId : s.roomId,
            booked: moving ? BookedAnswer.move : BookedAnswer.keep,
          ),
    if (entryChanges && follow.any(asEntry))
      EntryPlanned(
        draft.copyWith(
          capacity: places,
          slot: (
            weekday: entry.weekday,
            startMinute: entry.startMinute,
            durationMinutes: entry.durationMinutes,
            practitionerId: entry.practitionerId,
            roomId: room,
          ),
        ),
        entryId: entry.id,
        expectedRevision: entry.revision,
        booked: moving ? BookedAnswer.move : BookedAnswer.keep,
      ),
  ];
}
