// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:crypto/crypto.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';

import 'take_on_file.dart';
import 'take_on_kind.dart';
import 'take_on_numbers.dart';
import 'take_on_table.dart';
import 'take_on_words.dart';

/// Reads the file [name] with its [bytes] as lines of one [kind], in the [words] of the person who brings it.
///
/// A workbook, or a text a spreadsheet or an old system saved. Every line keeps the row number the person sees. Whether
/// a value is right is the server's to say, so one that fits nothing goes as it was typed. A file from which lines or
/// amounts would come out other than the person sees them is refused with a [TakeOnProblem], and what is passed over is
/// named in the result.
TakeOnFile readTakeOnFile(
  TakeOnKind kind,
  String name,
  List<int> bytes,
  TakeOnWords words, {
  XlsxReadLimits limits = const XlsxReadLimits(),
}) {
  final reader = _Reader(kind, words);
  final table = readTakeOnTable(bytes, limits: limits, known: reader.known);
  final lines = reader.read(table);
  return TakeOnFile(
    kind: kind,
    name: name,
    sha256: '${sha256.convert(bytes)}',
    lines: lines,
    notes: reader.notes,
    otherSheets: table.otherSheets,
    readByFormat: reader.numbers.readByFormat,
  );
}

/// A long number as a spreadsheet shortens it: 4.00638E+12.
final _shortened = RegExp(r'^[0-9](?:[.,][0-9]+)?E\+[0-9]{2,}$', caseSensitive: false);

/// A formula that went wrong, as a spreadsheet writes it into a text in each of its languages.
final _formulaError = RegExp(r'^#(?:N/A|N/D|NV|[¡¿]?[A-ZÀ-Ý][A-ZÀ-Ý0-9/]*[!?])$');

/// Makes the lines of one file from its rows.
class _Reader {
  _Reader(this.kind, this.words) : numbers = TakeOnNumbers(words.locale);

  final TakeOnKind kind;
  final TakeOnWords words;
  final TakeOnNumbers numbers;

  /// The rows that are no lines: notes and repeated headings.
  final notes = <int>[];

  /// How many cells of [row] name a column of the kind.
  int known(XlsxRow row) => row.cells.values.where((cell) => _columnOf(cell) != null).length;

  String? _columnOf(XlsxCell cell) => words.columnOf(cell.text, [...kind.columns, ...TakeOnKind.passedOver]);

  /// The lines of [table].
  List<TakeOnLine> read(TakeOnTable table) {
    XlsxRow? headings;
    final rows = <XlsxRow>[];
    for (final row in table.rows) {
      if (isTakeOnNote(row)) {
        notes.add(row.number);
      } else if (headings == null) {
        headings = row;
      } else if (rows.isEmpty && _repeats(headings, row)) {
        notes.add(row.number);
      } else {
        rows.add(row);
      }
    }
    if (headings == null) throw TakeOnEmpty(otherSheets: table.otherSheets);
    final columns = _columns(headings, rows);
    if (rows.isEmpty) throw TakeOnEmpty(otherSheets: table.otherSheets);
    _judge(columns, rows);
    return [
      for (final row in rows)
        TakeOnLine(row.number, {
          for (final MapEntry(key: place, value: column) in columns.entries)
            if (row.cells[place] case final cell?) column: _value(column, cell),
        }),
    ];
  }

  /// Whether [row] names the same columns as the [headings], once more in other words: a template may have the machine
  /// names above the titles, and that second row would become a customer called "Company".
  bool _repeats(XlsxRow headings, XlsxRow row) =>
      row.cells.length == headings.cells.length &&
      row.cells.entries.every((e) {
        final column = _columnOf(e.value);
        final heading = headings.cells[e.key];
        return column != null && heading != null && column == _columnOf(heading);
      });

  /// The column of the kind at each place of the table. Everything that is wrong with the headings is refused at once.
  Map<int, String> _columns(XlsxRow headings, List<XlsxRow> rows) {
    final columns = <int, String>{};
    final unknown = <int>{};
    final repeated = <int>{};
    for (final MapEntry(key: place, value: cell) in headings.cells.entries) {
      final column = _columnOf(cell);
      if (column == null) {
        unknown.add(place);
      } else if (TakeOnKind.passedOver.contains(column)) {
        continue;
      } else if (columns.containsValue(column)) {
        repeated.add(place);
      } else {
        columns[place] = column;
      }
    }
    for (final row in rows) {
      unknown.addAll(row.cells.keys.where((place) => !headings.cells.containsKey(place)));
    }
    final missing = columns.containsValue(kind.keyColumn) ? null : words.titleOf(kind.keyColumn);
    if (unknown.isEmpty && repeated.isEmpty && missing == null) return columns;
    List<TakeOnColumn> named(Set<int> places) => [
      for (final place in places.toList()..sort())
        (letter: xlsxColumnName(place), title: headings.cells[place]?.text ?? ''),
    ];
    throw TakeOnHeadings(headings.number, unknown: named(unknown), repeated: named(repeated), missing: missing);
  }

  /// Looks at every cell before the first value is made: the content that is lost, and the decimal sign of the file.
  void _judge(Map<int, String> columns, List<XlsxRow> rows) {
    final lost = <(TakeOnCell, TakeOnCellProblem)>[];
    for (final row in rows) {
      for (final MapEntry(key: place, value: column) in columns.entries) {
        final cell = row.cells[place];
        if (cell == null) continue;
        final here = TakeOnCell(row.number, words.titleOf(column), cell.text);
        final problem = _problemOf(column, cell);
        if (problem != null) lost.add((here, problem));
        if (TakeOnKind.numbers.contains(column) && cell.kind == XlsxCellKind.text) {
          numbers.hear(here, _withoutPercent(column, cell.text));
        }
      }
    }
    if (lost.isNotEmpty) throw TakeOnLostCells(lost);
    numbers.settle();
  }

  /// What is lost in [cell]. In a column of numbers the server names an error or a shortened number itself; anywhere
  /// else it would be a name, a key or a barcode like any other.
  TakeOnCellProblem? _problemOf(String column, XlsxCell cell) {
    if (cell.kind == XlsxCellKind.unsolved) return TakeOnCellProblem.noResult;
    if (TakeOnKind.numbers.contains(column)) return null;
    if (cell.kind == XlsxCellKind.error || _formulaError.hasMatch(cell.text)) return TakeOnCellProblem.error;
    final digits = cell.text.replaceAll(RegExp('[^0-9]'), '').replaceFirst(RegExp('^0+'), '');
    final cut = cell.isNumber && digits.length > 15;
    return cut || _shortened.hasMatch(cell.text) ? TakeOnCellProblem.digitsLost : null;
  }

  /// The value of [cell] in [column] as the server takes it.
  String _value(String column, XlsxCell cell) {
    if (cell.moment case final moment?) return _shown(cell, moment);
    if (!TakeOnKind.numbers.contains(column)) return words.codeOf(column, cell.text);
    return switch (cell.kind) {
      XlsxCellKind.number => plainTakeOnNumber(cell.text),
      XlsxCellKind.percent => _withoutPercent(column, cell.text),
      XlsxCellKind.text => numbers.read(_withoutPercent(column, cell.text)) ?? cell.text,
      XlsxCellKind.error || XlsxCellKind.unsolved => cell.text,
    };
  }

  /// [text] without the percent sign in the one column that is a percentage.
  static String _withoutPercent(String column, String text) => column == TakeOnKind.percentage && text.endsWith('%')
      ? text.substring(0, text.length - 1).trimRight()
      : text;

  /// A date the way the person can recognise it. A spreadsheet makes the 12th of May of a typed 12.5: as the number
  /// behind it that would be a price of 46154, as a date the server refuses the line and names it.
  static String _shown(XlsxCell cell, DateTime moment) {
    String two(int number) => '$number'.padLeft(2, '0');
    final time = '${two(moment.hour)}:${two(moment.minute)}';
    if (double.parse(cell.text) < 1) return time;
    final day = '${moment.year}-${two(moment.month)}-${two(moment.day)}';
    return moment.hour == 0 && moment.minute == 0 ? day : '$day $time';
  }
}
