// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms held, in the planner: the blocks drawn in the column of their room or of their practitioner, under the classes
// given inside them; the class planned from a reservation; and the check that keeps a class off a room somebody else holds
// before it reaches the draft. The server would leave such a class out of the timetable, so the planner says it at once.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/codes/dk_code.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/day_axis.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/trace/trace_logger.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_room_reservations.dart';
import '../../features/sessions/domain/session_timetable.dart';
import '../../features/sessions/presentation/session_room_hold_words.dart';
import '../../features/sessions/presentation/widgets/session_room_holds.dart' show roomHeldOn;
import '../../features/sessions/providers/session_providers.dart' show sessionTimetableProvider;
import '../../features/sessions/providers/session_room_reservation_providers.dart';
import '../../features/workspace/providers/operation_context_providers.dart';
import 'desk_planner.dart';
import 'desk_planner_edits.dart';

/// The holds a week of the planner draws, and what a tap on one does.
typedef PlannerHolds = ({List<RoomHold> holds, void Function(RoomHold hold) onOpen});

/// Where one day's holds are drawn: the day, its axis and its columns, each [column] wide, [height] down.
typedef PlannerHoldDay = ({
  DateTime day,
  DayAxis axis,
  List<PlanColumn> columns,
  PlanColumnSource source,
  double column,
  double height,
  double pixelsPerMinute,
  DateTime Function(DateTime instant) dayOf,
});

/// One block per hold that takes its room on [at]'s day, cut to the day when it runs over several. In the practitioners'
/// columns only a hold whose practitioner is known is drawn.
Iterable<Widget> plannerHoldBlocks(PlannerHolds held, PlannerHoldDay at) sync* {
  for (final h in held.holds) {
    if (!roomHeldOn(h, at.day, at.dayOf)) continue;
    final id = at.source == PlanColumnSource.rooms ? h.roomId : h.details?.practitionerId;
    final column = id == null ? -1 : at.columns.indexWhere((c) => c.id == id);
    if (column < 0) continue;
    final top = at.axis.offsetOf(h.heldFrom) * at.pixelsPerMinute;
    yield Positioned(
      top: top,
      left: column * at.column + AppSpacing.xs / 2,
      width: at.column - AppSpacing.xs,
      height: (at.axis.offsetOf(h.heldUntil) * at.pixelsPerMinute - top).clamp(AppSpacing.lg, at.height),
      child: _HoldBlock(hold: h, source: at.source, dateOf: at.dayOf, onOpen: () => held.onOpen(h)),
    );
  }
}

/// A hold in the grid: whom it is for (or its room, by practitioner), its hours and what for. Reached with Tab, opened
/// with Enter or a tap.
class _HoldBlock extends StatelessWidget {
  _HoldBlock({required this.hold, required this.source, required this.dateOf, required this.onOpen})
    : super(key: ValueKey('planner-hold-${hold.key}'));

  final RoomHold hold;
  final PlanColumnSource source;
  final DateTime Function(DateTime instant) dateOf;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final hours = roomHoursWords(businessClockFormatOf(context), hold.heldFrom, hold.heldUntil, dateOf: dateOf);
    final opens = hold.details != null;
    return Semantics(
      label: roomHoldSpoken(l10n, hold, hours),
      button: opens,
      onTap: opens ? onOpen : null,
      excludeSemantics: true,
      child: Material(
        color: theme.colorScheme.tertiaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.smAll,
          side: BorderSide(color: theme.colorScheme.tertiary),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: opens ? onOpen : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            // a short hold shows what fits: the rest is read by opening it
            child: ClipRect(
              child: OverflowBox(
                alignment: AlignmentDirectional.topStart,
                maxHeight: double.infinity,
                child: Text(
                  [
                    if (source == PlanColumnSource.rooms) roomHoldTitle(l10n, hold) else hold.room,
                    hours,
                    ...roomHoldLines(l10n, hold),
                  ].join('\n'),
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onTertiaryContainer),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The earliest and the latest minute of [day] that [holds] take, on whole hours, so a hold outside the open hours is
/// drawn rather than cut; null when none does.
({int start, int end})? plannerHoldMinutes(List<RoomHold> holds, List<DateTime> days, WorkspaceCalendar calendar) {
  ({int start, int end})? out;
  for (final h in holds) {
    for (final day in days) {
      if (!roomHeldOn(h, day, calendar.dateOf)) continue;
      final from = calendar.wall(h.heldFrom), to = calendar.wall(h.heldUntil);
      final start = calendar.dateOf(h.heldFrom) == day ? from.hour * Duration.minutesPerHour : 0;
      final end = calendar.dateOf(h.heldUntil) == day
          ? (to.hour + (to.minute > 0 ? 1 : 0)) * Duration.minutesPerHour
          : Duration.minutesPerDay;
      out = (
        start: out == null || start < out.start ? start : out.start,
        end: out == null || end > out.end ? end : out.end,
      );
    }
  }
  return out;
}

/// The planner's form for one class inside [hold], its room, day, hour and teacher filled in, given that day only. It goes
/// into the draft like any other; the planner then opens on that day, where it is published.
Future<void> planClassInHeldRoom(BuildContext context, WidgetRef ref, String workspaceId, RoomHold hold) async {
  final details = hold.details;
  final calendar = ref.read(readyWorkspaceContextProvider)?.calendar;
  if (details == null || calendar == null) return;
  final wall = calendar.wall(details.startsAt);
  final day = calendar.dateOf(details.startsAt);
  final added = await PlannerEdits.newEntry(context, ref, workspaceId, (
    day: day,
    minute: wall.hour * Duration.minutesPerHour + wall.minute,
    roomId: hold.roomId,
    practitionerId: details.practitionerId,
    until: day,
  ));
  if (added && context.mounted) context.go(DeskPlannerAddress(day: day, view: PlannerView.day).location);
}

/// Where and when one class is planned to be given.
typedef _Planned = ({String roomId, String practitionerId, DateTime from, DateTime to, Duration before, Duration after});

/// The first class [change] gives: a new class's first date, a moved or restaffed date itself; null when it gives none in a
/// room, or changes a whole class, whose dates the server judges one by one.
_Planned? _givenBy(PlanChange change, Map<String, TimetableEntry> entries, WorkspaceCalendar calendar) {
  _Planned? on(DateTime day, int minute, TimetableEntryDraft e, {String? room, String? practitioner}) {
    final roomId = room ?? e.roomId;
    if (roomId == null) return null;
    final from = calendar.at(day.year, day.month, day.day, minute ~/ Duration.minutesPerHour, minute % Duration.minutesPerHour);
    return (
      roomId: roomId,
      practitionerId: practitioner ?? e.practitionerId,
      from: from,
      to: from.add(Duration(minutes: e.durationMinutes)),
      before: Duration(minutes: e.bufferBeforeMinutes),
      after: Duration(minutes: e.bufferAfterMinutes),
    );
  }

  switch (change) {
    case EntryPlanned(entryId: null, :final entry) when !entry.retired:
      final first = entry.validFrom;
      final day = DateTime(first.year, first.month, first.day + (entry.weekday - first.weekday) % DateTime.daysPerWeek);
      if (entry.validUntil case final last? when day.isAfter(last)) return null;
      return on(day, entry.startMinute, entry);
    case EntryPlanned():
      return null;
    case DatePlanned(:final entryId, :final recurrenceDate, :final change):
      final entry = entries[entryId]?.draft;
      if (entry == null) return null;
      return switch (change) {
        DateMoved(:final date, :final startMinute, :final roomId, :final practitionerId) =>
          on(date, startMinute, entry, room: roomId, practitioner: practitionerId),
        DateRestaffed(:final roomId, :final practitionerId) =>
          on(recurrenceDate, entry.startMinute, entry, room: roomId, practitioner: practitionerId),
        // more or fewer places need no other room
        DateCancelled() || DatePlacesSet() || null => null,
      };
  }
}

/// Those of [changes] that would give a class in a room held then, unless it lies in a reservation for the business's
/// sessions of its own practitioner. When the holds cannot be read none is named: the server judges them at Publish.
Future<List<PlanChange>> changesOnHeldRooms(WidgetRef ref, String workspaceId, List<PlanChange> changes) async {
  final calendar = ref.read(readyWorkspaceContextProvider)?.calendar;
  if (calendar == null) return const [];
  final port = ref.read(sessionRoomReservationPortProvider);
  try {
    final entries = {for (final e in await ref.read(sessionTimetableProvider(workspaceId).future)) e.id: e};
    final given = [
      for (final c in changes)
        if (_givenBy(c, entries, calendar) case final g?) (change: c, at: g),
    ];
    if (given.isEmpty) return const [];
    final from = given.map((g) => g.at.from.subtract(g.at.before)).reduce((a, b) => a.isBefore(b) ? a : b);
    final to = given.map((g) => g.at.to.add(g.at.after)).reduce((a, b) => a.isAfter(b) ? a : b);
    final holds = await port.holds(workspaceId, from: from, to: to);
    return [
      for (final (:change, :at) in given)
        if (holds.any((h) =>
            h.roomId == at.roomId &&
            h.meets(at.from.subtract(at.before), at.to.add(at.after)) &&
            !(h.details?.admits(at.practitionerId, at.from, at.to) ?? false)))
          change,
    ];
  } on Object catch (e, st) {
    TraceLogger.instance.warn('sessions', 'the planner could not read the rooms held', error: e, stackTrace: st);
    return const [];
  }
}

/// The refusal of a class on a room held, as the server words it.
const heldRoomRefusal = PublishRefusal(code: DkCode.dko15, details: 'room_reserved');
