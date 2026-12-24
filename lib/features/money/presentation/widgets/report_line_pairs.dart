// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart' show listEquals;

import 'report_visual_line.dart';

/// Whether a move keeps every pair of the bands it touches: a `{% for %}`, an `{% if %}` or any other block stays with
/// its end and with its `{% else %}`, a `:::` with the `:::` that closes it and the `|||` between them.
///
/// [before] and [after] are the lines of the bands, as the move finds them and as it would leave them; a line is known by
/// its object, so the same objects stand in both. Only a pair that is whole in [before] is kept: a band with a fault in it
/// can be repaired by a move.
bool reportMoveKeepsPairs({
  required List<List<ReportVisualLine>> before,
  required List<List<ReportVisualLine>> after,
}) {
  final left = [for (final band in after) ..._pairsOf(band)];
  return before.expand(_pairsOf).every(
        (pair) => left.any((other) => listEquals(_tagsOf(pair), _tagsOf(other))),
      );
}

/// One tag of a band: the tag number [tag] of [line], which stands at place [at].
typedef _Mark = ({ReportVisualLine line, int tag, int at});

/// The tags of [pair] without their places, which a move may change.
List<(ReportVisualLine, int)> _tagsOf(List<_Mark> pair) => [for (final mark in pair) (mark.line, mark.tag)];

/// The name of a tag, with or without the dash that swallows the blank before it.
final RegExp _tag = RegExp(r'\{%-?\s*(\w+)');

/// The tags that need an end of their own.
const Set<String> _blocks = {
  'if', 'for', 'unless', 'case', 'capture', 'comment', 'raw', 'tablerow', 'repeat', 'doc', //
};

/// The blocks whose content the engine does not read: a tag in one is text.
const Set<String> _verbatim = {'raw', 'comment', 'doc'};

/// The tags that part a block in two and belong to it.
const Set<String> _middles = {'else', 'elsif', 'when'};

/// The whole pairs of one band, each from its start over its middles to its end.
///
/// The engine fills the loops first and the page then reads the columns, so the two are paired apart; a pair that runs
/// across one of the other sort is no whole pair, since a column would then begin in a loop that ends elsewhere.
List<List<_Mark>> _pairsOf(List<ReportVisualLine> lines) {
  final blocks = _blocksOf(lines);
  final columns = _columnsOf(lines);
  bool whole(List<_Mark> pair, List<List<_Mark>> others) => !others.any((other) => _cross(pair, other));
  return [
    ...blocks.where((pair) => whole(pair, columns)),
    ...columns.where((pair) => whole(pair, blocks)),
  ];
}

/// The blocks of [lines] that are opened and closed.
List<List<_Mark>> _blocksOf(List<ReportVisualLine> lines) {
  final closed = <List<_Mark>>[];
  final open = <({String name, List<_Mark> marks})>[];
  for (final (at, line) in lines.indexed) {
    for (final (tag, match) in _tag.allMatches(line.serialize()).indexed) {
      final name = match.group(1)!;
      final mark = (line: line, tag: tag, at: at);
      final last = open.lastOrNull;
      if (last != null && name == 'end${last.name}') {
        closed.add(open.removeLast().marks..add(mark));
      } else if (last != null && _verbatim.contains(last.name)) {
        continue;
      } else if (_blocks.contains(name)) {
        open.add((name: name, marks: [mark]));
      } else if (last != null && _middles.contains(name)) {
        last.marks.add(mark);
      }
    }
  }
  return closed;
}

/// The column groups of [lines] that are opened and closed; a group holds no other.
List<List<_Mark>> _columnsOf(List<ReportVisualLine> lines) {
  final closed = <List<_Mark>>[];
  List<_Mark>? open;
  for (final (at, line) in lines.indexed) {
    final mark = (line: line, tag: 0, at: at);
    if (line.kind == ReportLineKind.columnsSplit) {
      open?.add(mark);
    } else if (line.kind == ReportLineKind.columnsFence) {
      if (open == null) {
        open = [mark];
      } else {
        closed.add(open..add(mark));
        open = null;
      }
    }
  }
  return closed;
}

/// Whether [a] and [b] run across each other: neither stands whole in one gap of the other.
bool _cross(List<_Mark> a, List<_Mark> b) => !_inOneGap(a, b) && !_inOneGap(b, a);

/// Whether all of [pair] stands between two neighbouring marks of [other], or on one side of it.
bool _inOneGap(List<_Mark> pair, List<_Mark> other) =>
    pair.map((mark) => other.where((o) => o.at < mark.at).length).toSet().length == 1;
