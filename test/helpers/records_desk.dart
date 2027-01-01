// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A desk of records as the walk over all of them reads it. What has to stand whole comes from the desk's own table, the
// values of its columns that are read whole (a number, a date, a document's number, a state), so a column added there is
// walked without a word here. In every size each of them that is painted, in a row or on a card, stands on one line, not
// cut and inside the window; a table keeps the heading of its state and the columns that stay to the last; and the page
// does not scroll sideways, its row of filters apart.
import 'package:deskilo/core/ui/edge_fade_scroll.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/core/ui/kit/records_table_fit.dart' show recordWords;
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'figures_whole.dart';

/// The amount every desk of the walk shows, in minor units: 1,234,567.89.
const int deskAmount = 123456789;

/// The person or business every desk of the walk names, 60 letters long.
const String deskName = 'Coopérative Intercommunale des Charpentiers du Bas-Languedoc';

/// What a desk of records shows that is read whole, per column: its values as they are written.
typedef DeskFigures = List<({String column, RecordColumnKind kind, String head, bool stays, Set<String> values})>;

/// A page whose rows are of [T] in a records table.
class RecordsDesk<T> {
  const RecordsDesk(this.pump);

  /// Builds the page in a language, with [deskAmount] and [deskName] among its rows; the walk sizes the window after it.
  final Future<void> Function(WidgetTester tester, Locale locale) pump;

  /// What the table on screen has to keep whole.
  DeskFigures figures(WidgetTester tester) {
    final found = find.byType(RecordsTable<T>);
    final table = tester.widget<RecordsTable<T>>(found);
    final context = tester.element(found);
    return [
      for (final c in table.columns)
        if (c.kind.readWhole)
          (
            column: c.id,
            kind: c.kind,
            head: c.label.toUpperCase(),
            stays: c.rank == 0 || !c.hideable,
            values: {for (final r in table.rows) ..._parts(recordWords(c.cell(context, r)) ?? '')},
          ),
    ];
  }

  /// The [words] of a cell, and each of its lines.
  static Iterable<String> _parts(String words) => {words, ...words.split(' · ')}.where((w) => w.isNotEmpty);
}

/// What is broken, cut or missing of [figures] on the page as it stands; empty when nothing is.
List<String> deskProblems(WidgetTester tester, DeskFigures figures) {
  final said = {for (final f in figures) ...f.values};
  // a figure among other words of a card: what may not break is the figure, not the line it stands in
  final inWords = {
    for (final f in figures)
      if (f.kind != RecordColumnKind.state) ...f.values.where((v) => v.contains(RegExp(r'\d'))),
  };
  final painted = <String>{};
  final problems = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    if (e.renderObject case final RenderParagraph p) {
      final text = p.text.toPlainText();
      if (said.contains(text)) {
        painted.add(text);
      } else {
        problems.addAll([
          for (final n in inWords)
            if (_breaks(p, text, n)) '"$n" breaks in "$text"',
        ]);
      }
    }
  }
  problems
    ..addAll(figureProblems(tester, find.byWidgetPredicate((w) => w is Text && said.contains(w.data))))
    ..addAll(figureProblems(tester, find.byType(StatusChip)));
  if (find.byKey(const ValueKey('records-rows')).evaluate().isNotEmpty) {
    final states = [for (final f in figures) if (f.kind == RecordColumnKind.state) f.head];
    problems.addAll([
      if (states.isNotEmpty && !states.any((head) => find.text(head).evaluate().isNotEmpty)) 'no heading of ${states.join(', ')}',
      for (final f in figures)
        if (f.stays && f.values.isNotEmpty && !f.values.any(painted.contains)) 'no value of "${f.column}"',
    ]);
  }
  return [...problems, ..._sideways(tester)];
}

/// Whether [number] stands in the [text] of [paragraph] on more than one line.
bool _breaks(RenderParagraph paragraph, String text, String number) {
  final at = text.indexOf(number);
  if (at < 0) return false;
  final boxes = paragraph.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + number.length));
  return {for (final b in boxes) b.top.round()}.length > 1;
}

/// What scrolls sideways on the page; a row of filters may, and a field scrolls what is typed in it.
List<String> _sideways(WidgetTester tester) => [
  for (final e in find.byType(Scrollable).evaluate())
    if (e.widget case Scrollable(:final axis) when axis == Axis.horizontal)
      if (((e as StatefulElement).state as ScrollableState).position case final position
          when position.hasContentDimensions &&
              position.maxScrollExtent > 0.5 &&
              e.findAncestorWidgetOfExactType<EdgeFadeScroll>() == null &&
              e.findAncestorWidgetOfExactType<EditableText>() == null)
        'the page scrolls ${position.maxScrollExtent} sideways',
];
