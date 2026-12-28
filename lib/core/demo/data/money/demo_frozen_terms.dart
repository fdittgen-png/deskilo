// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server freezes on an invoice at its issue (invoice_legal_snapshot), for an invoice issued in the Demo: the
// business's legal facts, when its tax falls due, its flat-rate regime, and the numbers of the payment-term profile its draft names. The Demo's
// invoice then prints and counts as a real one does.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../demo_workspace_context.dart' show demoTaxReference;
import '../workspace_repository.dart';
import 'standalone/demo_line_tax.dart' show DemoBuyerTax;

/// The payment-term profile [profileId] of [workspaceId] as the snapshot's `terms` hold it, in [currency]; null when the
/// business keeps no such profile.
typedef DemoNamedTerms = Future<Map<String, Object?>?> Function(String workspaceId, String profileId, String currency);

/// What the request of an invoice the seed issues begins with: it stands for one issued before the visit, and freezes
/// only the terms it names.
const demoSeedRequest = 'demo-seed-';

/// The [terms] of the profile [profileId] that a draft of [workspaceId] names; null when it names none.
Future<Map<String, Object?>?> demoNamedTermsOf(
  FakeWorkspaceRepository? business,
  String workspaceId,
  String profileId,
  DemoNamedTerms? terms,
) async => switch (business?.workspaces.where((w) => w.id == workspaceId).firstOrNull) {
  final workspace? => await terms?.call(workspaceId, profileId, workspace.currencyCode),
  null => null,
};

/// The legal snapshot of an invoice [workspaceId] issues to [memberId], a [customer] of its register or a member. [today]
/// is the day of issue, whose tax reference says when goods fall due.
///
/// Without named [terms] only a business in a country that dates goods apart from services, now or in another version of
/// its rule, or whose notes name another law from a day on, freezes them: elsewhere the day of the tax is what the
/// settings say, and the Demo's paper stays as it was.
Map<String, Object?>? demoFrozenFacts(
  FakeWorkspaceRepository? business,
  String workspaceId, {
  required String memberId,
  required DateTime today,
  DemoBuyerTax? customer,
  Map<String, Object?>? terms,
}) {
  final workspace = business?.workspaces.where((w) => w.id == workspaceId).firstOrNull;
  if (business == null || workspace == null) return null;
  final country = workspace.countryCode.trim().toUpperCase();
  if (terms == null && !_datesGoodsApart(country) && !_changesNotes(country)) return null;
  final legal = InvoiceLegal.fromJson(workspace.invoiceLegal);
  final member = business.memberOf(memberId);
  final capacity = _capacityOf(customer?.capacity ?? member?.customerCapacity, legal.customerCapacity);
  final exigibility = exigibilityOf(legal, country, reference: demoTaxReference());
  // the regime chosen, while the business charges no VAT and its country has it on the day of issue
  final regime = vatRegimeFromWire(workspace.vatRegime);
  final hasChoice = offersAssociationsFlatRate(country, regime, asOf: isoDay(today), reference: demoTaxReference());
  final flatRate = hasChoice ? legal.flatRateRegime : '';
  return {
    'schema': 1,
    'seller_kind': legal.sellerKind,
    'seller_country': country,
    'buyer_country': (customer?.country.trim() ?? '').isEmpty ? country : customer!.country.trim().toUpperCase(),
    'buyer_capacity': capacity.of,
    'capacity_source': capacity.source,
    'terms_source': PaymentTerms.sourceOf(member?.paymentTerms),
    'clauses': PaymentTerms.ofLegal(legal).mergedWith(member?.paymentTerms).toJson(),
    'legal_form': legal.legalForm,
    'registration': legal.registration,
    'insurance': legal.insurance,
    'special_mentions': legal.specialMentions,
    'vat_exigibility': exigibility,
    // the day of the goods apart, where the country's policy in force has one
    goodsExigibilityKey: ?goodsExigibilityOf(exigibility, country, asOf: isoDay(today), reference: demoTaxReference()),
    if (flatRate.isNotEmpty) flatRateRegimeKey: flatRate,
    'terms': ?terms,
  };
}

/// Whether any version of the rule of [country] gives goods a day of their own.
bool _datesGoodsApart(String country) => demoTaxReference()
    .history(TaxDomain.taxPoint, country, 'policy')
    .any((row) => (row.value as TaxPointValue).goods.isNotEmpty);

/// Whether a note of [country] has a version from a later day, so a credit note must know the day of its invoice.
bool _changesNotes(String country) =>
    demoTaxReference().rows.any((r) => r.domain == TaxDomain.mention && r.country == country && r.validTo != null);

/// What a credit note of [invoice] freezes: the facts of the invoice and the day whose notes it printed, as
/// `invoice_legal_snapshot_credited` does. An invoice that froze nothing leaves nothing.
Map<String, Object?>? demoCreditedFacts(Invoice invoice) => switch (invoice.legalSnapshot) {
  final facts? => {...facts, notesDayKey: isoDay(invoice.issuedAt)},
  null => null,
};

/// How the invoice sorts its buyer, and who said so: what the customer [stated], else the [usual] customer of the business,
/// else a consumer, as every private customer of the Demo is.
({String of, String source}) _capacityOf(String? stated, String? usual) {
  bool says(String? capacity) => CustomerCapacity.fromWire(capacity) != CustomerCapacity.unknown;
  return says(stated)
      ? (of: stated!, source: 'member')
      : says(usual)
      ? (of: usual!, source: 'workspace')
      : (of: CustomerCapacity.consumer.wire, source: 'none');
}
