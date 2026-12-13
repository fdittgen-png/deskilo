// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The feed the calendar's views serve, apart from the hub's state: the whole agenda or week, or the one selected day
// of the month (from the month's page).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/calendar/calendar_item.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/time/workspace_time.dart';
import '../../../../../core/ui/calendar/calendar_view.dart';
import '../../../../workspace/providers/workspace_providers.dart';
import '../../../providers/calendar_providers.dart';
import '../../widgets/calendar_feed.dart';
import 'calendar_hub_rules.dart';

/// The feed of [selection]: [page]'s items and the [projects]' work, by day.
class CalendarViewFeed extends ConsumerWidget {
  const CalendarViewFeed({
    super.key,
    required this.selection,
    required this.page,
    required this.names,
    required this.projects,
    required this.today,
    required this.onOpen,
  });

  final CalendarSelection selection;
  final CalendarPage page;
  final Map<String, String> names;
  final List<CalendarItem> projects;
  final DateTime today;
  final Future<void> Function(CalendarItem item) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = selection;
    final empty = switch (s.view) {
      CalendarView.agenda => l10n.calendarAgendaEmpty(calendarAgendaDays),
      CalendarView.week => l10n.calendarWeekEmpty,
      CalendarView.month => l10n.calendarDayEmpty,
    };
    // The agenda and the week list only the days that carry something (or are closed); the month's
    // single day always shows its header.
    return CalendarFeed(
      page: calendarFeedPage(s, page, WorkspaceTime.dateOf),
      projects: calendarFeedPage(s, withCalendarProjects(CalendarPage.empty, projects), WorkspaceTime.dateOf).items,
      names: names,
      onOpen: onOpen,
      onRefresh: () async => ref.invalidate(calendarItemsProvider),
      view: s.view,
      today: today,
      days: calendarFeedDays(s),
      closures: ref.watch(closureDaysProvider).value ?? const [],
      openWeekdays: ref.watch(openWeekdaysProvider).value,
      relative: true,
      coloured: true,
      emptyTitle: empty,
    );
  }
}
