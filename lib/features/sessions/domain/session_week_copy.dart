// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- a week copied in the planner. Each session of the week before that its own entry does not bring back
// on the same day of the new week becomes an entry of one date in the new week, at the hour and in the room it ran, and
// names the session it was copied from. A session already copied into that date, or one of a course (a course is
// timetabled as its series), is left out; a cancelled one too. What is made is a list of changes for the draft: nothing
// reaches the timetable until Publish.
import 'session_change_set.dart';
import 'session_plan.dart';
import 'session_timetable.dart';

/// The wall date and the minute of the day of an instant, on the business's clock.
typedef WallOf = ({DateTime Function(DateTime at) dateOf, int Function(DateTime at) minuteOf});

/// The changes that copy [sessions] (the week before) into the week [days] later. [entries] are the timetable as read:
/// a session its entry brings back anyway, or one already copied into its date, makes no change.
List<EntryPlanned> copyWeek({
  required List<PlannedSession> sessions,
  required List<TimetableEntry> entries,
  required WallOf wall,
  int days = DateTime.daysPerWeek,
}) {
  final byId = {for (final e in entries) e.id: e};
  final copies = <EntryPlanned>[];
  for (final s in sessions) {
    final entry = byId[s.entryId];
    final recurred = s.recurrenceDate;
    if (entry == null || recurred == null || entry.courseSeriesId != null) continue;
    if (s.state == PlannedSessionState.cancelled) continue;
    final ran = wall.dateOf(s.startsAt);
    final into = DateTime(ran.year, ran.month, ran.day + days);
    if (_recursOn(entry, into)) continue;
    final source = (entryId: entry.id, date: recurred);
    if (entries.any((e) => !e.retired && e.copiedFrom == source && e.validFrom == into)) continue;
    copies.add(
      EntryPlanned(
        TimetableEntryDraft(
          serviceId: s.serviceId,
          practitionerId: s.practitionerId,
          roomId: s.roomId,
          weekday: into.weekday,
          startMinute: wall.minuteOf(s.startsAt),
          durationMinutes: s.endsAt.difference(s.startsAt).inMinutes,
          bufferBeforeMinutes: entry.bufferBeforeMinutes,
          bufferAfterMinutes: entry.bufferAfterMinutes,
          capacity: s.capacity,
          validFrom: into,
          validUntil: into,
          dstPolicy: entry.dstPolicy,
          copiedFrom: source,
        ),
      ),
    );
  }
  return copies;
}

/// Whether [entry] makes a session on [day] by itself.
bool _recursOn(TimetableEntry entry, DateTime day) =>
    !entry.retired &&
    entry.weekday == day.weekday &&
    !day.isBefore(entry.validFrom) &&
    switch (entry.validUntil) {
      final until? => !day.isAfter(until),
      null => true,
    };
