// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fixture the report editor's quick preview renders against when no
// real invoice exists yet (#474). Split out of report_defaults.dart:
// the shipped TEMPLATES and the SAMPLE DATA they are previewed with are
// separate concerns, and only one of them is legally load-bearing.
//
// Everything here is invented. Nothing reads the workspace, and nothing
// here may ever start to — a preview that quietly showed a real member's
// name and balance would leak one member's money to whoever is editing
// the template.
import '../../../l10n/app_localizations.dart';
import '../domain/escpos_receipt.dart';
import '../domain/till_report_data.dart';

/// #4481 — a sale as the till prints it: its words arrive written, as on the roll. Only its own fields join the sample;
/// the business, the day, the lines and the total are the invoice's.
const _sampleTillReceipt = ReceiptPrint(
  business: 'Coworking Demo',
  title: 'Receipt R-00042',
  issuedAt: '2026-07-31',
  lines: [],
  taxLabel: 'Of which VAT',
  tax: '24,17 €',
  totalLabel: 'Total',
  total: '145,00 €',
  tenders: [ReceiptPrintTender(label: 'Cash', amount: '150,00 €')],
  changeLabel: 'Change',
  change: '5,00 €',
  footer: 'Thank you',
);

/// The tax rules a sample invoice names: one invented version of one rule.
List<Map<String, String>> _sampleTaxRules(AppLocalizations l10n) => [
      {'line': l10n.invoiceTaxRuleVersion(l10n.invoiceTaxRuleIssuing(l10n.countryNameFR), '2026-01-01', '2026-07-31')},
    ];

/// Simulated-execution data (#474): a plausible invoice with lines and
/// VAT, plus the reminder and legal-mention fields (#480) — the quick
/// preview runs on it when no real invoice exists yet. Everything is
/// sample text, no live data.
Map<String, Object?> sampleReportData(AppLocalizations l10n) => {
      'workspace': 'Coworking Demo',
      'workspace_address': '1 Example Street, 12345 Demo City',
      'member': 'Alex Sample',
      'number': 'INV-2026-0042',
      'period': 'July 2026',
      'period_month': 'July',
      'period_year': '2026',
      'due_date': '19 sept. 2026',
      'purchase_order': 'ENG-2026-0009',
      'buyer_reference': 'SERVICE-42', 'delivery_term': 'DAP Lyon',
      'issued': '2026-07-31',
      'issued_by': 'Demo Owner',
      'replaces': '',
      'total': '145,00 €',
      'currency': '',
      'charges': '165,00 €',
      'payments': '-20,00 €',
      'net_total': '120,83 €',
      'vat_total': '24,17 €',
      'voided': false,
      'proforma': false,
      'copy': false,
      'credit_note': false,
      'refund_total': '',
      'has_vat': true, 'vat_lines': true,
      'lines': [
        {
          'label': l10n.invoicePdfDescription,
          'kind': 'subscription',
          'pct': '100',
          'month': 'July',
          'amount': '120,00 €',
          'negative': false,
          'qty': '1',
          'unit_price': '120,00 €', 'unit_net': '100,00 €',
          'vat_rate': '20 %',
          'net': '100,00 €',
        },
        {
          'label': 'Extra day',
          'amount': '25,00 €',
          'negative': false,
          'qty': '1',
          'unit_price': '25,00 €', 'unit_net': '20,83 €',
          'vat_rate': '20 %',
          'net': '20,83 €',
        },
        {
          'label': 'Credit',
          'amount': '-20,00 €',
          'negative': true,
          'qty': '1',
          'unit_price': '-20,00 €', 'unit_net': '-20,00 €',
          'vat_rate': '',
          'net': '-20,00 €',
        },
      ],
      'vat': [
        {'rate': '20 %', 'net': '120,83 €', 'amount': '24,17 €'},
      ],
      'reminder_level': 1,
      'reminder_date': '2026-08-15',
      'days_open': 15,
      'days_open_text': 'Open for 15 days', 'days_late_text': 'Overdue by 5 days', 'new_deadline': '3 oct. 2026',
      // #480 — the legal mention variables, filled like a French SARL.
      'seller_legal_form': 'SARL au capital de 7 500 €',
      'seller_registration': 'RCS Demo City 123 456 789',
      // #871 — the bank block, so the designer's preview shows what a
      // real document will print rather than four empty lines.
      'iban': 'FR76 3000 1007 9412 3456 7890 185',
      'bic': 'BDFEFRPPCCT',
      'bank_name': 'Banque de Démonstration',
      'bank_account': '',
      'bank_code': '',
      'account_holder': 'Demo Coworking',
      'payment_reference': 'INV-2026-0007',
      'invoice_reference': 'RF48INV20260007',
      'tax_rules': _sampleTaxRules(l10n),
      'seller_vat_id': 'FR 39 680 357 910',
      'seller_legal_id': '680 357 910',
      'exemption_reason': '',
      'vat_exigibility_mention': 'TVA acquittée sur les encaissements.',
      'client_name': 'Anne DUPONT',
      'client_company': 'Atelier Dupont SARL',
      'client_phone': '+33 6 12 34 56 78',
      'client_email': 'anne@atelier-dupont.example',
      'client_address': 'Atelier Dupont SARL\n3 Avenue de la Liberté\n35000 RENNES',
      'client_vat_id': 'FR 79 849 149 108',
      'client_legal_id': '849 149 108',
      'client_member_number': 'M-0042',
      'payment_terms_source': 'workspace',
      'usage_paid': '100,00 €',
      'usage_included_half_days': '22',
      'usage_used_half_days': '6',
      'usage_remaining_half_days': '16',
      'usage_extra_half_days': '0',
      'usage_overage': '',
      'usage_supplements': '',
      'usage_records': [
        {'date': '2026-09-02', 'space': 'A1', 'counted': '4 h 00'},
        {'date': '2026-09-04', 'space': 'A1', 'counted': '8 h 00'},
      ],
      'vat_period': 'Sep 1, 2026 – Sep 30, 2026',
      // #934 — the workspace status.
      'site_name': '', 'site_address': '', 'usage_sites': '',
      'pending_payments_total': '', 'pending_expenses_total': '',
      'status_from': 'July 2026', 'status_to': 'September 2026',
      'status_invoiced': '1 730,00 €', 'status_credit_notes': '120,00 €',
      'status_payments': '1 600,00 €', 'status_reimbursed': '86,40 €',
      'status_repartitioned': '240,00 €', 'status_credits': '0,00 €',
      'status_net': '1 643,60 €',
      'status_members': [
        {'number': 'M-0001', 'name': 'Ma Petite Entreprise', 'pct': 50, 'invoiced': '300,00 €', 'paid': '300,00 €'},
        {'number': 'M-0003', 'name': 'Gaspard MOREAU', 'pct': 100, 'invoiced': '600,00 €', 'paid': '500,00 €'},
      ],
      'vat_period_net': '1 000,00 €',
      'vat_period_vat': '200,00 €',
      'vat_period_gross': '1 200,00 €',
      'vat_basis_note':
          'Base : encaissements (TVA sur les paiements reçus pendant la '
              'période).',
      'declaration_invoice_count': '2',
      'declaration_status': 'draft',
      'declaration_note': l10n.vatDeclDisclaimer,
      'configuration_rows': [{'heading': true, 'label': 'Configuration'}, {'label': 'Country', 'value': 'FR', 'detail': ''}],
      'vat_form_boxes': <Map<String, Object?>>[],
      'vat_positions': [
        {'number': 'INV-2026-0007', 'date': '2026-09-03', 'customer': 'Anne DUPONT', 'rate': '20 %', 'category': 'S', 'net': '500,00 €', 'vat': '100,00 €', 'gross': '600,00 €', 'reverses': ''},
        {'number': 'INV-2026-0008', 'date': '2026-09-12', 'customer': 'Atelier Dupont SARL', 'rate': '20 %', 'category': 'S', 'net': '500,00 €', 'vat': '100,00 €', 'gross': '600,00 €', 'reverses': ''},
      ],
      'vat_rate_totals': [
        {'rate': '20 %', 'category': 'S', 'count': '2', 'net': '1 000,00 €', 'vat': '200,00 €', 'gross': '1 200,00 €'},
      ],
      'payment_terms':
          l10n.invoiceLegalPaymentTermsDefault,
      'late_penalty': l10n.invoiceLegalLatePenaltyDefault,
      'recovery_indemnity': l10n.invoiceLegalRecoveryDefault,
      'escompte': l10n.invoiceLegalEscompteDefault,
      'insurance': '',
      'special_mentions': '',
      ..._sampleBook,
      ..._sampleTill,
      ..._sampleBill,
    };

/// What the sample of a month's bill lists.
const _sampleBill = <String, Object?>{
  'entitlement': '8 / 10',
  'services': [
    {'label': 'Café ×2', 'amount': '−4,00 €'},
  ],
  'services_total': '−4,00 €',
  'packages': [
    {'label': '5 × 1/2', 'amount': '−45,00 €'},
  ],
  'open_positions': [
    {'label': 'Café ×1', 'amount': '−2,00 €'},
  ],
  'payments_credits': [
    {'label': 'SEPA (3 sept. 2026)', 'amount': '+150,00 €'},
  ],
  'invoiced_separately': <Map<String, Object?>>[],
  'balance_state': '',
  'balance_amount': '',
  'balance_note': '',
  'document_title': 'Accord',
  'terms_from': 'Ces prix s’appliquent depuis le 1 sept. 2026.',
  'price_basis': 'Les prix comprennent la TVA.',
  'terms_discount': '',
  'next_terms': '',
  'monthly_prices': [
    {'label': 'Abonnement', 'amount': '100,00 €', 'when': ''},
  ],
  'use_prices': [
    {'label': 'Demi-journée supplémentaire', 'amount': '12,00 €', 'when': 'par demi-journée au-delà de celles comprises'},
    {'label': 'Bureau 4 — Réservations de bureau', 'amount': '30,00 €', 'when': 'par demi-journée, réservé en entier'},
  ],
  'included_items': [
    {'label': '22 demi-journées en septembre 2026', 'amount': '', 'when': ''},
  ],
};

/// The general ledger's sample: one account, its heading and its total.
const _sampleBook = <String, Object?>{
  'book_period': '1 oct. 2025 – 30 sept. 2026', 'book_total_debit': '600,00 €', 'book_total_credit': '600,00 €',
  'book_rows': [
    {'heading': true, 'strong': false, 'label': '411000 Clients', 'detail': '', 'debit': '', 'credit': '', 'balance': ''},
    {'heading': false, 'strong': true, 'label': 'Total 411000', 'detail': '', 'debit': '600,00 €', 'credit': '0,00 €', 'balance': '600,00 € D'},
  ],
};

/// The till's own fields of [_sampleTillReceipt].
final _sampleTill = {for (final k in tillReportPlaceholders) k: tillReportData(_sampleTillReceipt)[k]};
