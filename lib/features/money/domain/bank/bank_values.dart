// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The values every bank file parser reads the same way: an amount as an
// exact number of the currency's minor units (never a double), a calendar
// day that really exists, an ISO 4217 code. A value that is not one of
// these refuses the whole file with the problem named. Pure Dart.
import 'dart:convert';

import 'package:meta/meta.dart';

import 'bank_statement.dart';

/// The ISO 4217 minor-unit exponents that are not 2. Not a choice: the
/// standard fixes them.
@visibleForTesting
abstract final class CurrencyExponents {
  /// The exponent of every currency the map does not name.
  static const int standard = 2;

  static const Map<String, int> nonStandard = {
    'BHD': 3,
    'CLP': 0,
    'IQD': 3,
    'ISK': 0,
    'JOD': 3,
    'JPY': 0,
    'KRW': 0,
    'KWD': 3,
    'LYD': 3,
    'OMR': 3,
    'TND': 3,
    'VND': 0,
  };

  /// The minor-unit exponent of [currency].
  static int of(String currency) => nonStandard[currency] ?? standard;
}

/// The most integer digits an amount may carry: beyond it the figure is not
/// a bank movement and would overflow the stored integer.
const int _maxIntegerDigits = 13;

final _ccy = RegExp(r'^[A-Z]{3}$');
final _plain = RegExp(r'^(\d+)(?:\.(\d*))?$');

/// [code] upper-cased when it is an ISO 4217 code; refuses the file
/// otherwise.
String bankCurrency(String code, {int? line}) {
  final c = code.trim().toUpperCase();
  if (!_ccy.hasMatch(c)) {
    throw BankFileException(
      BankFileProblem.badCurrency,
      line: line,
      detail: code,
    );
  }
  return c;
}

/// [text] in minor units of [currency]: an optional sign, digits and
/// [decimalSeparator]. Only where the format allows digit grouping
/// ([grouping]: a spreadsheet) are spaces, apostrophes and the other
/// separator read as thousands groups; elsewhere they refuse the file, so a
/// comma is never mistaken for a grouper. Decimals beyond the currency's
/// exponent must be zeros.
int bankAmount(
  String text,
  String currency, {
  int? line,
  String decimalSeparator = '.',
  bool grouping = false,
}) {
  BankFileException bad() =>
      BankFileException(BankFileProblem.badAmount, line: line, detail: text);
  var s = text.trim();
  var negative = false;
  if (s.startsWith('-') || s.startsWith('+')) {
    negative = s.startsWith('-');
    s = s.substring(1).trim();
  }
  if (grouping) {
    final group = decimalSeparator == ',' ? '.' : ',';
    s = s.replaceAll(RegExp("[ '  ]"), '').replaceAll(group, '');
  }
  if (decimalSeparator != '.') {
    if (s.contains('.')) throw bad();
    s = s.replaceAll(decimalSeparator, '.');
  }
  final m = _plain.firstMatch(s);
  if (m == null) throw bad();
  final whole = m.group(1)!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (whole.length > _maxIntegerDigits) throw bad();
  final exponent = CurrencyExponents.of(currency);
  var fraction = m.group(2) ?? '';
  if (fraction.length > exponent) {
    if (fraction.substring(exponent).replaceAll('0', '').isNotEmpty) {
      throw bad();
    }
    fraction = fraction.substring(0, exponent);
  }
  final units = int.parse('$whole${fraction.padRight(exponent, '0')}');
  return negative ? -units : units;
}

/// The day [year]-[month]-[day] at UTC midnight; refuses the file when it
/// is not a calendar day.
DateTime bankDay(int year, int month, int day, {int? line}) {
  final d = DateTime.utc(year, month, day);
  if (d.year != year || d.month != month || d.day != day) {
    throw BankFileException(
      BankFileProblem.badDate,
      line: line,
      detail: '$year-$month-$day',
    );
  }
  return d;
}

/// An ISO day (`YYYY-MM-DD`, optionally followed by a time) as written, the
/// time and its offset ignored: the bank's own calendar day.
DateTime bankIsoDay(String text, {int? line}) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text.trim());
  if (m == null) {
    throw BankFileException(BankFileProblem.badDate, line: line, detail: text);
  }
  return bankDay(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
    line: line,
  );
}

/// [iban] upper-cased without spaces.
String compactIban(String iban) =>
    iban.replaceAll(RegExp(r'\s'), '').toUpperCase();

/// [bytes] as text: UTF-8 without its byte-order mark; when they are not
/// UTF-8 and [latin1Fallback] holds (the fixed-record formats older bank
/// systems still write in ISO 8859-1), Latin-1. Otherwise the file is
/// refused.
String bankText(List<int> bytes, {required bool latin1Fallback}) {
  const bom = [0xEF, 0xBB, 0xBF];
  final body =
      bytes.length >= bom.length &&
          bytes[0] == bom[0] &&
          bytes[1] == bom[1] &&
          bytes[2] == bom[2]
      ? bytes.sublist(bom.length)
      : bytes;
  try {
    return utf8.decode(body);
  } on FormatException catch (e, st) {
    if (latin1Fallback) return latin1.decode(body);
    Error.throwWithStackTrace(
      BankFileException(BankFileProblem.malformed, detail: e.message),
      st,
    );
  }
}

/// #5067 -- [bytes] in Windows-1252, the charset older French and German bank exports declare (`CHARSET:1252`): Latin-1
/// but for 0x80-0x9F, where it has the euro sign, typographic quotes and dashes. A byte it leaves undefined reads as
/// Latin-1 does.
@visibleForTesting
String windows1252Text(List<int> bytes) {
  const high = <int, int>{
    0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026, 0x86: 0x2020, 0x87: 0x2021, //
    0x88: 0x02C6, 0x89: 0x2030, 0x8A: 0x0160, 0x8B: 0x2039, 0x8C: 0x0152, 0x8E: 0x017D, 0x91: 0x2018, //
    0x92: 0x2019, 0x93: 0x201C, 0x94: 0x201D, 0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014, 0x98: 0x02DC, //
    0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A, 0x9C: 0x0153, 0x9E: 0x017E, 0x9F: 0x0178,
  };
  return String.fromCharCodes([for (final b in bytes) high[b] ?? b]);
}

/// #5067 -- an OFX file as text, by the charset it declares: an OFX 1.x header `CHARSET:1252` (or `ISO-8859-1`), an OFX
/// 2.x `encoding="windows-1252"`, read so unless its bytes are UTF-8; otherwise UTF-8, and a file that is not UTF-8
/// read as Windows-1252, as the other legacy formats fall back to their old charset.
String ofxText(List<int> bytes) {
  final head = latin1.decode(bytes.length > 512 ? bytes.sublist(0, 512) : bytes, allowInvalid: true).toUpperCase();
  final declared = RegExp(r'CHARSET:\s*([A-Z0-9-]+)').firstMatch(head)?.group(1) ??
      RegExp(r'ENCODING="([A-Z0-9-]+)"').firstMatch(head)?.group(1) ??
      '';
  final windows = declared == '1252' || declared == 'WINDOWS-1252' || declared == 'CP1252';
  if (windows || declared == 'ISO-8859-1' || declared == '8859-1' || declared == 'LATIN1') {
    // #5136 -- some exports declare the old charset and are written in UTF-8: read by the header, every accent came
    // out as two wrong letters. Bytes above ASCII that are all valid UTF-8 are UTF-8; an accented text in the old
    // charset is not (its accent is one byte, followed by a letter).
    if (bytes.any((b) => b > 0x7F)) {
      final unicode = utf8.decode(bytes, allowMalformed: true);
      if (!unicode.contains('\uFFFD')) return unicode;
    }
    return windows ? windows1252Text(bytes) : latin1.decode(bytes);
  }
  const bom = [0xEF, 0xBB, 0xBF];
  final body = bytes.length >= 3 && bytes[0] == bom[0] && bytes[1] == bom[1] && bytes[2] == bom[2]
      ? bytes.sublist(3)
      : bytes;
  final text = utf8.decode(body, allowMalformed: true);
  return text.contains('\uFFFD') ? windows1252Text(body) : text;
}
