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

/// The row a class stands in, on a board whose rows are [rows]; null on a board without rows.
String? classRowOf(PlanColumnSource? rows, {required String? roomId, required String practitionerId}) => switch (rows) {
  PlanColumnSource.rooms => roomId ?? onlineRow,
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
}) => switch (colour) {
  CalendarColour.what => serviceId,
  CalendarColour.who => practitionerId,
  CalendarColour.where => roomId ?? onlineRow,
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
        if (id == onlineRow) null else id,
    },
  ))
    BoardResource(id: row.id ?? onlineRow, title: row.online ? l10n.sessionPlannerOnline : row.name),
];

/// When each of [practitioners] usually works, so that the rest of their row is shaded; closed on [closures] like the
/// business.
Map<String, OpenHours> teacherHours(List<SessionPractitioner> practitioners, {Map<Day, String> closures = const {}}) =>
    {
      for (final teacher in practitioners)
        if (teacher.hours.isNotEmpty)
          teacher.id: OpenHours({
            for (final weekday in {for (final hours in teacher.hours) hours.weekday})
              weekday: [
                for (final hours in teacher.hours)
                  if (hours.weekday == weekday) (from: hours.startMinute, to: hours.endMinute),
              ],
          }, closures: closures),
    };
