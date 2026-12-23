// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files for another accounting system that ask for account numbers or are written from books kept here, saved while
// the app is being filmed: Xero, DATEV, the generic journal and Business Central. The customer stands in the first two
// by the true name; the two journals name nobody. No file holds an invented name.
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/features/money/application/accounting_export_source.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/domain/accounting_format.dart';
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
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import 'support/filmed_documents.dart';

/// The book the business keeps here from the start of the year.
final _localBook = BookProfile(
  id: 'book-1',
  workspaceId: 'ws-1',
  issuerSiteId: 'site-1',
  authority: BookAuthority.localBook,
  externalSystem: '',
  functionalCurrency: 'EUR',
  fiscalYearStartMonth: 1,
  fiscalYearStartDay: 1,
  basis: AccountingBasis.accrual,
  effectiveFrom: DateTime(2026),
  revision: 1,
);

/// The source of the exports, for a business that keeps a local book.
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
        bookProfiles: [_localBook],
      );
}

/// The local book, with the entry of [invoice].
class _Books extends FakeBookProfileRepository {
  _Books(this.invoice);

  /// The one invoice that is posted.
  final Invoice invoice;

  @override
  Future<PostingSet> fetchPostings(String workspaceId, String issuerSiteId, DateTime from, DateTime to) async {
    final amount = AccountingAmount('EUR', invoice.totalCents);
    final none = AccountingAmount('EUR', 0);
    return PostingSet([
      Posting(
        journal: PostingJournal.sales,
        date: invoice.issuedAt,
        kind: PostingKind.invoice,
        documentId: invoice.id,
        documentNumber: invoice.number,
        lines: [
          PostingLine(role: BookRole.customers, accountCode: '411000', debit: amount, credit: none),
          PostingLine(role: BookRole.revenue, accountCode: '706000', debit: none, credit: amount),
        ],
      ),
    ], const []);
  }
}

/// One file: its [id] and [country], what its form is given, the button that saves it, and whether it names the customer.
typedef _File = ({String id, String country, Map<String, String> typed, List<String> then, bool names, bool localBook});

const List<_File> _files = [
  (
    id: 'xero_invoice_csv',
    country: 'FR',
    typed: {'xero-account-code': '200', 'xero-tax-type-0.0|O': 'No VAT'},
    then: ['xero-invoice-confirm'],
    names: true,
    localBook: false,
  ),
  (
    id: 'datev',
    country: 'DE',
    typed: {'datev-consultant': '1234567', 'datev-client': '12345'},
    then: ['datev-accounts-confirm'],
    names: true,
    localBook: false,
  ),
  (id: 'generic_journal_csv', country: 'FR', typed: {}, then: [], names: false, localBook: true),
  (id: 'business_central_journal_xlsx', country: 'DE', typed: {}, then: [], names: false, localBook: true),
];

void main() {
  for (final file in _files) {
    testWidgets('${file.id} saves the true words of the business', (tester) async {
      final DemoMoney money = await filmedBooks();
      final invoice = money.invoices.single;
      final overrides = <Override>[
        if (file.localBook) ...[
          accountingExportSourceProvider.overrideWithValue(
            AccountingExportSource(_Source(invoice), () => GenericJournalExport(_Books(invoice))),
          ),
        ],
      ];
      final saved = await filmed(
        tester,
        country: file.country,
        features: {if (file.localBook) accountingBookKey},
        typed: file.typed,
        then: file.then,
        overrides: overrides,
        (context, ref) async {
          final shown = await ref.read(shownInvoicesReadProvider);
          expect(shown.single.memberName, inventedColette);
          if (!context.mounted) return;
          final AccountingFormat format = exportFormatsOf(
            ref,
            file.country,
            reference: requireWorkspaceTaxReference(ref),
          ).firstWhere((f) => f.id == file.id);
          await exportAccountingFile(context, ref, shown, label: '2026', format: format);
        },
      );
      expect(saved, isNotEmpty, reason: '${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList()}');
      final words = {for (final document in saved) ...wordsOf(document.name, document.bytes)};
      nothingInvented(words);
      expect(words.values.any((text) => text.contains(invoice.number)), isTrue);
      expect(words.values.any((text) => text.contains(colette)), file.names);
    });
  }
}
