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
import 'stage.dart';
import 'surface.dart';
import 'words.dart';

/// Time running down, side by side either the days or the places of one day: the calendar and the timetable. What lasts
/// whole days, and what has no length at all, lies above the hours.
class TimeGrid<T> extends StatelessWidget {
  const TimeGrid({required this.board, required this.cells, super.key});

  final Board<T> board;

  /// One for each column.
  final List<BoardCell> cells;

  /// The part of the height that what lies above the hours takes, to the nearest lane.
  static const double _above = 0.25;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _build);

  Widget _build(BuildContext context, BoxConstraints room) {
    final look = BoardLook.of(context), zone = BoardScope.zoneOf(context);
    final timed = [
      for (final item in board.items)
        if (!standsAbove(item.placement)) item,
    ];
    final days = {for (final cell in cells) cell.day};
    final shown = hoursFor(days, timed.map((item) => item.placement), board.options, zone);
    final gutter = [
      BoardLook.grown(context, look.gutter),
      HourLabels.widthOf(context, shown) + 10,
      // counted without anything that lasts all day too: the hours stay where they are from week to week
      _allDayWidth(context),
    ].reduce(math.max);
    final column = BoardLook.columnIn(context, room.maxWidth - gutter, cells.length);
    final whole = barsIn(cells, [
      for (final item in board.items)
        if (standsAbove(item.placement)) item,
    ], zone);
    // a single day has no name here: the board and its host say it above
    final names = cells.length > 1 || cells.single.resourceId != null ? DayHead.heightOf(context) : 0.0;
    final bar = ItemTile.barExtent(context), all = lanesOf(whole);
    final lanes = math.min(all, math.max(1, (room.maxHeight * _above / bar).round()));
    final strip = whole.isEmpty ? 0.0 : lanes * bar + 4;
    final hours = HourAxis(
      Axis.vertical,
      shown: shown,
      // never less than what fills the view: free time ends where the day ends, not where the screen has room left
      hourExtent: math.max(
        look.hourExtent * board.controller.zoom,
        (room.maxHeight - names - strip) / ((shown.to - shown.from) / 60),
      ),
    );
    final surface = BoardSurface(
      lefts: [for (var i = 0; i <= cells.length; i++) i * column],
      tops: [0, hours.length],
      cells: ListedCells([cells]),
      hours: hours,
    );
    final closed = [
      for (final (i, cell) in cells.indexed)
        for (final span in board.hoursOf(cell.resourceId).closedWithin(cell.day, shown))
          Rect.fromLTRB(i * column, hours.offsetOf(span.from), (i + 1) * column, hours.offsetOf(span.to)),
    ];
    final pieces = columnPieces(surface, timed, zone, atLeast: ItemTile.lineExtent(context));
    return BoardFrame(
      size: surface.size,
      sideWidth: gutter,
      // the day looked at is in sight, with the one before it
      start: Offset(
        (cells.indexWhere((cell) => cell.day == board.controller.anchor) - 1) * column,
        hours.startFor(board.firstMinute(context, cells)),
      ),
      across: (zero: 0, step: column),
      down: hours.scale,
      // what only happens stands there with its own time
      corner: whole.every((bar) => bar.item.placement.isMoment) ? null : _allDay(context),
      headHeight: names + strip,
      head: _Head<T>(
        board: board,
        surface: surface,
        bars: fitting(whole, lanes: lanes, columns: cells.length),
        names: names,
        strip: strip,
      ),
      side: (context, _) => HourLabels(hours: hours),
      body: (context, window) => BoardStage<T>(
        board: board,
        surface: surface,
        pieces: pieces,
        window: window,
        rectsOf: (placement) => standsAbove(placement) ? const [] : surface.rectsOf(placement, zone),
        ground: CustomPaint(painter: GroundPainter.of(context, surface, closed)),
        over: days.contains(BoardScope.todayOf(context)) ? NowLine(surface: surface) : null,
      ),
    );
  }

  /// The space kept between the words of the corner and the first column.
  static const double _corner = 6;

  Widget _allDay(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: _corner, bottom: 4),
    child: Text(
      BoardScope.wordsOf(context).allDay,
      textAlign: TextAlign.end,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  /// The width at which no word of "all day" is cut in two in the corner.
  static double _allDayWidth(BuildContext context) =>
      BoardLook.widthOf(
        context,
        Theme.of(context).textTheme.labelSmall,
        BoardScope.wordsOf(context).allDay.split(' '),
      ) +
      _corner;
}

/// The names of the columns, and under them what lasts whole days.
class _Head<T> extends StatelessWidget {
  const _Head({
    required this.board,
    required this.surface,
    required this.bars,
    required this.names,
    required this.strip,
  });

  final Board<T> board;
  final BoardSurface surface;
  final ({List<Bar<T>> shown, List<int> hidden}) bars;

  /// The heights of the two parts, 0 for one that is not there.
  final double names;
  final double strip;

  @override
  Widget build(BuildContext context) {
    final cells = [for (var i = 0; i < surface.lefts.length - 1; i++) surface.cells.at(i, 0)!];
    final whole = BoardSurface(lefts: surface.lefts, tops: [0, strip], cells: surface.cells);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (names > 0)
          Row(
            children: [
              for (final cell in cells)
                SizedBox(
                  width: surface.lefts[1],
                  child: cell.resourceId == null
                      ? DayHead<T>(board: board, day: cell.day)
                      : ResourceHead(resource: board.resource(cell.resourceId)),
                ),
            ],
          ),
        if (strip > 0)
          SizedBox.fromSize(
            size: whole.size,
            child: Stack(
              children: [
                BoardStage<T>(
                  board: board,
                  surface: whole,
                  pieces: barPieces(whole, [bars.shown], extent: ItemTile.barExtent(context)),
                  rectsOf: (placement) =>
                      standsAbove(placement) ? whole.rectsOf(placement, BoardScope.zoneOf(context)) : const [],
                ),
                for (final (i, cell) in cells.indexed)
                  if (bars.hidden[i] case final hidden when hidden > 0)
                    PositionedDirectional(
                      start: whole.lefts[i],
                      width: whole.lefts[1],
                      bottom: 0,
                      height: ItemTile.barExtent(context),
                      child: _More(count: hidden, onTap: () => _list(cell.day)),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  /// Everything of [day], one line each.
  void _list(Day day) => board.controller
    ..goTo(day, period: BoardPeriod.day)
    ..form = BoardForm.list;
}

/// How many a day has above its hours beside those shown.
class _More extends StatelessWidget {
  const _More({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final words = BoardScope.wordsOf(context);
    return Semantics(
      container: true,
      button: true,
      label: '${words.more(count)}, ${words.form(BoardForm.list)}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        // the keyboard has a key for the list
        canRequestFocus: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(words.more(count), style: Theme.of(context).textTheme.labelMedium),
        ),
      ),
    );
  }
}
