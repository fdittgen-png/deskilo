// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Synthetic documents whose legal snapshot names the tax rules they read, in
// the shape the server freezes.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// One reference row as the snapshot names it.
Map<String, Object?> taxRuleRow(String country, String key, String from, {num? percent, String? to}) => {
  'percent': ?percent,
  'id': '00000000-0000-4000-8000-000000000001',
  'country': country,
  'key': key,
  'valid_from': from,
  'valid_to': to,
};

/// The `tax_rules` of an invoice issued on 4 August for July, whose rate is
/// split since 1 March.
final invoiceTaxRules = <String, Object?>{
  'gate': {'on': '2026-08-04', 'rule': taxRuleRow('CA', 'gate', '1900-01-01')},
  'components': {
    'on': '2026-07-31',
    'rules': [taxRuleRow('CA', '14.975', '2026-03-01', percent: 14.975)],
  },
};

/// The `tax_rules` of a credit note on that invoice: no issuing rule, and the
/// rate row of the invoice's tax point.
final creditTaxRules = <String, Object?>{
  ...invoiceTaxRules,
  'gate': {'on': null, 'rule': null},
};

/// A document that froze [taxRules], or none when null; [creditOf] makes it
/// the credit note of that invoice, [language] the one it was issued in.
Invoice taxRuledInvoice(Object? taxRules, {String? creditOf, String language = 'en'}) {
  final sign = creditOf == null ? 1 : -1;
  return Invoice(
    id: creditOf == null ? 'invoice-1' : 'credit-1',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: creditOf == null ? 'INV-2026-0001' : 'CN-2026-0001',
    issuedAt: DateTime(2026, 8, 4),
    title: '2026-07',
    period: creditOf == null ? '2026-07' : null,
    lines: [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: 11498 * sign, vatPercent: 14.975)],
    totalCents: 11498 * sign,
    currency: 'CAD',
    memberName: 'Synthetic Customer',
    memberAddress: '200 King St, Toronto',
    workspaceName: 'Test Space',
    workspaceAddress: '100 Main St, Montreal',
    issuerName: 'Test Issuer',
    signature: 'f' * 64,
    creditOfInvoiceId: creditOf,
    documentLanguage: language,
    formatLocale: language,
    legalSnapshot: {'schema': 1, 'buyer_capacity': 'business', 'tax_rules': ?taxRules},
  );
}
