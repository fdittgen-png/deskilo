// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5120 -- the rounding table (test/fixtures/rounding_cases.json) and the app's answers to its rows, shared by the
// parity test (rounding_cases_test.dart) and the locale invariance test (test/core/format/amount_locale_invariance_test.dart).
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/money/standalone/demo_standalone_rules.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_rounding_pgtap.dart';

/// The table, as committed.
final Map<String, Object?> roundingFixture = jsonDecode(
  File(roundingFixturePath).readAsStringSync(),
) as Map<String, Object?>;

/// The rows of the table's [key] section.
List<Map<String, Object?>> roundingRows(String key) =>
    (roundingFixture[key]! as List).cast<Map<String, Object?>>();

/// The minor units [major] of [currency] reads as on the wire, or null when it is refused.
int? amountMinor(String currency, String major) {
  try {
    return AccountingAmount.parse(currency, major).minor;
  } on AccountingException {
    return null;
  }
}

/// Line [c] of the table frozen by the app's mirror of the server's rule (0820/0996): net, tax and gross minor units.
({int net, int tax, int gross}) lineAmounts(Map<String, Object?> c) {
  final out = demoStandaloneLine(
    1,
    StandaloneLine(
      description: c['id']! as String,
      quantity: c['quantity']! as String,
      unitCode: 'piece',
      unitLabel: 'piece',
      unitPrice: c['unit_price']! as String,
      baseQuantity: c['base_quantity']! as String,
      grossPrice: c['basis'] == 'gross',
    ),
    double.parse(c['percent']! as String),
    currency: c['currency']! as String,
    goods: null,
  );
  expect(out.missing, isEmpty, reason: '${c['id']} is a complete line');
  final amounts = ((out.line!['commercial']! as Map)['amounts']! as Map)
      .cast<String, Object?>();
  int minor(String key) => int.parse(amounts[key]! as String);
  return (
    net: minor('net_minor'),
    tax: minor('tax_minor'),
    gross: minor('gross_minor'),
  );
}

/// The first stage at which line [c] differs from the table, or null when it holds.
String? lineDivergence(Map<String, Object?> c) {
  final got = lineAmounts(c);
  for (final (stage, value) in [
    ('net', got.net),
    ('tax', got.tax),
    ('gross', got.gross),
  ]) {
    if (value != c[stage]) {
      return '${c['id']} diverges first at the line $stage: ${c[stage]} expected, $value computed (${c['why']})';
    }
  }
  return null;
}
