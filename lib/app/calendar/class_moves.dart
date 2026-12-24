// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a class can be given where a hand holds it. The answer comes while the class is still carried, from what the
// board has read; the server decides again when the draft is published.
import 'package:schedule_board/schedule_board.dart';

import '../../core/ui/board/board_zones.dart';
import '../../features/sessions/domain/class_plan.dart';
import '../../features/sessions/domain/room_booked_span.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_leaders.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_resources.dart';
import '../../features/sessions/domain/session_room_reservations.dart';
import '../../features/sessions/presentation/class_rows.dart';
import '../../features/sessions/presentation/class_verdicts.dart';
import '../../features/sessions/presentation/session_room_hold_words.dart';
import '../../l10n/app_localizations.dart';
import 'class_entries.dart';

/// What a class is held against.
typedef ClassGround = ({
  PlanFacts facts,
  BoardZone zone,
  List<ClassAhead> ahead,
  List<RoomHold> holds,
  List<RoomBookedSpan> booked,
  List<SessionPractitioner> practitioners,
  List<SessionRoom> rooms,
});

/// When and where [session] is given once it stands at [after] on a board whose rows are [rows].
DateStand classAtPlacement(PlannedSession session, Placement after, {required String? rows, required BoardZone zone}) {
  final wall = zone.wallOf(after.start), row = after.resourceId;
  return DateStand(
    day: wall.day.date,
    minute: wall.minute,
    roomId: rows == PlanColumnSource.rooms.wire && row != onlineRow ? row ?? session.roomId : session.roomId,
    practitionerId: rows == PlanColumnSource.practitioners.wire
        ? row ?? session.practitionerId
        : session.practitionerId,
  );
}

/// What stands in the way of [change], in the words of the board.
Verdict judgeClass(BoardChange<ClassEntry> change, AppLocalizations l10n, ClassGround ground, {required String? rows}) {
  final after = change.after;
  if (after == null) return const Fits();
  final day = ground.zone.wallOf(after.start).day;
  if (ground.facts.calendar.isClosedOn(day.date)) return const Blocks(BoardIssue.closed);
  final given = change.item?.data;
  if (given is! GivenClass) return const Fits();
  // one date has a room or none: a class goes online as a whole, in its form
  if (after.resourceId == onlineRow && change.changesResource && rows == PlanColumnSource.rooms.wire) {
    return Blocks(BoardIssue.other, l10n.sessionTimetableChooseRoom);
  }
  final session = given.session, at = classAtPlacement(session, after, rows: rows, zone: ground.zone);
  final around = _around(session, after.start, after.end, ground);
  return _otherClass(session, at, around, ground) ??
      _roomTaken(at, after, around, l10n, ground) ??
      _teacherOrRoom(session, at, after, l10n, ground) ??
      const Fits();
}

typedef _Span = ({DateTime from, DateTime to});

/// From [start] to [end] with the time the class needs before and after.
_Span _around(PlannedSession session, DateTime start, DateTime end, ClassGround ground) {
  final entry = ground.facts.entries[session.entryId];
  return (
    from: start.subtract(Duration(minutes: entry?.bufferBeforeMinutes ?? 0)),
    to: end.add(Duration(minutes: entry?.bufferAfterMinutes ?? 0)),
  );
}

bool _meet(_Span a, _Span b) => a.from.isBefore(b.to) && b.from.isBefore(a.to);

/// Another class in the same room, or led by one of those who lead this one: an organiser is taken as well.
Verdict? _otherClass(PlannedSession session, DateStand at, _Span around, ClassGround ground) {
  final led = {for (final leader in session.leaders.ledBy(at.practitionerId)) leader.practitionerId};
  for (final (session: other, position: _) in ground.ahead) {
    if (other.id == session.id || other.state.isOff) continue;
    final sameRoom = at.roomId != null && other.roomId == at.roomId;
    if (!sameRoom && other.leaderIds.intersection(led).isEmpty) continue;
    if (_meet(around, _around(other, other.startsAt, other.endsAt, ground))) {
      return Blocks(BoardIssue.taken, other.serviceName);
    }
  }
  return null;
}

/// A room held for somebody else, or booked as a place.
Verdict? _roomTaken(DateStand at, Placement after, _Span around, AppLocalizations l10n, ClassGround ground) {
  if (at.roomId == null) return null;
  for (final hold in ground.holds) {
    if (hold.roomId != at.roomId || !hold.meets(around.from, around.to)) continue;
    if (hold.details?.admits(at.practitionerId, after.start, after.end) ?? false) continue;
    return Blocks(BoardIssue.taken, roomHoldTitle(l10n, hold));
  }
  for (final span in ground.booked) {
    if (span.roomId == at.roomId && _meet(around, (from: span.startsAt, to: span.endsAt))) {
      return Blocks(BoardIssue.taken, l10n.sessionPlannerRoomBooked);
    }
  }
  return null;
}

/// A teacher who does not give the class; and what is unusual and yet allowed: a room too small, a teacher who does not
/// usually work then.
Verdict? _teacherOrRoom(
  PlannedSession session,
  DateStand at,
  Placement after,
  AppLocalizations l10n,
  ClassGround ground,
) {
  final teacher = ground.practitioners.where((known) => known.id == at.practitionerId).firstOrNull;
  final room = ground.rooms.where((known) => known.id == at.roomId).firstOrNull;
  return (at.practitionerId == session.practitionerId
          ? null
          : judgeTeacher(l10n, teacher, serviceId: session.serviceId, service: session.serviceName)) ??
      (at.roomId == session.roomId ? null : judgeRoom(l10n, room, capacity: session.capacity, once: true)) ??
      judgeHours(l10n, teacher, weekday: at.day.weekday, startMinute: at.minute, minutes: after.length.inMinutes);
}
