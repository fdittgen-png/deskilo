// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the FatturaPA schema writes a number, a date and a text: the shapes its simple types ask for.

/// [minor] units as a decimal text with [exponent] places.
String sdiDecimal(int minor, int exponent) {
  final sign = minor < 0 ? '-' : '';
  final abs = minor.abs();
  if (exponent == 0) return '$sign$abs';
  var per = 1;
  for (var i = 0; i < exponent; i++) {
    per *= 10;
  }
  final fraction = (abs % per).toString().padLeft(exponent, '0');
  return '$sign${abs ~/ per}.$fraction';
}

/// The day of [value], as the schema writes a date.
String sdiDate(DateTime value) => value.toIso8601String().split('T').first;

/// RateType: always two decimals ('22.00', '0.00').
String sdiRate(double percent) => percent.toStringAsFixed(2);

/// [text] with two places where it has none ('3' is '3.00').
String sdiTwoDecimals(String text) => text.contains('.') ? text : '$text.00';

/// An exact decimal text with at least two places ('0.75' stays, '3' is
/// '3.00', '0.5' is '0.50'); the commercial contract keeps at most six.
String sdiAtLeastTwo(String text) {
  final dot = text.indexOf('.');
  if (dot < 0) return '$text.00';
  final places = text.length - dot - 1;
  return places >= 2 ? text : '$text${'0' * (2 - places)}';
}

/// Latin-1 text on one line, cut to [max]; [empty] when nothing is left
/// (the schema refuses an empty element).
String sdiLatin(String text, int max, String empty) {
  final line = String.fromCharCodes(
    text
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .runes
        .map((r) => r <= 0xFF ? r : 0x3F),
  );
  if (line.isEmpty) return empty;
  return line.length > max ? line.substring(0, max) : line;
}

/// Basic-latin only (Numero, IdDocumento), cut to [max].
String sdiBasic(String text, int max) {
  final line = String.fromCharCodes(
    text.trim().runes.map((r) => r < 0x80 && r >= 0x20 ? r : 0x3F),
  );
  return line.length > max ? line.substring(0, max) : line;
}
