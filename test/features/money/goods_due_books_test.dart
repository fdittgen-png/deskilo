// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The books and the accountant's export show the VAT that the return declares, also where one invoice holds goods and
// services: the invoices of 903_goods_due_at_delivery.sql, each part of whose tax is booked, released and written off
// on its own.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';

const _codes = {
  BookRole.customers: '411',
  BookRole.bank: '512',
  BookRole.revenue: '706',
  BookRole.writeOff: '654',
  BookRole.vatOutput: '44571',
  BookRole.vatPending: '44574',
};

/// The chart of [_codes].
PostingBook _book() => PostingBook(
  issuerSiteId: 'site',
  accounts: [
    for (final MapEntry(key: role, value: code) in _codes.entries)
      BookAccount(
        id: code, workspaceId: 'ws', issuerSiteId: 'site', code: code, name: code,
        type: role.type, isPosting: true, origin: AccountOrigin.manual, revision: 1,
      ),
  ],
  mappings: [
    for (final MapEntry(key: role, value: code) in _codes.entries)
      BookMapping(
        id: role.wire, workspaceId: 'ws', issuerSiteId: 'site', role: role,
        accountId: code, effectiveFrom: DateTime(2020), revision: 1,
      ),
  ],
);

/// The parts of the tax of [invoices], as the books and the export read them.
List<VatTaxPointAmount> _parts(List<Invoice> invoices) => vatTaxPointParts(
  invoices, matches: dueMatches, basis: VatTaxPointBasis.receipt, reference: ActiveTaxReference.current, dayOf: dueDay,
);

/// The entries of the invoice [number].
List<Posting> _entries(String number) {
  final invoices = [dueInvoices.singleWhere((i) => i.number == number)];
  final set = postingsOf(
    invoices: invoices, matches: dueMatches, book: _book(),
    groupOf: (t) => '${t.percent}', taxPoints: VatTaxPointIndex(_parts(invoices)),
  );
  expect(set.blockers, isEmpty);
  return set.postings;
}

/// Credit less debit of [role] in [entries], per entry.
Iterable<(DateTime, int)> _on(Iterable<Posting> entries, BookRole role) => [
  for (final p in entries)
    for (final l in p.lines)
      if (l.role == role) (p.date, l.credit.minor - l.debit.minor),
];

/// What still waits of [number] after all its entries.
int _waits(String number) => _on(_entries(number), BookRole.vatPending).fold(0, (s, e) => s + e.$2);

/// The rows of the FEC of the invoice [number].
List<Map<String, String>> _fec(String number) {
  final invoices = [dueInvoices.singleWhere((i) => i.number == number)];
  final lines = buildFecFile(FecRequest(
    dayOf: dueDay, currency: 'EUR', invoices: invoices, matches: dueMatches,
    company: const InvoiceParty(name: 'W', country: 'FR', legalId: '123456789', vatRegime: 'vat_registered'),
    accounts: FecAccounts(reference: ActiveTaxReference.current, chartCountry: 'FR', journals: accountingJournalsOf(const {})),
    lineText: (line) => invoiceLineText(const ReportStrings(), line),
    taxPoints: _parts(invoices), reference: ActiveTaxReference.current,
  )).split('\r\n').where((l) => l.isNotEmpty).toList();
  final header = lines.first.split('\t');
  return [
    for (final line in lines.skip(1))
      {for (final (i, cell) in line.split('\t').indexed) header[i]: cell},
  ];
}

int _cents(String amount) => (double.parse(amount.replaceAll(',', '.')) * 100).round();

/// The VAT the FEC of [number] moves on [account], per day.
Iterable<(DateTime, int)> _exported(String number, String account) => [
  for (final r in _fec(number))
    if (r['CompteNum'] == account)
      (DateTime.parse(r['EcritureDate']!), _cents(r['Credit']!) - _cents(r['Debit']!)),
];

void main() {
  for (final number in ['GOODS', 'SERVICE', 'MIXED', 'DEPOSIT', 'FINAL', 'RATES', 'GOODS-CN', 'BEFORE', 'EARLIER']) {
    test('return, books and export show the same VAT: $number', () {
      final server = dueOnServer[number]!;
      expect(byMonth(_on(_entries(number), BookRole.vatOutput)), server, reason: 'the books');
      expect(byMonth(_exported(number, '445710')), server, reason: 'the export');
    });
  }

  test('goods are booked at once, only the service waits', () {
    final sale = _entries('MIXED').first;
    expect([for (final l in sale.lines) (l.role, l.credit.minor)],
        [(BookRole.customers, 0), (BookRole.revenue, 100000), (BookRole.vatOutput, 10000), (BookRole.vatPending, 10000)]);
    expect(_waits('MIXED'), 5000);
  });

  test('nothing waits once an invoice is paid, delivered or given up', () {
    expect({for (final n in ['GOODS', 'SERVICE', 'DEPOSIT', 'FINAL', 'EARLIER', 'GIVEN-UP']) n: _waits(n)}.values.toSet(), {0});
  });

  test('a write-off takes the goods\' part from vat_output, the rest from vat_pending', () {
    final off = _entries('GIVEN-UP').singleWhere((p) => p.kind == PostingKind.writeOff);
    expect({for (final l in off.lines) if (l.debit.minor > 0) l.role: l.debit.minor},
        {BookRole.writeOff: 50000, BookRole.vatPending: 5000, BookRole.vatOutput: 5000});
  });

  test('every entry balances', () {
    for (final invoice in dueInvoices) {
      for (final p in _entries(invoice.number)) {
        expect(p.lines.fold(0, (s, l) => s + l.debit.minor - l.credit.minor), 0, reason: '${invoice.number} ${p.kind}');
      }
    }
  });
}
