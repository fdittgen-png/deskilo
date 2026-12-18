// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S8 -- a day typed into Me's command bar: an ISO date (2026-12-15), or the person's own short date with or
// without its year (15/12/2026, 15/12 in French; 12/15 in American English), and the day as Me's addresses write it
// (`?day=2026-12-15`). Pure Dart.
import 'package:intl/intl.dart';

abstract final class MeTypedDay {
  /// The day [text] names in [locale]; a short date without a year is in [year]. Null when it names none.
  static DateTime? read(String text, String locale, {required int year}) {
    final t = text.trim();
    if (t.length < 3 || !t.contains(RegExp('[0-9]'))) return null;
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return DateTime.tryParse(t);
    for (final (format, withYear) in [
      (DateFormat.yMd(locale), true),
      (DateFormat.Md(locale), false),
    ]) {
      final d = format.tryParseStrict(t);
      if (d != null) return withYear ? d : DateTime(year, d.month, d.day);
    }
    return null;
  }

  /// [day] as an address writes it: `2026-12-15`.
  static String address(DateTime day) => DateFormat('yyyy-MM-dd').format(day);
}
