// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S8 -- a day typed into Me's command bar: an ISO date (2026-12-15), or the person's own short date with or
// without its year (15/12/2026, 15/12 in French; 12/15 in American English), and the day as Me's addresses write it
// (`?day=2026-12-15`). Pure Dart.
//
// #5236 -- a date that does not exist (2026-02-31, 29/02 in a year that has none) is never normalised into another
// day: it reads as an invalid date, told apart from a text that is no date at all.
import 'package:intl/intl.dart';

/// What a typed text names as a day.
sealed class MeDayReading {
  const MeDayReading();
}

/// A day that exists.
final class MeDayFound extends MeDayReading {
  const MeDayFound(this.day);
  final DateTime day;
}

/// A text shaped as a date whose day does not exist in the calendar.
final class MeDayImpossible extends MeDayReading {
  const MeDayImpossible();
}

abstract final class MeTypedDay {
  /// The day [text] names in [locale]; a short date without a year is in [year]. Null when it names none, or none
  /// that exists ([reading] tells the two apart).
  static DateTime? read(String text, String locale, {required int year}) => switch (reading(text, locale, year: year)) {
        MeDayFound(:final day) => day,
        _ => null,
      };

  /// What [text] names in [locale]: a day, a date that does not exist, or (null) no date at all.
  static MeDayReading? reading(String text, String locale, {required int year}) {
    final t = text.trim();
    if (t.length < 3 || !t.contains(RegExp('[0-9]'))) return null;
    final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(t);
    if (iso != null) {
      return _civil(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
    }
    final full = DateFormat.yMd(locale).tryParseStrict(t);
    if (full != null) return MeDayFound(full);
    final short = _yearless(t, locale);
    if (short != null) return _civil(year, short.$1, short.$2);
    // shaped like the locale's short date (digits and its own separator only) yet no day: a date that does not exist
    final sep = RegExp.escape(_separator(DateFormat.yMd(locale).pattern ?? 'M/d/y'));
    return RegExp('^\\d{1,4}$sep\\d{1,2}($sep\\d{0,4})?\$').hasMatch(t) ? const MeDayImpossible() : null;
  }

  /// The day an address names (`?day=2026-12-15`); null for anything else, a day that does not exist included.
  static DateTime? ofAddress(String text) => switch (reading(text, 'en', year: 2000)) {
        MeDayFound(:final day) when RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text.trim()) => day,
        _ => null,
      };

  /// [day] as an address writes it: `2026-12-15`.
  static String address(DateTime day) => DateFormat('yyyy-MM-dd').format(day);

  /// The year, month and day as a day of the calendar, never carried into the next month.
  static MeDayReading _civil(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1) return const MeDayImpossible();
    final day = DateTime(y, m, d);
    return day.year == y && day.month == m && day.day == d ? MeDayFound(day) : const MeDayImpossible();
  }

  /// The month and day of a short date without its year, in the order [locale] writes them: read without a year, so
  /// 29/02 is not refused for the parser's own year before the intended one is attached.
  static (int, int)? _yearless(String t, String locale) {
    final pattern = DateFormat.Md(locale).pattern ?? 'M/d';
    // the locale's own separator only: `1-2` in a French search is no date
    final separator = _separator(pattern);
    final m = RegExp('^(\\d{1,2})${RegExp.escape(separator)}(\\d{1,2})\\.?\$').firstMatch(t);
    if (m == null) return null;
    final monthFirst = pattern.indexOf('M') < pattern.indexOf('d');
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    return monthFirst ? (a, b) : (b, a);
  }

  /// The character a locale's numeric date pattern puts between its fields.
  static String _separator(String pattern) => RegExp('[^Mdy]').firstMatch(pattern)?[0] ?? '/';
}
