// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the teacher and the room say of a class held before them, the same on the calendar and on the timetable, and the
// same as the server says when it is saved.
import 'package:schedule_board/schedule_board.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/session_resources.dart';
import '../domain/session_timetable.dart';

/// More places than [room] holds. The timetable refuses it; one date may stand in a smaller room when that is what there
/// is, so with [once] it is only said.
Verdict? judgeRoom(AppLocalizations l10n, SessionRoom? room, {required int capacity, required bool once}) {
  if (room == null || capacity <= room.capacity) return null;
  final words = l10n.sessionTimetableCapacityAboveRoom(room.capacity);
  return once ? Warns(BoardIssue.other, words) : Blocks(BoardIssue.other, words);
}

/// A class that [teacher] does not give, not even once.
Verdict? judgeTeacher(
  AppLocalizations l10n,
  SessionPractitioner? teacher, {
  required String serviceId,
  required String service,
}) => teacher == null || teacher.serviceIds.contains(serviceId)
    ? null
    : Blocks(BoardIssue.other, l10n.appointmentReassignNotDelivered(teacher.displayName, service));

/// Outside the hours [teacher] usually works: said, and allowed.
Verdict? judgeHours(
  AppLocalizations l10n,
  SessionPractitioner? teacher, {
  required int weekday,
  required int startMinute,
  required int minutes,
}) {
  if (teacher == null || teacher.hours.isEmpty) return null;
  final held = weeklyHoursHold(teacher.hours, weekday: weekday, startMinute: startMinute, durationMinutes: minutes);
  return held ? null : Warns(BoardIssue.other, l10n.sessionTimetableOutsideHours(teacher.displayName));
}
