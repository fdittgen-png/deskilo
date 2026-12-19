// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3626 (desk M7) — the calendar at the desk: a week, a day and a month that
// use the monitor, with the booking beside them. The period, the view and the
// open booking are the address (`/calendar?view=week&day=…&res=…`), so a
// reload or a link opens the same thing; the keys T, ← →, D / W / M and N come
// from the registry. Below the large window class the calendar branch draws
// the phone's hub instead (unchanged).
import 'dart:async';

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
import '../../core/ui/calendar/calendar_view_bar.dart'
    show CalendarAlertsIcon;
import '../../core/ui/calendar/period_button.dart';
import '../../core/ui/loading_view.dart';
import '../../features/calendar/presentation/screens/calendar_hub_screen.dart';
import '../../features/calendar/providers/calendar_view_request.dart';
import '../../features/events/presentation/widgets/calendar_decisions.dart'
    show pendingAlertCount;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../projects_calendar.dart';
import '../resource_agenda/resource_agenda.dart';
import 'desk_calendar.dart';
import 'desk_calendar_body.dart';

/// The key of the Today button.
const Key _deskTodayKey = ValueKey('desk-today');

/// The key of the view choice (day, week, month).
const Key _deskViewKey = ValueKey('desk-view');

/// The key of the mode choice (calendar, all bookings, agenda).
const Key _deskModeKey = ValueKey('desk-mode');

class DeskCalendarPage extends ConsumerWidget {
  const DeskCalendarPage({required this.query, this.boardSwitch, super.key});

  /// The address' query (`view`, `day`, `mode`, `res`).
  final Map<String, String> query;

  /// #3636 — the places-or-sessions switch, when the business has both.
  final Widget? boardSwitch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
    if (calendar == null) return const LoadingView();
    final today = calendar.dateOf(ref.watch(clockProvider).now());
    final parsed = DeskCalendarAddress.parse(query, today: today);
    void go(DeskCalendarAddress next) => context.go(next.location);
    // The bell and a link to the alerts ask for the alerts: #4056 — the
    // desk's own Alerts view, taken once, off the build frame.
    final alerts = ref.watch(calendarAlertsRequestProvider);
    final address = alerts ? parsed.copyWith(mode: DeskMode.alerts) : parsed;
    if (alerts) {
      scheduleMicrotask(() {
        if (!context.mounted) return;
        ref.read(calendarAlertsRequestProvider.notifier).consume();
        if (parsed.mode != DeskMode.alerts) go(address);
      });
    }
    return ShortcutScope(
      handlers: address.mode.isFeed ? const {} : {
        AppShortcutId.today: () => go(address.copyWith(day: today)),
        AppShortcutId.previousPeriod: () => go(
          address.copyWith(
            day: shiftDeskAnchor(address.view, address.day, -1),
          ),
        ),
        AppShortcutId.nextPeriod: () => go(
          address.copyWith(day: shiftDeskAnchor(address.view, address.day, 1)),
        ),
        AppShortcutId.viewDay: () => go(address.copyWith(view: DeskView.day)),
        AppShortcutId.viewWeek: () => go(address.copyWith(view: DeskView.week)),
        AppShortcutId.viewMonth: () =>
            go(address.copyWith(view: DeskView.month)),
      },
      child: Scaffold(
        body: Column(
          children: [
            _Header(address: address, today: today, go: go, boardSwitch: boardSwitch),
            Expanded(
              child: address.mode.isFeed
                  ? CalendarHubScreen(
                      deskDay: address.day,
                      onDeskDay: (day) => go(address.copyWith(day: day)),
                      deskAlerts: address.mode == DeskMode.alerts,
                      agendaFor: resourceAgendaFor,
                      projects: projectsOnCalendar,
                    )
                  : DeskCalendarBody(address: address, calendar: calendar),
            ),
          ],
        ),
      ),
    );
  }
}

/// Period, view and mode: the controls above the grid.
class _Header extends ConsumerWidget {
  const _Header({
    required this.address,
    required this.today,
    required this.go,
    required this.boardSwitch,
  });

  final DeskCalendarAddress address;
  final DateTime today;
  final void Function(DeskCalendarAddress next) go;
  final Widget? boardSwitch;

  String _label(BuildContext context, AppFormat format, int firstWeekday) {
    final span = deskSpanOf(address.view, address.day, firstWeekday);
    return switch (address.view) {
      DeskView.day => format.dates(DateShape.weekdayMonthDay).format(address.day),
      DeskView.week =>
        '${format.dates(DateShape.monthDay).format(span.from)} – '
            '${format.dates(DateShape.monthDay).format(DateTime(span.to.year, span.to.month, span.to.day - 1))}',
      DeskView.month => format.dates(DateShape.monthYear).format(address.day),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final agenda = address.mode.isFeed;
    final alertsOffered = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.eventsTab);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ?boardSwitch,
          if(!agenda)ResourceAgenda(address.day,compact:true),
          if (!agenda) ...[
            IconButton(
              key: const ValueKey('calendar-prev'),
              tooltip: l10n.calendarPrevious,
              icon: const Icon(Icons.chevron_left),
              onPressed: () => go(
                address.copyWith(
                  day: shiftDeskAnchor(address.view, address.day, -1),
                ),
              ),
            ),
            PeriodButton(
              day: address.day,
              onPick: (day) => go(address.copyWith(day: day)),
              child: Text(
                _label(context, format, weekStartOf(format)),
                key: const ValueKey('calendar-period-label'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              key: const ValueKey('calendar-next'),
              tooltip: l10n.calendarNext,
              icon: const Icon(Icons.chevron_right),
              onPressed: () => go(
                address.copyWith(
                  day: shiftDeskAnchor(address.view, address.day, 1),
                ),
              ),
            ),
            TextButton(
              key: _deskTodayKey,
              onPressed: () => go(address.copyWith(day: today)),
              child: Text(l10n.calendarToday),
            ),
            // #4056 — each choice says what it chooses, on screen and to a
            // screen reader. #4822 — a label and its control wrap as one, so
            // a narrow toolbar never ends on a label whose control went to
            // the next line.
            _Labelled(
              label: l10n.calendarDeskRangeLabel,
              child: SegmentedButton<DeskView>(
              key: _deskViewKey,
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: DeskView.day,
                  label: Text(l10n.calendarDay),
                ),
                ButtonSegment(
                  value: DeskView.week,
                  label: Text(l10n.calendarViewWeek),
                ),
                ButtonSegment(
                  value: DeskView.month,
                  label: Text(l10n.reserveMonthView),
                ),
              ],
              selected: {address.view},
              onSelectionChanged: (s) => go(address.copyWith(view: s.first)),
            )),
          ],
          _Labelled(
            label: l10n.calendarDeskViewLabel,
            child: SegmentedButton<DeskMode>(
            key: _deskModeKey,
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: DeskMode.grid,
                icon: const Icon(Icons.calendar_view_week_outlined),
                label: Text(l10n.tabCalendar),
              ),
              ButtonSegment(
                value: DeskMode.table,
                icon: const Icon(Icons.table_rows_outlined),
                label: Text(l10n.calendarDeskModeTable),
              ),
              ButtonSegment(
                value: DeskMode.agenda,
                icon: const Icon(Icons.view_agenda_outlined),
                label: Text(l10n.calendarViewAgenda),
              ),
              if (alertsOffered)
                ButtonSegment(
                  value: DeskMode.alerts,
                  icon: CalendarAlertsIcon(
                    count: pendingAlertCount(ref),
                    icon: const Icon(Icons.notifications_outlined),
                  ),
                  label: Text(l10n.calendarViewAlerts),
                ),
            ],
            selected: {address.mode},
            onSelectionChanged: (s) => go(address.copyWith(mode: s.first)),
          )),
        ],
      ),
    );
  }
}

/// A toolbar label kept on the same line as the control it names.
class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  /// A Wrap of its own: the outer toolbar moves the pair to a new line as
  /// one; only a pair wider than the whole toolbar breaks between them.
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: AppSpacing.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          child,
        ],
      );
}
