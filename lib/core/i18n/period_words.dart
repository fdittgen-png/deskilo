// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A period and a day as the server writes them ('2026-05', '2026-05-13'), read for a person: neither is ever shown as it is
// written.
import 'package:intl/intl.dart';

/// A day as the server writes it ('2026-05-13'), and nothing more.
final isoDayText = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// A month as the server writes it, with or without its first day ('2026-05', '2026-05-01'), and nothing more.
final _isoMonthText = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])(-\d{2})?$');

/// A month of the server in words ('July 2026', 'juillet 2026'), or null when [period] is not one: a title somebody typed
/// that only begins with a date stays the title it is.
String? monthInWords(String? locale, String period) {
  final said = _isoMonthText.firstMatch(period);
  if (said == null) return null;
  return DateFormat.yMMMM(locale).format(DateTime(int.parse(said.group(1)!), int.parse(said.group(2)!)));
}
