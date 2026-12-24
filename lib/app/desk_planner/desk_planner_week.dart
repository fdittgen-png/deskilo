// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The planner's board at the desk: the week or the day as a grid, the month and the agenda as a summary. Its frame (days,
// hours, the columns known) stands before anything is read; the classes, the holds and the draft fill it as they arrive.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/cache/read_failure.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/kept_unless_refused.dart';
import '../../core/state/settled_value.dart';
import '../../core/time/clock.dart';
import '../../core/time/day_axis.dart';
import '../../core/time/work_hours.dart';
import '../../core/time/workspace_calendar.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/providers/money_providers.dart' show allServicesProvider;
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_room_reservations.dart';
import '../../features/sessions/presentation/session_leader_words.dart';
import '../../features/sessions/presentation/session_room_hold_sheet.dart';
import '../../features/sessions/presentation/widgets/session_room_holds.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/sessions/providers/session_room_reservation_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskSpan, DeskView, deskSpanOf;
import 'desk_planner.dart';
import 'desk_planner_draft.dart';
import 'desk_planner_edits.dart';
import 'desk_planner_grid.dart';
import 'planner_column_pick.dart';
import 'planner_overview.dart';
import 'planner_reads.dart';
import 'planner_room_holds.dart';

/// The board of the period and the columns [address] names, for the business [workspaceId].
class DeskPlannerWeek extends ConsumerWidget {
  const DeskPlannerWeek({required this.address, required this.calendar, required this.workspaceId, super.key});

  final DeskPlannerAddress address;
  final WorkspaceCalendar calendar;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = address.view == PlannerView.month;
    final span = deskSpanOf(month ? DeskView.month : DeskView.week, address.day, weekStartOf(ref.watch(appFormatProvider)));
    DateTime at(DateTime day) => calendar.at(day.year, day.month, day.day);
    final key = (workspaceId: workspaceId, from: at(span.from), to: at(span.to));
    final week = keptUnlessRefused(ref.watch(sessionPlanWeekProvider(key)));
    final rooms = keptUnlessRefused(ref.watch(sessionRoomsProvider(workspaceId)));
    final practitioners = ref.watch(sessionPractitionersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final read = (span: span, key: key, week: week, rooms: rooms, practitioners: practitioners);
    final reads = <PlannerRead>[
      (value: week, again: () => ref.invalidate(sessionPlanWeekProvider(key))),
      (value: rooms, again: () => ref.invalidate(sessionRoomsProvider(workspaceId))),
      (value: practitioners, again: () => ref.invalidate(sessionPractitionersProvider(workspaceId))),
    ];
    final columns = _columnsOf(read);
    if (week.hasValue && (columns?.isEmpty ?? false)) {
      return PlannerReadFrame(
        reads: reads,
        child: Center(child: Text(context.l10n.sessionPlannerEmpty, key: const ValueKey('planner-empty'))),
      );
    }
    if (!month && address.view != PlannerView.agenda) return _grid(context, ref, read, columns, reads);
    final names = _namesOf(read);
    final online = context.l10n.sessionPlannerOnline;
    return PlannerReadFrame(
      reads: reads,
      child: PlannerOverview(
        month: month,
        anchor: address.day,
        today: calendar.dateOf(ref.watch(clockProvider).now()),
        days: _daysOf(span),
        sessions: week.value,
        waiting: firstRead(week),
        dayOf: calendar.dateOf,
        open: (day) => _openDay(context, day),
        details: (s) => [
          if (s.roomId == null) online else ?names.rooms[s.roomId],
          if (s.leaderNamesIn(names.practitioners) case final who when who.isNotEmpty) leaderNamesJoined(context.l10n, who),
        ].join(' · '),
      ),
    );
  }

  /// The day view of [day], at its own address.
  void _openDay(BuildContext context, DateTime day) =>
      context.go(address.copyWith(view: PlannerView.day, day: day).location);

  /// The columns of the address, null until the rooms or the practitioners they stand for are read.
  List<PlanColumn>? _columnsOf(_Read read) {
    final known = switch (address.columns) {
      PlanColumnSource.rooms => read.rooms.hasValue,
      PlanColumnSource.practitioners => read.practitioners.hasValue,
    };
    if (!known) return null;
    return planColumnsOf(
      address.columns,
      rooms: read.rooms.value ?? const [], // empty-ok: only the columns' own source counts, and it is read
      practitioners: read.practitioners.value ?? const [], // empty-ok: as above
      sessions: read.week.value ?? const [], // empty-ok: a class online adds its column once read
    );
  }

  /// The week or the one day as a grid, with the draft beside or below it.
  Widget _grid(BuildContext context, WidgetRef ref, _Read read, List<PlanColumn>? columns, List<PlannerRead> reads) {
    final (:span, :key, :week, :rooms, :practitioners) = read;
    final entries = keptUnlessRefused(ref.watch(sessionTimetableProvider(workspaceId)));
    final draft = keptUnlessRefused(ref.watch(sessionPlanDraftProvider(workspaceId)));
    final services = keptUnlessRefused(ref.watch(allServicesProvider));
    final booked = keptUnlessRefused(ref.watch(roomBookedSpansProvider(key)));
    final heldWeek = roomHoldWeek(workspaceId, span.from);
    final holds = ref.watch(sessionRoomHoldsProvider(heldWeek)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final sessions = week.value ?? const <PlannedSession>[]; // empty-ok: placeholders stand until read
    final heldRooms = holds.value ?? const <RoomHold>[]; // empty-ok: running or failed is said above
    final byId = {for (final e in entries.value ?? const <TimetableEntry>[]) e.id: e}; // empty-ok: read only until read
    // Editing asks for all of it: where a class may go, what it is, and what the draft holds already.
    final needed = [week, rooms, practitioners, entries, draft];
    final ready = needed.every((r) => r.hasValue) && !firstRead(holds) && !firstRead(booked);
    final source = address.columns;
    final days = _daysOf(span);
    // Focus one day without narrowing the week available to the move and copy commands.
    final visible = address.view == PlannerView.day ? [address.day] : days;
    final editor = !ready
        ? null
        : PlannerEditor(
            context: context,
            ref: ref,
            workspaceId: workspaceId,
            week: (
              days: days,
              rooms: rooms.requireValue,
              practitioners: practitioners.requireValue,
              source: source,
              minuteOf: _minuteOf,
              dateOf: calendar.dateOf,
            ),
            entries: byId,
          );
    // #4837 -- a week of every column that does not fit shows one at a time, picked above the grid
    final board = PlannerColumnsBoard(
      columns: columns,
      counted: week.hasValue,
      focus: address.focus,
      days: visible.length,
      load: plannerColumnLoad(sessions.where((s) => visible.contains(calendar.dateOf(s.startsAt))), source),
      onPick: (f) => context.go(address.copyWith(focus: () => f).location),
      grid: (shown) => DeskPlannerGrid(
        days: visible,
        onDay: (day) => _openDay(context, day),
        focusDay: address.day,
        axes: _axes(visible, sessions, calendar.workHours, heldRooms),
        columns: shown,
        waiting: firstRead(week) || (columns == null && reads.any((r) => firstRead(r.value))),
        source: source,
        sessions: sessions,
        // #4690: none for whoever may not read them
        roomBooked: booked.value ?? const [], // empty-ok: running or failed is said above
        held: (
          holds: heldRooms,
          onOpen: (h) => RoomHoldSheet.open(context, ref, workspaceId: workspaceId, hold: h),
        ),
        dayOf: calendar.dateOf,
        otherName: _otherName(read, context.l10n.sessionPlannerOnline),
        leadersOf: _leadersOf(read),
        actions: editor?.actions,
      ),
    );
    final changed = ready && (draft.value?.changes.isNotEmpty ?? false);
    return PlannerReadFrame(
      reads: [
        ...reads,
        (value: entries, again: () => ref.invalidate(sessionTimetableProvider(workspaceId))),
        (value: draft, again: () => ref.invalidate(sessionPlanDraftProvider(workspaceId))),
        // rooms whose holds could not be read are not shown as free: the failure stands above them
        (value: holds, again: () => ref.invalidate(sessionRoomHoldsProvider(heldWeek))),
        if (booked.error case final e? when classifyReadFailure(e) == ReadFailure.denied) ...const <PlannerRead>[]
        else (value: booked, again: () => ref.invalidate(roomBookedSpansProvider(key))),
        // the services only name the classes of the draft
        if (changed) (value: services, again: () => ref.invalidate(allServicesProvider)),
      ],
      child: Flex(
        direction: changed ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: changed ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: [
          Expanded(child: board),
          if (ready)
            _panel(context, read, visible, (entries: entries.requireValue, draft: draft.value, services: services.value))
          else if ([...needed, holds, booked].any(firstRead))
            const PlannerDraftWaiting(),
        ],
      ),
    );
  }

  /// The name a class shows under its own: the practitioner by room, the room (or [online]) by practitioner.
  String Function(PlannedSession) _otherName(_Read read, String online) {
    final names = _namesOf(read);
    return (s) => switch (address.columns) {
      PlanColumnSource.rooms => names.practitioners[s.practitionerId] ?? '',
      PlanColumnSource.practitioners => s.roomId == null ? online : names.rooms[s.roomId] ?? '',
    };
  }

  /// The names of everybody who leads a class, the lead first, as far as the practitioners are read.
  List<String> Function(PlannedSession) _leadersOf(_Read read) {
    final names = _namesOf(read).practitioners;
    return (s) => s.leaderNamesIn(names);
  }

  /// The draft beside or below the grid of the [visible] days, once all it needs is read.
  Widget _panel(
    BuildContext context,
    _Read read,
    List<DateTime> visible,
    ({List<TimetableEntry> entries, SessionChangeSet? draft, List<ServiceItem>? services}) beside,
  ) {
    final span = read.span;
    final sessions = read.week.requireValue;
    return PlannerDraftPanel(
      workspaceId: workspaceId,
      draft: beside.draft,
      words: PlanChangeWords(
        l10n: context.l10n,
        format: businessClockFormatOf(context),
        services: {for (final s in beside.services ?? const <ServiceItem>[]) s.id: s.name}, // empty-ok: a name shows once read
        entries: {for (final e in beside.entries) e.id: e},
      ),
      published: plannerPublishedOn(sessions, visible, calendar.dateOf),
      sessions: sessions,
      copy: (
        from: calendar.at(span.from.year, span.from.month, span.from.day - DateTime.daysPerWeek),
        to: calendar.at(span.from.year, span.from.month, span.from.day),
        entries: beside.entries,
        wall: (dateOf: calendar.dateOf, minuteOf: _minuteOf),
      ),
    );
  }

  /// The days of [span], first to last.
  List<DateTime> _daysOf(DeskSpan span) =>
      [for (var d = span.from; d.isBefore(span.to); d = DateTime(d.year, d.month, d.day + 1)) d];

  /// The rooms' and the practitioners' names by id, as far as they are read.
  ({Map<String, String> rooms, Map<String, String> practitioners}) _namesOf(_Read read) => (
    rooms: {for (final r in read.rooms.value ?? const <SessionRoom>[]) r.id: r.name}, // empty-ok: a name shows once read
    practitioners: {
      for (final p in read.practitioners.value ?? const <SessionPractitioner>[]) p.id: p.displayName, // empty-ok: as above
    },
  );

  /// The minutes past midnight of [instant] on the business's clock.
  int _minuteOf(DateTime instant) {
    final wall = calendar.wall(instant);
    return wall.hour * Duration.minutesPerHour + wall.minute;
  }

  /// Each day's axis over the open hours, widened to hold every session of the week and every room held on the days shown,
  /// so one outside them is drawn rather than dropped.
  List<DayAxis> _axes(List<DateTime> days, List<PlannedSession> sessions, WorkHours hours, List<RoomHold> holds) {
    var start = hours.startMinutes;
    var end = hours.endMinutes;
    for (final s in sessions) {
      final to = calendar.wall(s.endsAt);
      final fromMinutes = calendar.wall(s.startsAt).hour * Duration.minutesPerHour;
      final toMinutes = calendar.dateOf(s.endsAt) == calendar.dateOf(s.startsAt)
          ? (to.hour + (to.minute > 0 ? 1 : 0)) * Duration.minutesPerHour
          : Duration.minutesPerDay;
      if (fromMinutes < start) start = fromMinutes;
      if (toMinutes > end) end = toMinutes;
    }
    if (plannerHoldMinutes(holds, days, calendar) case final h?) {
      if (h.start < start) start = h.start;
      if (h.end > end) end = h.end;
    }
    return [
      for (final d in days)
        buildDayAxis(
          calendar.location,
          d,
          startMinutes: start,
          endMinutes: end > Duration.minutesPerDay ? Duration.minutesPerDay : end,
        ),
    ];
  }
}

/// What every view of the board reads: its span and the key of its classes, the classes, the rooms, the practitioners.
typedef _Read = ({
  DeskSpan span,
  ({String workspaceId, DateTime from, DateTime to}) key,
  AsyncValue<List<PlannedSession>> week,
  AsyncValue<List<SessionRoom>> rooms,
  AsyncValue<List<SessionPractitioner>> practitioners,
});
