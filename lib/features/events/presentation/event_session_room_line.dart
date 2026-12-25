// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of the notices that the business reserved a room for a practitioner or moved their reservation: which room and
// when, on the business's clock. It names no price: the reservation it leads to shows it to whoever may read it.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_notice_from_json.dart';
import '../domain/workspace_event.dart';

/// The line of a `session_room_reserved` or `session_room_moved` [event]; without the time when there is no [format] or the
/// payload does not name it.
String sessionRoomNoticeLine(AppLocalizations l10n, WorkspaceEvent event, AppFormat? format) {
  final what = event.type == EventType.sessionRoomMoved ? l10n.eventSessionRoomMoved : l10n.eventSessionRoomReserved;
  final room = reservedRoomOf(event);
  if (room.isEmpty) return what;
  final when = switch ((format, noticedRoomOf(event))) {
    (final f?, (startsAt: final from?, endsAt: final to?, reservationId: _)) => _hours(f, from, to),
    _ => null,
  };
  return l10n.labelWithValue(what, when == null ? room : l10n.eventSessionRoomLine(room, when));
}

/// The line of a `session_teacher_account` [event]: which teacher the reader is linked to, or no longer is.
String teacherAccountLine(AppLocalizations l10n, WorkspaceEvent event) {
  final (:teacher, :linked) = teacherAccountOf(event);
  if (teacher.isEmpty) return l10n.eventTypeSessionTeacherAccount;
  return linked ? l10n.eventSessionTeacherLinked(teacher) : l10n.eventSessionTeacherUnlinked(teacher);
}

/// From [from] to [to]: the day once when both fall on it.
String _hours(AppFormat format, DateTime from, DateTime to) {
  String withDay(DateTime at) => format.datesAndTime(DateShape.weekdayMonthDay, at);
  // an end at midnight belongs to the day before it
  final oneDay = format.date(from) == format.date(to.subtract(const Duration(microseconds: 1)));
  return '${withDay(from)} – ${oneDay ? format.time(to) : withDay(to)}';
}
