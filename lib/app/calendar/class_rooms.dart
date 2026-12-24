// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Classes and the rooms somebody holds: a class planned from a reservation, and the check that keeps a class off a room held
// for somebody else before it reaches the draft. The server would leave such a class out, so it is said at once.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board_core/schedule_board_core.dart' show BoardPeriod, Day;

import '../../core/codes/dk_code.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/trace/trace_logger.dart';
import '../../features/sessions/domain/class_plan.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_room_reservations.dart';
import '../../features/sessions/domain/session_timetable.dart';
import '../../features/sessions/providers/session_providers.dart' show sessionTimetableProvider;
import '../../features/sessions/providers/session_room_reservation_providers.dart';
import '../../features/workspace/providers/operation_context_providers.dart';
import 'calendar_address.dart';
import 'class_edits.dart';

/// The form of one class inside [hold], its room, day, hour and teacher filled in, given that day only. It goes into the
/// draft like any other; the calendar then opens on that day, where it is published.
Future<void> planClassInHeldRoom(BuildContext context, WidgetRef ref, String workspaceId, RoomHold hold) async {
  final details = hold.details, calendar = ref.read(readyWorkspaceContextProvider)?.calendar;
  if (details == null || calendar == null) return;
  final wall = calendar.wall(details.startsAt), day = calendar.dateOf(details.startsAt);
  final added = await ClassEdits.newClass(context, ref, workspaceId, (
    day: day,
    minute: wall.hour * Duration.minutesPerHour + wall.minute,
    minutes: null,
    roomId: hold.roomId,
    practitionerId: details.practitionerId,
    until: day,
  ));
  if (!added || !context.mounted) return;
  final there = CalendarAddress(tab: CalendarTab.sessions, day: Day.fromDate(day), period: BoardPeriod.day);
  context.go(there.location);
}

/// Where and when one class is planned to be given, with the time it needs before and after.
typedef _Given = ({String roomId, String practitionerId, DateTime from, DateTime to, Duration before, Duration after});

/// The class [change] gives first: a new class on its first date, a date itself. Null when it gives none in a room, only
/// other places, or changes a whole class, whose dates the server judges one by one.
_Given? _givenBy(PlanChange change, Map<String, TimetableEntry> entries, WorkspaceCalendar calendar) {
  switch (change) {
    case EntryPlanned(entryId: null, :final entry) when !entry.retired:
      return switch (firstDateOf(entry)) {
        final first? => _givenAt(entry, DateStand.of(entry, first, null), calendar),
        null => null,
      };
    case DatePlanned(:final entryId, :final recurrenceDate, change: final date?)
        when date is! DateCancelled && date is! DatePlacesSet:
      final entry = entries[entryId]?.draft;
      return entry == null ? null : _givenAt(entry, DateStand.of(entry, recurrenceDate, date), calendar);
    case _:
      return null;
  }
}

_Given? _givenAt(TimetableEntryDraft entry, DateStand at, WorkspaceCalendar calendar) {
  final roomId = at.roomId;
  if (roomId == null) return null;
  final from = classInstantOf(at, calendar);
  return (
    roomId: roomId,
    practitionerId: at.practitionerId,
    from: from,
    to: from.add(Duration(minutes: entry.durationMinutes)),
    before: Duration(minutes: entry.bufferBeforeMinutes),
    after: Duration(minutes: entry.bufferAfterMinutes),
  );
}

/// Those of [changes] that would give a class in a room held then, unless it lies in a reservation for the business's
/// classes of its own teacher. When the holds cannot be read none is named: the server judges them at Publish.
Future<List<PlanChange>> changesOnHeldRooms(WidgetRef ref, String workspaceId, List<PlanChange> changes) async {
  final calendar = ref.read(readyWorkspaceContextProvider)?.calendar;
  if (calendar == null) return const [];
  final port = ref.read(sessionRoomReservationPortProvider);
  try {
    final entries = {for (final entry in await ref.read(sessionTimetableProvider(workspaceId).future)) entry.id: entry};
    final given = [
      for (final change in changes)
        if (_givenBy(change, entries, calendar) case final at?) (change: change, at: at),
    ];
    if (given.isEmpty) return const [];
    final from = given.map((g) => g.at.from.subtract(g.at.before)).reduce((a, b) => a.isBefore(b) ? a : b);
    final to = given.map((g) => g.at.to.add(g.at.after)).reduce((a, b) => a.isAfter(b) ? a : b);
    final holds = await port.holds(workspaceId, from: from, to: to);
    return [
      for (final (:change, :at) in given)
        if (holds.any(
          (hold) =>
              hold.roomId == at.roomId &&
              hold.meets(at.from.subtract(at.before), at.to.add(at.after)) &&
              !(hold.details?.admits(at.practitionerId, at.from, at.to) ?? false),
        ))
          change,
    ];
  } on Object catch (e, st) {
    TraceLogger.instance.warn('sessions', 'the rooms held could not be read for a change', error: e, stackTrace: st);
    return const [];
  }
}

/// The refusal of a class on a room held, as the server words it.
const heldRoomRefusal = PublishRefusal(code: DkCode.dko15, details: 'room_reserved');
