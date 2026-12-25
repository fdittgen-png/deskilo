// SPDX-License-Identifier: AGPL-3.0-or-later
import 'xlsx_table.dart';

final _number = RegExp(r'^([+-]?)([0-9]*)(?:\.([0-9]*))?(?:[eE]([+-]?[0-9]{1,4}))?$');

/// The digits Excel keeps and shows; what a file has behind them is how a double is written, not what was typed.
const _significant = 15;

/// [raw] as decimal text with a point and without an exponent, rounded to 15 significant digits, the point moved
/// [shift] places to the right; null when it is no number. It works on the digits, so that no double rounds it again.
String? xlsxDecimal(String raw, {int shift = 0}) {
  final match = _number.firstMatch(raw.trim());
  if (match == null) return null;
  final whole = match[2]!;
  final all = whole + (match[3] ?? '');
  if (all.isEmpty) return null;
  var digits = all.replaceFirst(RegExp('^0+'), '');
  if (digits.isEmpty) return '0';
  // How many of the digits stand before the point; negative for zeros right after it.
  var point = whole.length + int.parse(match[4] ?? '0') + shift - (all.length - digits.length);
  if (point.abs() > 400) return null;
  if (digits.length > _significant) {
    final up = digits.codeUnitAt(_significant) >= 0x35;
    digits = digits.substring(0, _significant);
    if (up) {
      final next = _plusOne(digits);
      point += next.length - digits.length;
      digits = next;
    }
  }
  digits = digits.replaceFirst(RegExp(r'0+$'), '');
  final text = switch (point) {
    <= 0 => '0.${'0' * -point}$digits',
    _ when point >= digits.length => digits.padRight(point, '0'),
    _ => '${digits.substring(0, point)}.${digits.substring(point)}',
  };
  return match[1] == '-' ? '-$text' : text;
}

/// The whole number [digits] plus one, one digit longer when all of them are nines.
String _plusOne(String digits) {
  final kept = digits.replaceFirst(RegExp(r'9+$'), '');
  final zeros = '0' * (digits.length - kept.length);
  if (kept.isEmpty) return '1$zeros';
  return '${kept.substring(0, kept.length - 1)}${int.parse(kept[kept.length - 1]) + 1}$zeros';
}

/// What a number format makes of a number, as far as it changes what the person reads.
class XlsxNumberFormat {
  const XlsxNumberFormat._({this.percent = false, this.date = false, this.zeros = 0});

  /// The format of Excel's own [id] below 164, or of the [code] a workbook brings.
  factory XlsxNumberFormat.of(int id, String? code) {
    if (code == null) return XlsxNumberFormat._(percent: id == 9 || id == 10, date: _dates.any((r) => id >= r.$1 && id <= r.$2));
    final signs = code.replaceAll(_literal, '');
    return XlsxNumberFormat._(
      percent: signs.contains('%'),
      date: _dateSign.hasMatch(signs),
      zeros: _onlyZeros.hasMatch(code) ? code.length : 0,
    );
  }

  /// The format of a cell that names none.
  static const plain = XlsxNumberFormat._();

  /// The formats of dates and times Excel numbers itself, the East Asian ones among them.
  static const _dates = [(14, 22), (27, 36), (45, 47), (50, 58)];

  /// What a format shows as it stands: quoted text, an escaped sign, the width of one, and colours, currencies and
  /// conditions in brackets, but for [h], [m] and [s], which count hours past a day.
  static final _literal = RegExp(r'"[^"]*"|\\.|[_*].|\[(?!(?:h+|m+|s+)\])[^\]]*\]', caseSensitive: false);
  static final _dateSign = RegExp('[ymdhs]', caseSensitive: false);
  static final _onlyZeros = RegExp(r'^0{2,}$');

  /// Whether the number is shown as a percentage, a hundred times what it is.
  final bool percent;

  /// Whether the number is shown as a date or a time.
  final bool date;

  /// How many digits it is filled up to with zeros in front; 0 when it is not.
  final int zeros;

  /// The cell a person sees for the stored number [raw], or null when it is no number. [from1904] is the calendar of
  /// workbooks that began in Excel for Mac.
  XlsxCell? cell(String raw, {required bool from1904}) {
    final text = xlsxDecimal(raw, shift: percent ? 2 : 0);
    if (text == null) return null;
    if (percent) return XlsxCell('$text%', kind: XlsxCellKind.percent);
    final whole = !text.contains('.') && !text.startsWith('-');
    return XlsxCell(
      whole ? text.padLeft(zeros, '0') : text,
      kind: XlsxCellKind.number,
      moment: date ? _moment(double.parse(text), from1904) : null,
    );
  }

  /// The moment [days] after the calendar's first day. Excel counts a 29th of February 1900 that never was, so the days
  /// before it start one later.
  static DateTime? _moment(double days, bool from1904) {
    if (days < 0 || days >= 2958466) return null;
    final first = from1904 ? DateTime.utc(1904) : DateTime.utc(1899, 12, days < 60 ? 31 : 30);
    return first.add(Duration(seconds: (days * Duration.secondsPerDay).round()));
  }
}
