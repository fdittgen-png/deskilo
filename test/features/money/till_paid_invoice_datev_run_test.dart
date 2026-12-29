// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The whole DATEV export of a business with a book, from the format a person
// picks to the saved archive: an invoice of the year paid in cash at the till
// in the January after it. The entries of the year do not hold that payment, so
// the export reads the books a second time, for that day.
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/features/money/application/accounting_export_source.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/application/till_payments_beyond.dart';
import 'package:deskilo/features/money/domain/accounting_source_queries.dart';
import 'package:deskilo/features/money/domain/accounting_source_snapshot.dart';
import 'package:deskilo/features/money/presentation/accounting_export.dart';
import 'package:deskilo/features/money/presentation/accounting_export_fec.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/recorded_invoices.dart';
import 'package:deskilo/features/workspace/providers/workspace_tax_reference.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart' show Text;
import 'package:flutter_test/flutter_test.dart';

import 'support/filmed_documents.dart';
import 'support/till_day_postings.dart';

/// The book the business keeps from the start of the year.
final _book = BookProfile(
  id: 'book-1', workspaceId: 'ws-1', issuerSiteId: 'site-1', authority: BookAuthority.localBook, externalSystem: '',
  functionalCurrency: 'EUR', fiscalYearStartMonth: 1, fiscalYearStartDay: 1, basis: AccountingBasis.accrual,
  effectiveFrom: DateTime(2026), revision: 1,
);

/// The day after the year on which the invoice was paid at the till.
final _paidOn = DateTime(2027, 1, 4);

/// The export's source: [invoice], paid in full on [_paidOn].
class _Source implements AccountingSourceQueries {
  _Source(this.invoice);

  /// The one invoice of the year.
  final Invoice invoice;

  @override
  Future<AccountingSourceSnapshot> fetchAccountingSource({required String workspaceId, required int year}) async =>
      AccountingSourceSnapshot.demo(
        invoices: [(id: invoice.id, number: invoice.number, totalCents: invoice.totalCents)],
        ledger: const [],
        repartitions: const [],
        bookProfiles: [_book],
        matches: {invoice.id: InvoiceMatch(invoiceId: invoice.id, paidCents: invoice.totalCents, matchedAt: _paidOn, resolution: MatchResolution.exact.wire)},
      );
}

/// The books: the year holds no payment; the day of the payment holds the
/// cash, or the missing account for it.
class _Books extends FakeBookProfileRepository {
  _Books(this.invoice, {required this.cashHasAccount});

  /// The invoice paid at the till.
  final Invoice invoice;

  /// Whether the business gave its cash an account.
  final bool cashHasAccount;

  /// Every period that was read.
  final List<String> asked = [];

  @override
  Future<PostingSet> fetchPostings(String workspaceId, String issuerSiteId, DateTime from, DateTime to) async {
    asked.add('$issuerSiteId ${isoDay(from)} ${isoDay(to)}');
    if (isoDay(from) != isoDay(_paidOn)) {
      return _entry('sales', 'invoice', invoice.issuedAt, [
        tillLine('customers', '1400', invoice.totalCents),
        tillLine('revenue', '8400', -invoice.totalCents, qualifier: 'standard'),
      ]);
    }
    if (!cashHasAccount) return const PostingSet([], [PostingBlocker(PostingBlock.unmappedRole, 'cash')]);
    return _entry('bank', 'receipt', _paidOn, [
      tillLine('cash', '1000', invoice.totalCents),
      tillLine('customers', '1400', -invoice.totalCents),
    ]);
  }

  /// The one entry of [kind] of the invoice on [day], as the server writes it.
  PostingSet _entry(String journal, String kind, DateTime day, List<Map<String, Object?>> lines) => PostingSet.fromJson({
    'postings': [
      {
        'journal': journal, 'date': isoDay(day), 'kind': kind, 'currency': 'EUR',
        'document_id': invoice.id, 'document_number': invoice.number, 'lines': lines,
      },
    ],
    'blockers': const <Object?>[],
  });
}

/// What the whole export did: the files it saved, the books it read, the
/// invoice, and the words on the page.
Future<({List<SavedDocument> saved, _Books books, Invoice invoice, String page})> _export(
  WidgetTester tester, {
  required bool cashHasAccount,
}) async {
  final invoice = (await filmedBooks()).invoices.single;
  final books = _Books(invoice, cashHasAccount: cashHasAccount);
  final saved = await filmed(
    tester,
    country: 'DE',
    features: {accountingBookKey},
    typed: {'datev-consultant': '1234567', 'datev-client': '12345'},
    then: ['datev-accounts-confirm'],
    overrides: [
      tillPaymentsBeyondProvider.overrideWithValue(TillPaymentsBeyond(books)),
      accountingExportSourceProvider.overrideWithValue(
        AccountingExportSource(_Source(invoice), () => GenericJournalExport(books)),
      ),
    ],
    (context, ref) async {
      final shown = await ref.read(shownInvoicesReadProvider);
      if (!context.mounted) return;
      final format = exportFormatsOf(ref, 'DE', reference: requireWorkspaceTaxReference(ref)).firstWhere((f) => f.id == 'datev');
      await exportAccountingFile(context, ref, shown, label: '2026', format: format);
    },
  );
  final page = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').join('\n');
  return (saved: saved, books: books, invoice: invoice, page: page);
}

void main() {
  testWidgets('an invoice paid in cash after the year is debited to the drawer in the saved archive', (tester) async {
    final done = await _export(tester, cashHasAccount: true);
    expect(done.saved, hasLength(1), reason: done.page);
    // The day of the payment is read for itself, for the issuer of the book.
    expect(done.books.asked.last, 'site-1 2027-01-04 2027-01-04');
    final rows = [
      for (final MapEntry(:key, :value) in wordsOf(done.saved.single.name, done.saved.single.bytes).entries)
        if (key.contains('EXTF_Buchungsstapel'))
          for (final line in value.split('\n'))
            if (line.contains('Zahlung ${done.invoice.number}')) line.split(';'),
    ];
    final amount = (done.invoice.totalCents / 100).toStringAsFixed(2).replaceAll('.', ',');
    expect([for (final r in rows) (r[0], r[6])], [(amount, '1000')]);
  });

  testWidgets('without an account for that cash no file is saved, and the page says what is missing', (tester) async {
    final done = await _export(tester, cashHasAccount: false);
    expect(done.saved, isEmpty);
    // In words, not under the name the server gives it.
    expect(done.page, contains('The books could not post every entry: Cash in the till'));
  });
}
