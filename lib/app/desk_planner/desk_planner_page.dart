// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the timetable planner at the desk: the week's sessions with the rooms or the practitioners as
// columns and the hours down, read from the sessions the timetable made. The week and the columns are the address
// (`/calendar?board=sessions&day=…&cols=…`); the keys T and ← → come from the registry the place calendar uses, N plans a
// new class. The week is edited into the business's draft (desk_planner_edits.dart) and published from the panel beside it.
import 'package:deskilo/app/resource_agenda/resource_agenda.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/privacy/recording_providers.dart';
import '../../core/shortcuts/app_shortcuts.dart';
import '../../core/shortcuts/shortcut_scope.dart';
import '../../core/state/settled_value.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/time/day_axis.dart';
import '../../core/time/work_hours.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/calendar/period_button.dart';
import '../../core/ui/loading_view.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/providers/money_providers.dart' show allServicesProvider;
import '../../features/sessions/domain/room_booked_span.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_room_reservations.dart';
import '../../features/sessions/presentation/session_room_hold_sheet.dart';
import '../../features/sessions/presentation/widgets/session_room_holds.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/sessions/providers/session_room_reservation_providers.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/screens/inbox_screen.dart' show InboxFace;
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskSpan, DeskView, deskSpanOf, shiftDeskAnchor;
import '../projects_calendar.dart';
import 'desk_planner.dart';
import 'desk_planner_draft.dart';
import 'desk_planner_edits.dart';
import 'desk_planner_grid.dart';
import 'planner_column_pick.dart';
import 'planner_overview.dart';
import 'planner_projects_board.dart';
import 'planner_room_holds.dart';
import 'planner_view_control.dart';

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
    final alerts = plannerAlertsShown(ref, address);
    DateTime shift(int steps) => shiftDeskAnchor(plannerPeriod(address.view), address.day, steps);
    return ShortcutScope(
      handlers: alerts ? const {} : {
        AppShortcutId.today: () => go(address.copyWith(day: today)),
        AppShortcutId.previousPeriod: () => go(address.copyWith(day: shift(-1))),
        AppShortcutId.nextPeriod: () => go(address.copyWith(day: shift(1))),
        AppShortcutId.viewDay: () => go(address.copyWith(view: PlannerView.day)),
        AppShortcutId.viewWeek: () => go(address.copyWith(view: PlannerView.week)),
        AppShortcutId.viewMonth: () => go(address.copyWith(view: PlannerView.month)),
        AppShortcutId.newRecord: () => PlannerEdits.newEntry(context, ref, workspaceId),
      },
      child: Scaffold(
        body: Column(
          children: [
            _Header(address: address, today: today, go: go, boardSwitch: boardSwitch),
            Expanded(
              child: alerts
                  ? const InboxFace(key: ValueKey('calendar-alerts-view'))
                  : plannerProjectsShown(ref, address)
                  ? PlannerProjectsBoard(days: plannerShownDays(address, weekStartOf(ref.watch(appFormatProvider))), calendar: calendar)
                  : _Week(address: address, calendar: calendar, workspaceId: workspaceId),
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
    final span = deskSpanOf(plannerPeriod(address.view), address.day, weekStartOf(format));
    final last = DateTime(span.to.year, span.to.month, span.to.day - 1);
    // The alerts have no day and no columns: only what leads back to a board stays beside them.
    final alerts = plannerAlertsShown(ref, address);
    final choice = PlannerViewControl(
      view: address.view,
      onSelect: (view) => go(address.copyWith(view: view)),
      alerts: alerts,
      onAlerts: (shown) => go(address.copyWith(alerts: shown)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ?boardSwitch,
          if (alerts) choice else ...[
            ResourceAgenda(address.day, compact: true),
            IconButton(
              key: const ValueKey('planner-prev'),
              tooltip: l10n.calendarPrevious,
              icon: const Icon(Icons.chevron_left),
              onPressed: () => go(address.copyWith(day: shiftDeskAnchor(plannerPeriod(address.view), address.day, -1))),
            ),
            PeriodButton(
              day: address.day,
              onPick: (day) => go(address.copyWith(day: day)),
              child: Text(
                switch (plannerPeriod(address.view)) {
                  DeskView.day => format.dates(DateShape.weekdayMonthDay).format(address.day),
                  DeskView.month => format.dates(DateShape.monthYear).format(address.day),
                  DeskView.week =>
                    '${format.dates(DateShape.monthDay).format(span.from)} – ${format.dates(DateShape.monthDay).format(last)}',
                },
                key: const ValueKey('planner-period-label'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              key: const ValueKey('planner-next'),
              tooltip: l10n.calendarNext,
              icon: const Icon(Icons.chevron_right),
              onPressed: () => go(address.copyWith(day: shiftDeskAnchor(plannerPeriod(address.view), address.day, 1))),
            ),
            TextButton(
              key: const ValueKey('planner-today'),
              onPressed: () => go(address.copyWith(day: today)),
              child: Text(l10n.calendarToday),
            ),
            choice,
            if (address.view == PlannerView.day || address.view == PlannerView.week)
              SegmentedButton<String>(
                key: deskPlannerColumnsKey,
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: PlanColumnSource.rooms.wire,
                    icon: const Icon(Icons.meeting_room_outlined),
                    label: Text(l10n.sessionRoomsTitle),
                  ),
                  ButtonSegment(
                    value: PlanColumnSource.practitioners.wire,
                    icon: const Icon(Icons.badge_outlined),
                    label: Text(l10n.sessionPractitionersTitle),
                  ),
                  // #5012 -- the projects' dated work as its own column, beside the practitioners
                  if (projectsOnCalendar.offered(ref))
                    ButtonSegment(
                      value: plannerProjectsColumns,
                      icon: const Icon(Icons.work_outline),
                      label: Text(l10n.projectsMenu),
                    ),
                ],
                selected: {if (plannerProjectsShown(ref, address)) plannerProjectsColumns else address.columns.wire},
                onSelectionChanged: (s) => go(s.first == plannerProjectsColumns
                    ? address.copyWith(projects: true)
                    : address.copyWith(columns: PlanColumnSource.of(s.first), projects: false)),
              ),
            IconButton(
              key: const ValueKey('planner-timetable'),
              tooltip: l10n.sessionTimetableTitle,
              icon: const Icon(Icons.view_week_outlined),
              onPressed: () => context.push(Routes.sessionTimetable),
            ),
            if (ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewRoster))
              IconButton(
                key: const ValueKey('planner-roster'),
                tooltip: '${l10n.sessionRosterTitle} · ${format.calendarDay(address.day)}',
                icon: const Icon(Icons.fact_check_outlined),
                onPressed: () => context.push(_rosterOf(address.day)),
              ),
            if (ref.watch(currentWorkspaceProvider).value?.id case final workspaceId?)
              RoomReserveButton(workspaceId: workspaceId, day: address.day),
          ],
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
    final span = deskSpanOf(address.view == PlannerView.month ? DeskView.month : DeskView.week, address.day, weekStartOf(format));
    DateTime at(DateTime day) => calendar.at(day.year, day.month, day.day);
    final key = (workspaceId: workspaceId, from: at(span.from), to: at(span.to));
    final week = ref.watch(sessionPlanWeekProvider(key));
    final rooms = ref.watch(sessionRoomsProvider(workspaceId));
    final practitioners = ref.watch(sessionPractitionersProvider(workspaceId)).shownRead(filming: ref.watch(recordingPrivacyProvider));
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
          (
            sessions: sessions,
            rooms: rooms,
            practitioners: practitioners,
            // #4690: no booked room until read, and none for whoever may not read them
            booked: address.view == PlannerView.month || address.view == PlannerView.agenda ? const [] : ref.watch(roomBookedSpansProvider(key)).value ?? const [], // empty-ok: shown once read
          ),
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

  Widget _loaded(BuildContext context, WidgetRef ref, DeskSpan span, _Read read, WorkHours hours, _Editing editing) {
    final columns = planColumnsOf(
      address.columns,
      rooms: read.rooms,
      practitioners: read.practitioners,
      sessions: read.sessions,
    );
    if (columns.isEmpty) {
      return Center(child: Text(context.l10n.sessionPlannerEmpty, key: const ValueKey('planner-empty')));
    }
    final days = [for (var d = span.from; d.isBefore(span.to); d = DateTime(d.year, d.month, d.day + 1)) d];
    final source = address.columns;
    final roomNames = {for (final r in read.rooms) r.id: r.name};
    final practitionerNames = {for (final p in read.practitioners) p.id: p.displayName};
    final online = context.l10n.sessionPlannerOnline;
    void openDay(DateTime day) => context.go(address.copyWith(view: PlannerView.day, day: day).location);
    if (address.view == PlannerView.month || address.view == PlannerView.agenda) {
      return PlannerOverview(
        month: address.view == PlannerView.month,
        anchor: address.day,
        today: calendar.dateOf(ref.watch(clockProvider).now()),
        sessions: read.sessions,
        dayOf: calendar.dateOf,
        open: openDay,
        details: (s) => [
          if (s.roomId == null) online else ?roomNames[s.roomId],
          ?practitionerNames[s.practitionerId],
        ].join(' · '),
      );
    }
    final heldWeek = roomHoldWeek(workspaceId, span.from);
    final heldRead = ref.watch(sessionRoomHoldsProvider(heldWeek));
    final holds = heldRead.shownRead(filming: ref.watch(recordingPrivacyProvider)).value ?? const <RoomHold>[]; // empty-ok: a failed read is said above
    // Focus one day without narrowing the week available to the move and copy commands.
    final visible = address.view == PlannerView.day ? [address.day] : days;
    Widget gridOf(List<PlanColumn> shown) => DeskPlannerGrid(
      days: visible,
      onDay: openDay,
      focusDay: address.day,
      axes: _axes(visible, read.sessions, hours, holds),
      columns: shown,
      source: source,
      sessions: read.sessions,
      roomBooked: read.booked,
      held: (
        holds: holds,
        onOpen: (h) => RoomHoldSheet.open(context, ref, workspaceId: workspaceId, hold: h),
      ),
      dayOf: calendar.dateOf,
      otherName: (s) => switch (source) {
        PlanColumnSource.rooms => practitionerNames[s.practitionerId] ?? '',
        PlanColumnSource.practitioners => s.roomId == null ? online : roomNames[s.roomId] ?? '',
      },
      actions: !editing.ready
          ? null
          : PlannerEditor(
              context: context,
              ref: ref,
              workspaceId: workspaceId,
              week: (
                days: days,
                rooms: read.rooms,
                practitioners: read.practitioners,
                source: source,
                minuteOf: _minuteOf,
                dateOf: calendar.dateOf,
              ),
              entries: editing.entries,
            ).actions,
    );
    // #4837 -- a week of every column that does not fit shows one at a time, picked above the grid
    final board = PlannerColumnsBoard(
      columns: columns,
      focus: address.focus,
      days: visible.length,
      load: plannerColumnLoad(read.sessions.where((s) => visible.contains(calendar.dateOf(s.startsAt))), source),
      grid: gridOf,
      onPick: (f) => context.go(address.copyWith(focus: () => f).location),
    );
    // rooms whose holds could not be read are not shown as free: the failure stands above them, with Try again
    final grid = !heldRead.hasError
        ? board
        : Column(children: [
            ReadFailureBanner(error: heldRead.error!, onRetry: () => ref.invalidate(sessionRoomHoldsProvider(heldWeek))),
            Expanded(child: board),
          ]);
    if (!editing.ready) return grid;
    final words = PlanChangeWords(
      l10n: context.l10n,
      format: businessClockFormatOf(context),
      services: editing.services,
      entries: editing.entries,
    );
    final panel = PlannerDraftPanel(
      workspaceId: workspaceId,
      draft: editing.draft,
      words: words,
      published: plannerPublishedOn(read.sessions, visible, calendar.dateOf),
      sessions: read.sessions,
      copy: (
        from: calendar.at(span.from.year, span.from.month, span.from.day - DateTime.daysPerWeek),
        to: calendar.at(span.from.year, span.from.month, span.from.day),
        entries: editing.entries.values.toList(),
        wall: (dateOf: calendar.dateOf, minuteOf: _minuteOf),
      ),
    );
    if (editing.draft?.changes.isEmpty ?? true) {
      return Column(children: [Expanded(child: grid), panel]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Expanded(child: grid), panel],
    );
  }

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

/// The week as read: its sessions, the business's rooms and practitioners.
typedef _Read = ({
  List<PlannedSession> sessions,
  List<SessionRoom> rooms,
  List<SessionPractitioner> practitioners,
  List<RoomBookedSpan> booked,
});

/// What editing the week reads beside it: the timetable's entries by id, the business's draft, the service names.
typedef _Editing = ({
  Map<String, TimetableEntry> entries,
  SessionChangeSet? draft,
  bool ready,
  Map<String, String> services,
});

/// The places-or-sessions switch at the head of either board, when the business has both.
class CalendarBoardSwitch extends StatelessWidget {
  const CalendarBoardSwitch({required this.board, this.query = const {}, super.key});

  final CalendarBoard board;
  final Map<String, String> query;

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
      onSelectionChanged: (s) => context.go(calendarBoardLocation(s.first, query: query)),
    );
  }
}

/// The roster's address for one day.
String _rosterOf(DateTime day) => Uri(path: Routes.sessionRoster, queryParameters: {'day': isoDay(day)}).toString();
