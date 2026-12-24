// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's calendar at the desk: a week as seven columns, a month as its weeks, and the agenda as its
// days, each date a chip in its business's colour. A day's header picks the day; a chip picks the date.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/week_start.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/personal_day.dart';
import '../../domain/me_calendar.dart';
import '../../providers/me_calendar_providers.dart';
import '../kit/me_tokens.dart';
import '../me_calendar_style.dart';

/// A date drawn as a chip; [compact] in a month's cell.
typedef MeCalendarChipOf = Widget Function(MeCalendarItem item, {bool compact});

/// The dates a month's cell shows before it says how many more there are.
const _cellDates = 3;

/// One date: its time and what it is, tinted by its business's colour (stronger when picked).
class MeCalendarChip extends ConsumerWidget {
  const MeCalendarChip({
    super.key,
    required this.item,
    required this.color,
    required this.picked,
    required this.onTap,
    this.compact = false,
  });

  final MeCalendarItem item;
  final Color color;
  final bool picked;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = personalFormatOf(context);
    final l10n = context.l10n;
    final site = meCalendarSiteTimeText(l10n, format, item, ref.watch(meCalendarZonesProvider));
    // #5224 -- two dates at one hour are told apart by their business; one on another clock says its time there
    final line = [
      meCalendarTimeOf(l10n, format, item),
      meCalendarTitleOf(l10n, item),
      if (item.role != null) '· ${meCalendarItemKind(l10n, item)}',
      if (item.business.isNotEmpty) '· ${item.business}',
      if (site != null) '($site)',
    ].join(' ');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Material(
        color: color.withValues(
          alpha: picked ? meCalendarTint * 2 : meCalendarTint,
        ),
        borderRadius: AppRadius.smAll,
        child: InkWell(
          key: ValueKey('me-calendar-desk-item-${item.key}'),
          borderRadius: AppRadius.smAll,
          // in a month's cell the date is a line of the day: the cell opens the day, and the day lists it
          onTap: compact ? null : onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: compact ? 0 : kMinInteractiveDimension,
            ),
            child: Padding(
              padding: AppSpacing.xsH,
              child: Row(
                children: [
                  Icon(
                    meDateIcon(item.kind),
                    size: 14,
                    color: color,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      line,
                      // #5224 -- read out whole: day, hours, what, where, and its own clock's time
                      semanticsLabel: meCalendarSpokenLabel(l10n, format, item, site),
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A day's header: its weekday and its number, today and the day picked marked.
class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.date,
    required this.today,
    required this.picked,
    required this.onTap,
  });

  final DateTime date;
  final bool today;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final format = personalFormatOf(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return InkWell(
      key: ValueKey(
        'me-calendar-desk-day-${date.year}-${date.month}-${date.day}',
      ),
      onTap: onTap,
      child: Container(
        color: picked ? scheme.secondaryContainer : null,
        padding: AppSpacing.smAll,
        child: Column(
          children: [
            Text(
              format.dates(DateShape.weekday).format(date),
              style: text.labelMedium,
            ),
            Text(
              format.dates(DateShape.day).format(date),
              style: text.titleMedium?.copyWith(
                color: today ? scheme.primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A week as seven columns: each day's header, then its dates.
class MeCalendarWeekColumns extends StatelessWidget {
  const MeCalendarWeekColumns({
    super.key,
    required this.weekStart,
    required this.today,
    required this.day,
    required this.byDay,
    required this.chip,
    required this.onDay,
    this.onDraw,
    this.onMove,
  });

  /// #4921 -- a new meeting on the day tapped (its empty end); null where meetings are hidden.
  final ValueChanged<DateTime>? onDraw;

  /// #4921 -- one of the person's meetings dropped on another day.
  final void Function(MeCalendarItem item, DateTime day)? onMove;

  final DateTime weekStart;
  final DateTime today;
  final DateTime day;
  final Map<DateTime, List<MeCalendarItem>> byDay;
  final MeCalendarChipOf chip;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).dividerColor;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var n = 0; n < DateTime.daysPerWeek; n++)
          if (DateTime(weekStart.year, weekStart.month, weekStart.day + n)
              case final date)
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: line)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DayHeader(
                      date: date,
                      today: date == today,
                      picked: date == day,
                      // recorder-key-exempt: the header keys its own InkWell (me-calendar-desk-day-…)
                      onTap: () => onDay(date),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: DragTarget<MeCalendarItem>(
                        key: ValueKey('me-calendar-drop-${isoDay(date)}'),
                        onWillAcceptWithDetails: (d) => onMove != null && personalDateOf(d.data.at) != date,
                        onAcceptWithDetails: (d) => onMove?.call(d.data, date),
                        builder: (context, over, _) => ColoredBox(
                          color: over.isEmpty ? meClear(MeTokens.of(context).accentTint) : MeTokens.of(context).accentTint,
                          child: ListView(
                            padding: AppSpacing.xsAll,
                            children: [
                              for (final i in byDay[date] ?? const <MeCalendarItem>[]) chip(i),
                              if (onDraw case final draw?) _DrawHere(date: date, onDraw: draw),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// A month as its weeks: each day's number and its first dates, then how many more.
class MeCalendarMonthCells extends StatelessWidget {
  const MeCalendarMonthCells({
    super.key,
    required this.month,
    required this.today,
    required this.day,
    required this.byDay,
    required this.chip,
    required this.onDay,
  });

  final DateTime month;
  final DateTime today;
  final DateTime day;
  final Map<DateTime, List<MeCalendarItem>> byDay;
  final MeCalendarChipOf chip;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final format = personalFormatOf(context);
    final first = startOfWeek(month, weekStartOf(format));
    final end = DateTime(month.year, month.month + 1);
    var weeks = 0;
    while (DateTime(
      first.year,
      first.month,
      first.day + weeks * DateTime.daysPerWeek,
    ).isBefore(end)) {
      weeks++;
    }
    DateTime at(int w, int d) => DateTime(
      first.year,
      first.month,
      first.day + w * DateTime.daysPerWeek + d,
    );
    return Column(
      children: [
        Row(
          children: [
            for (var d = 0; d < DateTime.daysPerWeek; d++)
              Expanded(
                child: Padding(
                  padding: AppSpacing.xsAll,
                  child: Text(
                    format.dates(DateShape.weekday).format(at(0, d)),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ),
          ],
        ),
        for (var w = 0; w < weeks; w++)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var d = 0; d < DateTime.daysPerWeek; d++)
                  Expanded(child: _cell(context, at(w, d))),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, DateTime date) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final dates = byDay[date] ?? const <MeCalendarItem>[];
    final inMonth = date.month == month.month;
    return InkWell(
      key: ValueKey(
        'me-calendar-desk-day-${date.year}-${date.month}-${date.day}',
      ),
      onTap: () => onDay(date),
      child: Container(
        decoration: BoxDecoration(
          color: date == day ? scheme.secondaryContainer : null,
          border: Border.all(color: Theme.of(context).dividerColor, width: 0.5),
        ),
        padding: AppSpacing.xsAll,
        // a cell shows what fits: the rest is behind the day
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                personalFormatOf(context).dates(DateShape.day).format(date),
                style: text.labelLarge?.copyWith(
                  color: date == today
                      ? scheme.primary
                      : (inMonth ? null : scheme.outline),
                ),
              ),
              for (final i in dates.take(_cellDates)) chip(i, compact: true),
              if (dates.length > _cellDates)
                Text(
                  context.l10n.meCalendarMore(dates.length - _cellDates),
                  style: text.labelSmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The agenda: each day that has dates, then its dates.
class MeCalendarAgendaDays extends StatelessWidget {
  const MeCalendarAgendaDays({
    super.key,
    required this.byDay,
    required this.chip,
    required this.onDay,
  });

  final Map<DateTime, List<MeCalendarItem>> byDay;
  final MeCalendarChipOf chip;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final format = personalFormatOf(context);
    final days = byDay.keys.toList()..sort();
    return ListView(
      padding: AppSpacing.mdAll,
      children: [
        for (final date in days) ...[
          InkWell(
            key: ValueKey(
              'me-calendar-desk-agenda-day-${date.year}-${date.month}-${date.day}',
            ),
            onTap: () => onDay(date),
            child: Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.md,
                bottom: AppSpacing.xs,
              ),
              child: Text(
                format.dates(DateShape.weekdayMonthDay).format(date),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ),
          for (final i in byDay[date]!) chip(i),
        ],
      ],
    );
  }
}

/// #4921 -- the empty end of a day: a new meeting that day.
class _DrawHere extends StatelessWidget {
  const _DrawHere({required this.date, required this.onDraw});

  final DateTime date;
  final ValueChanged<DateTime> onDraw;

  @override
  Widget build(BuildContext context) {
    final key = ValueKey('me-calendar-draw-${isoDay(date)}');
    final t = MeTokens.of(context);
    final day = personalFormatOf(context).dates(DateShape.weekdayMonthDay).format(date);
    return Semantics(
      button: true,
      label: context.l10n.meCalendarNewOn(day),
      excludeSemantics: true,
      child: InkWell(
        key: key,
        borderRadius: MeRadius.controlAll,
        onTap: () => onDraw(date),
        child: SizedBox(
          height: MeLayout.minTarget,
          child: Icon(Icons.add, color: t.secondaryText),
        ),
      ),
    );
  }
}
