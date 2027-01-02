// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- what a business keeps to give sessions: its rooms (name, kind, capacity) and its practitioners (the
// name and lines the public page may show, the services each gives, weekly hours and the dated exceptions to them). The
// server keeps them (1065) and decides
// every rule; whoever manages the services writes them while the sessions are on. Nothing is deleted: a room or a practitioner
// is retired. A practitioner's link to a member is written on its own, never with their name and services.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/places/plan_places.dart' show PlaceKind, PlaceRef, PlanPlace;
import 'practitioner_engagements.dart' show EngagementChanges;

/// A room of the business.
/// #4690 -- the place a class room is: one office, desk (a table), level or meeting room of the business ([kind] is its wire name).
typedef RoomPlace = PlaceRef;

/// The kinds of place a class room may be: a whole room, table or floor, and of the seats only a meeting room
/// ([mayHoldClasses]).
const Set<PlaceKind> roomPlaceKinds = {PlaceKind.office, PlaceKind.desk, PlaceKind.level, PlaceKind.seat};

/// Whether a class room may be [place]: no chair and no parking space, which the server refuses too.
bool mayHoldClasses(PlanPlace place) => place.kind != PlaceKind.seat || place.isMeetingRoom;

@immutable
class SessionRoom {
  const SessionRoom({required this.id, required this.name, this.kind = '', this.capacity = 1, this.retired = false, this.place, this.revision = 1});

  factory SessionRoom.fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'session_rooms');
    return SessionRoom(
      id: r.string('id'),
      name: r.string('name'),
      kind: r.stringOr('kind'),
      capacity: r.intOrNull('capacity') ?? 1,
      retired: r.stringOrNull('retired_at') != null,
      revision: r.intOrNull('revision') ?? 1,
      place: switch ((r.stringOrNull('place_kind'), r.stringOrNull('place_id'))) {
        (final String kind, final String id) => (kind: kind, id: id),
        _ => null,
      },
    );
  }

  final String id;
  final String name;

  /// #4801 -- the room as it was read: a change is saved over this revision only, never over another manager's.
  final int revision;

  /// '' = any kind.
  final String kind;
  final int capacity;
  final bool retired;

  /// #4690 -- the seat, desk, office or level this room is, where a class and a booking never meet; null for none.
  final RoomPlace? place;
}

/// #4719 -- a booking in a class room's place that meets one of the room's planned classes or reservations: listed under the room, never a
/// reason to refuse giving the room its place. The owner moves or cancels [reservationId], or the class.
@immutable
class RoomPlaceClash {
  const RoomPlaceClash({
    required this.reservationId,
    required this.person,
    required this.place,
    required this.startsAt,
    required this.endsAt,
    required this.className,
    required this.classStartsAt,
  });

  factory RoomPlaceClash.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'room place clash');
    return RoomPlaceClash(
      reservationId: r.string('reservation_id'),
      person: r.stringOr('person'),
      place: r.stringOr('place'),
      startsAt: DateTime.parse(r.string('starts_at')),
      endsAt: DateTime.parse(r.string('ends_at')),
      className: r.stringOr('class'),
      classStartsAt: DateTime.parse(r.string('class_starts_at')),
    );
  }

  final String reservationId;

  /// Who booked; '' when the booking names nobody the reader may see.
  final String person;

  /// The booked seat, table, office or level, by its name.
  final String place;
  final DateTime startsAt;
  final DateTime endsAt;

  /// The class the booking meets, and when it starts; '' when it meets a reservation of the room, which then starts there.
  final String className;
  final DateTime classStartsAt;
}

/// One span of a practitioner's week: the day (1 Monday .. 7 Sunday) and the minutes of the day it starts and ends.
typedef WeeklyHours = ({int weekday, int startMinute, int endMinute});

/// A dated exception to a practitioner's week: on [day] (a date, no time), the span from [startMinute] to [endMinute] is
/// worked ([available]) or not.
typedef HoursException = ({DateTime day, int startMinute, int endMinute, bool available});

/// When one practitioner works: the week, and the dates that differ from it.
typedef PractitionerTimes = ({String id, List<WeeklyHours> hours, List<HoursException> exceptions});

/// What can be wrong with a span of hours a person writes.
enum HoursProblem {
  /// The span ends at or before it starts.
  endNotAfterStart,

  /// The span meets another one of the same day (and, for an exception, of the same kind).
  overlap,
}

/// The rules of a practitioner's hours, before they are saved: each span starts before it ends, and two spans of one day
/// (and, for exceptions, of the same kind) never meet. A span is half-open: 9:00-12:00 and 12:00-14:00 do not meet.
abstract final class PractitionerHours {
  /// The problem of each weekly span that has one, by its index in [hours].
  static Map<int, HoursProblem> weeklyProblems(List<WeeklyHours> hours) =>
      _problems([for (final h in hours) (key: '${h.weekday}', start: h.startMinute, end: h.endMinute)]);

  /// The problem of each exception that has one, by its index in [exceptions].
  static Map<int, HoursProblem> exceptionProblems(List<HoursException> exceptions) => _problems([
    for (final e in exceptions)
      (key: '${e.day.year}-${e.day.month}-${e.day.day}-${e.available}', start: e.startMinute, end: e.endMinute),
  ]);

  static Map<int, HoursProblem> _problems(List<({String key, int start, int end})> spans) {
    final problems = <int, HoursProblem>{};
    for (var i = 0; i < spans.length; i++) {
      final a = spans[i];
      if (a.end <= a.start) {
        problems[i] = HoursProblem.endNotAfterStart;
        continue;
      }
      for (var j = 0; j < spans.length; j++) {
        final b = spans[j];
        if (j != i && b.key == a.key && b.start < b.end && a.start < b.end && b.start < a.end) {
          problems[i] = HoursProblem.overlap;
          break;
        }
      }
    }
    return problems;
  }

  /// [hours] in order of day and start.
  static List<WeeklyHours> sortedWeekly(Iterable<WeeklyHours> hours) => [...hours]
    ..sort((a, b) => a.weekday != b.weekday ? a.weekday.compareTo(b.weekday) : a.startMinute.compareTo(b.startMinute));

  /// [exceptions] in order of day and start.
  static List<HoursException> sortedExceptions(Iterable<HoursException> exceptions) => [...exceptions]
    ..sort((a, b) => a.day != b.day ? a.day.compareTo(b.day) : a.startMinute.compareTo(b.startMinute));
}

/// A practitioner of the business.
@immutable
class SessionPractitioner {
  const SessionPractitioner({
    required this.id,
    required this.displayName,
    this.publicLines = '',
    this.publicConsent = false,
    this.linkedToMember = false,
    this.memberId,
    this.serviceIds = const {},
    this.hours = const [],
    this.exceptions = const [],
    this.travelMinutes = 0,
    this.retired = false,
    this.revision = 1,
  });

  final String id;
  final String displayName;

  /// #4801 -- the practitioner as it was read: a change is saved over this revision only, never over another manager's.
  final int revision;

  /// What the public page may show beside the name.
  final String publicLines;

  /// Whether the practitioner agreed to be shown on the public page.
  final bool publicConsent;

  /// Whether the practitioner is linked to a member of the business.
  final bool linkedToMember;

  /// #4690 -- the member this teacher is, when linked: their record shows the teacher they also are.
  final String? memberId;

  /// The services the practitioner gives.
  final Set<String> serviceIds;

  /// The weekly hours, in order of day and start.
  final List<WeeklyHours> hours;

  /// The dated exceptions to the week, in order of day and start.
  final List<HoursException> exceptions;

  /// The minutes the practitioner needs between a class here and a time taken elsewhere; 0 asks for none.
  final int travelMinutes;
  final bool retired;

  /// When the practitioner works.
  PractitionerTimes get times => (id: id, hours: hours, exceptions: exceptions);
}

/// What a person saves of a practitioner.
@immutable
class PractitionerDraft {
  const PractitionerDraft({
    required this.displayName,
    this.publicLines = '',
    this.serviceIds = const {},
    this.hours = const [],
    this.exceptions = const [],
    this.travelMinutes,
    this.engagements = const EngagementChanges(),
  });

  final String displayName;
  final String publicLines;
  final Set<String> serviceIds;
  final List<WeeklyHours> hours;
  final List<HoursException> exceptions;

  /// The minutes needed between two places ([SessionResourceLimits.travelMinutesMax] at most); null leaves them as they
  /// are, so that a server from before them still saves the rest.
  final int? travelMinutes;

  /// #4352 -- the engagements the sheet ends and adds, saved with the practitioner in one transaction.
  final EngagementChanges engagements;
}

/// The bounds the server checks (1065).
abstract final class SessionResourceLimits {
  static const int nameMaxLength = 80;
  static const int kindMaxLength = 40;
  static const int publicLinesMaxLength = 500;

  /// The most minutes needed between two places.
  static const int travelMinutesMax = 240;
  static const int maxCapacity = 1000;

  /// #4803 -- the smallest room, and what a new room holds until it is told more (the table's default, 1065).
  static const int minCapacity = 1;
}

/// The member a practitioner is linked to, null for none, and the practitioner's revision after that was written.
typedef PractitionerAccount = ({String? memberId, int revision});

/// The port the screens use. A refusal is the server's (DKO01, DKN01, 42501).
/// #4719 -- what a room is saved with: its name, kind, capacity and place (one value, so the save stays within its
/// parameters as the room grows).
typedef RoomDraft = ({String name, String kind, int capacity, RoomPlace? place});

abstract interface class SessionResourceRepository {
  Future<List<SessionRoom>> rooms(String workspaceId);

  /// The kinds of rooms of the business by name, those no room has any more included. A kind joins them when a room or a
  /// service is saved with it; two spellings that differ by letter case or blanks at the ends are one kind.
  Future<List<String>> roomKinds(String workspaceId);

  /// #4801 -- a change of [id] is saved over [expectedRevision] only; another one is refused as changed (DKO05).
  Future<SessionRoom> saveRoom(String workspaceId, RoomDraft room, {String? id, int? expectedRevision});

  /// #4719 -- the bookings in the room's place that meet its planned classes (1117), in the order they happen.
  Future<List<RoomPlaceClash>> roomPlaceClashes(String workspaceId, String roomId);

  /// [retiredAt] null brings the room back.
  Future<void> setRoomRetired(String workspaceId, String id, {required DateTime? retiredAt});

  Future<List<SessionPractitioner>> practitioners(String workspaceId);

  /// When each practitioner who has hours works. Every member may read it, also who books for clients without managing
  /// the practitioners.
  Future<List<PractitionerTimes>> practitionerTimes(String workspaceId);

  /// #4801 -- a change of [id] is saved over [expectedRevision] only; another one is refused as changed (DKO05).
  /// It answers the id of the practitioner saved, a new one's too: whatever follows a save goes by it.
  Future<String> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id, int? expectedRevision});

  /// The practitioner [id] agrees to be named to clients: only the person themselves may, the server refuses anybody
  /// else.
  Future<void> agreeToBeNamed(String workspaceId, String id);

  /// Links the practitioner [id] to the account of the active member [memberId], or takes the link back when it is null, over
  /// [expectedRevision] only. It answers the account the practitioner has now, and their revision.
  Future<PractitionerAccount> setPractitionerAccount(String workspaceId, String id,
      {required String? memberId, required int expectedRevision});

  /// [retiredAt] null brings the practitioner back.
  Future<void> setPractitionerRetired(String workspaceId, String id, {required DateTime? retiredAt});
}
