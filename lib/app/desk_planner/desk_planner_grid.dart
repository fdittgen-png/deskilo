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
import '../../core/theme/app_typography.dart';
import '../../core/time/day_axis.dart';
import '../../features/sessions/domain/room_booked_span.dart';
import '../../features/sessions/domain/session_plan.dart';

/// The key of a session's block.
Key _sessionKey(String id) => ValueKey('planner-session-$id');

/// The key of a day's header.
Key _dayKey(DateTime day) => ValueKey('planner-day-${day.year}-${day.month}-${day.day}');

/// What the page does with a click, a tap and a drop; the instants are where on the day's axis they fell.
class PlannerActions {
  const PlannerActions({required this.onFreeTap, required this.onSessionTap, required this.onDrop});

  final void Function(DateTime day, PlanColumn column, DateTime at) onFreeTap;
  final void Function(PlannedSession session) onSessionTap;
  final void Function(PlannedSession session, DateTime day, PlanColumn column, DateTime at) onDrop;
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
    this.focusDay,
    this.onDay,
    this.actions,
    this.roomBooked = const [],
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

  /// null: the week is read only.
  final PlannerActions? actions;

  /// #4690 1b -- when the placed rooms' places are booked on the floor plan: shown in the rooms' columns only.
  final List<RoomBookedSpan> roomBooked;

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
                _Headers(focusDay: focusDay, onDay: onDay, days: days, axes: axes, columns: columns, dayWidth: dayWidth, column: column),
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
    required this.dayWidth,
    required this.column,
  });

  final DateTime? focusDay;
  final ValueChanged<DateTime>? onDay;
  final List<DateTime> days;
  final List<DayAxis> axes;
  final List<PlanColumn> columns;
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
    this.booked = const [],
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
  final List<RoomBookedSpan> booked;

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
    return DragTarget<PlannedSession>(
      onAcceptWithDetails: (details) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return;
        if (_at(box.globalToLocal(details.offset)) case (final c, final at)) {
          actions.onDrop(details.data, day, c, at);
        }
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
          for (final s in sessions)
            if (columns.indexWhere((c) => c.id == planColumnIdOf(source, s)) case final at when at >= 0)
              Positioned(
                top: axis.offsetOf(s.startsAt) * _Metrics.pixelsPerMinute,
                left: at * column + AppSpacing.xs / 2,
                width: column - AppSpacing.xs,
                height: ((axis.offsetOf(s.endsAt) - axis.offsetOf(s.startsAt)) * _Metrics.pixelsPerMinute)
                    .clamp(AppSpacing.lg, height),
                child: _Movable(
                  session: s,
                  actions: actions,
                  size: Size(column - AppSpacing.xs, ((axis.offsetOf(s.endsAt) - axis.offsetOf(s.startsAt)) * _Metrics.pixelsPerMinute)
                      .clamp(AppSpacing.lg, height)),
                  child: _Block(session: s, other: otherName(s), format: format),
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

class _Block extends StatelessWidget {
  const _Block({required this.session, required this.other, required this.format});

  final PlannedSession session;
  final String other;
  final AppFormat format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final off = session.state.isOff;
    final hours = '${format.time(session.startsAt)} – ${format.time(session.endsAt)}';
    final style = theme.textTheme.labelSmall?.copyWith(
      color: off ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.onPrimaryContainer,
      decoration: off ? TextDecoration.lineThrough : null,
    );
    final label = [
      session.serviceName,
      hours,
      if (other.isNotEmpty) other,
      if (off) l10n.sessionPlannerCancelled,
    ].join(', ');
    return Semantics(
      key: _sessionKey(session.id),
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: off ? theme.colorScheme.surfaceContainerHighest : theme.colorScheme.primaryContainer,
            borderRadius: AppRadius.mdAll,
            border: BorderDirectional(
              start: BorderSide(
                color: off ? theme.colorScheme.outline : theme.colorScheme.primary,
                width: AppSpacing.xs,
              ),
            ),
          ),
          child: ClipRect(
            child: OverflowBox(
              alignment: AlignmentDirectional.topStart,
              maxHeight: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(session.serviceName, maxLines: 1, overflow: TextOverflow.ellipsis, style: style?.emphasised),
                  Text(hours, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                  if (other.isNotEmpty) Text(other, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A session that can be opened (a tap, or Enter once reached with Tab) and dragged: only one the timetable made, still
/// running; any other is shown as it is.
class _Movable extends StatelessWidget {
  const _Movable({required this.session, required this.actions, required this.size, required this.child});

  final PlannedSession session;
  final PlannerActions? actions;
  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final actions = this.actions;
    if (actions == null || session.entryId == null || session.state.isOff) return child;
    final open = InkWell(onTap: () => actions.onSessionTap(session), child: child);
    return Draggable<PlannedSession>(
      data: session,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox.fromSize(size: size, child: Opacity(opacity: 0.8, child: child)),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: child),
      child: open,
    );
  }
}
