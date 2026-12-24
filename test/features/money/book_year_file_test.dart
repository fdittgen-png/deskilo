// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The file of a year: every document in it, and no file at all when the
// register has documents the books do not.
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/application/journal_completeness.dart';
import 'package:deskilo/features/money/domain/accounting_export_formats.dart';
import 'package:deskilo/features/money/presentation/accounting_export_refusals.dart';
import 'package:deskilo/features/money/presentation/widgets/accounting_export_sheet.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Invoice _invoice(int day) => Invoice(
  id: 'i$day',
  workspaceId: 'w',
  memberId: 'm',
  memberName: 'A',
  memberAddress: '',
  workspaceName: 'W',
  workspaceAddress: '',
  issuerName: 'W',
  signature: '',
  number: 'INV-$day',
  issuedAt: DateTime(2026, 5, day),
  title: 'May',
  period: '2026-05',
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: 100)],
  totalCents: 100,
  currency: 'EUR',
);

final _book = BookProfile(
  id: 'b',
  workspaceId: 'w',
  issuerSiteId: 's1',
  authority: BookAuthority.localBook,
  externalSystem: '',
  functionalCurrency: 'EUR',
  fiscalYearStartMonth: 1,
  fiscalYearStartDay: 1,
  basis: AccountingBasis.accrual,
  effectiveFrom: DateTime(2026),
  revision: 1,
);

/// One balanced entry of [document] in [journal].
Map<String, Object?> _entry(String journal, String kind, String document, BookRole debit, BookRole credit) => {
  'journal': journal,
  'kind': kind,
  'date': '2026-05-04',
  'document_id': document,
  'document_number': document,
  'currency': 'EUR',
  'lines': [
    for (final (role, d, c) in [(debit, 100, 0), (credit, 0, 100)])
      {'role': role.wire, 'account_id': role.wire, 'account_code': role.wire, 'debit_cents': d, 'credit_cents': c},
  ],
};

void main() {
  final year = FiscalYear(DateTime(2026), DateTime(2026, 12, 31));

  test('4 invoices, 1 purchase and 6 bank lines are all in the file', () {
    final set = PostingSet.fromJson({
      'postings': [
        for (var i = 1; i <= 4; i++) _entry('sales', 'invoice', 'INV-$i', BookRole.customers, BookRole.revenue),
        _entry('purchases', 'supplier_bill', 'BILL-1', BookRole.expenses, BookRole.suppliers),
        for (var i = 1; i <= 6; i++) _entry('bank', 'receipt', 'BANK-$i', BookRole.bank, BookRole.customers),
      ],
      'blockers': <Object?>[],
    });
    expect(set.blockers, isEmpty);
    final file = journalFileOf(JournalPosted(set.postings, year: year, book: _book));
    final content = (file as JournalFile).content;
    for (final d in [for (var i = 1; i <= 4; i++) 'INV-$i', 'BILL-1', for (var i = 1; i <= 6; i++) 'BANK-$i']) {
      expect(content, contains(d));
    }
  });

  test('an empty journal is refused with the count while the register has documents', () {
    final empty = JournalPosted(const [], year: year);
    final invoices = [for (var i = 1; i <= 4; i++) _invoice(i)];
    expect((refusedWhenEmpty(empty, invoices) as JournalNothingPosted).count, 4);
    expect(refusedWhenEmpty(empty, const <Invoice>[]), same(empty));
  });

  testWidgets('a format that cannot be made says why, stays, and leads to the step that fixes it', (tester) async {
    ExportFix? fixed;
    var chosen = 0;
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              page = context;
              return AccountingFormatTile(
                format: exportFormats.firstWhere((f) => f.id == 'fec'),
                refusal: journalRefusalOf(context, const JournalBlocked(['bank'], documents: ['INV-7'])),
                onFix: (s) => fixed = s,
                onChosen: () => chosen++,
              );
            },
          ),
        ),
      ),
    );
    final l10n = AppLocalizations.of(page)!;
    // kinds of entry in words, documents apart
    expect(find.text('${l10n.journalBlocked('Bank')} ${l10n.journalBlockedDocuments('INV-7')}'), findsOneWidget);
    await tester.tap(find.byType(ListTile), warnIfMissed: false);
    expect(chosen, 0);
    await tester.tap(find.text(l10n.booksFixAccounts));
    expect(fixed, ExportFix.bookAccounts);
    expect(find.byType(AccountingFormatTile), findsOneWidget);
    final left = journalRefusalOf(page, const JournalWithoutIssuer(3, 'INV-1'))!.why;
    expect(left, allOf(contains('3'), contains('INV-1')));
  });
}
