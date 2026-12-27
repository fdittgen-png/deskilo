// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Work on a building abroad in the VAT return: taxed where the building stands, so it stands apart and in no box of any country's form.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/vat_declaration_build.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line without VAT of [cents] in [category], work on a building in [place] when one is named.
InvoiceLine _line(int cents, {String category = 'AE', String? place}) => invoiceLineFromSnapshot({
  'kind': 'service',
  'quantity': 1,
  'label': 'Work',
  'amount_cents': cents,
  'vat_percent': 0,
  'vat_category': category,
  'commercial': {
    'version': 1,
    'line_id': '00000000-0000-4000-8000-000000000001',
    'position': 1,
    'description': 'Work',
    'quantity': '1',
    'unit': {'code': 'hour', 'label': 'h', 'un_ece_code': 'HUR'},
    'unit_price': {'amount': '10', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
    'supply': place == null ? 'general' : 'property',
    'tax_facts': <String, Object?>{},
    'amounts': {'currency': 'EUR', 'net_minor': '$cents', 'tax_minor': '0', 'gross_minor': '$cents', 'rule': 'half_up_per_line'},
    'place_country': ?place,
  },
});

/// An invoice of [lines] issued on [issued], or a credit note when they come to less than nothing.
Invoice _invoice(String id, DateTime issued, List<InvoiceLine> lines) => Invoice(
  id: id,
  workspaceId: 'ws',
  memberId: 'm',
  number: id,
  issuedAt: issued,
  title: id,
  lines: lines,
  totalCents: lines.fold(0, (sum, l) => sum + l.amountCents),
  currency: 'EUR',
  memberName: 'Kunde',
  memberAddress: '',
  workspaceName: 'Demo',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
);

/// The lines of the September return of [invoices].
List<VatDeclarationLine> _return(List<Invoice> invoices) => computeVatDeclarationLines(
  invoices,
  DateTime(2026, 9),
  DateTime(2026, 9, 30),
  reference: ActiveTaxReference.current,
  dayOf: (at) => DateTime(at.year, at.month, at.day),
);

/// The return line of [net] without VAT in [category], as the server writes it.
VatDeclarationLine _zero(String category, int net) => VatDeclarationLine.fromJson({
  'percent': 0,
  'category': category,
  'gross_cents': net,
  'net_cents': net,
  'vat_cents': 0,
  'invoice_count': 1,
});

void main() {
  test('work abroad stands apart from other work without VAT, and a credit note takes away from it', () {
    final lines = _return([
      _invoice('mixed', DateTime(2026, 9, 3), [_line(1500), _line(1000, place: 'DE')]),
      _invoice('outside the Union', DateTime(2026, 9, 4), [_line(4000, category: 'G', place: 'CH')]),
      _invoice('credit', DateTime(2026, 9, 5), [_line(-300, place: 'DE')]),
      _invoice('home', DateTime(2026, 9, 6), [_line(700, category: 'E', place: 'DE')]),
    ]);
    expect({for (final l in lines) l.category: l.netCents}, {'': 2200, 'abroad': 4700});
  });

  test('the export states it once, apart from the rates and the boxes, and only where there is some', () {
    String exported(List<VatDeclarationLine> lines) => vatDeclarationXml(
      declaration: VatDeclaration(
        id: 'd',
        workspaceId: 'ws',
        periodStart: DateTime(2026, 9),
        periodEnd: DateTime(2026, 9, 30),
        status: 'prepared',
        lines: lines,
        totalNetCents: 1500,
        totalVatCents: 0,
        currency: 'EUR',
        invoiceCount: 1,
        createdAt: DateTime.utc(2026, 10),
      ),
      workspaceName: 'Demo',
      vatId: 'DE1',
      countryCode: 'DE',
      reference: ActiveTaxReference.current,
    );
    final xml = exported([_zero('AE', 1500), _zero('abroad', 4700)]);
    expect('4700'.allMatches(xml), hasLength(1));
    expect(xml, contains('<work-on-buildings-abroad taxed="where the building stands" box="none">'));
    expect(exported([_zero('AE', 1500)]), isNot(contains('abroad')));
  });

  test('Spain reads it in box 120, as not subject by the rules of location', () {
    final lines = vatDeclarationLinesOf(
      vatTaxPointLedger(
        [
          _invoice('inside the Union', DateTime(2026, 9, 3), [_line(1500), _line(1000, place: 'DE')]),
          _invoice('outside the Union', DateTime(2026, 9, 4), [_line(4000, category: 'G', place: 'CH')]),
          _invoice('credit', DateTime(2026, 9, 5), [_line(-300, place: 'DE')]),
        ],
        basis: VatTaxPointBasis.invoiceDate.forReturnOf('ES'),
        reference: ActiveTaxReference.current,
        dayOf: (at) => DateTime(at.year, at.month, at.day),
      ),
      DateTime(2026, 9),
      DateTime(2026, 9, 30),
    );
    final boxes = vatFormBoxes('ES', lines, periodEnd: DateTime(2026, 9, 30), reference: ActiveTaxReference.current);
    expect({for (final b in boxes) if (b.netCents != 0) b.code: b.netCents}, {'59': 1500, '120': 4700});
  });

  test('no box of any country reads the word the server has for it, nor does a Spanish return stored with it', () {
    for (final country in ['AT', 'BE', 'CA', 'CH', 'DE', 'ES', 'FR', 'GB', 'IT', 'LU', 'NL', 'PL', 'PT', 'US']) {
      List<String> filled(List<VatDeclarationLine> lines) => [
        for (final b in vatFormBoxes(country, lines, periodEnd: DateTime(2026, 9, 30), reference: ActiveTaxReference.current))
          '${b.code} ${b.netCents} ${b.vatCents}',
      ];
      final others = [_zero('AE', 1500), _zero('G', 900)];
      expect(filled([...others, _zero('abroad', 4700)]), filled(others), reason: country);
      expect(filled([_zero('abroad', 4700)]), filled(const []), reason: country);
    }
  });

  test('Sage gets it as out of scope, not as a service to a business in another country of the Union', () {
    List<(String, int, String)> codes(List<InvoiceLine> lines) {
      final net = lines.fold(0, (sum, l) => sum + l.amountCents);
      final trail = sageRowsOfInvoices(
        invoices: [
          _invoice('sage', DateTime(2026, 9, 3), lines).copyWith(
            sellerParty: const InvoiceParty(name: 'Demo', country: 'GB'),
            buyerParty: const InvoiceParty(name: 'Kunde', country: 'FR', memberNumber: 'C-0042'),
            vatTotals: [InvoiceVatTotal(percent: 0, category: 'AE', grossCents: net, netCents: net, vatCents: 0)],
          ),
        ],
        matches: const {},
        accounts: SageAccounts(reference: ActiveTaxReference.current),
        customers: const SageCustomers(memberNumbers: {}, sellerCountry: 'GB'),
        baseCurrency: 'EUR',
        groupOf: (t) => ActiveTaxReference.current.groupOfRate('GB', t.percent, t.category),
      );
      expect(trail.blockers, isEmpty);
      return [for (final r in trail.rows) (r.taxCode, r.netMinor, r.countryOfVat)];
    }

    expect(codes([_line(1500)]), [('T22', 1500, 'FR')]);
    expect(codes([_line(1500), _line(1000, place: 'DE')]), [('T22', 1500, 'FR'), ('T9', 1000, '')]);
    expect(codes([_line(1000, place: 'DE')]), [('T9', 1000, '')]);
  });
}
