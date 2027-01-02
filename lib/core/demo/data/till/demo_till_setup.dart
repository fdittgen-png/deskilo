// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- what a Demo till is set up with: its country, currency and VAT, whether it is ready, its decimals, its drawer,
// its clock, its pricing and its TSE; and the two rules read from them, a line's tax and whether a sale is supported.
import '../demo_promotions.dart' show demoTillPrice;
import '../demo_till_drawer.dart';
import '../demo_till_parts.dart' show DemoTillPricing;
import '../demo_tse_signer.dart';
import 'demo_till_rules.dart' show demoTillRateFor, demoTillRowFor, demoTillTax, demoTillUnstocked;

class DemoTillSetup {
  const DemoTillSetup({
    required this.country,
    required this.currency,
    required this.vatPercent,
    required this.ready,
    required this.minorDigits,
    required this.drawer,
    required this.clock,
    required this.pricing,
    required this.tse,
    this.reducedRates,
    this.mealVouchers,
    this.madePrice,
  });

  final String country;
  final String currency;
  final int vatPercent;

  /// #4819 -- the business's own reduced VAT rates, read when a line is priced; null keeps every line at
  /// [vatPercent].
  final Iterable<num> Function()? reducedRates;
  /// Whether the business takes meal vouchers, read when a sale is paid; null takes none.
  final bool Function()? mealVouchers;

  /// The price of what is made on the spot, a service with a key at the till; null for anything else.
  final int? Function(String itemId)? madePrice;
  final bool ready;
  final int minorDigits;
  final DemoTillDrawer? drawer;
  final DateTime Function()? clock;
  final DemoTillPricing pricing;
  final DemoTseSigner? tse;

  /// What one of [itemId] costs here today; null for what this till does not sell.
  int? price(String itemId) => demoTillPrice(itemId, demoTillUnstocked) ?? madePrice?.call(itemId);

  /// The tax inside [gross] at this till's VAT.
  int tax(int gross) => demoTillTax(gross, vatPercent);

  /// #4819 -- the rate [itemId] is sold at here.
  num rateFor(String itemId) => demoTillRateFor(itemId, reducedRates?.call() ?? const [], vatPercent);

  /// Whether this till issues a receipt: ready, and its country's registry row supported.
  bool get supported => ready && (demoTillRowFor(country)?.supported ?? false);
}

/// #4873 -- when a Demo till receipt is stamped: [hour]:[minute] on the Demo's day by its [clock] (its date, in UTC
/// as a server row has it), or on the fixed day the till tests use when the till has no clock.
DateTime demoTillStamp(DateTime Function()? clock, int hour, [int minute = 0]) {
  final day = clock?.call();
  return day == null
      ? DateTime.utc(2026, 11, 23, hour, minute)
      : DateTime.utc(day.year, day.month, day.day, hour, minute);
}
