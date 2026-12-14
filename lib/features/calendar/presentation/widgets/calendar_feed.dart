// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/calendar/calendar_item.dart';
import '../../../../core/calendar/calendar_kind_labels.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/ui/calendar/calendar_view.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/closure_day.dart';
import 'calendar_item_row.dart';

/// #818 — the hub's feed, grouped by workspace day. With [relative] on,
/// a day header reads *Today · Wed 2 Sep* rather than a bare date, a
/// closed day says so before its rows, and the empty state names the
/// view ("nothing in the next 30 days", not "nothing on these dates").
///
/// #5012 — the projects' dated work stands in its own section of each day, under the day's other rows, each one
/// the same row a class is.
class CalendarFeed extends ConsumerWidget {
  const CalendarFeed({
    super.key,
    required this.page,
    this.projects = const [],
    required this.names,
    required this.onOpen,
    required this.onRefresh,
    this.view,
    this.today,
    this.days,
    this.closures = const [],
    this.openWeekdays,
    this.relative = false,
    this.coloured = false,
    this.emptyTitle,
  });

  final CalendarPage page;

  /// #5012 — the projects' dated work ([CalendarKind.project]), shown apart from [page]'s items.
  final List<CalendarItem> projects;
  final Map<String, String> names;
  final void Function(CalendarItem item) onOpen;
  final Future<void> Function() onRefresh;

  /// The view the feed serves (empty-state wording); null = the plain hub.
  final CalendarView? view;
  final DateTime? today;

  /// The days the feed covers, in order — with [relative] on, every one
  /// of them gets a header, so an empty closed day still says "Closed".
  /// Null = only the days that have items.
  final List<DateTime>? days;
  final List<ClosureDay> closures;
  final List<int>? openWeekdays;
  final bool relative;
  final bool coloured;
  final String? emptyTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = ref.watch(appFormatProvider);
    final byDay = _byDay(page.items);
    final projectsByDay = _byDay(projects);
    // The days that carry a row or a project's work.
    final dated = {...byDay.keys, ...projectsByDay.keys};
    // Every covered day when asked; otherwise the days that have items.
    final shown = days == null
        ? (dated.toList()..sort())
        : [
            for (final d in days!)
              if (dated.contains(d) || !_open(d)) d,
          ];
    if (dated.isEmpty && page.locked.isEmpty && shown.isEmpty) {
      return EmptyState(
        icon: Icons.event_available_outlined,
        title: emptyTitle ??
            (l10n.calendarNothingHere),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        key: const ValueKey('calendar-feed'),
        padding: const EdgeInsets.only(bottom: kMinInteractiveDimension),
        children: [
          if (page.locked.isNotEmpty)
            Padding(
              padding: AppSpacing.mdAll,
              child: Row(children: [
                Icon(Icons.lock_outline,
                    size: 18, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.calendarLockedKinds(
                          page.locked
                              .map((k) => calendarKindLabel(l10n, k))
                              .join(', '),
                        ),
                    key: const ValueKey('calendar-locked'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ]),
            ),
          // #1183 — NOT when the days carry their own line. In the
          // month view on a closed day the feed printed "Nothing on
          // this day." here, orphaned above the "Today" heading, and
          // then again under it: the same sentence twice, the first
          // time attached to nothing.
          if (!relative && dated.isEmpty)
            Padding(
              padding: AppSpacing.lgAll,
              child: Text(
                emptyTitle ??
                    (l10n.calendarNothingHere),
                key: const ValueKey('calendar-empty-line'),
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ),
          for (final day in shown) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xs),
              // #1183 — the badge sits WITH its date, not at the far
              // right of the panel. Expanded on the date pushed it to
              // the edge, where sideways it landed half over the
              // scrollbar and read as belonging to nothing.
              child: Row(children: [
                Flexible(
                  child: Text(
                    _header(l10n, format, day),
                    key: ValueKey('calendar-day-${day.year}-${day.month}-${day.day}'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: relative && _isToday(day)
                          ? theme.colorScheme.primary
                          : null,
                    ),
                  ),
                ),
                if (relative && !_open(day)) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    key: ValueKey(
                        'calendar-closed-${day.year}-${day.month}-${day.day}'),
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Text(
                      _closedText(l10n, day),
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ],
              ]),
            ),
            if (relative && !dated.contains(day))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Text(
                  l10n.calendarDayEmpty,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            for (final item in byDay[day] ?? const <CalendarItem>[])
              CalendarItemRow(
                key: ValueKey('calendar-feed-calendar-item-row-${item.id}'),
                item: item,
                memberName: names[item.memberId] ?? '',
                coloured: coloured,
                onTap: () => onOpen(item),
              ),
            ..._projectsSection(l10n, theme, day, projectsByDay[day]),
          ],
        ],
      ),
    );
  }

  /// #5012 — [day]'s Projects section: its heading, then each work as the row a class is; nothing without [work].
  List<Widget> _projectsSection(AppLocalizations l10n, ThemeData theme, DateTime day, List<CalendarItem>? work) => [
    if (work != null) ...[
      Padding(
        padding: const EdgeInsets.only(left: AppSpacing.lg, top: AppSpacing.sm, right: AppSpacing.lg),
        child: Text(
          calendarKindLabel(l10n, CalendarKind.project),
          key: ValueKey('calendar-projects-${day.year}-${day.month}-${day.day}'),
          style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
      for (final item in work)
        CalendarItemRow(
          key: ValueKey('calendar-feed-calendar-item-row-${item.id}'),
          item: item,
          memberName: '',
          coloured: coloured,
          onTap: () => onOpen(item),
        ),
    ],
  ];

  /// [items] by the workspace day they fall on, in their order.
  static Map<DateTime, List<CalendarItem>> _byDay(List<CalendarItem> items) {
    final byDay = <DateTime, List<CalendarItem>>{};
    for (final item in items) {
      final day = WorkspaceTime.dateOf(item.at);
      byDay.putIfAbsent(DateTime(day.year, day.month, day.day), () => []).add(item);
    }
    return byDay;
  }

  bool _isToday(DateTime day) =>
      today != null && relativeDayOf(day, today!) == RelativeDay.today;

  bool _open(DateTime day) {
    final weekdays = openWeekdays;
    if (weekdays != null && !weekdays.contains(day.weekday)) return false;
    return !closures.any((c) =>
        c.day.year == day.year &&
        c.day.month == day.month &&
        c.day.day == day.day);
  }

  String _closedText(AppLocalizations l10n, DateTime day) {
    final reason = closures
        .where((c) =>
            c.day.year == day.year &&
            c.day.month == day.month &&
            c.day.day == day.day)
        .map((c) => c.reason)
        .firstOrNull;
    if (reason == null || reason.trim().isEmpty) {
      return l10n.calendarClosedDay;
    }
    return l10n.calendarClosedDayReason(reason);
  }

  String _header(
    AppLocalizations l10n,
    AppFormat format,
    DateTime day,
  ) {
    final noon = WorkspaceTime.at(day.year, day.month, day.day, 12);
    // #1175 — ONE formatter. `AppFormat.shortDate` is `DateFormat.MMMEd`,
    // and the E in MMMEd is already the weekday, so prefixing `EEEE` made
    // every header read "Sunday Sun 13 Sept" — in all five languages.
    final date = format.shortDate(noon);
    if (!relative || today == null) return date;
    return switch (relativeDayOf(day, today!)) {
      RelativeDay.today => '${l10n.calendarToday} · $date',
      RelativeDay.tomorrow => '${l10n.calendarTomorrow} · $date',
      RelativeDay.yesterday =>
        '${l10n.calendarYesterday} · $date',
      null => date,
    };
  }
}
