// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the timetable planner at the desk: the week's sessions with the rooms or the practitioners as
// columns and the hours down, read from the sessions the timetable made. The week and the columns are the address
// (`/calendar?board=sessions&day=…&cols=…`); the keys T and ← → come from the registry the place calendar uses, N plans a
// new class. The week is edited into the business's draft (desk_planner_edits.dart) and published from the panel beside it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/shortcuts/app_shortcuts.dart';
import '../../core/shortcuts/shortcut_scope.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/time/day_axis.dart';
import '../../core/time/work_hours.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/loading_view.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/providers/money_providers.dart' show allServicesProvider;
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskSpan, DeskView, deskSpanOf, shiftDeskAnchor;
import 'desk_planner.dart';
import 'desk_planner_draft.dart';
import 'desk_planner_edits.dart';
import 'desk_planner_grid.dart';

/// The key of the column source choice (rooms, practitioners).
@visibleForTesting
const Key deskPlannerColumnsKey = ValueKey('planner-columns');

class DeskPlannerPage extends ConsumerWidget {
  const DeskPlannerPage({required this.query, this.boardSwitch, super.key});

  /// The address' query (`day`, `cols`).
  final Map<String, String> query;

  /// The places-or-sessions switch, when the business has both.
  final Widget? boardSwitch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (calendar == null || workspaceId == null) return const LoadingView();
    final today = calendar.dateOf(ref.watch(clockProvider).now());
    final address = DeskPlannerAddress.parse(query, today: today);
    void go(DeskPlannerAddress next) => context.go(next.location);
    DateTime shift(int steps) => shiftDeskAnchor(DeskView.week, address.day, steps);
    return ShortcutScope(
      handlers: {
        AppShortcutId.today: () => go(address.copyWith(day: today)),
        AppShortcutId.previousPeriod: () => go(address.copyWith(day: shift(-1))),
        AppShortcutId.nextPeriod: () => go(address.copyWith(day: shift(1))),
        AppShortcutId.newRecord: () => PlannerEdits.newEntry(context, ref, workspaceId),
      },
      child: Scaffold(
        body: Column(
          children: [
            _Header(address: address, today: today, go: go, boardSwitch: boardSwitch),
            Expanded(
              child: _Week(address: address, calendar: calendar, workspaceId: workspaceId),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.address, required this.today, required this.go, required this.boardSwitch});

  final DeskPlannerAddress address;
  final DateTime today;
  final void Function(DeskPlannerAddress next) go;
  final Widget? boardSwitch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final span = deskSpanOf(DeskView.week, address.day, weekStartOf(format));
    final last = DateTime(span.to.year, span.to.month, span.to.day - 1);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ?boardSwitch,
          IconButton(
            key: const ValueKey('planner-prev'),
            tooltip: l10n.calendarPrevious,
            icon: const Icon(Icons.chevron_left),
            onPressed: () => go(address.copyWith(day: shiftDeskAnchor(DeskView.week, address.day, -1))),
          ),
          Text(
            '${format.dates(DateShape.monthDay).format(span.from)} – ${format.dates(DateShape.monthDay).format(last)}',
            key: const ValueKey('planner-period-label'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          IconButton(
            key: const ValueKey('planner-next'),
            tooltip: l10n.calendarNext,
            icon: const Icon(Icons.chevron_right),
            onPressed: () => go(address.copyWith(day: shiftDeskAnchor(DeskView.week, address.day, 1))),
          ),
          TextButton(
            key: const ValueKey('planner-today'),
            onPressed: () => go(address.copyWith(day: today)),
            child: Text(l10n.calendarToday),
          ),
          SegmentedButton<PlanColumnSource>(
            key: deskPlannerColumnsKey,
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: PlanColumnSource.rooms,
                icon: const Icon(Icons.meeting_room_outlined),
                label: Text(l10n.sessionRoomsTitle),
              ),
              ButtonSegment(
                value: PlanColumnSource.practitioners,
                icon: const Icon(Icons.badge_outlined),
                label: Text(l10n.sessionPractitionersTitle),
              ),
            ],
            selected: {address.columns},
            onSelectionChanged: (s) => go(address.copyWith(columns: s.first)),
          ),
        ],
      ),
    );
  }
}

class _Week extends ConsumerWidget {
  const _Week({required this.address, required this.calendar, required this.workspaceId});

  final DeskPlannerAddress address;
  final WorkspaceCalendar calendar;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = ref.watch(appFormatProvider);
    final span = deskSpanOf(DeskView.week, address.day, weekStartOf(format));
    DateTime at(DateTime day) => calendar.at(day.year, day.month, day.day);
    final key = (workspaceId: workspaceId, from: at(span.from), to: at(span.to));
    final week = ref.watch(sessionPlanWeekProvider(key));
    final rooms = ref.watch(sessionRoomsProvider(workspaceId));
    final practitioners = ref.watch(sessionPractitionersProvider(workspaceId));
    // the default hours draw the week until the business's own are read; the axis widens to hold every session
    final hours = ref.watch(workHoursProvider).value ?? WorkHours.defaults; // empty-ok: default hours, not an empty list
    final entries = ref.watch(sessionTimetableProvider(workspaceId));
    final draft = ref.watch(sessionPlanDraftProvider(workspaceId));
    final services = ref.watch(allServicesProvider);
    return switch ((week, rooms, practitioners)) {
      (AsyncData(value: final sessions), AsyncData(value: final rooms), AsyncData(value: final practitioners)) =>
        _loaded(
          context,
          ref,
          span,
          sessions,
          rooms,
          practitioners,
          hours,
          (
            // the timetable and the draft read for editing: until they are, the week is read only
            entries: {for (final e in entries.value ?? const <TimetableEntry>[]) e.id: e}, // empty-ok: read only until read
            draft: draft.value,
            ready: entries.hasValue && draft.hasValue,
            services: {for (final s in services.value ?? const <ServiceItem>[]) s.id: s.name}, // empty-ok: a name shows once read
          ),
        ),
      (AsyncError(:final error), _, _) || (_, AsyncError(:final error), _) || (_, _, AsyncError(:final error)) =>
        ReadFailureBanner(
          error: error,
          onRetry: () => ref
            ..invalidate(sessionPlanWeekProvider(key))
            ..invalidate(sessionRoomsProvider(workspaceId))
            ..invalidate(sessionPractitionersProvider(workspaceId)),
        ),
      _ => const LoadingView(),
    };
  }

  Widget _loaded(
    BuildContext context,
    WidgetRef ref,
    DeskSpan span,
    List<PlannedSession> sessions,
    List<SessionRoom> rooms,
    List<SessionPractitioner> practitioners,
    WorkHours hours,
    _Editing editing,
  ) {
    final columns = planColumnsOf(address.columns, rooms: rooms, practitioners: practitioners, sessions: sessions);
    if (columns.isEmpty) {
      return Center(child: Text(context.l10n.sessionPlannerEmpty, key: const ValueKey('planner-empty')));
    }
    final days = [for (var d = span.from; d.isBefore(span.to); d = DateTime(d.year, d.month, d.day + 1)) d];
    // the open hours, widened to hold every session of the week, so a session outside them is drawn rather than dropped
    var start = hours.startMinutes;
    var end = hours.endMinutes;
    for (final s in sessions) {
      final from = calendar.wall(s.startsAt);
      final to = calendar.wall(s.endsAt);
      final fromMinutes = from.hour * Duration.minutesPerHour;
      final toMinutes = calendar.dateOf(s.endsAt) == calendar.dateOf(s.startsAt)
          ? (to.hour + (to.minute > 0 ? 1 : 0)) * Duration.minutesPerHour
          : Duration.minutesPerDay;
      if (fromMinutes < start) start = fromMinutes;
      if (toMinutes > end) end = toMinutes;
    }
    final axes = [
      for (final d in days)
        buildDayAxis(
          calendar.location,
          d,
          startMinutes: start,
          endMinutes: end > Duration.minutesPerDay ? Duration.minutesPerDay : end,
        ),
    ];
    final roomNames = {for (final r in rooms) r.id: r.name};
    final practitionerNames = {for (final p in practitioners) p.id: p.displayName};
    final online = context.l10n.sessionPlannerOnline;
    int minuteOf(DateTime instant) {
      final wall = calendar.wall(instant);
      return wall.hour * Duration.minutesPerHour + wall.minute;
    }

    final source = address.columns;
    final grid = DeskPlannerGrid(
      days: days,
      axes: axes,
      columns: columns,
      source: source,
      sessions: sessions,
      dayOf: calendar.dateOf,
      otherName: (s) => switch (source) {
        PlanColumnSource.rooms => practitionerNames[s.practitionerId] ?? '',
        PlanColumnSource.practitioners => s.roomId == null ? online : roomNames[s.roomId] ?? '',
      },
      actions: !editing.ready
          ? null
          : PlannerActions(
              onFreeTap: (day, column, at) => PlannerEdits.newEntry(
                context,
                ref,
                workspaceId,
                day: day,
                minute: minuteOf(at),
                roomId: source == PlanColumnSource.rooms ? column.id : null,
                practitionerId: source == PlanColumnSource.practitioners ? column.id : null,
              ),
              onSessionTap: (s) async {
                if (editing.entries[s.entryId] case final entry?) {
                  await PlannerEdits.session(
                    context,
                    ref,
                    workspaceId,
                    session: s,
                    entry: entry,
                    days: days,
                    sessionDay: calendar.dateOf(s.startsAt),
                    sessionMinute: minuteOf(s.startsAt),
                    rooms: rooms,
                    practitioners: practitioners,
                  );
                }
              },
              onDrop: (s, day, column, at) async {
                if (editing.entries[s.entryId] case final entry?) {
                  await PlannerEdits.drop(
                    context,
                    ref,
                    workspaceId,
                    session: s,
                    entry: entry,
                    day: day,
                    minute: minuteOf(at),
                    column: column,
                    source: source,
                    sessionMinute: minuteOf(s.startsAt),
                    sessionDay: calendar.dateOf(s.startsAt),
                  );
                }
              },
            ),
    );
    if (!editing.ready) return grid;
    final words = PlanChangeWords(
      l10n: context.l10n,
      format: appFormatOf(context),
      services: editing.services,
      entries: editing.entries,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: grid),
        PlannerDraftPanel(workspaceId: workspaceId, draft: editing.draft, words: words),
      ],
    );
  }
}

/// What editing the week reads beside it: the timetable's entries by id, the business's draft, the service names.
typedef _Editing = ({
  Map<String, TimetableEntry> entries,
  SessionChangeSet? draft,
  bool ready,
  Map<String, String> services,
});

/// The places-or-sessions switch at the head of either board, when the business has both.
class CalendarBoardSwitch extends StatelessWidget {
  const CalendarBoardSwitch({required this.board, super.key});

  final CalendarBoard board;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SegmentedButton<CalendarBoard>(
      key: const ValueKey('calendar-board'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: CalendarBoard.places,
          icon: const Icon(Icons.event_seat_outlined),
          label: Text(l10n.calendarBoardPlaces),
        ),
        ButtonSegment(
          value: CalendarBoard.sessions,
          icon: const Icon(Icons.self_improvement_outlined),
          label: Text(l10n.calendarBoardSessions),
        ),
      ],
      selected: {board},
      onSelectionChanged: (s) => context.go(calendarBoardLocation(s.first)),
    );
  }
}
