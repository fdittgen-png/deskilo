// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 (leaf 5, AC3) / #3730 -- an invoice row as a newer server writes it,
// read through the app's own reader: one line this app understands (1.5 h),
// one of a commercial version it does not know (2.25 m) and one of a supply
// kind it does not know. Every consumer reads the unknown lines' raw facts or
// refuses them; none shows the legacy integer 1, states them in a structured
// invoice, offers them to a credit note, or recomputes their amounts into
// something the server did not freeze.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/application/jurisdiction/invoice_document_context_builder.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line as the server writes it: the legacy members an integer reader
/// reads (quantity 1, the gross), and the commercial facts.
Map<String, Object?> _line(
  String id,
  String quantity,
  String unit,
  String unEce,
  String price,
  int net,
  int gross, {
  int version = 1,
  String supply = 'general',
}) => {
  'kind': 'service',
  'label': 'Line $id',
  'quantity': 1,
  'amount_cents': gross,
  'vat_percent': 20,
  'vat_category': 'S',
  'commercial': {
    'version': version,
    'line_id': id,
    'quantity': quantity,
    'unit': {'code': unit, 'un_ece_code': unEce, 'label': unit},
    'unit_price': {
      'amount': price,
      'currency': 'EUR',
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': supply,
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '$net',
      'tax_minor': '${gross - net}',
      'gross_minor': '$gross',
      'rule': 'half_up_per_line',
    },
  },
};

final _row = <String, dynamic>{
  'id': 'inv-future',
  'workspace_id': 'ws-1',
  'member_id': 'member-1',
  'number': 'F-2026-0099',
  'issued_at': '2026-11-30T09:00:00Z',
  'title': '2026-11-30',
  'source': 'standalone',
  'currency': 'EUR',
  'total_cents': 14400 + 1080 + 600,
  'member_name': 'Ana Martin',
  'member_address': '1 rue X, 75001 Paris',
  'workspace_name': 'Kessler Conseil',
  'workspace_address': '3 rue Y, 34000 Montpellier',
  'issuer_name': 'Bruno',
  'signature': 'f' * 64,
  'lines': [
    _line('L-1', '1.5', 'h', 'HUR', '80', 12000, 14400),
    _line('L-2', '2.25', 'm', 'MTR', '4', 900, 1080, version: 2),
    _line(
      'L-3',
      '1',
      'piece',
      'C62',
      '5',
      500,
      600,
      supply: 'digital_download',
    ),
  ],
};

const _seller = InvoiceParty(
  name: 'Kessler Conseil',
  street: '3 rue Y',
  city: 'Montpellier',
  postalCode: '34000',
  country: 'FR',
  vatId: 'FR40303265045',
  vatRegime: 'vat_registered',
);
const _buyer = InvoiceParty(
  name: 'Ana Martin',
  street: '1 rue X',
  city: 'Paris',
  postalCode: '75001',
  country: 'FR',
);

EInvoiceInput _input(Invoice invoice) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: invoice,
  seller: _seller,
  buyer: _buyer,
  lineText: (line) => line.label,
  reference: ActiveTaxReference.current,
);

void main() {
  final invoice = Invoice.fromRow(_row, clock: (at) => at);
  final [known, newer, unknownSupply] = invoice.lines;

  test('the app reads the row: the known line exactly, the others as raw facts it cannot use', () {
    expect(known.commercial, isA<CommercialLineV1>());
    expect(newer.unsupportedFacts?.reason, CommercialRefusal.unknownVersion);
    expect(
      unknownSupply.unsupportedFacts?.reason,
      CommercialRefusal.unknownSupply,
    );
    expect(
      [for (final l in invoice.lines) l.quantityText],
      ['1.5', '2.25', '1'],
    );
    expect(
      newer.exactFacts,
      isNull,
      reason: 'nothing of a newer version is interpreted',
    );
  });

  test('the printed document shows the raw quantity, never the legacy 1', () {
    final data = invoiceReportData(
      const ReportStrings(),
      invoice,
      reference: ActiveTaxReference.current,
      proforma: false,
      copy: false,
    );
    final qty = [for (final l in data['lines']! as List) (l as Map)['qty']];
    expect(qty, ['1.5 h', '2.25', '1']);
    expect(newer.printedQuantity, isNot('1'));
  });

  test('no structured invoice states a line it cannot interpret: CII, UBL, the national profiles, SAF-T', () {
    for (final format in [
      EInvoiceFormat.en16931Cii,
      EInvoiceFormat.en16931Ubl,
      EInvoiceFormat.xrechnung,
      EInvoiceFormat.peppolBis,
    ]) {
      expect(
        () => buildChannelEInvoiceXml(format, _input(invoice)),
        throwsA(isA<CommercialOutputBlocked>()),
        reason: format.name,
      );
    }
    expect(
      () => invoiceDocumentContextOf(_input(invoice)),
      throwsA(isA<CommercialOutputBlocked>()),
      reason: 'FatturaPA, KSeF and Verifactu read the same context',
    );
    expect(
      () => buildSafTFile(
        SafTRequest(
          invoices: [invoice],
          matches: const {},
          company: _seller,
          currency: 'EUR',
          softwareVersion: safTSoftwareVersion,
          createdAt: DateTime(2026, 12),
          lineText: (line) => line.label,
          reference: ActiveTaxReference.current,
        ),
      ),
      throwsA(isA<CommercialOutputBlocked>()),
      reason: 'SAF-T',
    );
  });

  test('a credit note offers only the line it can read', () {
    expect(
      [
        for (final c in creditableLines(invoice, [invoice])) c.lineId,
      ],
      ['L-1'],
    );
  });

  test('the tax point declares the frozen net of the known line and the legacy split of the others, '
      'which the server keeps equal to their frozen nets', () {
    expect(
      [for (final l in invoice.lines) l.authoritativeNetCents],
      [12000, 900, 500],
    );
    final declared = vatTaxPointLedger(
      [invoice],
      dayOf: (d) => DateTime(d.year, d.month, d.day),
      reference: ActiveTaxReference.current,
    );
    expect(declared.fold<int>(0, (s, a) => s + a.netCents), 12000 + 900 + 500);
  });
}
