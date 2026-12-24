// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'finger_wide.dart';
import 'ground.dart';
import 'item_tile.dart';
import 'look.dart';
import 'stage.dart';
import 'surface.dart';
import 'words.dart';

/// A month in whole weeks. Where a day has room for words it shows its items, and how many more there are; where it has
/// not (a phone), a dot for each and the choice of a day.
class MonthGrid<T> extends StatelessWidget {
  const MonthGrid({required this.board, super.key});

  final Board<T> board;

  /// The width from which a day shows words.
  static const double _wordsFrom = 88;

  /// The height a month asks for where it stands above a list.
  static double heightOf(BuildContext context, Day anchor, int firstWeekday) =>
      _weekdaysHeight(context) +
      monthWeeks(anchor, firstWeekday: firstWeekday).length * math.max(48, _numberHeight(context) + 20);

  static double _weekdaysHeight(BuildContext context) => BoardLook.grown(context, 20) + 8;

  static double _numberHeight(BuildContext context) => BoardLook.grown(context, 20) + 6;

  @override
  Widget build(BuildContext context) => FingerWide(
    columns: board.options.weekdays.length,
    child: LayoutBuilder(builder: _build),
  );

  Widget _build(BuildContext context, BoxConstraints room) {
    final zone = BoardScope.zoneOf(context), controller = board.controller;
    final weeks = [
      for (final week in monthWeeks(controller.anchor, firstWeekday: controller.firstWeekday))
        [
          for (final day in week.days)
            if (board.options.weekdays.contains(day.weekday)) (day: day, resourceId: null as String?),
        ],
    ];
    final columns = weeks.first.length, column = room.maxWidth / columns, wordy = column >= _wordsFrom;
    final row = (room.maxHeight - _weekdaysHeight(context)) / weeks.length;
    final surface = BoardSurface(
      lefts: [for (var i = 0; i <= columns; i++) i * column],
      tops: [for (var i = 0; i <= weeks.length; i++) i * row],
      cells: ListedCells(weeks),
    );
    final bars = [for (final week in weeks) barsIn(week, board.items, zone)];
    final number = _numberHeight(context), bar = ItemTile.barExtent(context);
    final lanes = wordy ? math.max(1, (row - number) ~/ bar) : 0;
    final cells = [
      for (final (r, week) in weeks.indexed)
        for (final (c, cell) in week.indexed) (day: cell.day, row: r, column: c),
    ];
    return Column(
      children: [
        _weekdays(context, [for (final cell in weeks.first) cell.day], wordy: wordy),
        Expanded(
          child: BoardStage<T>(
            board: board,
            surface: surface,
            pieces: barPieces(
              surface,
              [
                for (final week in bars) [...week.where((b) => b.lane < lanes)],
              ],
              extent: bar,
              inset: number,
            ),
            offersFree: false,
            onFree: (spot) => controller.goTo(spot.day, period: wordy ? BoardPeriod.day : null),
            ground: CustomPaint(
              painter: GroundPainter.of(context, surface, [
                for (final cell in cells)
                  if (!board.hours.isOpenOn(cell.day)) surface.rectOfCell(cell.column, cell.row),
              ]),
              child: Stack(
                children: [
                  for (final cell in cells)
                    PositionedDirectional(
                      start: surface.lefts[cell.column],
                      top: surface.tops[cell.row],
                      width: column,
                      height: row,
                      child: _day(context, cell.day, [
                        for (final b in bars[cell.row])
                          if (b.from <= cell.column && cell.column < b.to) b,
                      ], lanes: lanes),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The names of [days] above their columns, in line with the numbers below them.
  Widget _weekdays(BuildContext context, List<Day> days, {required bool wordy}) {
    final theme = Theme.of(context), words = BoardScope.wordsOf(context);
    return SizedBox(
      height: _weekdaysHeight(context),
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (final day in days)
              Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: wordy ? 8 : 0),
                  child: Text(
                    words.weekday(day, narrow: !wordy),
                    textAlign: wordy ? TextAlign.start : TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The cell of [day] with [bars] on it, of which the first [lanes] stand there in words. Without any lane, on a phone,
  /// each is a dot and a tap chooses the day.
  Widget _day(BuildContext context, Day day, List<Bar<T>> bars, {required int lanes}) {
    final controller = board.controller, anchor = controller.anchor, wordy = lanes > 0;
    return _MonthDay(
      day: day,
      inMonth: day.month == anchor.month,
      chosen: !wordy && day == anchor,
      tones: wordy ? null : [for (final b in bars) b.item.tone],
      label: board.dayWords(context, day, count: board.complete ? bars.length : null),
      why: wordy ? board.whyClosed(context, day) : null,
      hidden: wordy ? bars.where((b) => b.lane >= lanes).length : 0,
      onTap: () => controller.goTo(day, period: wordy ? BoardPeriod.day : null),
    );
  }
}

/// The number of a day. Where its items stand in words it begins the line, and beside it are the reason the day is closed
/// for and how many items more there are than fit. On a phone it stands in the middle, with a dot below for each item.
class _MonthDay extends StatelessWidget {
  const _MonthDay({
    required this.day,
    required this.inMonth,
    required this.chosen,
    required this.tones,
    required this.label,
    required this.why,
    required this.hidden,
    required this.onTap,
  });

  final Day day;
  final bool inMonth;
  final bool chosen;

  /// What the dots stand for; null where the items stand in words.
  final List<Object?>? tones;

  /// What a screen reader says of it.
  final String label;

  /// Why it is closed; null where that is not said.
  final String? why;
  final int hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme, why = this.why, tones = this.tones;
    final today = day == BoardScope.todayOf(context);
    final ink = today
        ? scheme.onPrimary
        : inMonth
        ? scheme.onSurface
        : scheme.onSurfaceVariant;
    final number = Container(
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: today ? ShapeDecoration(color: scheme.primary, shape: const StadiumBorder()) : null,
      child: Text(
        '${day.dayOfMonth}',
        textAlign: TextAlign.center,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: theme.textTheme.labelLarge?.copyWith(
          color: ink,
          fontWeight: inMonth ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      selected: chosen,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(border: chosen ? Border.all(color: scheme.primary, width: 2) : null),
        child: Column(
          children: [
            const SizedBox(height: 2),
            if (tones != null)
              number
            else
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4, end: 6),
                child: Row(
                  children: [
                    number,
                    if (why != null)
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 4),
                          child: Text(
                            why,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ),
                    if (hidden > 0)
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(BoardScope.wordsOf(context).more(hidden), style: theme.textTheme.labelMedium),
                        ),
                      ),
                  ],
                ),
              ),
            if (tones != null && tones.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final tone in tones.take(4))
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: BoardLook.of(context).tone(scheme, tone),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
