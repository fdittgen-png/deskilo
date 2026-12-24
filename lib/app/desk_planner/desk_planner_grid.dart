// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's week: the days across, within each day a column per room or practitioner, the hours
// down. A position down a day is elapsed time on that day's axis (DayAxis), so the day the clocks change keeps its
// missing or repeated hour, marked on its own lines. With [PlannerActions] the week is edited: a click on a free time,
// a session tapped (or reached with Tab and opened with Enter), a session dragged to another day, hour or column -- each
// handed to the page, which makes the one change the draft takes.
import 'package:flutter/material.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/day_axis.dart';
import '../../core/ui/kit/skeleton.dart';
import '../../features/sessions/domain/room_booked_span.dart';
import '../../features/sessions/domain/session_plan.dart';
import 'desk_planner_block.dart';
import 'planner_room_holds.dart';

/// The key of a day's header.
Key _dayKey(DateTime day) => ValueKey('planner-day-${day.year}-${day.month}-${day.day}');

/// What the page does with a click, a tap and a drop; the instants are where on the day's axis they fell. The planner
/// edits the timetable with all three; the appointments at the desk only open: without [onDrop] nothing is dragged, and
/// every session still running opens, not only one the timetable made.
class PlannerActions {
  const PlannerActions({required this.onFreeTap, required this.onSessionTap, this.onDrop});

  final void Function(DateTime day, PlanColumn column, DateTime at) onFreeTap;
  final void Function(PlannedSession session) onSessionTap;
  final void Function(PlannedSession session, DateTime day, PlanColumn column, DateTime at)? onDrop;
}

/// The grid's measures: fits of content, never postures of the window.
abstract final class _Metrics {
  // content-fit: the hour labels of the ruler
  static const double ruler = 56;
  // content-fit: a day's name, then a room's or a practitioner's name
  static const double dayHeader = 32;
  static const double columnHeader = 28;
  // content-fit: a block holds a class's name and its hours
  static const double minColumn = 96;
  // content-fit: an hour holds a block of 45 minutes with two lines
  static const double pixelsPerMinute = 1;
  // content-fit: a click or a drop lands on the quarter hour
  static const int snapMinutes = 15;
}

class DeskPlannerGrid extends StatelessWidget {
  /// #4837 -- whether [days] of [columns] each fit [width] at a readable column width.
  static bool fits(double width, int days, int columns) => _Metrics.ruler + days * (columns < 1 ? 1 : columns) * _Metrics.minColumn <= width;

  const DeskPlannerGrid({
    required this.days,
    required this.axes,
    required this.columns,
    required this.source,
    required this.sessions,
    required this.dayOf,
    required this.otherName,
    this.leadersOf,
    this.focusDay,
    this.onDay,
    this.actions,
    this.roomBooked = const [],
    this.held,
    this.waiting = false,
    super.key,
  });

  final DateTime? focusDay;
  final ValueChanged<DateTime>? onDay;

  /// The visible days, first column first (date-only), and the axis of each.
  final List<DateTime> days;
  final List<DayAxis> axes;
  final List<PlanColumn> columns;
  final PlanColumnSource source;
  final List<PlannedSession> sessions;

  /// The business day of an instant.
  final DateTime Function(DateTime instant) dayOf;

  /// The name a block shows under its class: the practitioner by room, the room by practitioner.
  final String Function(PlannedSession session) otherName;

  /// The names of everybody who leads a session, the lead first; null where a session has one person only.
  final List<String> Function(PlannedSession session)? leadersOf;

  /// null: the week is read only.
  final PlannerActions? actions;

  /// Whether the classes are still being read: quiet shapes stand where they will be. With no [columns] yet each day is
  /// one column whose name is still to come.
  final bool waiting;

  /// #4690 1b -- when the placed rooms' places are booked on the floor plan: shown in the rooms' columns only.
  final List<RoomBookedSpan> roomBooked;

  /// The rooms held for a practitioner or blocked, drawn under the classes; null where they are not shown.
  final PlannerHolds? held;

  /// The blocks of the rooms held on [day], drawn along [axis] in columns [column] wide.
  List<Widget> _heldOn(DateTime day, DayAxis axis, double column, double height) => switch (held) {
    final h? => plannerHoldBlocks(h, (
      day: day,
      axis: axis,
      columns: columns,
      source: source,
      column: column,
      height: height,
      pixelsPerMinute: _Metrics.pixelsPerMinute,
      dayOf: dayOf,
    )).toList(),
    null => const [],
  };

  @override
  Widget build(BuildContext context) {
    final height = axes.fold(0, (h, a) => a.minutes > h ? a.minutes : h) * _Metrics.pixelsPerMinute;
    return LayoutBuilder(
      builder: (context, box) {
        final cells = days.length * (columns.isEmpty ? 1 : columns.length);
        final fit = (box.maxWidth - _Metrics.ruler) / cells;
        final column = fit > _Metrics.minColumn ? fit : _Metrics.minColumn;
        final dayWidth = column * (columns.isEmpty ? 1 : columns.length);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: _Metrics.ruler + dayWidth * days.length,
            child: Column(
              children: [
                _Headers(focusDay: focusDay, onDay: onDay, days: days, axes: axes, columns: columns, waiting: waiting, dayWidth: dayWidth, column: column),
                Expanded(
                  child: SingleChildScrollView(
                    child: SizedBox(
                      height: height,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Ruler(axis: axes.first, height: height),
                          for (final (i, day) in days.indexed)
                            _Day(
                              day: day,
                              actions: actions,
                              axis: axes[i],
                              columns: columns,
                              source: source,
                              sessions: [for (final s in sessions) if (dayOf(s.startsAt) == day) s],
                              booked: [
                                if (source == PlanColumnSource.rooms)
                                  for (final b in roomBooked) if (dayOf(b.startsAt) == day) b,
                              ],
                              column: column,
                              height: height,
                              otherName: otherName,
                              leadersOf: leadersOf,
                              held: _heldOn(day, axes[i], column, height),
                              waiting: waiting,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Headers extends StatelessWidget {
  const _Headers({
    required this.focusDay,
    required this.onDay,
    required this.days,
    required this.axes,
    required this.columns,
    required this.waiting,
    required this.dayWidth,
    required this.column,
  });

  final DateTime? focusDay;
  final ValueChanged<DateTime>? onDay;
  final List<DateTime> days;
  final List<DayAxis> axes;
  final List<PlanColumn> columns;
  final bool waiting;
  final double dayWidth;
  final double column;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    final l10n = context.l10n;
    return Row(
      children: [
        const SizedBox(width: _Metrics.ruler),
        for (final (i, day) in days.indexed)
          SizedBox(
            width: dayWidth,
            child: Column(
              children: [
                SizedBox(
                  key: _dayKey(day),
                  height: _Metrics.dayHeader,
                  child: Material(
                    color: day == focusDay ? theme.colorScheme.primaryContainer : theme.colorScheme.surfaceContainerLow,
                    borderRadius: AppRadius.mdAll,
                    child: InkWell(
                      onTap: onDay == null ? null : () => onDay!(day),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              format.dates(DateShape.weekdayMonthDay).format(day),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (axes[i].hasClockChange)
                            Padding(
                              padding: const EdgeInsets.only(left: AppSpacing.xs),
                              child: Tooltip(
                                message: l10n.sessionTimetableClockChange,
                                child: Icon(Icons.schedule, size: 16, color: theme.colorScheme.error),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: _Metrics.columnHeader,
                  child: Row(
                    children: [
                      if (columns.isEmpty && waiting)
                        Expanded(
                          child: Center(child: SkeletonLine(width: SkeletonLine.shortWidth, style: theme.textTheme.labelMedium)),
                        ),
                      for (final c in columns)
                        SizedBox(
                          width: column,
                          child: Text(
                            c.online ? l10n.sessionPlannerOnline : c.name,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The hours of the week's first day down the side; a day whose clock changes marks its own lines.
class _Ruler extends StatelessWidget {
  const _Ruler({required this.axis, required this.height});

  final DayAxis axis;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    return SizedBox(
      width: _Metrics.ruler,
      height: height,
      child: Stack(
        children: [
          for (final t in axis.ticks)
            Positioned(
              top: axis.offsetOf(t.instant) * _Metrics.pixelsPerMinute,
              left: AppSpacing.xs,
              child: Text(
                format.time(t.instant),
                style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.actions,
    required this.axis,
    required this.columns,
    required this.source,
    required this.sessions,
    required this.column,
    required this.height,
    required this.otherName,
    this.leadersOf,
    this.booked = const [],
    this.held = const [],
    this.waiting = false,
  });

  final DateTime day;
  final PlannerActions? actions;
  final DayAxis axis;
  final List<PlanColumn> columns;
  final PlanColumnSource source;
  final List<PlannedSession> sessions;
  final double column;
  final double height;
  final String Function(PlannedSession session) otherName;
  final List<String> Function(PlannedSession session)? leadersOf;
  final List<RoomBookedSpan> booked;

  /// The blocks of the rooms held that day.
  final List<Widget> held;

  /// Whether the day's classes are still being read.
  final bool waiting;

  /// The column and the instant a point of this day falls on, on the quarter hour.
  (PlanColumn, DateTime)? _at(Offset local) {
    if (columns.isEmpty) return null;
    final at = (local.dx / column).floor().clamp(0, columns.length - 1);
    final elapsed = (local.dy / _Metrics.pixelsPerMinute).clamp(0, axis.minutes - _Metrics.snapMinutes).toDouble();
    final snapped = (elapsed / _Metrics.snapMinutes).round() * _Metrics.snapMinutes;
    return (columns[at], axis.instantAt(snapped));
  }

  @override
  Widget build(BuildContext context) {
    final actions = this.actions;
    final grid = _grid(context);
    if (actions == null) return grid;
    final onDrop = actions.onDrop;
    return DragTarget<PlannedSession>(
      onAcceptWithDetails: (details) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || onDrop == null) return;
        if (_at(box.globalToLocal(details.offset)) case (final c, final at)) onDrop(details.data, day, c, at);
      },
      builder: (context, candidates, _) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          if (_at(details.localPosition) case (final c, final at)) actions.onFreeTap(day, c, at);
        },
        child: grid,
      ),
    );
  }

  Widget _grid(BuildContext context) {
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    final l10n = context.l10n;
    final line = theme.colorScheme.outlineVariant;
    return Container(
      width: column * (columns.isEmpty ? 1 : columns.length),
      height: height,
      decoration: BoxDecoration(border: Border(left: BorderSide(color: line))),
      child: Stack(
        children: [
          for (var i = 1; i < columns.length; i++)
            Positioned(left: column * i, top: 0, bottom: 0, width: 1, child: ColoredBox(color: line)),
          for (final t in axis.ticks)
            Positioned(
              top: axis.offsetOf(t.instant) * _Metrics.pixelsPerMinute,
              left: 0,
              right: 0,
              child: Container(
                height: 1,
                color: t.afterGap || t.repeated ? theme.colorScheme.error : line,
                // the day the clocks change says it on the line: the hour repeated, the hour missing
                child: t.repeated
                    ? Semantics(label: l10n.calendarDeskRepeatedHour(format.time(t.instant)))
                    : null,
              ),
            ),
          ..._bookedBlocks(theme, format, l10n.sessionPlannerRoomBooked),
          ...held,
          if (waiting) ...plannerWaitingBlocks(day, columns: columns.isEmpty ? 1 : columns.length, column: column, height: height),
          for (final s in sessions)
            if (columns.indexWhere((c) => c.id == planColumnIdOf(source, s)) case final at when at >= 0)
              Positioned(
                top: axis.offsetOf(s.startsAt) * _Metrics.pixelsPerMinute,
                left: at * column + AppSpacing.xs / 2,
                width: column - AppSpacing.xs,
                height: ((axis.offsetOf(s.endsAt) - axis.offsetOf(s.startsAt)) * _Metrics.pixelsPerMinute)
                    .clamp(AppSpacing.lg, height),
                child: PlannerMovable(
                  session: s,
                  onOpen: actions?.onSessionTap,
                  dropped: actions?.onDrop != null,
                  size: Size(column - AppSpacing.xs, ((axis.offsetOf(s.endsAt) - axis.offsetOf(s.startsAt)) * _Metrics.pixelsPerMinute)
                      .clamp(AppSpacing.lg, height)),
                  child: PlannerBlock(
                    session: s,
                    other: otherName(s),
                    leaders: leadersOf?.call(s) ?? const [],
                    format: format,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// #4690 1b -- the spans in which a room's place is booked on the floor plan, under the classes: times only, never who
/// booked; not a target, so a tap there plans a class as anywhere else (the server refuses the overlap).
extension on _Day {
  Iterable<Widget> _bookedBlocks(ThemeData theme, AppFormat format, String label) sync* {
    for (final b in booked) {
      final at = columns.indexWhere((c) => c.id == b.roomId);
      if (at < 0) continue;
      final hours = '${format.time(b.startsAt)} – ${format.time(b.endsAt)}';
      yield Positioned(
        key: ValueKey('room-booked-${b.roomId}-${b.startsAt.toIso8601String()}'),
        top: axis.offsetOf(b.startsAt) * _Metrics.pixelsPerMinute,
        left: at * column + AppSpacing.xs / 2,
        width: column - AppSpacing.xs,
        height: ((axis.offsetOf(b.endsAt) - axis.offsetOf(b.startsAt)) * _Metrics.pixelsPerMinute)
            .clamp(AppSpacing.lg, height),
        child: IgnorePointer(
          child: Semantics(
            label: '$label, $hours',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                border: Border.all(color: theme.colorScheme.outline),
                borderRadius: AppRadius.smAll,
              ),
              child: ClipRect(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall),
              ),
            ),
          ),
        ),
      );
    }
  }
}
