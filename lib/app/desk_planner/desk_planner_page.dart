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
import '../../core/shortcuts/app_shortcuts.dart';
import '../../core/shortcuts/shortcut_scope.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/ui/calendar/period_button.dart';
import '../../core/ui/loading_view.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/widgets/session_room_holds.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/screens/inbox_screen.dart' show InboxFace;
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show DeskView, deskSpanOf, shiftDeskAnchor;
import '../projects_calendar.dart';
import 'desk_planner.dart';
import 'desk_planner_edits.dart';
import 'desk_planner_week.dart';
import 'planner_projects_board.dart';
import 'planner_reads.dart';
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
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final calendar = plannerCalendarOf(ref, workspaceId);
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
                  : DeskPlannerWeek(address: address, calendar: calendar, workspaceId: workspaceId),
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
