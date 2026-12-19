// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5209 — the report's data map of an issued invoice holds the invoice's own
// payment reference under `invoice_reference`: the frozen QR reference when
// the business receives on a QR-IBAN, else the creditor reference (frozen, or
// for an older invoice its number's own); nothing for a proforma, a credit
// note, or a business with no account. `payment_reference` keeps the
// workspace's hint, the same on every invoice.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _frozenQrr = '100000000000000000000000416';

Workspace _workspace(Map<String, dynamic> pay) => Workspace(
  id: 'ws-1',
  name: 'Test Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'CODE123456',
  paymentInstructions: pay,
);

Invoice _invoice({int total = 12000, Map<String, Object?>? snapshot}) => Invoice(
  id: 'inv-1', workspaceId: 'ws-1', memberId: 'm1',
  number: 'INV-2026-0007', issuedAt: DateTime(2026, 7),
  title: '2026-07', lines: const [], totalCents: total,
  currency: 'EUR', memberName: 'Ana Martin', memberAddress: '',
  workspaceName: 'Test Space', workspaceAddress: '', issuerName: 'Flo',
  signature: 'f', legalSnapshot: snapshot,
);

Map<String, Object?> _data(Invoice invoice, Workspace workspace, {bool proforma = false}) =>
    invoiceReportData(const ReportStrings(), invoice,
        proforma: proforma, copy: false, workspace: workspace,
        reference: ActiveTaxReference.current);

void main() {
  final iban = _workspace({'iban': 'FR76 3000 6000 0112 3456 7890 189', 'reference': 'Member name and month'});

  test('an issued invoice carries its frozen creditor reference; the hint stays '
      'the workspace\'s', () {
    final data = _data(_invoice(snapshot: const {'rf': 'RF18539007547034'}), iban);
    expect(data['invoice_reference'], 'RF18539007547034');
    expect(data['payment_reference'], 'Member name and month');
  });

  test('an older invoice carries the reference its number derives', () {
    expect(_data(_invoice(), iban)['invoice_reference'], 'RF48INV20260007');
  });

  test('a QR-IBAN takes the frozen QR reference, and none without one', () {
    final qr = _workspace({'qr_iban': 'CH44 3199 9123 0008 8901 2'});
    expect(_data(_invoice(snapshot: const {'qrr': _frozenQrr, 'rf': 'RF18539007547034'}), qr)
        ['invoice_reference'], _frozenQrr);
    expect(_data(_invoice(), qr)['invoice_reference'], '');
  });

  test('a proforma, a credit note and a business without an account print none', () {
    expect(_data(_invoice(), iban, proforma: true)['invoice_reference'], '');
    expect(_data(_invoice(total: -12000), iban)['invoice_reference'], '');
    expect(_data(_invoice(), _workspace(const {}))['invoice_reference'], '');
  });

  test('the field is a placeholder of every template, in the bank group', () {
    expect(InvoicePdfTemplate.placeholders, contains('invoice_reference'));
  });
}
