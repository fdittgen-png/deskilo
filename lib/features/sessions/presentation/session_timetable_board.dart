// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4709 -- the timetable at the desk: the week as a board, a column per day in the reader's week order. Each class is a
// card -- its time span, the class, who gives it and where, its places -- that opens its sheet; each day ends with Add,
// which opens the sheet on that day after its last class. From [_fullWidth] the seven days share the room;
// below it the board scrolls sideways with columns of [_columnWidth]. The retired classes follow the board.
//
// #4803 -- Add on an empty day starts the class when the business's working day starts (its working hours), not at a
// fixed hour. #4951 -- each card's Retire (or Bring back) names its class to a screen reader: the class, its day and
// time, its teacher and room; the corner keeps its icon and short tooltip.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_timetable.dart';
import 'session_timetable_editor.dart';
import 'session_timetable_fields.dart' show timetableDayStart;

/// The room from which the seven days share the width rather than scroll.
const double _fullWidth = 960;

/// A day's column where the board scrolls sideways.
const double _columnWidth = 168;

/// The names the board shows: the classes, the teachers and the rooms, by id.
typedef TimetableNames = ({Map<String, String> services, Map<String, String> practitioners, Map<String, String> rooms});

class SessionTimetableBoard extends ConsumerWidget {
  const SessionTimetableBoard({
    super.key,
    required this.workspaceId,
    required this.entries,
    required this.names,
  });

  final String workspaceId;
  final List<TimetableEntry> entries;
  final TimetableNames names;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = appFormatOf(context);
    final first = weekStartOf(format);
    final headers = weekdayHeaders(format);
    final active = [for (final e in entries) if (!e.retired) e]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    final retired = [for (final e in entries) if (e.retired) e];
    final days = [
      for (var i = 0; i < 7; i++)
        (weekday: (first - 1 + i) % 7 + 1, name: headers[i].full),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // content-fit: seven day columns stay readable side by side from this room; below it they scroll
            final full = constraints.maxWidth >= _fullWidth;
            final columns = [
              for (final (i, day) in days.indexed) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                _sized(
                  full,
                  _DayColumn(
                    workspaceId: workspaceId,
                    weekday: day.weekday,
                    name: day.name,
                    entries: [for (final e in active) if (e.weekday == day.weekday) e],
                    names: names,
                  ),
                ),
              ],
            ];
            final row = Row(crossAxisAlignment: CrossAxisAlignment.start, children: columns);
            return full
                ? row
                : Scrollbar(
                    child: SingleChildScrollView(
                      key: const ValueKey('session-timetable-board-scroll'),
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: row,
                    ),
                  );
          },
        ),
        if (retired.isNotEmpty) ...[
          const FormGap.large(),
          Text(context.l10n.sessionRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final e in retired)
                SizedBox(
                  width: _columnWidth * 1.5,
                  child: TimetableClassCard(workspaceId: workspaceId, entry: e, names: names, showDay: true),
                ),
            ],
          ),
        ],
      ],
    );
  }

  static Widget _sized(bool full, Widget column) =>
      full ? Expanded(child: column) : SizedBox(width: _columnWidth, child: column);
}

class _DayColumn extends ConsumerWidget {
  const _DayColumn({
    required this.workspaceId,
    required this.weekday,
    required this.name,
    required this.entries,
    required this.names,
  });

  final String workspaceId;
  final int weekday;
  final String name;
  final List<TimetableEntry> entries;
  final TimetableNames names;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // a new class of the day starts when its last one ends, on an empty day when the working day starts (read on the tap)
    int next() => entries.isEmpty
        ? timetableDayStart(ref)
        : entries.map((e) => e.startMinute + e.durationMinutes).reduce((a, b) => a > b ? a : b);
    return DecoratedBox(
      key: ValueKey('session-timetable-column-$weekday'),
      decoration: BoxDecoration(
        color: entries.isEmpty ? theme.colorScheme.surface : theme.colorScheme.surfaceContainerLow,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: AppSpacing.xs),
              child: Text(name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Text(
                l10n.sessionTimetableDayCount(entries.length),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            const FormGap.small(),
            for (final e in entries) ...[
              TimetableClassCard(workspaceId: workspaceId, entry: e, names: names),
              const SizedBox(height: AppSpacing.sm),
            ],
            TextButton.icon(
              key: ValueKey('session-timetable-add-day-$weekday'),
              onPressed: () => TimetableEditor.open(
                context,
                ref,
                workspaceId,
                null,
                at: (weekday: weekday, startMinute: next() % (24 * 60)),
              ),
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionTimetableAddShort, semanticsLabel: l10n.sessionTimetableAddOn(name)),
            ),
          ],
        ),
      ),
    );
  }
}

/// One class of the timetable as a card: its time span, the class, who gives it and where, its places. A tap opens its
/// sheet; its corner retires it or brings it back.
class TimetableClassCard extends ConsumerWidget {
  const TimetableClassCard({
    super.key,
    required this.workspaceId,
    required this.entry,
    required this.names,
    this.showDay = false,
  });

  final String workspaceId;
  final TimetableEntry entry;
  final TimetableNames names;

  /// Whether the card names its day (a retired class, out of its column).
  final bool showDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    String clock(int minute) => format.wallTime(DateTime(2000, 1, 1, 0, minute));
    final e = entry;
    final span = '${clock(e.startMinute)} – ${clock(e.startMinute + e.durationMinutes)}';
    final weekday = weekdayHeaders(appFormatOf(context))[(e.weekday - weekStartOf(appFormatOf(context)) + 7) % 7].full;
    final day = showDay ? '$weekday · ' : '';
    final who = [names.practitioners[e.practitionerId] ?? '', ?names.rooms[e.roomId]].join(' · ');
    final act = e.retired ? l10n.sessionRestore : l10n.sessionRetire;
    final spoken = [names.services[e.serviceId] ?? '', weekday, span, ?names.practitioners[e.practitionerId], ?names.rooms[e.roomId]]
        .where((part) => part.isNotEmpty)
        .join(', ');
    return Card(
      key: ValueKey('session-timetable-entry-${e.id}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: e.retired ? theme.colorScheme.surfaceContainerHighest : theme.colorScheme.surface,
      child: InkWell(
        key: ValueKey('session-timetable-open-${e.id}'),
        onTap: () => TimetableEditor.open(context, ref, workspaceId, e),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(start: BorderSide(color: e.retired ? theme.colorScheme.outline : theme.colorScheme.primary, width: AppSpacing.xs)),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(AppSpacing.sm, AppSpacing.sm, 0, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: Text(
                    '$day$span',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: e.retired ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.primary,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: Text(names.services[e.serviceId] ?? '', style: theme.textTheme.titleSmall),
                ),
                if (who.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                    child: Text(
                      who,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(child: Text(l10n.sessionTimetablePlaces(e.capacity), style: theme.textTheme.bodySmall)),
                    // the short word shown on hover; the class it acts on said to a screen reader
                    Tooltip(
                      message: act,
                      excludeFromSemantics: true,
                      child: IconButton(
                        key: ValueKey('session-timetable-retire-${e.id}'),
                        icon: Icon(
                          e.retired ? Icons.unarchive_outlined : Icons.archive_outlined,
                          size: 20,
                          semanticLabel: l10n.sessionActOn(act, spoken),
                        ),
                        onPressed: () =>
                            TimetableEditor.setRetired(context, ref, workspaceId, e, retired: !e.retired),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
