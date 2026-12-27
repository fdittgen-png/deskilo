// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'frame.dart';
import 'item_tile.dart';
import 'look.dart';
import 'plan_painter.dart';
import 'rows.dart';
import 'stage.dart';
import 'surface.dart';
import 'words.dart';

/// A plan drawn: the tasks with their days at the side, months and days on top, and the bars on the board every other view
/// uses, so they are taken, carried and undone like any item. At its own size the whole project is in sight.
class PlanBars<T> extends StatelessWidget {
  const PlanBars({required this.board, required this.sight, super.key});

  final Board<T> board;
  final PlanSight sight;

  /// The narrowest and the widest a day is drawn before zooming.
  static const double _least = 6, _most = 40;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _build);

  Widget _build(BuildContext context, BoxConstraints room) {
    final look = BoardLook.of(context), zone = BoardScope.zoneOf(context);
    final words = BoardScope.wordsOf(context), range = sight.range;
    final side = math.min(BoardLook.grown(context, look.titleExtent * 1.25), room.maxWidth * 0.4);
    final extent = ((room.maxWidth - side) / range.length).clamp(_least, _most) * board.controller.zoom;
    final bar = ItemTile.lineExtent(context);
    final days = {for (final item in board.items) item.id: daysOf(item.start, item.end, zone)};
    final rows = rowsOf([
      for (final row in board.resources)
        BoardResource(
          id: row.id,
          title: row.title,
          group: row.group,
          detail: switch (days[row.id]) {
            null => '',
            final days => words.range(days),
          },
        ),
    ]);
    final tops = [0.0];
    for (final row in rows) {
      tops.add(tops.last + (row.resource == null ? bar + 8 : math.max(48, BoardLook.grown(context, 36) + 8)));
    }
    final rowOf = {for (final (i, row) in rows.indexed) row.resource?.id: i};
    double x(Day day) => day.since(range.first) * extent;
    Rect rectOf(int row, DayRange days, {required bool milestone}) {
      final middle = (tops[row] + tops[row + 1]) / 2, end = x(days.last + 1);
      return milestone
          ? Rect.fromCenter(center: Offset(end, middle), width: bar, height: bar)
          : Rect.fromLTRB(x(days.first), middle - bar / 2, math.max(end, x(days.first) + 8), middle + bar / 2);
    }

    final surface = BoardSurface(
      lefts: [for (var i = 0; i <= range.length; i++) i * extent],
      tops: tops,
      cells: CrossedCells(days: range.days, resourceIds: [for (final row in rows) row.resource?.id]),
    );
    final rects = {
      for (final item in board.items)
        item.id: rectOf(rowOf[item.id]!, days[item.id]!, milestone: sight.isMilestone(item.id)),
    };
    final now = zone.wallOf(BoardScope.nowOf(context));
    return BoardFrame(
      size: surface.size,
      sideWidth: side,
      start: Offset(range.contains(now.day) ? math.max(0, x(now.day) - (room.maxWidth - side) / 4) : 0, 0),
      across: (zero: x(const Day(0)), step: extent),
      headHeight: _PlanHead.heightOf(context),
      head: _PlanHead(sight: sight, extent: extent),
      side: (context, window) => RowNames(
        rows: rows,
        tops: tops,
        window: window,
        onTap: board.onOpen == null
            ? null
            : (row) => board.onOpen!(board.items.firstWhere((item) => item.id == row.id)),
      ),
      body: (context, window) => BoardStage<T>(
        board: board,
        surface: surface,
        pieces: [for (final item in board.items) (item: item, rect: rects[item.id]!, startsHere: true, endsHere: true)],
        window: window,
        offersFree: false,
        rectsOf: (placement) => [
          if (rowOf[placement.resourceId] case final row?)
            rectOf(
              row,
              daysOf(placement.start, placement.end, zone),
              milestone: sight.isMilestone(board.session?.inHand?.item?.id ?? ''),
            ),
        ],
        ground: CustomPaint(
          painter: PlanPainter(
            sight: sight,
            rects: rects,
            tops: tops,
            now: now,
            firstWeekday: board.controller.firstWeekday,
            scheme: Theme.of(context).colorScheme,
            direction: Directionality.of(context),
          ),
        ),
        tile: _tile,
      ),
    );
  }

  Widget _tile(BuildContext context, Piece<T> piece, {required bool faint}) {
    final scheme = Theme.of(context).colorScheme, item = piece.item, task = sight.plan.tasks[item.id]!;
    final tone = BoardLook.of(context).tone(scheme, item.tone);
    if (sight.isMilestone(item.id)) {
      final color = task.critical ? scheme.error : tone;
      return CustomPaint(painter: Diamond(color: faint ? color.withValues(alpha: 0.4) : color));
    }
    return ItemTile(
      title: item.detail,
      color: tone,
      size: piece.rect.size,
      status: item.status,
      along: Axis.horizontal,
      faint: faint,
      sign: task.done ? Icons.check_rounded : null,
      outline: task.critical ? scheme.error : null,
    );
  }
}

/// The months, and under them as many days as have room.
class _PlanHead extends StatelessWidget {
  const _PlanHead({required this.sight, required this.extent});

  final PlanSight sight;
  final double extent;

  static double heightOf(BuildContext context) => BoardLook.grown(context, 40) + 8;

  @override
  Widget build(BuildContext context) {
    final words = BoardScope.wordsOf(context), theme = Theme.of(context), scheme = theme.colorScheme;
    final range = sight.range, today = BoardScope.todayOf(context);
    final line = (heightOf(context) - 8) / 2;
    double x(Day day) => day.since(range.first) * extent;
    final months = [
      range.first,
      for (final day in range.days)
        if (day.dayOfMonth == 1 && day != range.first) day,
    ];
    final every = extent >= line * 1.2 ? 1 : (extent * 7 >= line * 1.4 ? 7 : 0);
    return ExcludeSemantics(
      child: SizedBox(
        width: range.length * extent,
        height: heightOf(context),
        child: Stack(
          children: [
            for (final (i, first) in months.indexed)
              PositionedDirectional(
                start: x(first) + 4,
                top: 2,
                width: math.max(0, (i + 1 < months.length ? x(months[i + 1]) : x(range.last + 1)) - x(first) - 8),
                height: line,
                child: Text(
                  words.month(first),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            if (every > 0)
              for (var day = range.first; day <= range.last; day = day + every)
                PositionedDirectional(
                  start: x(day) + (every == 1 ? 0 : 4),
                  top: line + 4,
                  width: extent * every,
                  height: line,
                  child: Text(
                    '${day.dayOfMonth}',
                    textAlign: every == 1 ? TextAlign.center : TextAlign.start,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: day == today ? scheme.onSurface : scheme.onSurfaceVariant,
                      fontWeight: day == today ? FontWeight.w700 : null,
                    ),
                  ),
                ),
            for (final mark in sight.marks)
              PositionedDirectional(
                start: x(mark.day) + (extent - line) / 2,
                bottom: 0,
                child: Tooltip(
                  message: mark.title,
                  child: CustomPaint(size: Size.square(line), painter: Diamond(color: scheme.tertiary)),
                ),
              ),
            if (sight.deadline case final deadline?)
              PositionedDirectional(
                start: x(deadline + 1) - 2,
                bottom: 0,
                child: Icon(Icons.flag_rounded, size: line, color: scheme.error),
              ),
          ],
        ),
      ),
    );
  }
}
