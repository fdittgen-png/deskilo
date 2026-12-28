// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From 1 January 2027 two notes on Italian documents name the law in force: the one of the flat-rate regime and the one
// of VAT that is due when it is paid. The day of the document decides, so a document of December keeps its words when it
// is printed again, reminded of or credited in January.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';

const _flatRateBefore = "Operazione senza applicazione dell'IVA ai sensi dell'art. 1, commi 54-89, L. 190/2014.";
const _flatRateNow = "Operazione senza applicazione dell'IVA ai sensi degli artt. 232-243, D.Lgs. 117/2026.";
const _cashBefore = 'IVA per cassa (art. 32-bis D.L. 83/2012).';
const _cashNow = 'IVA per cassa (art. 132 D.Lgs. 10/2026).';

/// The Italian business, with VAT or without.
Workspace _business({bool vat = false}) => Workspace(
  id: 'ws-1',
  name: 'Studio',
  countryCode: 'IT',
  currencyCode: 'EUR',
  timezone: 'Europe/Rome',
  inviteCode: 'CODE',
  vatRegime: vat ? 'vat_registered' : 'exempt',
  invoiceLegal: vat ? const {'vat_exigibility': 'payment'} : const {},
);

/// A document of [day]; [credits] is the invoice it gives back, [frozen] what the server froze beside the usual facts.
Invoice _document(DateTime day, {String? credits, Map<String, Object?> frozen = const {}}) => Invoice(
  id: 'inv-${day.year}',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'F-${day.year}',
  issuedAt: day,
  period: '2026-12',
  title: 'Dicembre',
  lines: [InvoiceLine(label: 'Quota', amountCents: credits == null ? 10000 : -10000)],
  totalCents: credits == null ? 10000 : -10000,
  currency: 'EUR',
  memberName: 'Ada',
  memberAddress: '',
  workspaceName: 'Studio',
  workspaceAddress: '',
  issuerName: 'Ada',
  signature: 'sig',
  creditOfInvoiceId: credits,
  legalSnapshot: {'schema': 1, 'seller_country': 'IT', 'vat_exigibility': 'payment', ...frozen},
);

/// The two notes [invoice] prints: why it has no VAT, and when its VAT is due.
({Object? exempt, Object? cash}) _notes(Invoice invoice, {bool copy = false}) {
  Object? printed(String field, {required bool vat}) => invoiceReportData(
    const ReportStrings(),
    invoice,
    reference: ActiveTaxReference.current,
    workspace: _business(vat: vat),
    proforma: false,
    copy: copy,
  )[field];
  return (exempt: printed('exemption_reason', vat: false), cash: printed('vat_exigibility_mention', vat: true));
}

void main() {
  final december = DateTime(2026, 12, 31, 18), january = DateTime(2027, 1, 1, 9);
  const before = (exempt: _flatRateBefore, cash: _cashBefore), now = (exempt: _flatRateNow, cash: _cashNow);

  test('an invoice of 31 December and one of 1 January name the law of their day', () {
    expect(_notes(_document(december)), before);
    expect(_notes(_document(january)), now);
  });

  test('an invoice of December that is printed again keeps its notes', () {
    // the words come from the day on the document: nothing of the day it is printed on is handed over
    expect(_notes(_document(december), copy: true), before);
  });

  test('a credit note names no law its invoice did not name', () {
    expect(_notes(_document(january, credits: 'inv-2026', frozen: const {'notes_on': '2026-12-31'})), before);
    expect(_notes(_document(DateTime(2027, 2, 3), credits: 'inv-2027', frozen: const {'notes_on': '2027-01-01'})), now);
  });

  test('a credit note that froze no day of its invoice keeps the rule it was printed by', () {
    expect(_notes(_document(december, credits: 'inv-2026')), before);
  });

  test('a reminder repeats the note of its invoice', () {
    Object? reminded(Invoice invoice) => reminderReportData(
      const ReportStrings(),
      ReminderFacts(workspace: _business(), now: DateTime(2027, 2, 15)),
      invoice,
      level: 1,
      reference: ActiveTaxReference.current,
    )['exemption_reason'];
    expect(reminded(_document(december)), _flatRateBefore);
    expect(reminded(_document(january)), _flatRateNow);
  });

  test('a letter of its own names the law of the day it is dated', () {
    Object? noted(DateTime? on) => letterMentionData(
      const ReportStrings(),
      _business(),
      reference: ActiveTaxReference.current,
      on: on,
    )['exemption_reason'];
    expect(noted(december), _flatRateBefore);
    expect(noted(january), _flatRateNow);
    expect(noted(null), _flatRateBefore, reason: 'without a day the last confirmed words answer');
  });

  test('the notes of every other country, and the other Italian ones, are the same on both days', () {
    final mentions = ActiveTaxReference.current.rows.where((r) => r.domain == TaxDomain.mention).toList();
    expect(mentions, isNotEmpty);
    for (final row in mentions) {
      if (row.country == 'IT' && (row.key == 'exempt' || row.key == 'exigibility_receipts')) continue;
      final (last, first) = (
        ActiveTaxReference.current.mentionFor(row.key, row.country, asOf: '2026-12-31'),
        ActiveTaxReference.current.mentionFor(row.key, row.country, asOf: '2027-01-01'),
      );
      expect(first, last, reason: '${row.country} ${row.key}');
    }
  });

  test('the new rows name their source and wait for a confirmation', () {
    final added = [
      for (final r in ActiveTaxReference.current.rows)
        if (r.domain == TaxDomain.mention && r.country == 'IT' && r.validFrom == '2027-01-01') r,
    ];
    expect({for (final r in added) r.key}, {'exempt', 'exigibility_receipts'});
    for (final row in added) {
      expect(row.confirmed, isFalse);
      expect(row.source, contains('version 1.5 of 20 November 2026'));
    }
  });
}
