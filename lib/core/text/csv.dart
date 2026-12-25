// SPDX-License-Identifier: AGPL-3.0-or-later

/// One CSV cell writer for every file the app exports (#2385). It lives in the
/// standards package since #3333 (the country add-ons share ONE copy); this
/// library keeps the application's callers where they were. The one reader of
/// a CSV file a person brings stands here too: [csvRecords].
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show Currencies;

import '../failure/app_failure.dart' show TypedRefusal;

export 'package:deskilo_jurisdiction_standards/deskilo_jurisdiction_standards.dart'
    show CsvDialect, csvCell, csvText;

/// [minor] units of [currency] as a plain decimal number (`-12.50`), in
/// the currency's own exponent, never a universal /100: the one way an
/// exported CSV writes an amount.
String csvAmount(int minor, String currency) {
  final digits = Currencies.minorDigits(currency);
  if (digits == 0) return '$minor';
  final sign = minor < 0 ? '-' : '';
  final text = minor.abs().toString().padLeft(digits + 1, '0');
  final cut = text.length - digits;
  return '$sign${text.substring(0, cut)}.${text.substring(cut)}';
}

/// One record of a CSV file.
class CsvRecord {
  /// Record [number], which starts on [line], with its [cells].
  const CsvRecord(this.number, this.line, this.cells);

  /// Its place in the file from 1, blank records counted: the row a spreadsheet shows it in.
  final int number;

  /// The line of the file it starts on, from 1. It is past [number] once a value before it had a line break.
  final int line;

  /// The values, without the quotes around them.
  final List<String> cells;
}

/// A quote that opens in record [record], on line [line] of the file, and is never closed.
class CsvOpenQuote implements TypedRefusal {
  /// The refusal of everything from this record on.
  const CsvOpenQuote({required this.record, required this.line});

  /// The number of the record, blank ones counted.
  final int record;

  /// The line the record starts on.
  final int line;

  @override
  String toString() => 'CsvOpenQuote(record $record, line $line)';
}

/// The records of [text], one after the other as they are asked for: values between [separator]s, a value in quotes with
/// separators, line breaks and doubled quotes inside. Blank records are records. The iteration throws a [CsvOpenQuote]
/// at the end of a text whose last quote is open.
///
/// A quote opens at the start of a value only, as in a spreadsheet: in Monitor 24" it is a sign for inches.
/// [quotesAnywhere] opens one wherever it stands.
Iterable<CsvRecord> csvRecords(String text, String separator, {bool quotesAnywhere = false}) =>
    _CsvReader(text, separator, quotesAnywhere: quotesAnywhere).records();

/// The scan behind [csvRecords], character by character.
class _CsvReader {
  _CsvReader(this.text, this.separator, {required this.quotesAnywhere});

  final String text;
  final String separator;
  final bool quotesAnywhere;

  var _cells = <String>[];
  final _cell = StringBuffer();
  // Whether the value being read has had its quotes: after them a quote is a sign like any other.
  var _wasQuoted = false;
  var _record = 1;
  var _line = 1;
  var _start = 1;

  Iterable<CsvRecord> records() sync* {
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (quoted) {
        (i, quoted) = _inQuotes(i, ch);
      } else if (ch == '"' && (quotesAnywhere || (_cell.isEmpty && !_wasQuoted))) {
        quoted = _wasQuoted = true;
      } else if (ch == separator) {
        _endCell();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && _next(i) == '\n') i++;
        yield _endRecord();
      } else {
        _cell.write(ch);
      }
    }
    if (quoted) throw CsvOpenQuote(record: _record, line: _start);
    if (_cell.isNotEmpty || _cells.isNotEmpty) yield _endRecord();
  }

  String? _next(int i) => i + 1 < text.length ? text[i + 1] : null;

  /// One character inside quotes: a doubled quote is a quote, a single one closes them. Returns where the scan resumes
  /// and whether still quoted.
  (int, bool) _inQuotes(int i, String ch) {
    if (ch != '"') {
      if (ch == '\n') _line++;
      _cell.write(ch);
      return (i, true);
    }
    if (_next(i) == '"') {
      _cell.write('"');
      return (i + 1, true);
    }
    return (i, false);
  }

  void _endCell() {
    _cells.add(_cell.toString());
    _cell.clear();
    _wasQuoted = false;
  }

  CsvRecord _endRecord() {
    _endCell();
    final record = CsvRecord(_record++, _start, _cells);
    _cells = [];
    _start = ++_line;
    return record;
  }
}
