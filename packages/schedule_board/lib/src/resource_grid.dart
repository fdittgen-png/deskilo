// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'day_head.dart';
import 'frame.dart';
import 'ground.dart';
import 'item_tile.dart';
import 'look.dart';
import 'rows.dart';
import 'stage.dart';
import 'surface.dart';
import 'words.dart';

/// A row for each place (a desk, a room, a teacher) and time running across: the hours of one day, or whole days. A row
/// grows with what overlaps in it.
class ResourceGrid<T> extends StatelessWidget {
  const ResourceGrid({required this.board, required this.days, super.key});

  final Board<T> board;
  final List<Day> days;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _build);

  Widget _build(BuildContext context, BoxConstraints room) {
    final look = BoardLook.of(context), zone = BoardScope.zoneOf(context);
    final byHour = days.length == 1;
    final rows = rowsOf(board.resources);
    final shown = hoursFor(days, board.items.map((item) => item.placement), board.options, zone);
    final side = _sideOf(
      context,
      rows,
      room.maxWidth,
      asked: byHour
          ? (shown.to - shown.from) / 60 * look.hourExtent
          : days.length * BoardLook.grown(context, look.minColumn),
    );
    final across = room.maxWidth - side;
    final hours = byHour
        ? HourAxis(
            Axis.horizontal,
            shown: shown,
            hourExtent: math.max(look.hourExtent * board.controller.zoom, across / ((shown.to - shown.from) / 60)),
          )
        : null;
    final column = BoardLook.columnIn(context, across, days.length);
    final lane = byHour ? look.rowExtent - 6 : ItemTile.barExtent(context);
    final bars = [
      for (final row in rows)
        row.resource == null
            ? <Bar<T>>[]
            : barsIn(
                [for (final day in days) (day: day, resourceId: row.resource!.id)],
                board.items,
                zone,
                byMinutes: byHour,
                atLeast: byHour ? 24 / hours!.hourExtent * 60 : 0,
              ),
    ];
    final tops = <double>[0];
    for (final (i, row) in rows.indexed) {
      tops.add(
        tops.last +
            (row.resource == null
                ? ItemTile.lineExtent(context) + 8
                : math.max(look.rowExtent, lanesOf(bars[i]) * lane + 6)),
      );
    }
    final surface = BoardSurface(
      lefts: byHour ? [0, hours!.length] : [for (var i = 0; i <= days.length; i++) i * column],
      tops: tops,
      cells: CrossedCells(days: days, resourceIds: [for (final row in rows) row.resource?.id]),
      hours: hours,
    );
    final pieces = barPieces(surface, bars, extent: lane, inset: 3);
    return BoardFrame(
      size: surface.size,
      sideWidth: side,
      // the day looked at is in sight, with the one before it
      start: Offset(
        byHour
            ? hours!.startFor(board.firstMinute(context, [(day: days.single, resourceId: null)]))
            : (days.indexOf(board.controller.anchor) - 1) * column,
        0,
      ),
      across: byHour ? hours!.scale : (zero: 0, step: column),
      headHeight: byHour ? HourLabels.heightOf(context) : DayHead.heightOf(context),
      head: byHour
          ? HourLabels(hours: hours!)
          : Row(
              children: [
                for (final day in days)
                  SizedBox(
                    width: column,
                    child: DayHead<T>(board: board, day: day),
                  ),
              ],
            ),
      side: (context, window) => RowNames(rows: rows, tops: surface.tops, window: window),
      body: (context, window) => BoardStage<T>(
        board: board,
        surface: surface,
        pieces: pieces,
        window: window,
        ground: CustomPaint(painter: GroundPainter.of(context, surface, _closed(surface, rows))),
        over: byHour && rows.isNotEmpty && days.single == BoardScope.todayOf(context)
            ? NowLine(surface: surface)
            : null,
      ),
    );
  }

  /// The width of the names of [rows]. Where the days or hours have less than the [asked] room beside them, the names keep
  /// only what the longest needs.
  double _sideOf(BuildContext context, List<BoardRow> rows, double room, {required double asked}) {
    final most = BoardLook.grown(context, BoardLook.of(context).titleExtent);
    final names = rows.isEmpty || most + asked <= room ? most : math.min(most, RowNames.widthOf(context, rows));
    return math.min(names, room * 0.4);
  }

  List<Rect> _closed(BoardSurface surface, List<BoardRow> rows) {
    final hours = surface.hours;
    return [
      for (final (i, row) in rows.indexed)
        if (row.resource != null)
          for (final (column, day) in days.indexed)
            if (hours != null)
              for (final span in board.hoursOf(row.resource!.id).closedWithin(day, hours.shown))
                Rect.fromLTRB(hours.offsetOf(span.from), surface.tops[i], hours.offsetOf(span.to), surface.tops[i + 1])
            else if (!board.hoursOf(row.resource!.id).isOpenOn(day))
              surface.rectOfCell(column, i),
    ];
  }
}
