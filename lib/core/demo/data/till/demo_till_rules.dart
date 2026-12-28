// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo till's pure rules, no state: the readiness registry of the declared case `none` (#4184), the prices
// of the items the stock registry does not carry, a line's amount and its tax, a receipt's number.
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../jurisdiction/installed_invoice_mentions.dart';
import '../../demo_names.dart';
import '../demo_money.dart'
    show
        demoCarnetTenItem,
        demoDayPackItem,
        demoStudioPassTenId,
        demoStudioPassTrialId;
import 'demo_till_domain.dart';

/// The Demo's bag of coffee beans, which the seeded book sells.
String get demoTillBeansName => DemoNames.of(DemoName.coffeeBeans); // #4819

/// The prices, in cents, of Demo items the stock registry does not carry (the variants' T-shirt, the counter's day desk).
const demoTillUnstocked = <String, int>{
  'demo-item-shirt': 1900, 'demo-item-basket': 3900, 'demo-item-apples': 1800,
  demoDayDeskItem: 2500,
  demoStudioPassTenId: 12000,
  demoStudioPassTrialId: 1500, // #4578 the studio's passes
  demoCarnetTenItem: 15000, demoDayPackItem: 4000,
}; // #4718 P4 the space's passes

/// #4185 -- the service the Demo's counter sells: a day at a hot desk, no stock behind it.
@visibleForTesting
const demoDayDeskItem = 'demo-service-day-desk';

/// One registry row of the declared case `none`, as `counter_country_operations` carries it (0893).
typedef DemoTillRow = ({
  String specification,
  String version,
  String from,
  bool supported,
  String note,

  /// What the evidence of a receipt adds in this country; empty without a limit.
  String limit,
});

const _supportedOps = ['issue_receipt', 'correct_receipt', 'reconcile_tender'];

const _evidence = {
  'issue_receipt': 'pgTAP 520 (finalize, number once, frozen original) and 521 (totals in 0, 2 and 3 decimals)',
  'correct_receipt':
      'pgTAP 522 (a correction is a new receipt citing the original)',
  'reconcile_tender': 'pgTAP 523 (tender states and reconciliation)',
};

/// The rows by the module id of the installed add-on that states the country's law: a country with no installed add-on has
/// no row (the country is the one in the add-on's capability id, `invoice_mentions.IT`).
const _registry = <String, DemoTillRow>{
  'fr.invoice_mentions': (
    specification: 'Code général des impôts, annexe II, art. 242 nonies A (mentions des factures)',
    version: '2026-11',
    from: '2013-01-01',
    supported: true,
    limit: '',
    note: '',
  ),
  'de.invoice_mentions': (
    specification: 'Umsatzsteuer-Durchführungsverordnung, § 33 (Rechnungen über Kleinbeträge)',
    version: '2026-11',
    from: '2017-01-01',
    supported: true,
    limit: '',
    note: '',
  ),
  'es.invoice_mentions': (
    specification: 'Real Decreto 1619/2012, art. 4 y 7 (factura simplificada)',
    version: '2026-11',
    from: '2013-01-01',
    supported: true,
    limit: '',
    note: '',
  ),
  'gb.invoice_mentions': (
    specification: 'The Value Added Tax Regulations 1995, regulation 16A (simplified invoices)',
    version: 'SI 2012/2951',
    from: '2013-01-01',
    supported: true,
    limit: '; for a supply above 250 pounds the buyer gets a full invoice',
    note: '',
  ),
  'it.invoice_mentions': (
    specification: 'Decreto legislativo 127/2015, art. 2 (memorizzazione e trasmissione telematica dei corrispettivi)',
    version: 'D.Lgs. 127/2015',
    from: '2020-01-01',
    supported: false,
    limit: '',
    note:
        "The retail sale in Italy is recorded through the telematic transmission of the day's takings; "
        "a receipt of this kind is not that, and no adapter transmits it.",
  ),
};

/// The registry's row for [country]: by the installed add-on that states the country's law, none without one.
DemoTillRow? demoTillRowFor(String country) {
  for (final addOn in installedInvoiceMentions) {
    if (addOn.descriptor.capabilityId == 'invoice_mentions.$country') {
      return _registry[addOn.descriptor.moduleId];
    }
  }
  return null;
}

/// #5230 -- the server's note on a row of the declared case `register_required` (0893): no fiscal adapter exists.
const _registerNote = 'A fiscal register obligation applies in this case and no fiscal adapter exists: '
    'nothing is numbered and no tender is taken.';

/// What the server answers for [country]'s readiness under [declaration] (`counter.fiscal_obligation`, the one the
/// business's settings hold); [ready] false makes every operation unavailable. The Demo's registry carries the case
/// `none`; under `register_required` every operation is unavailable with the server's note, as no fiscal adapter
/// runs in the Demo; a declaration the server does not know names no row.
TillReadiness demoTillReadiness(String country, {required bool ready, String declaration = 'none'}) {
  final row = demoTillRowFor(country);
  if (row == null || (declaration != 'none' && declaration != 'register_required')) {
    return TillReadiness(
      country: country,
      fiscalObligation: declaration,
      ready: false,
      operations: const [],
    );
  }
  if (declaration == 'register_required') {
    return TillReadiness(
      country: country,
      fiscalObligation: declaration,
      ready: false,
      operations: [
        for (final op in _supportedOps)
          TillOperation(operation: op, outcome: 'unavailable', reason: 'unavailable', note: _registerNote),
      ],
    );
  }
  final ok = ready && row.supported;
  return TillReadiness(
    country: country,
    fiscalObligation: declaration,
    ready: ok,
    operations: [
      for (final op in _supportedOps)
        TillOperation(
          operation: op,
          outcome: ok ? 'supported' : 'unavailable',
          reason: ok ? '' : 'unavailable',
          note: row.note,
          specification: row.specification,
          specificationVersion: row.version,
          effectiveFrom: row.from,
          adapter: row.supported ? 'counter_receipt_v1' : '',
          evidence: row.supported
              ? '${_evidence[op]!}${op == 'issue_receipt' ? row.limit : ''}'
              : 'tests: pgTAP 519 (the registry says unavailable)',
        ),
    ],
  );
}

/// The tax inside [gross] at [vatPercent], half away from zero.
int demoTillTax(int gross, num vatPercent) =>
    gross - (gross * 100 / (100 + vatPercent)).round();

/// #4819 -- the Demo's food items: the rate belongs to the product, and food is taxed at a reduced rate.
const _foodItems = {'demo-item-beans', 'demo-item-milk', 'demo-item-syrup'};

/// #4819 -- the rate of [itemId] at a till whose standard rate is [standard], given the business's own reduced
/// rates [reduced]: food takes the lowest of them, anything else (or food where none is set up) the standard one.
/// No country is named: each business's rates are its own configuration.
num demoTillRateFor(String itemId, Iterable<num> reduced, int standard) {
  if (!_foodItems.contains(itemId) || reduced.isEmpty) return standard;
  // fold, not reduce: the rates may arrive as a List<double> typed as Iterable<num>
  return reduced.fold<num>(reduced.first, (a, b) => a < b ? a : b);
}

/// [unit] (minor units of one inventory unit) times [quantity] (an exact decimal text), half away from zero.
int demoTillTimes(int unit, String quantity) =>
    (unit * counterQuantityUnits(quantity) / counterQuantityUnits('1')).round();

/// The [n]th receipt's number.
String demoTillNumber(int n) => 'R-${n.toString().padLeft(5, '0')}';

/// #4372 -- the Demo's gift basket and the tags of its pieces, as the stock binds them (`DemoStockTags`).
String get demoTillBasketName => DemoNames.of(DemoName.giftBasket); // #4819
const demoTillGiftBasketTags = [
  'E2801160600002054AF3E000',
  'E2801160600002054AF3E001',
  'E2801160600002054AF3E002',
];

/// #4896 -- a card tender's reference as the server makes it: six symbols without 0, O, 1, I or L, one per tender [n].
String demoCardKey(int n) {
  const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  var v = 7919 * n + 104729;
  final key = StringBuffer();
  for (var i = 0; i < 6; i++) {
    key.write(alphabet[v % alphabet.length]);
    v ~/= alphabet.length;
  }
  return key.toString();
}
