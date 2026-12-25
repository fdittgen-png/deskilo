// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_xlsx/deskilo_xlsx.dart';

import '../../../core/text/csv.dart';
import '../../../core/text/windows1252.dart';
import 'take_on_file.dart';

/// The rows with content of a file, whichever program saved it, and the visible sheets of it that were not read.
typedef TakeOnTable = ({List<XlsxRow> rows, List<String> otherSheets});

/// Reads the table in [bytes]: a workbook by its first bytes, anything else as text. [known] counts the headings of a
/// row that name a column, which decides between two separators that cut the headings into as many cells.
TakeOnTable readTakeOnTable(List<int> bytes, {required XlsxReadLimits limits, required int Function(XlsxRow) known}) {
  if (_isWorkbook(bytes)) {
    final sheet = _sheetOf(bytes, limits);
    return (rows: [for (final row in sheet.rows) ?_cleaned(row)], otherSheets: sheet.otherSheets);
  }
  if (bytes.length > limits.unpackedBytes) throw const TakeOnTooLarge();
  return (rows: _textRows(_textOf(bytes), limits, known), otherSheets: const []);
}

/// Whether [row] is a note: its first cell begins with a hash and a blank.
bool isTakeOnNote(XlsxRow row) => _note.hasMatch(row.cells[0]?.text ?? '');

final _note = RegExp(r'^#\s');

/// A zip, or the older format of Excel. The letters PK alone are not enough: a column may be called so.
bool _isWorkbook(List<int> bytes) =>
    _begins(bytes, const [0x50, 0x4B, 0x03, 0x04]) ||
    _begins(bytes, const [0x50, 0x4B, 0x05, 0x06]) ||
    _begins(bytes, const [0xD0, 0xCF, 0x11, 0xE0]);

bool _begins(List<int> bytes, List<int> mark) {
  if (bytes.length < mark.length) return false;
  for (final (i, byte) in mark.indexed) {
    if (bytes[i] != byte) return false;
  }
  return true;
}

XlsxTable _sheetOf(List<int> bytes, XlsxReadLimits limits) {
  try {
    return readXlsx(bytes, limits: limits);
  } on XlsxReadException catch (e, st) {
    Error.throwWithStackTrace(switch (e.problem) {
      XlsxReadProblem.notAWorkbook => const TakeOnNoTable(),
      XlsxReadProblem.oldOrLocked => const TakeOnOldOrLocked(),
      XlsxReadProblem.damaged => const TakeOnDamaged(),
      XlsxReadProblem.tooLarge => const TakeOnTooLarge(),
    }, st);
  }
}

/// [row] with its texts trimmed and its line breaks made one kind, without the cells that are blank; null when all are.
XlsxRow? _cleaned(XlsxRow row) {
  final cells = <int, XlsxCell>{};
  for (final MapEntry(key: column, value: cell) in row.cells.entries) {
    if (cell.kind != XlsxCellKind.text) {
      cells[column] = cell;
      continue;
    }
    final text = _cleanText(cell.text);
    if (text.isNotEmpty) cells[column] = XlsxCell(text);
  }
  return cells.isEmpty ? null : XlsxRow(row.number, cells);
}

final _lineBreak = RegExp(r'\r\n?');

/// The database keeps no text with the character 0, which a workbook can hold.
String _cleanText(String text) => text.replaceAll(_lineBreak, '\n').replaceAll('\x00', '').trim();

/// The letters of [bytes]: UTF-16 with its mark, UTF-8 with or without one, otherwise Windows-1252.
String _textOf(List<int> bytes) {
  final little = _begins(bytes, const [0xFF, 0xFE]);
  final text = little || _begins(bytes, const [0xFE, 0xFF])
      ? _utf16(bytes, little ? Endian.little : Endian.big)
      : _utf8(bytes) ?? windows1252Text(bytes);
  // Programs of the DOS age end a text with the character 26.
  final whole = text.endsWith('\x1A') ? text.substring(0, text.length - 1) : text;
  if (_binary.hasMatch(whole) || whole.trimLeft().startsWith('<')) throw const TakeOnNoTable();
  // Windows-1252 has no letter there. Older alphabets do, ü and ì among them, and nothing in the file says which.
  if (_noLetter.hasMatch(whole)) throw const TakeOnUnknownLetters();
  return whole;
}

final _binary = RegExp(r'[\x00-\x08\x0E-\x1F]');
final _noLetter = RegExp(r'[\x80-\x84\x86-\x9F]');

String _utf16(List<int> bytes, Endian endian) {
  if (bytes.length.isOdd) throw const TakeOnDamaged();
  final data = ByteData.sublistView(Uint8List.fromList(bytes));
  return String.fromCharCodes([for (var i = 2; i < bytes.length; i += 2) data.getUint16(i, endian)]);
}

/// [bytes] as UTF-8, or null when they are none.
String? _utf8(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    // trace-exempt: no fault of the file; that it is not UTF-8 is what tells it is of an older alphabet
    return null;
  }
}

final _separatorLine = RegExp('^"?sep=([^"\\r\\n])"?(?:\\r\\n|\\r|\\n|\$)', caseSensitive: false);

/// The rows of [text], under the numbers a spreadsheet shows: a record with a line break inside is one row, a blank one
/// counts, and the line sep= is none, because a spreadsheet does not show it.
List<XlsxRow> _textRows(String text, XlsxReadLimits limits, int Function(XlsxRow) known) {
  final named = _separatorLine.firstMatch(text);
  final body = named == null ? text : text.substring(named.end);
  final separator = named?[1] ?? _separatorOf(body, known);
  final rows = <XlsxRow>[];
  try {
    for (final record in csvRecords(body, separator)) {
      final row = _rowOf(record);
      if (row == null) continue;
      if (rows.length == limits.rows || row.cells.keys.last >= limits.columns) throw const TakeOnTooLarge();
      rows.add(row);
    }
  } on CsvOpenQuote catch (e, st) {
    Error.throwWithStackTrace(TakeOnOpenQuote(e.record), st);
  }
  return rows;
}

/// The separator that cuts the headings of [body] into the most cells; of two, the one with more [known] headings.
String _separatorOf(String body, int Function(XlsxRow) known) {
  var best = ';';
  var most = (0, 0);
  for (final separator in const [';', ',', '\t']) {
    final headings = _headingsOf(body, separator);
    final found = headings == null ? (0, 0) : (headings.cells.length, known(headings));
    if (found.$1 > most.$1 || (found.$1 == most.$1 && found.$2 > most.$2)) {
      best = separator;
      most = found;
    }
  }
  return best;
}

/// The first row of [body] that is no note when [separator] cuts it, or null.
XlsxRow? _headingsOf(String body, String separator) {
  try {
    return csvRecords(body, separator).map(_rowOf).nonNulls.where((row) => !isTakeOnNote(row)).firstOrNull;
  } on CsvOpenQuote {
    // trace-exempt: with this separator a quote stays open, so it is not the one; the reading itself reports a quote
    // that never closes
    return null;
  }
}

/// A value written as ="007", with which programs keep a spreadsheet from taking the zeros away.
final _kept = RegExp(r'^="([^"]*)"$');

XlsxRow? _rowOf(CsvRecord record) => _cleaned(
  XlsxRow(record.number, {
    for (final (column, text) in record.cells.indexed)
      column: XlsxCell(_kept.firstMatch(text.trim())?[1] ?? text),
  }),
);
