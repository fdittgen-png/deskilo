// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The limits for small businesses, as the tax reference store holds them. A row is data, not logic: a change of the law is a
// new version of the row, with its source.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../core/vat/tax_reference_active.dart';

/// When the turnover of an exempt (small-business) seller leaves the exemption.
enum ThresholdEffect {
  /// The exemption ends with the year in which the figure is passed.
  nextYear,

  /// The exemption ends when the figure is passed.
  immediate,
}

/// The effects of a limit for small businesses, and whether each is one for a business that sells goods; the store's other
/// threshold rows (the modelo 347, a simplified invoice, stamp duty) are none.
const _effects = {
  'next_year': (effect: ThresholdEffect.nextYear, forGoods: false),
  'immediate': (effect: ThresholdEffect.immediate, forGoods: false),
  'goods_next_year': (effect: ThresholdEffect.nextYear, forGoods: true),
  'goods_immediate': (effect: ThresholdEffect.immediate, forGoods: true),
};

/// One limit of a country: a net turnover in minor units and what passing it does.
class SmallBusinessThreshold {
  const SmallBusinessThreshold({
    required this.key,
    required this.cents,
    required this.effect,
    required this.source,
    this.forGoods = false,
    this.servicesOnly = false,
    this.confirmed = true,
  });

  /// The key of the row in the store.
  final String key;
  final int cents;
  final ThresholdEffect effect;
  final String source;

  /// Whether the limit holds only for a business that sells goods; it is then measured by everything that business sells.
  final bool forGoods;

  /// Whether the limit is measured by the services alone.
  final bool servicesOnly;

  /// False when nobody has checked the figure for the running year.
  final bool confirmed;
}

/// The limits of [country] on the day [asOf], the highest first. Where a country has limits for goods, its others are the ones
/// for services alone; elsewhere they are measured by everything, as in Germany. None for another currency than the rows'.
List<SmallBusinessThreshold> smallBusinessThresholds({
  required String country,
  required String currency,
  String? asOf,
  TaxReferenceSet? reference,
}) {
  final code = country.trim().toUpperCase();
  final rows = [
    for (final row in (reference ?? ActiveTaxReference.current).resolved(asOf).where(TaxDomain.threshold, country: code))
      if (row.country == code)
        if (row.value case ThresholdValue(:final cents, :final effect, currency: final of)
            when of == currency.toUpperCase() && _effects.containsKey(effect))
          (row: row, cents: cents, what: _effects[effect]!),
  ];
  final goodsApart = rows.any((r) => r.what.forGoods);
  return [
    for (final r in rows)
      SmallBusinessThreshold(
        key: r.row.key,
        cents: r.cents,
        effect: r.what.effect,
        source: r.row.source,
        forGoods: r.what.forGoods,
        servicesOnly: goodsApart && !r.what.forGoods,
        confirmed: r.row.confirmed,
      ),
  ]..sort((a, b) => b.cents.compareTo(a.cents));
}
