// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows a board of classes has where it is read by room or by teacher, when each teacher usually works, and what the
// colour of a class stands for: the same on the calendar of classes and on the timetable.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/ui/board/board_preferences.dart' show CalendarColour;
import '../../../l10n/app_localizations.dart';
import '../domain/session_leaders.dart';
import '../domain/session_plan.dart';
import '../domain/session_resources.dart';
import 'session_leader_words.dart';

/// The row of the classes given online, last among the rooms.
const String onlineRow = 'online';

/// The row of the classes given on site that have no room yet, after the rooms and before the online one.
const String noRoomRow = 'no_room';

/// The row of a class by its room; without one it is [online] or waits for its room.
String roomRowOf(String? roomId, {required bool online}) => roomId ?? (online ? onlineRow : noRoomRow);

/// Whether [row] is a room, and not one of the two rows of the classes without one.
bool isRoomRow(String? row) => row != null && row != onlineRow && row != noRoomRow;

/// What stands in the place of a room's name for a class without one.
String withoutRoomText(AppLocalizations l10n, {required bool online}) =>
    online ? l10n.sessionPlannerOnline : l10n.sessionNoRoomYet;

/// The row a class stands in, on a board whose rows are [rows]; null on a board without rows.
String? classRowOf(
  PlanColumnSource? rows, {
  required String? roomId,
  required bool online,
  required String practitionerId,
}) => switch (rows) {
  PlanColumnSource.rooms => roomRowOf(roomId, online: online),
  PlanColumnSource.practitioners => practitionerId,
  null => null,
};

/// Who gives a class: its [leaders] where they were read with it, else its practitioner alone. In a teacher's row, where it
/// stands with the one who leads it, only the others are said.
String classLeaders(
  AppLocalizations l10n,
  PlanColumnSource? rows, {
  required List<SessionPractitioner> practitioners,
  required List<SessionLeader> leaders,
  required String practitionerId,
}) {
  final names = {for (final known in practitioners) known.id: known.displayName};
  if (rows != PlanColumnSource.practitioners) {
    return leaderNamesJoined(l10n, leaderNamesBy(names, leaders, practitionerId: practitionerId));
  }
  final others = [
    for (final leader in leaders)
      if (leader.practitionerId != practitionerId) ?names[leader.practitionerId],
  ];
  return leadersSentence(l10n, others) ?? '';
}

/// What the colour of a class stands for, as the business chose it.
String classTone(
  CalendarColour colour, {
  required String serviceId,
  required String practitionerId,
  required String? roomId,
  required bool online,
}) => switch (colour) {
  CalendarColour.what => serviceId,
  CalendarColour.who => practitionerId,
  CalendarColour.where => roomRowOf(roomId, online: online),
};

/// The rooms and the teachers as what the rows can stand for.
List<BoardRowsChoice> classRowChoices(AppLocalizations l10n) => [
  (id: PlanColumnSource.rooms.wire, label: l10n.boardRowsRoom, sign: Icons.meeting_room_outlined),
  (id: PlanColumnSource.practitioners.wire, label: l10n.boardRowsPractitioner, sign: Icons.badge_outlined),
];

/// The rooms or the teachers in use, and one no longer in use while it is among [named], the rows the classes stand in.
List<BoardResource> classRows(
  AppLocalizations l10n,
  PlanColumnSource rows, {
  required List<SessionRoom> rooms,
  required List<SessionPractitioner> practitioners,
  required Iterable<String?> named,
}) => [
  for (final row in planColumnsOf(
    rows,
    rooms: rooms,
    practitioners: practitioners,
    named: {
      for (final id in named)
        if (isRoomRow(id)) id,
    },
  ))
    BoardResource(id: row.id ?? onlineRow, title: row.name),
  if (rows == PlanColumnSource.rooms)
    for (final row in const [noRoomRow, onlineRow])
      if (named.contains(row)) BoardResource(id: row, title: withoutRoomText(l10n, online: row == onlineRow)),
];

/// When each of [teachers] works, on a date that differs from the week too, so that the rest of their row is shaded;
/// closed on [closures] like the business. [openOn] keeps the week to the weekdays the business opens; null to all of them.
Map<String, OpenHours> teacherHours(
  Iterable<PractitionerTimes> teachers, {
  Map<Day, String> closures = const {},
  Iterable<int>? openOn,
}) => {
  for (final teacher in teachers)
    if (teacher.hours.isNotEmpty || teacher.exceptions.isNotEmpty)
      teacher.id: _workedBy(teacher, closures: closures, openOn: openOn),
};

/// The hours of [teacher]. A date with an exception has the hours of its weekday and those added to it, less those off.
OpenHours _workedBy(PractitionerTimes teacher, {required Map<Day, String> closures, required Iterable<int>? openOn}) {
  final week = {
    for (final weekday in {for (final hours in teacher.hours) hours.weekday})
      if (openOn == null || openOn.contains(weekday))
        weekday: [
          for (final hours in teacher.hours)
            if (hours.weekday == weekday) (from: hours.startMinute, to: hours.endMinute),
        ],
  };
  List<MinuteSpan> spansOn(Day day, {required bool available}) => [
    for (final other in teacher.exceptions)
      if (Day.fromDate(other.day) == day && other.available == available) (from: other.startMinute, to: other.endMinute),
  ];
  return OpenHours(
    week,
    closures: closures,
    dated: {
      for (final day in {for (final other in teacher.exceptions) Day.fromDate(other.day)})
        day: freeSpans(
          joinedSpans([...?week[day.weekday], ...spansOn(day, available: true)]),
          spansOn(day, available: false),
        ),
    },
  );
}
