// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Work on a building abroad in the VAT report and in the French e-reporting.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_vat_filings.dart';
import 'package:deskilo/features/money/domain/fr_ereporting.dart';
import 'package:deskilo/features/money/domain/vat_report.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/building_abroad_documents.dart';
import '../../helpers/fr_ereport.dart';

/// The calendar day of an instant, for documents dated in local time.
DateTime _day(DateTime at) => DateTime(at.year, at.month, at.day);

/// The VAT report of February 2027 for [invoices].
VatReport _report(List<Invoice> invoices) => buildVatReport(
  invoices,
  start: DateTime(2027, 2),
  end: DateTime(2027, 2, 28),
  zeroCategory: 'E',
  reference: ActiveTaxReference.current,
  dayOf: _day,
);

void main() {
  test('the VAT report states it on its own line, as the VAT return does', () {
    final report = _report([
      abroadInvoice('DE', 'IT', [abroadLine(4000), abroadLine(10000, place: 'FR')]),
      abroadInvoice('DE', 'DE', [abroadLine(500, category: 'G', place: 'CH')], number: 'F-2'),
    ]);
    expect([for (final t in report.rateTotals) (t.category, t.netCents, t.documentCount)], [('AE', 4000, 1), ('abroad', 10500, 2)]);
    expect(report.abroadNetCents, 10500);
    expect(report.netCents, 14500);
    expect(vatReportCsv(report, currency: 'EUR').split('\n').where((r) => r.contains(';abroad;')), hasLength(2));
  });

  test('the line beside it keeps its own category', () {
    final report = _report([
      abroadInvoice('DE', 'IT', [abroadLine(4000), abroadLine(10000, category: 'G', place: 'CH')]),
    ]);
    expect([for (final p in report.positions) (p.category, p.netCents)], [('AE', 4000), ('abroad', 10000)]);
  });

  test('a report without it is as before', () {
    final report = _report([
      abroadInvoice('DE', 'IT', [abroadLine(4000)]),
    ]);
    expect(report.rateTotals.single.category, 'AE');
    expect(report.abroadNetCents, 0);
  });

  group('the French e-reporting', () {
    FrEReport reported(List<InvoiceLine> lines) => frEReport(
      [
        abroadInvoice('FR', 'DE', lines).copyWith(
          legalSnapshot: {'schema': 1, 'buyer_capacity': 'business', 'capacity_source': 'member', 'buyer_country': 'DE'},
        ),
      ],
      start: DateTime(2027, 2),
      end: DateTime(2027, 2, 28),
      reference: ActiveTaxReference.current,
      dayOf: _day,
      basis: EReportingBasis(homeCountry: eReportingCountry),
    );

    test('reports it as a sale not taxed in France', () {
      final report = reported([abroadLine(10000, place: 'ES')]);
      expect(report.unresolved, isEmpty);
      expect([for (final t in report.internationalTransactions) (t.category, t.netCents, t.vatCents)], [('TNT1', 10000, 0)]);
    });

    test('takes its materials with the work, not as goods sent abroad', () {
      final report = reported([abroadLine(10000, place: 'ES', supply: 'goods')]);
      expect(report.unresolved, isEmpty);
      expect([for (final t in report.internationalTransactions) (t.category, t.netCents)], [('TNT1', 10000)]);
      expect(reported([abroadLine(10000, supply: 'goods')]).unresolved, isNotEmpty);
    });
  });
}
