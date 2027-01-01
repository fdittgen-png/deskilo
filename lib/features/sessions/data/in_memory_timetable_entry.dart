// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An entry of the timetable kept in memory, as a saved draft makes it and as a change of one date leaves it.
import '../domain/session_leaders.dart';
import '../domain/session_timetable.dart';
import '../domain/timetable_course.dart';

/// The entry [id] as [draft] makes it, in the place of [before]; its series is the one [held] with the same service, or a
/// new one when it gives a [course].
TimetableEntry timetableEntryOf(
  TimetableEntryDraft draft, {
  required String id,
  required TimetableEntry? before,
  required TimetableEntry? held,
  required TimetableCourse? course,
  required List<SessionLeader> leaders,
}) => TimetableEntry(
  id: id,
  serviceId: draft.serviceId,
  practitionerId: draft.practitionerId,
  roomId: draft.roomId,
  courseSeriesId: draft.courseSeriesId ?? held?.courseSeriesId ?? (course == null ? null : 'course-$id'),
  weekday: draft.weekday,
  startMinute: draft.startMinute,
  durationMinutes: draft.durationMinutes,
  bufferBeforeMinutes: draft.bufferBeforeMinutes,
  bufferAfterMinutes: draft.bufferAfterMinutes,
  capacity: draft.capacity,
  validFrom: draft.validFrom,
  validUntil: draft.validUntil,
  dstPolicy: draft.dstPolicy,
  retired: draft.retired,
  revision: (before?.revision ?? 0) + 1,
  copiedFrom: before == null ? draft.copiedFrom : before.copiedFrom,
  course: course,
  leaders: leaders,
);

/// [e] at [revision], all else as it is.
TimetableEntry withRevision(TimetableEntry e, int revision) => TimetableEntry(
  id: e.id,
  serviceId: e.serviceId,
  practitionerId: e.practitionerId,
  roomId: e.roomId,
  courseSeriesId: e.courseSeriesId,
  weekday: e.weekday,
  startMinute: e.startMinute,
  durationMinutes: e.durationMinutes,
  bufferBeforeMinutes: e.bufferBeforeMinutes,
  bufferAfterMinutes: e.bufferAfterMinutes,
  capacity: e.capacity,
  validFrom: e.validFrom,
  validUntil: e.validUntil,
  dstPolicy: e.dstPolicy,
  retired: e.retired,
  revision: revision,
  copiedFrom: e.copiedFrom,
  course: e.course,
  leaders: e.leaders,
);
