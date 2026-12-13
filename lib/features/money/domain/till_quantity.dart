// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- a quantity at the till is an exact decimal: up to twelve whole digits and six decimals, above zero, kept as
// TEXT so a weighed 0.350 kg is never a float. The server reads the same shape (`^[0-9]{1,12}(\.[0-9]{1,6})?$`).
//
// #4942 -- every step on quantities and amounts is exact: sums and products are taken as BigInt, so nothing wraps on a 64-bit
// VM, and an amount is only turned back into an int when it is at most [tillAmountMax], the largest whole number the web holds
// exactly. A sum that leaves the quantity range, or an amount above that, is refused (null), never rounded or wrapped.

import 'dart:math' as math;

import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/format/decimal_input.dart';

final RegExp _quantityShape = RegExp(r'^[0-9]{1,12}(\.[0-9]{1,6})?$');

/// The decimals a till quantity keeps, and one whole unit in that many places (millionths).
const int tillQuantityDecimals = 6;
final int tillQuantityScale = math.pow(10, tillQuantityDecimals).toInt();

/// [typed] as the exact quantity text the server takes (a comma reads as the point), or null when it is not above
/// zero or has more than six decimals.
String? tillQuantityOf(String typed) {
  final read = exactQuantityFromInput(typed.trim(), grouping: false).value;
  if (read == null || read.micro <= BigInt.zero || read.micro >= _ceiling) return null;
  return read.text;
}

/// #4942 -- the largest amount (in minor units) a line or a total holds: 2^53 - 1, exact on the VM and on the web alike.
@visibleForTesting
const int tillAmountMax = 9007199254740991;
final BigInt _amountMax = BigInt.from(tillAmountMax);

/// Twelve whole digits, the most a quantity holds.
final BigInt _ceiling = BigInt.from(10).pow(12) * BigInt.from(tillQuantityScale);

/// [a] plus [b], both quantity texts, exactly; null when either is not a quantity or the sum is not one (#4942: twelve whole
/// digits at most, above zero), so a basket that cannot take it stays as it was.
String? tillQuantitySum(String a, String b) {
  if (!_quantityShape.hasMatch(a) || !_quantityShape.hasMatch(b)) return null;
  final sum = _units(a) + _units(b);
  if (sum <= BigInt.zero || sum >= _ceiling) return null;
  return _text(sum);
}

/// A quantity in millionths: whole and fraction read from the text, no floating point.
BigInt _units(String text) {
  final parts = text.split('.');
  final fraction = parts.length == 2 ? parts[1].padRight(6, '0') : '000000';
  return BigInt.parse(parts[0]) * _scale + BigInt.parse(fraction);
}

final BigInt _scale = BigInt.from(tillQuantityScale);

/// The shortest exact text of [units]: `1`, `0.35`, `12.5`.
String _text(BigInt units) {
  final whole = units ~/ _scale;
  final fraction = (units % _scale).toString().padLeft(tillQuantityDecimals, '0').replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? '$whole' : '$whole.$fraction';
}

/// What [unitMinor] (minor units of one unit) times [quantity] (an exact quantity text) comes to, rounded half up once;
/// null when [quantity] is not a quantity, or (#4942) when the line is above [tillAmountMax]. The server rounds a line the same
/// way (`half_up_per_line`): a half goes away from zero.
int? tillLineAmount(int unitMinor, String quantity) {
  if (!_quantityShape.hasMatch(quantity)) return null;
  final scaled = BigInt.from(unitMinor) * _units(quantity);
  final half = _scale ~/ BigInt.two;
  final amount = scaled.isNegative ? -((-scaled + half) ~/ _scale) : (scaled + half) ~/ _scale;
  return amount.abs() > _amountMax ? null : amount.toInt();
}

/// #4942 -- [amounts] added exactly; null when the total is above [tillAmountMax] (or below its negative).
int? tillAmountSum(Iterable<int> amounts) {
  final sum = amounts.fold(BigInt.zero, (a, x) => a + BigInt.from(x));
  return sum.abs() > _amountMax ? null : sum.toInt();
}

/// #4574 -- the quantity [unitMinor] (minor units of one unit) sells at for [askedMinor], the amount a customer asks of a
/// weighed item: the fewest decimals, up to six, whose line ([tillLineAmount]) comes to the amount asked, else the
/// six-decimal one (its line within a minor unit of it, which the till states). Null when either is not above zero or no
/// quantity holds it. The server computes the same (`counter_quantity_for_amount`).
String? tillQuantityForAmount(int unitMinor, int askedMinor) {
  if (unitMinor <= 0 || askedMinor <= 0) return null;
  final unit = BigInt.from(unitMinor);
  final asked = BigInt.from(askedMinor);
  final two = BigInt.two;
  var q = BigInt.zero;
  var scale = BigInt.one;
  for (var d = 0; d <= 6; d++) {
    scale = BigInt.from(10).pow(d);
    q = (asked * scale * two + unit) ~/ (unit * two); // asked / unit at d decimals, half up
    if (q > BigInt.zero && (unit * q * two + scale) ~/ (scale * two) == asked) break;
  }
  if (q <= BigInt.zero) return null;
  final units = q * BigInt.from(tillQuantityScale) ~/ scale;
  if (units >= _ceiling) return null;
  return _text(units);
}

/// The cash a customer may hand over for [totalMinor], from the currency's own decimal structure and not a table of
/// notes: the amount itself, then the total rounded up to the next whole 1, 2, 5, 10, 20, 50, 100... units of the
/// currency, the nearest first, without repeats; at most [count] amounts. [minorDigits] is the currency's decimals.
///
/// #4511 -- with the currency's [notes] (smallest first), the amount, then the total rounded up to the next whole note
/// of each value: what a customer hands over in the notes that exist.
List<int> tillCashSuggestions(int totalMinor, {required int minorDigits, int count = 4, List<int> notes = const []}) {
  if (totalMinor <= 0 || minorDigits < 0 || count < 1) return const [];
  if (notes.isNotEmpty) {
    final out = <int>[totalMinor];
    for (final note in notes) {
      if (out.length == count) break;
      final up = ((totalMinor + note - 1) ~/ note) * note;
      if (!out.contains(up)) out.add(up);
    }
    return out..sort();
  }
  var unit = 1;
  for (var i = 0; i < minorDigits; i++) {
    unit *= 10;
  }
  final out = <int>[totalMinor];
  // 1-2-5 steps of a whole currency unit, up to a thousand times the total's own size
  var decade = 1;
  while (out.length < count && decade <= totalMinor * 10) {
    for (final step in const [1, 2, 5]) {
      final size = step * decade * unit;
      final up = ((totalMinor + size - 1) ~/ size) * size;
      if (!out.contains(up)) out.add(up);
      if (out.length == count) break;
    }
    decade *= 10;
  }
  out.sort();
  return out;
}
