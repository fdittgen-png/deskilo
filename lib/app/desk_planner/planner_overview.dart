// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/kit/skeleton.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../desk_calendar/desk_calendar.dart';

/// The month as a grid of days, or the agenda as a list of [days] with their classes. Both open the existing day editor,
/// keeping draft actions in one place. The days stand before the classes are read.
class PlannerOverview extends StatelessWidget {
  const PlannerOverview({
    super.key,
    required this.month,
    required this.anchor,
    required this.today,
    required this.days,
    required this.sessions,
    required this.waiting,
    required this.dayOf,
    required this.details,
    required this.open,
  });

  final bool month;
  final DateTime anchor;
  final DateTime today;

  /// The days of the agenda; the month draws its own.
  final List<DateTime> days;

  /// The classes of the period; null while they are not read.
  final List<PlannedSession>? sessions;

  /// Whether [sessions] are being read for the first time: quiet shapes stand in their places.
  final bool waiting;
  final DateTime Function(DateTime) dayOf;
  final String Function(PlannedSession) details;
  final ValueChanged<DateTime> open;

  @override
  Widget build(BuildContext context) {
    final grouped = <DateTime, List<PlannedSession>>{};
    final ordered = [...?sessions]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    for (final item in ordered) {
      (grouped[dayOf(item.startsAt)] ??= []).add(item);
    }
    return month ? _month(context, grouped) : _agenda(context, grouped);
  }

  /// The [days] one below the other, each with its classes of [grouped].
  Widget _agenda(BuildContext context, Map<DateTime, List<PlannedSession>> grouped) {
    final format = businessClockFormatOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (sessions != null && grouped.isEmpty) return Center(child: Text(context.l10n.calendarNothingHere));
    return ListView(
      padding: AppSpacing.gutterAll,
      children: [
        // every day has its head, with classes or not: a day would otherwise vanish when the classes arrive
        for (final day in days) ...[
          ListTile(
            key: ValueKey('planner-agenda-${day.year}-${day.month}-${day.day}'),
            tileColor: colors.surfaceContainerLow,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(format.dates(DateShape.weekdayDate).format(day), style: theme.textTheme.titleMedium),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(day),
          ),
          if (waiting)
            ListTile(
              leading: const SkeletonBlock(width: AppSpacing.lg, height: AppSpacing.lg, round: true),
              title: const Align(alignment: AlignmentDirectional.centerStart, child: SkeletonLine()),
              subtitle: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SkeletonLine(style: theme.textTheme.bodySmall),
              ),
            ),
          for (final item in grouped[day] ?? const <PlannedSession>[]) // empty-ok: a day without a class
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
              onTap: () => open(day),
            ),
        ],
      ],
    );
  }

  /// The weeks of the month of [anchor], a cell for each day.
  Widget _month(BuildContext context, Map<DateTime, List<PlannedSession>> grouped) {
    final format = businessClockFormatOf(context);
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
                      : _cell(context, format, day, sessions == null ? null : grouped[day] ?? const []),
                ),
            ]),
          ),
      ],
    );
  }

  /// One day of the month: its number, how many classes it has and the first two of them. The two lines keep their place
  /// on a day with fewer, so the weeks stay where they are when the classes arrive. [items] is null while not read.
  Widget _cell(BuildContext context, AppFormat format, DateTime day, List<PlannedSession>? items) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active = [...?items?.where((s) => !s.state.isOff)];
    final selected = day == anchor;
    return Padding(
      key: ValueKey('planner-month-${day.year}-${day.month}-${day.day}'),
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
              _line(items == null ? null : context.l10n.sessionTimetableDayCount(active.length), theme.textTheme.labelMedium),
              const SizedBox(height: AppSpacing.xs),
              for (var i = 0; i < 2; i++)
                _line(
                  i < active.length
                      ? '${format.time(active[i].startsAt)}  ${active[i].serviceName}'
                      : items == null
                      ? null
                      : '',
                  theme.textTheme.bodySmall,
                ),
              if (items != null && items.length > active.length)
                Text(context.l10n.sessionPlannerCancelled, style: theme.textTheme.labelSmall),
            ]),
          ),
        ),
      ),
    );
  }

  /// A line of a day, as high as its text whatever it holds; null: not read, a quiet shape while it is waited for.
  Widget _line(String? text, TextStyle? style) => Stack(
    alignment: AlignmentDirectional.centerStart,
    children: [
      Text(text ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      if (text == null && waiting) SkeletonLine(width: SkeletonLine.shortWidth, style: style),
    ],
  );
}
