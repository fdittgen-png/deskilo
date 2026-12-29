// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The limits for small businesses in the tax reference data: which countries have one, what each is measured by, and that a row
// about something else is none.
import 'package:deskilo/features/money/domain/small_business_threshold.dart';
import 'package:flutter_test/flutter_test.dart';

List<SmallBusinessThreshold> _of(String country, {String currency = 'EUR', String? asOf}) =>
    smallBusinessThresholds(country: country, currency: currency, asOf: asOf);

void main() {
  test('Germany has two limits, both measured by everything', () {
    expect([for (final t in _of('de')) (t.cents, t.effect, t.forGoods, t.servicesOnly)], [
      (10000000, ThresholdEffect.immediate, false, false),
      (2500000, ThresholdEffect.nextYear, false, false),
    ]);
  });

  test('France has two for goods, measured by everything, and two for the services alone', () {
    expect([for (final t in _of('FR')) (t.cents, t.effect, t.forGoods, t.servicesOnly)], [
      (9350000, ThresholdEffect.immediate, true, false),
      (8500000, ThresholdEffect.nextYear, true, false),
      (4125000, ThresholdEffect.immediate, false, true),
      (3750000, ThresholdEffect.nextYear, false, true),
    ]);
    expect(_of('FR').every((t) => t.confirmed && t.source.contains('BOI-TVA-DECLA-40-10-10')), isTrue);
  });

  test('none for another currency or a country without one', () {
    expect(_of('DE', currency: 'CHF'), isEmpty);
    for (final country in const ['IT', 'ES', 'AT', 'CH', '']) {
      expect(_of(country), isEmpty, reason: country);
    }
  });
}
