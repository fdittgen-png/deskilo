// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

/// A stretch on an axis (minutes of a day, days of a month): [from] included, [to] excluded.
typedef Stretch = ({num from, num to});

/// Where an item stands among those it overlaps: in [column] of [columns], [span] columns wide.
typedef Slot = ({int column, int columns, int span});

/// The first free row of each stretch, in the order given, so that no two of one row overlap. A stretch shorter than
/// [atLeast] counts as that long: what is drawn at a minimum size never covers its neighbour.
List<int> packRows(List<Stretch> stretches, {num atLeast = 0}) {
  final rows = List.filled(stretches.length, 0);
  final ends = <num>[];
  for (final i in _byStart(stretches)) {
    final from = stretches[i].from;
    final free = ends.indexWhere((end) => end <= from);
    final to = math.max(stretches[i].to, from + atLeast);
    if (free < 0) {
      rows[i] = ends.length;
      ends.add(to);
    } else {
      rows[i] = free;
      ends[free] = to;
    }
  }
  return rows;
}

/// Side-by-side columns for overlapping stretches. Items that overlap, directly or through others, share one number of
/// columns; an item takes the free columns to its right.
List<Slot> packColumns(List<Stretch> stretches, {num atLeast = 0}) {
  final order = _byStart(stretches);
  final column = packRows(stretches, atLeast: atLeast);
  num endOf(int i) => math.max(stretches[i].to, stretches[i].from + atLeast);
  bool meet(int a, int b) => stretches[a].from < endOf(b) && stretches[b].from < endOf(a);

  final slots = List<Slot>.filled(stretches.length, (column: 0, columns: 1, span: 1));
  var group = <int>[];
  num groupEnd = double.negativeInfinity;
  void close() {
    if (group.isEmpty) return;
    final columns = 1 + group.map((i) => column[i]).reduce(math.max);
    for (final i in group) {
      var span = 1;
      while (column[i] + span < columns && !group.any((j) => column[j] == column[i] + span && meet(i, j))) {
        span++;
      }
      slots[i] = (column: column[i], columns: columns, span: span);
    }
    group = [];
  }

  for (final i in order) {
    if (stretches[i].from >= groupEnd) close();
    group.add(i);
    groupEnd = math.max(groupEnd, endOf(i));
  }
  close();
  return slots;
}

/// Earliest first, then the longest, then as given.
List<int> _byStart(List<Stretch> stretches) => List.generate(stretches.length, (i) => i)
  ..sort((a, b) {
    final byStart = stretches[a].from.compareTo(stretches[b].from);
    if (byStart != 0) return byStart;
    final byEnd = stretches[b].to.compareTo(stretches[a].to);
    return byEnd != 0 ? byEnd : a - b;
  });
