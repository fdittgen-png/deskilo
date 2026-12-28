// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month of a deposit invoice made in Spain for money already received: the VAT return, the SII export and the libro
// registro name the month of the money with the same amounts, though the invoice is of a later day. Every other document
// stands in the registers by its own day.
import 'dart:convert' show utf8;

import 'package:archive/archive.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/vat_register_files.dart';
import 'package:deskilo/features/money/domain/vat_filing_files.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'goods_due_fixture.dart';

/// A document [number] of [issued] over [lines] by a business in Spain, for a customer with a Spanish tax number.
Invoice _document(String number, DateTime issued, List<InvoiceLine> lines) => Invoice(
  id: number,
  workspaceId: 'w',
  memberId: 'm',
  number: number,
  issuedAt: issued,
  title: number,
  lines: lines,
  totalCents: lines.fold(0, (sum, l) => sum + l.amountCents),
  currency: 'EUR',
  memberName: 'Taller Luz, S.L.',
  memberAddress: '',
  workspaceName: 'Espacio',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
  vatTotals: [
    for (final percent in {for (final l in lines) l.vatPercent})
      for (final own in [lines.where((l) => l.vatPercent == percent)])
        for (final (gross, net) in [(own.fold(0, (s, l) => s + l.amountCents), own.fold(0, (s, l) => s + (l.amountCents / (1 + percent / 100)).round()))])
          InvoiceVatTotal(percent: percent, category: own.first.vatCategory, grossCents: gross, netCents: net, vatCents: gross - net),
  ],
  buyerParty: const InvoiceParty(name: 'Taller Luz, S.L.', country: 'ES', vatId: 'ESA58818501'),
  legalSnapshot: const {'seller_country': 'ES', 'vat_exigibility': 'invoice'},
);

/// A line of a deposit of [gross] cents at [percent]; [received] is the day of the money where the document names it.
InvoiceLine _asked(int gross, {double percent = 21, String? received, String supply = 'general'}) =>
    dueLine(supply, gross, percent, null, deposit: {'role': 'asked', 'for': 'service', 'received_on': ?received})
        .copyWith(vatCategory: percent == 0 ? 'E' : 'S');

/// The return's own reading of [documents], each paid as [payments] says; a document that names none is unpaid.
List<VatTaxPointAmount> _ledger(List<Invoice> documents, Map<String, List<TaxPointPayment>> payments) => vatTaxPointLedger(
  documents,
  matches: {
    for (final MapEntry(:key, :value) in payments.entries)
      key: InvoiceMatch(
        invoiceId: key,
        resolution: 'exact',
        paymentLedgerId: 'l-$key',
        paidCents: value.fold(0, (sum, p) => sum + p.cents),
        matchedAt: value.first.on,
      ),
  },
  instalments: payments,
  basis: VatTaxPointBasis(vatTaxPointPolicy('ES', reference: ActiveTaxReference.current).standard),
  reference: ActiveTaxReference.current,
  dayOf: dueDay,
);

/// The registers of [documents] for a business that files each month.
VatRegisterFiles _files(List<Invoice> documents, Map<String, List<TaxPointPayment>> payments) => VatRegisterFiles(
  party: const VatFilingParty(
    countryCode: 'ES', name: 'Espacio Coworking, S.L.', street: '', postalCode: '', city: '', vatId: 'ESB12345678', legalId: ''),
  invoices: () async => documents,
  taxPoints: () async => _ledger(documents, payments),
  declarations: () async => const [],
  reference: ActiveTaxReference.current,
  monthly: true,
);

/// The records of the SII export of month [month] of 2027: number, period, day of issue, day of the operation, the sum of
/// the bases and of the tax.
Future<List<String>> _sii(VatRegisterFiles files, int month) async {
  final file = await files.esSii(start: DateTime(2027, month), end: DateTime(2027, month + 1, 0));
  if (file == null) return const [];
  String text(XmlElement e, String tag) => e.findAllElements('sii:$tag').map((x) => x.innerText).join('+');
  return [
    for (final r in XmlDocument.parse(utf8.decode(file.bytes)).findAllElements('siiLR:RegistroLRFacturasEmitidas'))
      [
        text(r, 'NumSerieFacturaEmisor'),
        '${text(r, 'Ejercicio')}-${text(r, 'Periodo')}',
        text(r, 'FechaExpedicionFacturaEmisor'),
        text(r, 'FechaOperacion'),
        text(r, 'BaseImponible'),
        text(r, 'CuotaRepercutida'),
      ].join(' '),
  ];
}

/// The lines of the libro of 2027 up to the end of [month]: number, period, day of issue, day of the operation, base, tax.
Future<List<String>> _libro(VatRegisterFiles files, int month) async {
  final file = await files.esLibro(end: DateTime(2027, month + 1, 0), activity: 'A038612');
  if (file == null) return const [];
  final zip = ZipDecoder().decodeBytes(file.bytes);
  XmlDocument part(String name) => XmlDocument.parse(utf8.decode(zip.files.singleWhere((f) => f.name == name).content as List<int>));
  final shared = zip.files.any((f) => f.name == 'xl/sharedStrings.xml')
      ? [for (final s in part('xl/sharedStrings.xml').findAllElements('si')) s.innerText]
      : const <String>[];
  String cell(XmlElement row, String column) {
    final c = row.findElements('c').where((c) => c.getAttribute('r')!.replaceAll(RegExp(r'\d'), '') == column).firstOrNull;
    if (c == null) return '';
    return c.getAttribute('t') == 's' ? shared[int.parse(c.innerText)] : c.innerText;
  }

  return [
    for (final row in part('xl/worksheets/sheet1.xml').findAllElements('row').skip(2))
      if (cell(row, 'L').isNotEmpty)
        [
          cell(row, 'L'),
          '${cell(row, 'A')}-${cell(row, 'B')}',
          for (final c in ['I', 'J', 'V', 'X']) cell(row, c).replaceFirst(RegExp(r'\.0$'), ''),
        ].join(' '),
  ];
}

/// What the return of month [month] of 2027 states: net and tax of each rate.
List<String> _return(List<Invoice> documents, Map<String, List<TaxPointPayment>> payments, int month) => [
  for (final l in vatDeclarationLinesOf(_ledger(documents, payments), DateTime(2027, month), DateTime(2027, month + 1, 0)))
    '${l.netCents} ${l.vatCents}',
];

void main() {
  test('money of 31 January, invoice of 2 February: return, SII and libro name January', () async {
    final documents = [_document('D-1', DateTime(2027, 2, 2, 12), [_asked(12100, received: '2027-01-31')])];
    final payments = {'D-1': [TaxPointPayment(DateTime(2027, 1, 31, 12), 12100)]};
    final files = _files(documents, payments);
    expect(_return(documents, payments, 1), ['10000 2100']);
    expect(await _sii(files, 1), ['D-1 2027-01 02-02-2027 31-01-2027 100.00 21.00']);
    expect(await _libro(files, 1), ['D-1 2027-01 02/02/2027 31/01/2027 100 21']);
    expect(_return(documents, payments, 2), isEmpty);
    expect(await _sii(files, 2), isEmpty, reason: 'nothing is left for February');
  });

  test('an order paid in two parts in two months: each deposit stands in the month of its money', () async {
    final documents = [
      _document('D-1', DateTime(2027, 2, 2, 12), [_asked(12100, received: '2027-01-31')]),
      _document('D-2', DateTime(2027, 3, 3, 12), [_asked(24200, received: '2027-02-28')]),
    ];
    final payments = {
      'D-1': [TaxPointPayment(DateTime(2027, 1, 31, 12), 12100)],
      'D-2': [TaxPointPayment(DateTime(2027, 2, 28, 12), 24200)],
    };
    final files = _files(documents, payments);
    expect([for (final m in [1, 2, 3]) _return(documents, payments, m)], [['10000 2100'], ['20000 4200'], isEmpty]);
    expect(await _sii(files, 1), ['D-1 2027-01 02-02-2027 31-01-2027 100.00 21.00']);
    expect(await _sii(files, 2), ['D-2 2027-02 03-03-2027 28-02-2027 200.00 42.00']);
    expect(await _sii(files, 3), isEmpty);
    expect(await _libro(files, 3), ['D-1 2027-01 02/02/2027 31/01/2027 100 21', 'D-2 2027-02 03/03/2027 28/02/2027 200 42']);
  });

  test('money of the first day of a month, invoiced that day: one day, and no day of the operation beside it', () async {
    final documents = [_document('D-1', DateTime(2027, 2, 1, 9), [_asked(12100)])];
    final payments = {'D-1': [TaxPointPayment(DateTime(2027, 2, 1, 9), 12100)]};
    final files = _files(documents, payments);
    expect(_return(documents, payments, 2), ['10000 2100']);
    expect(await _sii(files, 1), isEmpty);
    expect(await _sii(files, 2), ['D-1 2027-02 01-02-2027  100.00 21.00']);
    expect(await _libro(files, 2), ['D-1 2027-02 01/02/2027  100 21']);
  });

  test('a deposit of a taxed and an exempt line names one month with the amounts of both', () async {
    final documents = [
      _document('D-1', DateTime(2027, 2, 2, 12), [_asked(12100, received: '2027-01-31'), _asked(5000, percent: 0, received: '2027-01-31')]),
    ];
    final payments = {'D-1': [TaxPointPayment(DateTime(2027, 1, 31, 12), 17100)]};
    final files = _files(documents, payments);
    expect(_return(documents, payments, 1), ['10000 2100', '5000 0']);
    expect(await _libro(files, 1), ['D-1 2027-01 02/02/2027 31/01/2027 100 21', 'D-1 2027-01 02/02/2027 31/01/2027 50 0']);
    expect(await _sii(files, 1), ['D-1 2027-01 02-02-2027 31-01-2027 50.00+100.00 21.00']);
    expect(await _sii(files, 2), isEmpty);
  });

  test('January closed before the invoice was made: return and registers take the deposit in the open period', () async {
    final documents = [_document('D-1', DateTime(2027, 2, 2, 12), [_asked(12100, received: '2027-01-31')])];
    // the server leaves the payment on the day it was assigned where the books of its own day are closed
    final payments = {'D-1': [TaxPointPayment(DateTime(2027, 2, 2, 12), 12100)]};
    final files = _files(documents, payments);
    expect(_return(documents, payments, 1), isEmpty);
    expect(await _sii(files, 1), isEmpty);
    expect(_return(documents, payments, 2), ['10000 2100']);
    expect(await _sii(files, 2), ['D-1 2027-02 02-02-2027 31-01-2027 100.00 21.00']);
    expect(await _libro(files, 2), ['D-1 2027-02 02/02/2027 31/01/2027 100 21']);
  });

  /// A deposit of 31 January and its credit note of 5 March.
  List<Invoice> credited() => [
    _document('D-1', DateTime(2027, 2, 2, 12), [_asked(12100, received: '2027-01-31')]),
    _document('R-1', DateTime(2027, 3, 5, 12), [_asked(-12100, received: '2027-01-31')]).copyWith(creditOfInvoiceId: 'D-1'),
  ];
  final paid = {
    'D-1': [TaxPointPayment(DateTime(2027, 1, 31, 12), 12100)],
  };

  test('a credited deposit: return, SII and libro take it off in the month the money went back, with the day of the first operation', () async {
    final documents = credited();
    final payments = {
      ...paid,
      'R-1': [TaxPointPayment(DateTime(2027, 4, 7, 12), 12100)],
    };
    final files = _files(documents, payments);
    expect(_return(documents, payments, 1), ['10000 2100']);
    expect(await _sii(files, 1), ['D-1 2027-01 02-02-2027 31-01-2027 100.00 21.00']);
    expect(_return(documents, payments, 3), isEmpty);
    expect(await _sii(files, 3), isEmpty);
    expect(_return(documents, payments, 4), ['-10000 -2100']);
    expect(await _sii(files, 4), ['R-1 2027-04 05-03-2027 31-01-2027 -100.00 -21.00']);
    expect(await _libro(files, 4), contains('R-1 2027-04 05/03/2027 31/01/2027 -100 -21'));
  });

  test('a credited deposit whose money has not gone back is in neither the return nor the registers yet', () async {
    final documents = credited();
    final files = _files(documents, paid);
    for (final month in [3, 4]) {
      expect(_return(documents, paid, month), isEmpty);
      expect(await _sii(files, month), isEmpty);
    }
    expect(await _libro(files, 4), ['D-1 2027-01 02/02/2027 31/01/2027 100 21']);
  });

  test('a deposit whose payment was taken back and its credit note both stay in the registers and come to nothing', () async {
    final documents = credited();
    final files = _files(documents, const {});
    expect(await _sii(files, 1), ['D-1 2027-01 02-02-2027 31-01-2027 100.00 21.00']);
    expect(await _sii(files, 3), ['R-1 2027-03 05-03-2027 31-01-2027 -100.00 -21.00']);
  });

  test('the modelo 347 counts a deposit in the year and the quarter of the libro', () async {
    final documents = [_document('D-1', DateTime(2027, 4, 2, 12), [_asked(484000, received: '2027-03-31')])];
    final files = _files(documents, {'D-1': [TaxPointPayment(DateTime(2027, 3, 31, 12), 484000)]});
    final file = await files.es347(year: 2027, immediateSupply: false);
    expect(utf8.decode(file!.bytes).trim().split('\n').last, endsWith('B;4840.00;4840.00;0.00;0.00;0.00'));
  });

  test('the final invoice takes the deposit off once, in the period of its own day', () async {
    final documents = [
      _document('D-1', DateTime(2027, 2, 2, 12), [_asked(12100, received: '2027-01-31')]),
      _document('F-1', DateTime(2027, 3, 10, 12), [
        dueLine('general', 121000, 21, '2027-03-10'),
        dueLine('general', -12100, 21, null, deposit: {'role': 'deducted', 'invoice_id': 'D-1'}),
      ]),
    ];
    final payments = {'D-1': [TaxPointPayment(DateTime(2027, 1, 31, 12), 12100)]};
    final files = _files(documents, payments);
    expect(_return(documents, payments, 3), ['90000 18900']);
    expect(await _sii(files, 3), ['F-1 2027-03 10-03-2027  900.00 189.00']);
    expect(await _libro(files, 3), ['D-1 2027-01 02/02/2027 31/01/2027 100 21', 'F-1 2027-03 10/03/2027  900 189']);
  });

  test('an ordinary invoice paid in the month before stands in the registers by its own day', () async {
    final documents = [_document('F-1', DateTime(2027, 2, 2, 12), [dueLine('general', 12100, 21, '2027-02-02')])];
    final files = _files(documents, {'F-1': [TaxPointPayment(DateTime(2027, 1, 31, 12), 12100)]});
    expect(await _sii(files, 1), isEmpty);
    expect(await _sii(files, 2), ['F-1 2027-02 02-02-2027  100.00 21.00']);
    expect(await _libro(files, 2), ['F-1 2027-02 02/02/2027  100 21']);
  });
}
