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

/// Which day an invoice counts on for the limit for small businesses.
enum CountedOn {
  /// The day it is issued: what a country without a rule of its own gets.
  issued('issued'),

  /// The day its money comes in, each part on its own.
  paid('paid'),

  /// The day its VAT would fall due: a service when it is paid, or issued where the business chose that; goods on their delivery.
  taxDue('tax_due'),

  /// A day this release has no words for: the turnover stands, and nothing is said of the day.
  unknown('');

  const CountedOn(this.wire);

  /// The word of the server.
  final String wire;

  /// What the server calls [wire]; the day of issue for a server that names no day.
  static CountedOn fromWire(String wire) =>
      wire.isEmpty ? issued : values.firstWhere((v) => v.wire == wire, orElse: () => unknown);
}

/// The key of the tax point that says which day counts for the limit; the policy for the VAT return has another.
const _countedOnKey = 'small_business';

/// A country's rule for the day an invoice counts on, and whether a professional has confirmed it.
typedef CountedOnRule = ({CountedOn countedOn, bool confirmed});

/// Which day counts in [country] on the day [asOf]: only its own row says so. The twin of the server's small_business_day_rule.
// each year takes the rule of its own last day, so where a rule changes an invoice can stand in both years, or its goods in none
CountedOnRule countedOnOf(String country, {String? asOf, TaxReferenceSet? reference}) {
  for (final row in (reference ?? ActiveTaxReference.current).ownRows(TaxDomain.taxPoint, country, asOf: asOf)) {
    if (row.key != _countedOnKey) continue;
    if (row.value case TaxPointValue(standard: 'receipt', :final invoiceOption, :final goods)) {
      return (countedOn: invoiceOption || goods == 'delivery' ? CountedOn.taxDue : CountedOn.paid, confirmed: row.confirmed);
    }
  }
  return (countedOn: CountedOn.issued, confirmed: true);
}
