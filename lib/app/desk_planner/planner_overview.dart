// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../desk_calendar/desk_calendar.dart';

/// Both summaries open the existing day editor, keeping draft actions in one place.
class PlannerOverview extends StatelessWidget {
  const PlannerOverview({
    super.key,
    required this.month,
    required this.anchor,
    required this.today,
    required this.sessions,
    required this.dayOf,
    required this.details,
    required this.open,
  });

  final bool month;
  final DateTime anchor;
  final DateTime today;
  final List<PlannedSession> sessions;
  final DateTime Function(DateTime) dayOf;
  final String Function(PlannedSession) details;
  final ValueChanged<DateTime> open;

  @override
  Widget build(BuildContext context) {
    final format = businessClockFormatOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final grouped = <DateTime, List<PlannedSession>>{};
    final ordered = [...sessions]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    for (final item in ordered) {
      (grouped[dayOf(item.startsAt)] ??= []).add(item);
    }
    if (!month) {
      if (grouped.isEmpty) return Center(child: Text(context.l10n.calendarNothingHere));
      return ListView(
        padding: AppSpacing.gutterAll,
        children: [
          for (final group in grouped.entries) ...[
            ListTile(
              tileColor: colors.surfaceContainerLow,
              leading: const Icon(Icons.calendar_today_outlined),
              title: Text(format.dates(DateShape.weekdayDate).format(group.key), style: theme.textTheme.titleMedium),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(group.key),
            ),
            for (final item in group.value)
              ListTile(
                leading: Icon(
                  item.state.isOff ? Icons.event_busy : Icons.schedule,
                  color: item.state.isOff ? colors.onSurfaceVariant : colors.primary,
                ),
                title: Text('${format.time(item.startsAt)} – ${format.time(item.endsAt)}   ${item.serviceName}'),
                subtitle: Text([
                  if (item.state.isOff) context.l10n.sessionPlannerCancelled,
                  details(item),
                ].join(' · ')),
                onTap: () => open(group.key),
              ),
          ],
        ],
      );
    }
    final weeks = deskMonthWeeks(anchor, weekStartOf(appFormatOf(context)));
    return ListView(
      padding: AppSpacing.gutterAll,
      children: [
        Row(children: [
          for (final day in weeks.first)
            Expanded(child: Center(child: Text(format.dates(DateShape.weekday).format(day)))),
        ]),
        for (final week in weeks)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final day in week)
                Expanded(
                  child: day.month != anchor.month
                      ? const SizedBox.shrink()
                      : _cell(context, format, day, grouped[day] ?? const []),
                ),
            ]),
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, AppFormat format, DateTime day, List<PlannedSession> items) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = items.where((s) => !s.state.isOff).toList();
    final selected = day == anchor;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Material(
        color: selected ? colors.primaryContainer : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: day == today ? BorderSide(color: colors.primary) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => open(day),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                format.dates(DateShape.day).format(day),
                style: theme.textTheme.titleMedium,
                semanticsLabel: format.dates(DateShape.weekdayDate).format(day),
              ),
              Text(
                context.l10n.sessionTimetableDayCount(active.length),
                style: theme.textTheme.labelMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.xs),
              for (final item in active.take(2))
                Text(
                  '${format.time(item.startsAt)}  ${item.serviceName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              if (items.length > active.length)
                Text(context.l10n.sessionPlannerCancelled, style: theme.textTheme.labelSmall),
            ]),
          ),
        ),
      ),
    );
  }
}
