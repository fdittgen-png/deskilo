// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/format/decimal_input.dart';
import 'take_on_file.dart';

/// The sign a number has before its decimals, with a format in which it has.
enum _Sign {
  point('en'),
  comma('de');

  const _Sign(this.locale);

  final String locale;
}

final _blanks = RegExp("[\\s'’]");
final _digitsAndSigns = RegExp(r'^[0-9.,]+$');
final _groupOrDecimals = RegExp(r'^[1-9][0-9]{0,2}[.,][0-9]{3}$');

/// Reads the numbers a person typed as text. One file has one decimal sign: 1.234 is 1234 beside a 12,5, and only when
/// no number of the file settles it does the person's own format.
class TakeOnNumbers {
  /// Numbers of a person whose format is [locale].
  TakeOnNumbers(this.locale);

  /// The person's format.
  final String locale;

  final _points = <TakeOnCell>[];
  final _commas = <TakeOnCell>[];
  final _open = <TakeOnCell>[];

  /// Hears [text], the number in [cell], before any of them is read.
  void hear(TakeOnCell cell, String text) {
    switch (_signOf(text)) {
      case _Sign.point:
        _points.add(cell);
      case _Sign.comma:
        _commas.add(cell);
      case null when _isOpen(text):
        _open.add(cell);
      case null:
    }
  }

  /// Refuses a file that has both signs and a number that could have either: whichever way it were read, it could be a
  /// thousand times too much. Without such a number every one can be read, whatever its sign.
  void settle() {
    if (_points.isNotEmpty && _commas.isNotEmpty && _open.isNotEmpty) {
      throw TakeOnMixedDecimals(points: _points, commas: _commas, open: _open);
    }
  }

  /// The numbers nothing in the file explains.
  List<TakeOnCell> get readByFormat => _points.isEmpty && _commas.isEmpty ? _open : const [];

  /// The number [text] is, with a point and without grouping, or null when it is none.
  String? read(String text) {
    final sign = _signOf(text) ?? (_commas.isNotEmpty ? _Sign.comma : _points.isNotEmpty ? _Sign.point : null);
    final number = decimalTextFromInput(text, locale: sign?.locale ?? locale);
    return number == null ? null : plainTakeOnNumber(number);
  }

  static String _bare(String text) => text.replaceAll(_blanks, '');

  static bool _isOpen(String text) => _groupOrDecimals.hasMatch(_bare(text));

  /// The sign that must be the decimal one in [text], or null when it is no number or does not say.
  static _Sign? _signOf(String text) {
    final bare = _bare(text);
    if (!_digitsAndSigns.hasMatch(bare) || _isOpen(bare)) return null;
    final points = '.'.allMatches(bare).length;
    final commas = ','.allMatches(bare).length;
    if (points + commas == 0) return null;
    final sign = switch ((points, commas)) {
      (0, 1) => _Sign.comma,
      (1, 0) => _Sign.point,
      // One sign several times groups the thousands, so the other one is left for the decimals.
      (0, _) => _Sign.point,
      (_, 0) => _Sign.comma,
      _ => bare.lastIndexOf('.') > bare.lastIndexOf(',') ? _Sign.point : _Sign.comma,
    };
    return decimalTextFromInput(bare, locale: sign.locale) == null ? null : sign;
  }
}

/// [number], a decimal text with a point, as the server takes one: a digit before the point, decimals behind it or no
/// point, and no zeros in front.
String plainTakeOnNumber(String number) {
  var text = number.replaceFirst(RegExp('^0+(?=[0-9])'), '');
  if (text.startsWith('.')) text = '0$text';
  return text.endsWith('.') ? text.substring(0, text.length - 1) : text;
}
