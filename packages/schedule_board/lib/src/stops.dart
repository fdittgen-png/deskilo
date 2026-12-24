// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'surface.dart';

/// A place the keyboard can go to: an item, or free time. [free] is the item that would begin there, [span] all of the free
/// time around it, where hours are shown.
typedef Stop<T> = ({Rect rect, BoardItem<T>? item, Placement? free, Placement? span});

extension StopKey<T> on Stop<T> {
  /// Tells one stop from another while the board changes.
  Object get key => item?.id ?? free!;
}

/// The free times of [surface]: between the hours that are taken where hours are shown, else each open cell, or every
/// cell with [everyCell]. No hour before [now] is free.
List<Stop<T>> freeStops<T>(
  Board<T> board,
  BoardSurface surface,
  PlacementMath math, {
  required DateTime now,
  bool everyCell = false,
}) {
  final today = math.zone.wallOf(now), stops = <Stop<T>>[];
  for (var row = 0; row < surface.tops.length - 1; row++) {
    for (var column = 0; column < surface.lefts.length - 1; column++) {
      final cell = surface.cells.at(column, row);
      if (cell == null || cell.day < today.day && !everyCell) continue;
      if (surface.hours != null) {
        stops.addAll(_betweenItems(board, surface, math, cell, today));
      } else if (everyCell || board.hoursOf(cell.resourceId).isOpenOn(cell.day)) {
        final whole = math.placed((day: cell.day, minute: null, resourceId: cell.resourceId));
        stops.add((rect: surface.rectOfCell(column, row), item: null, free: whole, span: null));
      }
    }
  }
  return stops;
}

/// The free hours of [cell], from the next step after [now] on.
Iterable<Stop<T>> _betweenItems<T>(
  Board<T> board,
  BoardSurface surface,
  PlacementMath math,
  BoardCell cell,
  WallTime now,
) sync* {
  final (:day, :resourceId) = cell;
  final zone = math.zone, step = board.options.step;
  final busy = [
    if (day == now.day) (from: 0, to: ((now.minute / step).ceil() * step).clamp(0, minutesPerDay)),
    // a column that stands for every place is free as long as the business is open
    if (resourceId != null || board.resources.isEmpty)
      for (final item in board.items)
        if (item.status != ItemStatus.cancelled && item.placement.resourceId == resourceId)
          ?minutesOn(day, item.start, item.end, zone),
  ];
  for (final free in freeSpans(board.hoursOf(resourceId).on(day), busy, atLeast: step)) {
    final span = Placement(
      start: zone.instantOf(day, free.from),
      end: zone.instantOf(day, free.to),
      resourceId: resourceId,
    );
    final rect = surface.rectsOf(span, zone).firstOrNull;
    if (rect == null) continue;
    final first = math.placed((day: day, minute: free.from, resourceId: resourceId));
    yield (rect: rect.deflate(1), item: null, free: first, span: span);
  }
}

/// The nearest of [stops] from [from] in [direction]: straight ahead when there is one, else the nearest aslant.
Stop<T>? nextStop<T>(List<Stop<T>> stops, Rect from, TraversalDirection direction) {
  double gap(double a, double b, double c, double d) => math.max(0, math.max(c - b, a - d));
  Stop<T>? best;
  var least = double.infinity, straight = false;
  for (final stop in stops) {
    final to = stop.rect, by = to.center - from.center;
    final beside = gap(from.top, from.bottom, to.top, to.bottom), over = gap(from.left, from.right, to.left, to.right);
    final (ahead, aslant) = switch (direction) {
      TraversalDirection.left => (-by.dx, beside),
      TraversalDirection.right => (by.dx, beside),
      TraversalDirection.up => (-by.dy, over),
      TraversalDirection.down => (by.dy, over),
    };
    final cost = ahead + 4 * aslant, onLine = aslant == 0;
    if (ahead <= 1 || straight && !onLine) continue;
    if (onLine && !straight || cost < least) (best, least, straight) = (stop, cost, onLine);
  }
  return best;
}
