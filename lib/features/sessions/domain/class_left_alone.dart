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
  const ClassLeftAlone({this.times = const [], this.staying = const [], this.changes = const [], this.needsRoom = false});

  /// All of them, by start.
  final List<PlannedSession> times;

  /// Those of [times] with more bookings than the new places; they stay as they are.
  final List<PlannedSession> staying;

  /// The changes for the others, in the order they are published.
  final List<PlanChange> changes;

  /// Whether one of [times] is in a room of another kind, so that a new room has to be chosen.
  final bool needsRoom;

  /// The times that are to follow: all but those that stay.
  List<PlannedSession> get followers => [for (final s in times) if (!staying.contains(s)) s];

  /// How many times [changes] bring along.
  int get following => times.length - staying.length;
}

/// The timetable as the server answered it: its sessions, entries and rooms at the moment [now] of [calendar].
typedef TimetableRead = ({
  List<PlannedSession> sessions,
  List<TimetableEntry> entries,
  List<SessionRoom> rooms,
  WorkspaceCalendar calendar,
  DateTime now,
});

/// The times of [change]'s class in [read] that are still to come with the old places or room, and the changes that bring
/// them along; [roomId] is the room they go to, null while none is chosen (the room then stays out of the changes).
ClassLeftAlone classLeftAlone(ClassChange change, TimetableRead read, {String? roomId}) {
  final entries = {
    for (final e in read.entries)
      if (!e.retired) e.id: e,
  };
  final planned = [
    for (final s in read.sessions)
      if (s.serviceId == change.serviceId && _toCome(s, read.now) && entries.containsKey(s.entryId)) s,
  ];
  bool old(PlannedSession s) => change.oldPlaces(s.capacity) || change.oldRoom(s.roomId, read.rooms);
  bool stays(PlannedSession s) => change.oldPlaces(s.capacity) && s.placesTaken > change.placesNow!;
  final times = planned.where(old).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  return ClassLeftAlone(
    times: times,
    staying: times.where(stays).toList(),
    needsRoom: times.any((s) => !stays(s) && change.oldRoom(s.roomId, read.rooms)),
    changes: [
      for (final entry in entries.values)
        ..._EntryFollows(change, read, roomId, entry, [
          for (final s in planned) if (s.entryId == entry.id) (session: s, follows: old(s) && !stays(s)),
        ]).changes,
    ],
  );
}

/// Whether [s] takes place after [now] and the timetable made it.
bool _toCome(PlannedSession s, DateTime now) =>
    s.state == PlannedSessionState.scheduled && s.startsAt.isAfter(now) && s.recurrenceDate != null;

/// The changes that bring the times of one [entry] along. Moving people to another room moves every booked time of the
/// entry that stands otherwise than the entry, so those that are not to follow are first written down as they stand, and so
/// is one that keeps the old places. Other places alone tell nobody.
class _EntryFollows {
  _EntryFollows(this.change, this.read, this.roomId, this.entry, this.own);

  final ClassChange change;
  final TimetableRead read;
  final String? roomId;
  final TimetableEntry entry;

  /// The planned times of the entry still to come, and whether each is to follow.
  final List<({PlannedSession session, bool follows})> own;

  late final Iterable<PlannedSession> _follow = own.where((s) => s.follows).map((s) => s.session);

  /// Whether times go to another room, so that the people booked are told.
  late final bool _moving = _follow.any((s) => _room(s.roomId) != s.roomId);

  late final bool _entryChanges = _places(entry.capacity) != entry.capacity || _room(entry.roomId) != entry.roomId;

  /// The places that [capacity] becomes.
  int _places(int capacity) => change.oldPlaces(capacity) ? change.placesNow! : capacity;

  /// The room that [id] becomes.
  String? _room(String? id) => roomId != null && change.oldRoom(id, read.rooms) ? roomId : id;

  /// Whether [s] stands as its entry says.
  bool _asEntry(PlannedSession s) => s.capacity == entry.capacity && standOf(s, read.calendar) == _usual(s);

  /// Where the entry has the date of [s].
  DateStand _usual(PlannedSession s) => DateStand.of(entry.draft, s.recurrenceDate!, null);

  BookedAnswer get _booked => _moving ? BookedAnswer.move : BookedAnswer.keep;

  /// All of them in the order they are published; none when no time is to follow.
  List<PlanChange> get changes => _follow.isEmpty
      ? const []
      : [
          for (final s in own)
            if (!s.follows && _isWrittenDown(s.session)) _date(s.session, s.session.capacity, s.session.roomId, BookedAnswer.keep),
          for (final s in _follow)
            if (_needsItsOwn(s)) _date(s, _places(s.capacity), _room(s.roomId), _booked),
          if (_entryChanges && _follow.any(_asEntry)) _entry(),
        ];

  /// Whether [s], which stays, would otherwise be carried along by the changes of the entry.
  bool _isWrittenDown(PlannedSession s) =>
      s.booked > 0 && (_moving ? _entryChanges || !_asEntry(s) : _entryChanges && s.capacity == entry.capacity);

  /// Whether [s] does not follow its entry: it stands otherwise, or is booked and takes its new places by itself.
  bool _needsItsOwn(PlannedSession s) {
    if (_places(s.capacity) == s.capacity && _room(s.roomId) == s.roomId) return false;
    return !_asEntry(s) || (!_moving && s.booked > 0);
  }

  /// The date of [s] with [capacity] places in the room [at], and all else as it stands.
  DatePlanned _date(PlannedSession s, int capacity, String? at, BookedAnswer booked) {
    final stand = standOf(s, read.calendar), usual = _usual(s);
    final lead = stand.practitionerId == usual.practitionerId ? null : stand.practitionerId;
    final places = DateOwn(capacity: capacity);
    return DatePlanned(
      entryId: entry.id,
      expectedRevision: entry.revision,
      recurrenceDate: s.recurrenceDate!,
      booked: booked,
      change: !stand.sameTime(usual)
          ? DateMoved(date: stand.day, startMinute: stand.minute, practitionerId: lead, roomId: at, own: places)
          : lead != null || _moving || at != usual.roomId
          ? DateRestaffed(practitionerId: lead, roomId: at, own: places)
          : DatePlacesSet(capacity),
    );
  }

  /// The entry itself with the new places and room.
  EntryPlanned _entry() => EntryPlanned(
    entry.draft.copyWith(
      capacity: _places(entry.capacity),
      slot: (
        weekday: entry.weekday,
        startMinute: entry.startMinute,
        durationMinutes: entry.durationMinutes,
        practitionerId: entry.practitionerId,
        roomId: _room(entry.roomId),
      ),
    ),
    entryId: entry.id,
    expectedRevision: entry.revision,
    booked: _booked,
  );
}
