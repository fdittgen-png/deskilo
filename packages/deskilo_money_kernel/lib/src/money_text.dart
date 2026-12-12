// SPDX-License-Identifier: AGPL-3.0-or-later
import 'currencies.dart';

/// A stored minor-unit amount as the plain decimal a FILE writes
/// (#2385): no symbol, no grouping, the currency's own grain —
/// 1 250 EUR → `12.50`, 1 250 JPY → `1250`, −5 EUR → `-0.05`.
///
/// This is the only way an export renders money; a screen renders it
/// with `formatMinor` (locale-aware), and nothing else divides by a
/// literal 100. Integer arithmetic, so no double rounding can move a
/// cent.
///
/// [decimalSeparator] is `,` for the French and German formats (FEC,
/// DATEV, the VAT report); [absolute] drops the sign for the formats
/// that carry it in a column of their own (DATEV's Soll/Haben).
String minorToText(
  int minor,
  String currency, {
  String decimalSeparator = '.',
  bool absolute = false,
}) {
  final per = Currencies.minorPerMajor(currency);
  final digits = Currencies.minorDigits(currency);
  final sign = minor < 0 && !absolute ? '-' : '';
  final abs = minor.abs();
  if (digits == 0) return '$sign$abs';
  final fraction = (abs % per).toString().padLeft(digits, '0');
  return '$sign${abs ~/ per}$decimalSeparator$fraction';
}

/// The inverse of [minorToText] (#4938): a plain dot-decimal amount ("12.50", "1250", "-0.125") in [currency]'s minor
/// units, at that currency's own grain. Null when [text] is not such a number, or carries more decimals than
/// [currency] allows (a JPY "12.5", a EUR "1.234"): never rounded. Fewer decimals are padded ("12.5" EUR → 1 250).
int? textToMinor(String text, String currency) {
  final m = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(text.trim());
  if (m == null) return null;
  final digits = Currencies.minorDigits(currency);
  final fraction = m[3] ?? '';
  if (fraction.length > digits) return null;
  final minor = int.parse(m[2]!) * Currencies.minorPerMajor(currency) +
      (digits == 0 ? 0 : int.parse(fraction.padRight(digits, '0')));
  return m[1] == '-' ? -minor : minor;
}
