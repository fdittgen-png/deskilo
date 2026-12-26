// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4715 -- what the server freezes on an invoice whose draft names a payment-term profile (invoice_legal_snapshot, 1114): the
// business's legal facts and the named profile's numbers. The Demo's invoice then prints the named terms, as a real one does;
// a draft that names none freezes nothing here, and prints the customer's terms as before.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../demo_workspace_context.dart' show demoTaxReference;
import '../workspace_repository.dart';

/// The payment-term profile [profileId] of [workspaceId] as the snapshot's `terms` hold it, in [currency]; null when the
/// business keeps no such profile.
typedef DemoNamedTerms = Future<Map<String, Object?>?> Function(String workspaceId, String profileId, String currency);

/// The legal snapshot of an invoice [workspaceId] issues from a draft naming [profileId], or null when it names none. [today] is
/// the day of issue, whose tax reference says when goods fall due.
Future<Map<String, Object?>?> demoFrozenTerms(
  FakeWorkspaceRepository? business,
  String workspaceId,
  String? profileId,
  DemoNamedTerms? namedTerms, {
  required DateTime today,
}) async {
  if (profileId == null || namedTerms == null) return null;
  final workspace = business?.workspaces.where((w) => w.id == workspaceId).firstOrNull;
  if (workspace == null) return null;
  final terms = await namedTerms(workspaceId, profileId, workspace.currencyCode);
  if (terms == null) return null;
  final legal = InvoiceLegal.fromJson(workspace.invoiceLegal);
  final country = workspace.countryCode.trim().toUpperCase();
  final clauses = <String, Object?>{
    if (legal.paymentTerms.trim().isNotEmpty) PaymentTerms.keyPaymentTerms: legal.paymentTerms,
    if (legal.latePenalty.trim().isNotEmpty) PaymentTerms.keyLatePenalty: legal.latePenalty,
    if (legal.recoveryIndemnity.trim().isNotEmpty) PaymentTerms.keyRecoveryIndemnity: legal.recoveryIndemnity,
    if (legal.escompte.trim().isNotEmpty) PaymentTerms.keyEscompte: legal.escompte,
  };
  final exigibility = exigibilityOf(legal, country, reference: demoTaxReference());
  return {
    'schema': 1,
    'seller_kind': legal.sellerKind,
    'seller_country': country,
    'buyer_country': country,
    'buyer_capacity': 'consumer',
    'capacity_source': 'none',
    'terms_source': 'workspace',
    'clauses': clauses,
    'legal_form': legal.legalForm,
    'registration': legal.registration,
    'insurance': legal.insurance,
    'special_mentions': legal.specialMentions,
    'vat_exigibility': exigibility,
    // the day of the goods apart, where the country's policy in force has one
    goodsExigibilityKey: ?goodsExigibilityOf(exigibility, country, asOf: isoDay(today), reference: demoTaxReference()),
    'terms': terms,
  };
}
