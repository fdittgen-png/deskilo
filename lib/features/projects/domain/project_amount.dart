// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The amounts of a project as exact decimals. An amount travels as decimal text and is counted in whole units of its
// last decimal, so 0.1 and 0.2 are 0.3 and nothing is rounded on the way.
import 'dart:math' as math;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import '../../../core/format/decimal_input.dart';

/// The exact decimal the server's number [value] stands for: its shortest text, which names every amount the server
/// can hold.
ExactDecimal projectAmount(num value) => ExactDecimal.parse('$value');

/// [amount] as plain text without decimals that say nothing: "80", "80.5". What a field holds and the server is sent.
String projectAmountText(ExactDecimal amount) => withoutEmptyDecimals('$amount');

/// How many decimals [amount] needs to be written whole.
int projectAmountDecimals(ExactDecimal amount) {
  final text = projectAmountText(amount);
  final dot = text.indexOf('.');
  return dot < 0 ? 0 : text.length - dot - 1;
}

/// [amount] in units of its [scale]th decimal; [scale] is not smaller than the decimals it needs.
BigInt projectAmountUnits(ExactDecimal amount, int scale) =>
    amount.units * BigInt.from(10).pow(scale) ~/ amount.denominator;

/// What [minutes] cost at [hourly], rounded half up to [decimals], or to the decimals of [hourly] where it has more: the
/// net amount the invoice will state for them.
ExactDecimal projectTimeAmount(ExactDecimal hourly, int minutes, int decimals) {
  final scale = math.max(decimals, projectAmountDecimals(hourly));
  // An invoice line holds its hours with six decimals and is priced from those: 50 minutes are 0.833333 h there, and the
  // exact five sixths would come to a cent more at some prices.
  final parts = _halfUp(BigInt.from(minutes) * _hourParts, BigInt.from(60));
  return _decimal(_halfUp(projectAmountUnits(hourly, scale) * parts, _hourParts), scale);
}

/// What [quantity] units cost at [price] each, rounded half up to [decimals], or to the decimals of [price] where it has
/// more: the net amount the invoice will state for them.
ExactDecimal projectQuantityAmount(ExactDecimal price, ExactDecimal quantity, int decimals) {
  final scale = math.max(decimals, projectAmountDecimals(price));
  return _decimal(_halfUp(projectAmountUnits(price, scale) * quantity.units, quantity.denominator), scale);
}

/// [price] times [count] whole [parts] of its unit, in the smallest unit of a currency with [digits] decimals, rounded half
/// up once: what the server reckons the same entry at, also for a price from before with more decimals than the currency.
int projectMinorOf(ExactDecimal price, int digits, {required BigInt count, required BigInt parts}) =>
    _halfUp(price.units * count * BigInt.from(10).pow(digits), price.denominator * parts).toInt();

/// What [minutes] come to at [hourly], in the smallest unit of a currency with [digits] decimals.
int projectTimeMinor(ExactDecimal hourly, int minutes, int digits) => projectMinorOf(
  hourly,
  digits,
  count: _halfUp(BigInt.from(minutes) * _hourParts, BigInt.from(60)),
  parts: _hourParts,
);

/// [gross] without the VAT of [percent] it holds, rounded half up to [decimals].
ExactDecimal projectNetOf(ExactDecimal gross, ExactDecimal percent, int decimals) {
  final parts = math.max(projectAmountDecimals(gross), projectAmountDecimals(percent));
  final hundred = BigInt.from(100) * BigInt.from(10).pow(parts);
  final amount = projectAmountUnits(gross, parts) * BigInt.from(10).pow(decimals) * BigInt.from(100);
  return _decimal(_halfUp(amount, hundred + projectAmountUnits(percent, parts)), decimals);
}

/// The sum of [amounts], none of them negative, with the decimals of the most exact of them; zero for none.
ExactDecimal projectAmountSum(List<ExactDecimal> amounts) {
  final scale = amounts.map(projectAmountDecimals).fold(0, math.max);
  return _decimal(amounts.fold(BigInt.zero, (sum, a) => sum + projectAmountUnits(a, scale)), scale);
}

/// [minor] of the smallest unit of a currency with [digits] decimals as an amount; it is not negative.
ExactDecimal projectAmountOfMinor(int minor, int digits) => _decimal(BigInt.from(minor), digits);

/// How many decimals of an hour an invoice line holds.
const _hourDecimals = 6;

/// The parts of one hour an invoice line counts in, a million.
final _hourParts = BigInt.from(10).pow(_hourDecimals);

/// [amount] / [by], none of them negative, rounded half up to a whole number.
BigInt _halfUp(BigInt amount, BigInt by) => (amount * BigInt.two + by) ~/ (by * BigInt.two);

/// [units] of the [scale]th decimal, none of them negative, as an exact decimal.
ExactDecimal _decimal(BigInt units, int scale) {
  final digits = '$units'.padLeft(scale + 1, '0');
  final whole = digits.substring(0, digits.length - scale);
  return ExactDecimal.parse(scale == 0 ? whole : '$whole.${digits.substring(digits.length - scale)}');
}

/// Why the server refuses an amount; [unknown] is a reason this app does not know.
enum ProjectAmountRefusal {
  notPositive('not_positive'),
  tooLarge('too_large'),

  /// There is none, and one is needed.
  missing('missing'),

  /// What it was sent for has one already.
  unexpected('unexpected'),
  precision('precision'),
  unknown('');

  const ProjectAmountRefusal(this.wire);

  /// The name the server gives it.
  final String wire;

  /// The reason the server calls [wire].
  static ProjectAmountRefusal of(String wire) =>
      values.firstWhere((r) => r.wire == wire, orElse: () => ProjectAmountRefusal.unknown);
}
