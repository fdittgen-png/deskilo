// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

/// The hours of a day along one direction of a view.
final class HourAxis {
  const HourAxis(this.axis, {required this.shown, required this.hourExtent});

  final Axis axis;
  final MinuteSpan shown;
  final double hourExtent;

  double get length => offsetOf(shown.to);

  double offsetOf(num minute) => (minute - shown.from) / 60 * hourExtent;

  /// Where midnight lies, and how long an hour is.
  ({double zero, double step}) get scale => (zero: offsetOf(0), step: hourExtent);

  int minuteAt(double offset) => (shown.from + offset / hourExtent * 60).round().clamp(shown.from, shown.to);

  /// Where a view begins that is to show [minute] near its start, with no hour cut in two: its label stands on its line
  /// where time runs down, and behind the line where time runs across.
  double startFor(int minute) {
    final from = axis == Axis.vertical ? ((minute - 30) / 60).floor() * 60 + 30 : (minute / 60).floor() * 60;
    return offsetOf(math.max(shown.from, from));
  }
}

/// What one cell of a view stands for; without a resource, for all of them.
typedef BoardCell = ({Day day, String? resourceId});

/// Which cell lies where, and where a cell lies.
abstract interface class BoardCells {
  /// Null over a heading and beyond the edges.
  BoardCell? at(int column, int row);

  (int column, int row)? find(Day day, String? resourceId);
}

/// Cells named one by one: the days of a week, the rooms of a day, the weeks of a month.
final class ListedCells implements BoardCells {
  ListedCells(this.rows);

  final List<List<BoardCell>> rows;

  late final _index = {
    for (var row = 0; row < rows.length; row++)
      for (var column = 0; column < rows[row].length; column++) rows[row][column]: (column, row),
  };

  @override
  BoardCell? at(int column, int row) =>
      row < 0 || row >= rows.length || column < 0 || column >= rows[row].length ? null : rows[row][column];

  @override
  (int, int)? find(Day day, String? resourceId) =>
      _index[(day: day, resourceId: resourceId)] ?? _index[(day: day, resourceId: null)];
}

/// Every day for every resource, however many: a room board over a month, a project over a year. A row without an id is a
/// heading.
final class CrossedCells implements BoardCells {
  CrossedCells({required this.days, required this.resourceIds});

  final List<Day> days;
  final List<String?> resourceIds;

  late final _column = {for (final (i, day) in days.indexed) day: i};
  late final _row = {for (final (i, id) in resourceIds.indexed) id: i};

  @override
  BoardCell? at(int column, int row) =>
      row < 0 || row >= resourceIds.length || column < 0 || column >= days.length || resourceIds[row] == null
      ? null
      : (day: days[column], resourceId: resourceIds[row]);

  @override
  (int, int)? find(Day day, String? resourceId) =>
      switch ((_column[day], resourceId == null ? null : _row[resourceId])) {
        (final column?, final row?) => (column, row),
        _ => null,
      };
}

/// How a view lays days, hours and resources out, in logical pixels from its start corner. Drawing, dragging and the keys
/// ask the same surface, so what is seen under the hand is what the hand changes. A calendar has a column for each day and
/// its hours running down; a room board a row for each room and the hours running across; a month only cells.
final class BoardSurface {
  const BoardSurface({required this.lefts, required this.tops, required this.cells, this.hours});

  /// The edges of the columns and of the rows, one more than there are of each.
  final List<double> lefts;
  final List<double> tops;
  final BoardCells cells;
  final HourAxis? hours;

  Size get size => Size(lefts.last, tops.last);

  Rect rectOfCell(int column, int row) => Rect.fromLTRB(lefts[column], tops[row], lefts[column + 1], tops[row + 1]);

  /// What lies under [point]; the nearest cell when it is outside. Null over a heading.
  Spot? spotAt(Offset point) {
    final at = cells.at(_indexIn(lefts, point.dx), _indexIn(tops, point.dy));
    if (at == null) return null;
    final minute = switch (hours?.axis) {
      null => null,
      Axis.vertical => hours!.minuteAt(point.dy),
      Axis.horizontal => hours!.minuteAt(point.dx),
    };
    return (day: at.day, minute: minute, resourceId: at.resourceId);
  }

  /// Where [placement] lies: one rectangle for each day where hours are shown, else one for each row it runs along.
  List<Rect> rectsOf(Placement placement, BoardZone zone) {
    final rects = <Rect>[];
    for (final day in daysOf(placement.start, placement.end, zone).days) {
      final at = cells.find(day, placement.resourceId);
      final span = minutesOn(day, placement.start, placement.end, zone);
      if (at == null || span == null) continue;
      final rect = _within(rectOfCell(at.$1, at.$2), span);
      final before = rects.lastOrNull;
      if (hours == null && before != null && before.top == rect.top && before.right == rect.left) {
        rects.last = before.expandToInclude(rect);
      } else {
        rects.add(rect);
      }
    }
    return rects;
  }

  Rect _within(Rect cell, MinuteSpan span) => switch (hours?.axis) {
    null => cell,
    Axis.vertical => Rect.fromLTRB(cell.left, hours!.offsetOf(span.from), cell.right, hours!.offsetOf(span.to)),
    Axis.horizontal => Rect.fromLTRB(hours!.offsetOf(span.from), cell.top, hours!.offsetOf(span.to), cell.bottom),
  };

  /// [placement] one step in [direction]: a step of time along the hours, a cell across them. Beyond the last day comes
  /// the next day; beyond the last resource there is no way, and the answer is null.
  Placement? nudged(Placement placement, TraversalDirection direction, PlacementMath math, {bool endOnly = false}) {
    final (dx, dy) = switch (direction) {
      TraversalDirection.left => (-1, 0),
      TraversalDirection.right => (1, 0),
      TraversalDirection.up => (0, -1),
      TraversalDirection.down => (0, 1),
    };
    final along = switch (hours?.axis) {
      null => 0,
      Axis.vertical => dy,
      Axis.horizontal => dx,
    };
    if (along != 0) return math.nudged(placement, steps: along, endOnly: endOnly);
    final day = math.zone.wallOf(placement.start).day;
    final from = cells.find(day, placement.resourceId);
    if (from == null) return math.nudged(placement, days: dx, endOnly: endOnly);
    var there = cells.at(from.$1 + dx, from.$2 + dy);
    // over the headings between the rows
    for (var row = from.$2 + 2 * dy; there == null && dy != 0 && row >= 0 && row < tops.length - 1; row += dy) {
      there = cells.at(from.$1, row);
    }
    if (there == null) return dy != 0 ? null : math.nudged(placement, days: dx, endOnly: endOnly);
    final moved = math.nudged(placement, days: there.day.since(day), endOnly: endOnly);
    return endOnly || there.resourceId == null ? moved : moved.copyWith(resourceId: there.resourceId);
  }

  static int _indexIn(List<double> edges, double at) {
    final next = edges.indexWhere((edge) => edge > at, 1);
    return next < 0 ? edges.length - 2 : next - 1;
  }
}

/// Whether [placement] stands above the hours instead of among them: a whole day or more, or only a moment, which would
/// take the room of what lasts.
bool standsAbove(Placement placement) =>
    placement.allDay || placement.isMoment || placement.length >= const Duration(days: 1);

/// The part of an item one view draws in one piece. [startsHere] and [endsHere] tell whether its own ends lie in it: only
/// there it is rounded and can be pulled.
typedef Piece<T> = ({BoardItem<T> item, Rect rect, bool startsHere, bool endsHere});

/// Timed [items] in the columns of [surface], side by side where they overlap; none lower than [atLeast] pixels, and none
/// over its neighbour.
List<Piece<T>> columnPieces<T>(
  BoardSurface surface,
  Iterable<BoardItem<T>> items,
  BoardZone zone, {
  double atLeast = 0,
}) {
  final hours = surface.hours!;
  final minutes = atLeast / hours.hourExtent * 60;
  final pieces = <Piece<T>>[];
  for (var column = 0; column < surface.lefts.length - 1; column++) {
    final (:day, :resourceId) = surface.cells.at(column, 0)!;
    final here = [
      for (final item in items)
        if (resourceId == null || item.placement.resourceId == resourceId)
          if (minutesOn(day, item.start, item.end, zone) case final span?) (item: item, span: span),
    ];
    final slots = packColumns([for (final h in here) h.span], atLeast: minutes);
    final cell = surface.rectOfCell(column, 0);
    for (final (i, h) in here.indexed) {
      final width = cell.width / slots[i].columns, top = hours.offsetOf(h.span.from);
      final height = hours.offsetOf(h.span.to) - top;
      pieces.add((
        item: h.item,
        rect: Rect.fromLTWH(
          cell.left + slots[i].column * width + 1,
          top + 1,
          slots[i].span * width - 3,
          (height < atLeast ? atLeast : height) - 2,
        ),
        startsHere: zone.wallOf(h.item.start).day == day,
        endsHere: h.span.to < minutesPerDay || zone.wallOf(h.item.end) == (day: day + 1, minute: 0),
      ));
    }
  }
  return pieces;
}

/// An item as a bar in one row: from where to where along the row, and in which lane.
typedef Bar<T> = ({BoardItem<T> item, num from, num to, int lane, bool startsHere, bool endsHere});

/// The bars of [items] in one row of [cells], each over the cells it touches, or over its minutes when the row is one day
/// and [byMinutes]; none shorter than [atLeast], so none covers its neighbour.
List<Bar<T>> barsIn<T>(
  List<BoardCell> cells,
  Iterable<BoardItem<T>> items,
  BoardZone zone, {
  bool byMinutes = false,
  num atLeast = 0,
}) {
  final found = <({BoardItem<T> item, num from, num to, bool startsHere, bool endsHere})>[];
  for (final item in items) {
    if (byMinutes) {
      final (:day, :resourceId) = cells.single;
      final span = minutesOn(day, item.start, item.end, zone);
      if (span == null || resourceId != null && resourceId != item.placement.resourceId) continue;
      found.add((
        item: item,
        from: span.from,
        to: span.to,
        startsHere: zone.wallOf(item.start).day == day,
        endsHere: span.to < minutesPerDay || zone.wallOf(item.end) == (day: day + 1, minute: 0),
      ));
      continue;
    }
    final days = daysOf(item.start, item.end, zone);
    bool covers(int i) =>
        days.contains(cells[i].day) &&
        (cells[i].resourceId == null || cells[i].resourceId == item.placement.resourceId);
    for (var i = 0; i < cells.length; i++) {
      if (!covers(i)) continue;
      final from = i;
      while (i + 1 < cells.length && covers(i + 1) && cells[i + 1].day >= cells[i].day) {
        i++;
      }
      found.add((
        item: item,
        from: from,
        to: i + 1,
        startsHere: cells[from].day == days.first,
        endsHere: cells[i].day == days.last,
      ));
    }
  }
  final lanes = packRows([for (final f in found) (from: f.from, to: f.to)], atLeast: atLeast);
  return [
    for (final (i, f) in found.indexed)
      (item: f.item, from: f.from, to: f.to, lane: lanes[i], startsHere: f.startsHere, endsHere: f.endsHere),
  ];
}

/// How many lanes [bars] take.
int lanesOf<T>(List<Bar<T>> bars) => bars.fold(0, (most, bar) => bar.lane >= most ? bar.lane + 1 : most);

/// The [bars] shown in [lanes] lanes over [columns] columns, and how many each column hides: where one has more than fit,
/// its last lane is left to their number.
({List<Bar<T>> shown, List<int> hidden}) fitting<T>(List<Bar<T>> bars, {required int lanes, required int columns}) {
  bool stands(Bar<T> bar, int column) => bar.from <= column && column < bar.to;
  final full = [for (var i = 0; i < columns; i++) bars.any((bar) => bar.lane >= lanes && stands(bar, i))];
  final shown = {
    for (final bar in bars)
      if (bar.lane < lanes - 1 || bar.lane < lanes && !full.sublist(bar.from.toInt(), bar.to.toInt()).contains(true))
        bar,
  };
  return (
    shown: [...shown],
    hidden: [for (var i = 0; i < columns; i++) bars.where((bar) => stands(bar, i) && !shown.contains(bar)).length],
  );
}

/// The bars of each row of [surface] where they are drawn: [inset] below the top of the row, one lane of [extent] under
/// another.
List<Piece<T>> barPieces<T>(BoardSurface surface, List<List<Bar<T>>> rows, {required double extent, double inset = 2}) {
  final hours = surface.hours;
  double x(num at) => hours == null ? surface.lefts[at.toInt()] : hours.offsetOf(at);
  return [
    for (final (row, bars) in rows.indexed)
      for (final bar in bars)
        (
          item: bar.item,
          rect: Rect.fromLTRB(
            x(bar.from) + 1,
            0,
            x(bar.to) - 2,
            extent - 2,
          ).translate(0, surface.tops[row] + inset + bar.lane * extent),
          startsHere: bar.startsHere,
          endsHere: bar.endsHere,
        ),
  ];
}
