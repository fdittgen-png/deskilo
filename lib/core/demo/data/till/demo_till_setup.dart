// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- what a Demo till is set up with: its country, currency and VAT, whether it is ready, its decimals, its drawer,
// its clock, its pricing and its TSE; and the two rules read from them, a line's tax and whether a sale is supported.
import '../demo_till_drawer.dart';
import '../demo_till_parts.dart' show DemoTillPricing;
import '../demo_tse_signer.dart';
import 'demo_till_rules.dart' show demoTillRowFor, demoTillTax;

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
  });

  final String country;
  final String currency;
  final int vatPercent;
  final bool ready;
  final int minorDigits;
  final DemoTillDrawer? drawer;
  final DateTime Function()? clock;
  final DemoTillPricing pricing;
  final DemoTseSigner? tse;

  /// The tax inside [gross] at this till's VAT.
  int tax(int gross) => demoTillTax(gross, vatPercent);

  /// Whether this till issues a receipt: ready, and its country's registry row supported.
  bool get supported => ready && (demoTillRowFor(country)?.supported ?? false);
}
