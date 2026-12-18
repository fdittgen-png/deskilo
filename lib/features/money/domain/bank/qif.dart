// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- Quicken Interchange Format, the plain export many banks still offer: a `!Type:Bank` (or `CCard`, `Cash`)
// header, then one record per movement of lines starting with a letter (D the date, T or U the amount, P the payee,
// M the memo, N the number) and closed by `^`. A QIF names no account and no currency: they are the account the person
// imports into. Its dates are day first or month first: the file says which when a day is over 12; otherwise the
// order the person reads dates in. Pure Dart.
import 'bank_statement.dart';
import 'bank_values.dart';
import 'structured_reference.dart';

/// What a QIF needs from outside the file: the account it is of, its currency, and the date order to read an
/// ambiguous date in.
typedef BankQifReading = ({String account, String currency, bool dayFirst});

/// The statement a QIF [text] carries, of [reading]'s account.
BankStatement readQif(String text, BankQifReading reading) {
  final lines = text.split(RegExp(r'\r?\n'));
  final header = lines
      .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '')
      .trim();
  if (!RegExp(
    r'^!Type:(Bank|CCard|Cash|Oth [AL])',
    caseSensitive: false,
  ).hasMatch(header)) {
    throw BankFileException(BankFileProblem.malformed, line: 1, detail: header);
  }
  final records = <Map<String, String>>[];
  final at = <int>[];
  var current = <String, String>{};
  for (final (i, raw) in lines.indexed) {
    final l = raw.trimRight();
    if (l.isEmpty || l.startsWith('!')) continue;
    if (l.startsWith('^')) {
      if (current.isNotEmpty) records.add(current);
      current = {};
      continue;
    }
    if (current.isEmpty) at.add(i + 1);
    current.putIfAbsent(
      _codes[l[0]] ?? l[0],
      () => l.substring(1).trim(),
    );
  }
  if (current.isNotEmpty) records.add(current);
  final dayFirst = _dayFirst([
    for (final r in records) r['D'] ?? '',
  ], reading.dayFirst);
  final currency = bankCurrency(reading.currency);
  return BankStatement(
    format: BankFileFormat.qif,
    account: reading.account,
    currency: currency,
    lines: [
      for (final (i, r) in records.indexed)
        _lineOf(
          r,
          position: i + 1,
          line: i < at.length ? at[i] : null,
          currency: currency,
          dayFirst: dayFirst,
        ),
    ],
  );
}

BankLine _lineOf(
  Map<String, String> r, {
  required int position,
  required int? line,
  required String currency,
  required bool dayFirst,
}) {
  final day = _day(r['D'] ?? '', dayFirst: dayFirst, line: line);
  final memo = r['M'] ?? '';
  return BankLine(
    position: position,
    bookingDate: day,
    valueDate: day,
    amountCents: _amount(r['T'] ?? r['U'] ?? '', currency, line),
    currency: currency,
    transactionId: r['N'] ?? '',
    counterpartyName: r['P'] ?? '',
    reference: structuredReferenceIn(memo) ?? '',
    remittance: memo,
  );
}

/// The field letters a QIF record uses, written in either case.
const _codes = {'d': 'D', 't': 'T', 'u': 'U', 'p': 'P', 'm': 'M', 'n': 'N'};

final _date = RegExp(
  r"^(\d{1,2})\s*[/.\-]\s*(\d{1,2})\s*[/.\-']\s*(\d{2}|\d{4})$",
);

/// Whether the dates of the file are day first: a first part over 12 says yes, a second over 12 says no; otherwise
/// [fallback].
bool _dayFirst(List<String> dates, bool fallback) {
  for (final d in dates) {
    final m = _date.firstMatch(d.trim());
    if (m == null) continue;
    if (int.parse(m.group(1)!) > 12) return true;
    if (int.parse(m.group(2)!) > 12) return false;
  }
  return fallback;
}

DateTime _day(String text, {required bool dayFirst, required int? line}) {
  final m = _date.firstMatch(text.trim());
  if (m == null) {
    throw BankFileException(BankFileProblem.badDate, line: line, detail: text);
  }
  final a = int.parse(m.group(1)!);
  final b = int.parse(m.group(2)!);
  final y = m.group(3)!;
  final year = y.length == 2 ? 2000 + int.parse(y) : int.parse(y);
  return dayFirst
      ? bankDay(year, b, a, line: line)
      : bankDay(year, a, b, line: line);
}

/// A QIF amount: spaces and apostrophes group thousands; the last point or comma is the radix when two digits or fewer
/// follow it, the other a grouping.
int _amount(String text, String currency, int? line) {
  final t = text.trim().replaceAll(RegExp("[\\s'\u00A0\u202F]"), '');
  final last = t.lastIndexOf(RegExp('[.,]'));
  final radix = last >= 0 && t.length - last - 1 <= 2 ? t[last] : '.';
  final grouping = radix == '.' ? ',' : '.';
  return bankAmount(
    t.replaceAll(grouping, ''),
    currency,
    line: line,
    decimalSeparator: radix,
  );
}
