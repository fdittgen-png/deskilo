// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the planner says of one date of a class. The server replaces what a date has of its own by each change of it, so a
// change states the date whole against its entry: a date already moved stays moved when only its places change, and a room
// or a practitioner of its own is sent again. Pure: the form, a drop and the draft's list share it.
import 'package:meta/meta.dart';

import 'session_change_set.dart';
import 'session_leaders.dart';
import 'session_timetable.dart';

/// Where and when one date of a class runs, and who leads it.
@immutable
class DateStand {
  const DateStand({required this.day, required this.minute, required this.practitionerId, this.roomId});

  /// The date [recurrenceDate] of [entry], as the timetable has it or a draft leaves it, once [change] is made; null, as
  /// the entry says.
  factory DateStand.of(TimetableEntryDraft entry, DateTime recurrenceDate, DateChange? change) {
    final (day, minute) = switch (change) {
      DateMoved(:final date, :final startMinute) => (date, startMinute),
      _ => (recurrenceDate, entry.startMinute),
    };
    final (lead, room) = switch (change) {
      DateMoved(:final practitionerId, :final roomId) ||
      DateRestaffed(:final practitionerId, :final roomId) => (practitionerId, roomId),
      _ => (null, null),
    };
    return DateStand(
      day: day,
      minute: minute,
      practitionerId: change?.own?.leaders?.leadId ?? lead ?? entry.practitionerId,
      roomId: room ?? entry.roomId,
    );
  }

  /// The day, whatever its hour; [minute] is the start after midnight.
  final DateTime day;
  final int minute;

  /// Who leads the class.
  final String practitionerId;

  /// Null for a class online.
  final String? roomId;

  /// Whether [other] is on the same day at the same time.
  bool sameTime(DateStand other) =>
      day.year == other.day.year && day.month == other.day.month && day.day == other.day.day && minute == other.minute;

  @override
  bool operator ==(Object other) =>
      other is DateStand && sameTime(other) && other.practitionerId == practitionerId && other.roomId == roomId;

  @override
  int get hashCode => Object.hash(day.year, day.month, day.day, minute, practitionerId, roomId);
}

/// A change to plan for one date. [change] null gives the date back to the timetable.
@immutable
class DateStatement {
  const DateStatement(this.change);

  final DateChange? change;
}

/// The change that takes [entry]'s date [recurrenceDate] from [now] to [asked]; null when nothing changes.
///
/// [own] are the leaders and places the date has of its own now, and those it shall have. Null means they are not known
/// here (a drop on the board, an older server): the change then leaves them as they are. [movedNow] tells that the date is
/// one already moved.
DateStatement? dateStatement({
  required TimetableEntryDraft entry,
  required DateTime recurrenceDate,
  required DateStand now,
  required DateStand asked,
  ({DateOwn now, DateOwn asked})? own,
  bool movedNow = false,
}) {
  final ownChanged = own != null && !_sameOwn(own.asked, own.now);
  if (asked == now && !ownChanged) return null;

  final planned = DateStand.of(entry, recurrenceDate, null);
  final room = asked.roomId == planned.roomId ? null : asked.roomId;
  // Whom the timetable names too goes without saying, unless the date may have somebody of its own who has to give way.
  final named = asked.practitionerId != planned.practitionerId ||
      (own == null && asked.practitionerId != now.practitionerId);
  final lead = own?.asked.leaders?.leadId ?? (named ? asked.practitionerId : null);
  // absent keys keep the date's own leaders and places; named, they are stated both
  final stated = ownChanged ? own.asked : null;

  if (!asked.sameTime(planned) || (movedNow && asked.sameTime(now))) {
    return DateStatement(
      DateMoved(date: asked.day, startMinute: asked.minute, practitionerId: lead, roomId: room, own: stated),
    );
  }
  if (room != null || lead != null) return DateStatement(DateRestaffed(practitionerId: lead, roomId: room, own: stated));
  if (own?.asked.capacity case final places?) return DateStatement(DatePlacesSet(places));
  if (own != null) return const DateStatement(null);
  // Back where the timetable has it, by someone who does not see what else the date has of its own: giving the date back
  // would lose that, so the change names the timetable's own time.
  return DateStatement(DateMoved(date: asked.day, startMinute: asked.minute));
}

/// Whether [change] of the date [recurrenceDate] of [entry], which runs as [now], changes something for the people booked
/// on it: it is called off, or has another day, time, room or lead. Other places and other people beside the lead do not.
bool dateTouchesPeople(
  DateChange? change, {
  required TimetableEntryDraft entry,
  required DateTime recurrenceDate,
  required DateStand now,
}) => change is DateCancelled || DateStand.of(entry, recurrenceDate, change) != now;

/// Whether [a] and [b] name the same leaders and places.
bool _sameOwn(DateOwn a, DateOwn b) =>
    a.capacity == b.capacity &&
    switch ((a.leaders, b.leaders)) {
      (null, null) => true,
      (final x?, final y?) => sameLeaders(x, y),
      _ => false,
    };
