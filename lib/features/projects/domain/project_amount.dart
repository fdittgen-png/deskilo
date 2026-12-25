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

/// The sum of [amounts], exactly.
ExactDecimal projectAmountSum(Iterable<ExactDecimal> amounts) {
  final scale = amounts.fold(0, (most, a) => math.max(most, projectAmountDecimals(a)));
  return _decimal(amounts.fold(BigInt.zero, (sum, a) => sum + projectAmountUnits(a, scale)), scale);
}

/// What [minutes] cost at [hourly], rounded half up to [decimals], or to the decimals of [hourly] where it has more.
ExactDecimal projectTimeAmount(ExactDecimal hourly, int minutes, int decimals) {
  final scale = math.max(decimals, projectAmountDecimals(hourly));
  final sixtieths = projectAmountUnits(hourly, scale) * BigInt.from(minutes);
  return _decimal((sixtieths + BigInt.from(30)) ~/ BigInt.from(60), scale);
}

/// [units] of the [scale]th decimal, none of them negative, as an exact decimal.
ExactDecimal _decimal(BigInt units, int scale) {
  final digits = '$units'.padLeft(scale + 1, '0');
  final whole = digits.substring(0, digits.length - scale);
  return ExactDecimal.parse(scale == 0 ? whole : '$whole.${digits.substring(digits.length - scale)}');
}
