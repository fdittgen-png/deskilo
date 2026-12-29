// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One month at a French till, end to end: the pgTAP file 1499_till_in_the_returns.sql proves that the books and the return
// come to 180.00 net and 32.55 VAT; here the French sales report is made of the very answer that file pins, and comes to the
// same cent. The invoice paid at the till is in it once.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_vat_filings.dart';
import 'package:deskilo/features/money/data/supabase_till_in_returns.dart';
import 'package:deskilo/features/money/domain/fr_ereporting.dart';
import 'package:deskilo/features/money/domain/fr_ereporting_capacity.dart';
import 'package:deskilo/features/money/domain/fr_ereporting_events.dart';
import 'package:deskilo/features/money/domain/till_in_returns.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The answer of the server the database test pins, between its two marks.
Map<String, Object?> _pinned() {
  final sql = File('supabase/tests/database/1499_till_in_the_returns.sql').readAsStringSync();
  final marked = sql.split('-- MONTH\n')[1].split('-- END OF MONTH')[0].trim();
  return jsonDecode(marked.substring(1, marked.length - 1)) as Map<String, Object?>;
}

/// The invoice of the same month, paid at the till on the day it was made.
final _invoice = Invoice(
  id: 'i1',
  workspaceId: 'ws-1',
  memberId: 'm-1',
  number: 'F-1',
  issuedAt: WorkspaceTime.at(2026, 11, 10, 9).toUtc(),
  period: '2026-11',
  title: 'Desk',
  lines: const [InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20)],
  totalCents: 12000,
  currency: 'EUR',
  memberName: 'M',
  memberAddress: '',
  workspaceName: 'Rennes',
  workspaceAddress: '',
  issuerName: 'M',
  signature: 's',
  legalSnapshot: const {'schema': 1, 'buyer_capacity': 'consumer', 'capacity_source': 'member', 'buyer_country': 'FR'},
);

/// The report of November with [till], for a seller whose VAT on services falls due with the money or not.
FrEReport _november(TillInReturns? till, {bool onReceipts = true}) => frEReportOf(
  FrReportEvents.of(
    [_invoice],
    matches: {
      'i1': InvoiceMatch(invoiceId: 'i1', paidCents: 12000, resolution: 'exact', matchedAt: WorkspaceTime.at(2026, 11, 10, 10).toUtc()),
    },
    reference: ActiveTaxReference.current,
    dayOf: WorkspaceTime.dateOf,
    basis: EReportingBasis(homeCountry: eReportingCountry, onReceipts: onReceipts),
  ),
  start: DateTime(2026, 11),
  end: DateTime(2026, 11, 30),
  currency: 'EUR',
  till: till,
);

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  test('the French report comes to the cent of the return and the books', () {
    final report = _november(tillInReturnsOf(_pinned()));
    expect(report.isComplete, isTrue);
    expect(report.b2cTransactions.fold(0, (sum, t) => sum + t.netCents), 18000);
    expect(report.b2cTransactions.fold(0, (sum, t) => sum + t.vatCents), 3255);
    expect(
      [for (final t in report.b2cTransactions) '${t.on.day} ${t.category} ${t.percent} ${t.netCents} ${t.vatCents} ${t.count}']..sort(),
      [
        '10 TPS1 20.0 10000 2000 1',
        '14 TLB1 20.0 5000 1000 1',
        '14 TPS1 10.0 2000 200 1',
        '14 TPS1 20.0 3000 600 1',
        '20 TPS1 20.0 -3000 -600 1',
        '28 TLB1 5.5 1000 55 1',
      ],
    );
  });

  test('the money of services is reported on its day, also the money given back', () {
    expect(
      [for (final p in _november(tillInReturnsOf(_pinned())).b2cPayments) '${p.on.day} ${p.percent} ${p.grossCents} ${p.vatCents}'],
      ['10 20.0 12000 2000', '14 20.0 3600 600', '14 10.0 2200 200', '21 20.0 -3600 -600'],
    );
    expect(_november(tillInReturnsOf(_pinned()), onReceipts: false).b2cPayments, isEmpty);
  });

  test('a sale at the till joins the invoice of the same day, kind and rate', () {
    final report = _november(TillInReturns(
      currency: 'EUR',
      days: [(day: DateTime(2026, 11, 10), goods: false, percent: 20, netCents: 100, taxCents: 20, receipts: 3)],
      money: [(day: DateTime(2026, 11, 10), percent: 20, grossCents: 120, taxCents: 20)],
    ));
    final line = report.b2cTransactions.single;
    expect((line.netCents, line.vatCents, line.count), (10100, 2020, 4));
    expect(report.b2cPayments.single.grossCents, 12120);
  });

  test('a service without tax is told apart from a taxed one', () {
    final report = _november(TillInReturns(
      currency: 'EUR',
      days: [(day: DateTime(2026, 11, 11), goods: false, percent: 0, netCents: 100, taxCents: 0, receipts: 1)],
    ));
    expect(report.b2cTransactions.last.category, 'TNT1');
  });

  test('a receipt nobody can sort stops the report, whatever the server calls the reason', () {
    final report = _november(TillInReturns(
      currency: 'EUR',
      open: [
        (receiptId: 'a', number: 'R1', day: DateTime(2026, 11, 5), reason: 'till_sale_to_business'),
        (receiptId: 'b', number: 'R2', day: DateTime(2026, 11, 5), reason: 'capacity_unknown'),
        (receiptId: 'c', number: 'R3', day: DateTime(2026, 11, 5), reason: 'a word of tomorrow'),
        (receiptId: 'd', number: 'R4', day: DateTime(2026, 12, 5), reason: 'capacity_unknown'),
      ],
    ));
    expect(report.isComplete, isFalse);
    expect(report.toXml, throwsStateError);
    expect(
      {for (final u in report.unresolved) u.number: u.reasons.single},
      {
        'R1': FrUnresolvedReason.tillSaleToBusiness,
        'R2': FrUnresolvedReason.tillCustomerUnknown,
        'R3': FrUnresolvedReason.unsupportedCommercialLine,
      },
    );
  });

  test('without a till the file is the one it was, to the byte', () {
    expect(_november(const TillInReturns(currency: 'EUR')).toXml(), _november(null).toXml());
  });
}
