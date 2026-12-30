// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accounting export of a business that sells at the till: without any invoice, in a year in which only the till sold, and
// while nobody can say in which years it sold. On both pages that offer the files.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/presentation/books/book_export_step.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import 'goods_due_fixture.dart';
import 'till_in_returns_fake.dart';

/// The words of a row whose file is made from invoices, in a year that has none.
const _noSale = 'would hold none of the sales at the till';

/// The words of a page that cannot tell the years of the till.
const _unread = 'The sales at the till could not be read';

/// A closed day with two rates, a correction, a day nobody closed and a receipt without its rate, all in 2027.
final _sold = TillVatDays(
  days: [
    TillVatDay(day: DateTime(2027, 3, 6), till: 'Bar', number: 'Z7', currency: 'EUR', receipts: 40, rates: const [
      (percent: 20, category: 'S', netCents: 10000, grossCents: 12000),
      (percent: 10, category: 'S', netCents: 2000, grossCents: 2200),
    ]),
    TillVatDay(day: DateTime(2027, 3, 7), till: 'Bar', number: 'R9', reverses: 'R3', currency: 'EUR', rates: const [
      (percent: 20, category: 'S', netCents: -1000, grossCents: -1200),
    ]),
    TillVatDay(day: DateTime(2027, 3, 8), till: 'Bar', number: 'R10', currency: 'EUR', receipts: 3, open: true, rates: const [
      (percent: 20, category: 'S', netCents: 500, grossCents: 600),
    ]),
  ],
  unsplit: [(day: DateTime(2027, 3, 8), till: 'Bar', number: 'R12', currency: 'EUR', totalMinor: 400)],
);

/// A till that sold in 2027.
FakeTill _till() => FakeTill()
  ..byDay.ofYears = [2027]
  ..byDay.held = _sold;

/// An invoice of December 2026.
final _december = dueInvoice('DEC', DateTime(2026, 12, 5, 12), [dueLine('general', 60000, 20, null)])
    .copyWith(workspaceId: 'ws-1', memberId: 'member-1');

/// The files the app saved.
final _saved = <({String name, List<int> bytes})>[];

/// The app of a French business with [invoices] and [till] on the page [open] leads to.
Future<void> _app(WidgetTester tester, FakeTill till, List<Invoice> invoices, {required bool books}) async {
  tester.view
    ..physicalSize = const Size(1280, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _saved.clear();
  final money = DemoMoney();
  money.invoices
    ..clear()
    ..addAll(invoices);
  money.invoiceMatchesStore.clear();
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: 'FR', currencyCode: 'EUR');
  Future<String?> keep({required List<int> bytes, required String fileName}) async {
    _saved.add((name: fileName, bytes: bytes));
    return '/saved/$fileName';
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        tillSalesLeftOutReaderProvider.overrideWithValue(till),
        bookProfileRepositoryProvider.overrideWithValue(FakeBookProfileRepository()),
        bookPeriodRepositoryProvider.overrideWithValue(FakeBookPeriodRepository(today: DateTime(2027, 4, 15))),
        fileSaverProvider.overrideWithValue(keep),
        typedFileSaverProvider.overrideWithValue(typedSaverOf(keep)),
        enabledFeaturesSyncProvider.overrideWithValue(
          effectiveFeatures(WorkspaceFeature.values.toSet().difference({
            WorkspaceFeature.accountingBook,
            WorkspaceFeature.accountingPeriods,
            WorkspaceFeature.accountingConnectors,
            WorkspaceFeature.accountingExportProfiles,
          })),
        ),
      ],
      child: books
          ? MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(body: BookExportStep(workspaceId: 'ws-1', country: 'FR', onFix: (_) {})),
            )
          : const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (books) return;
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/invoice-register');
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const ValueKey('invoice-accounting-export')));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The row of the format [id].
Finder _row(String id) => find.byKey(ValueKey('accounting-export-$id'));

void main() {
  for (final (page, books) in [('register', false), ('books', true)]) {
    testWidgets('$page: a shop without an invoice gets its files, each saying what it holds', (tester) async {
      await _app(tester, _till(), const [], books: books);
      expect(find.textContaining('Nothing to export'), findsNothing);
      expect(find.textContaining('2027'), findsWidgets);
      for (final id in ['fec', 'audit_trail', 'bundle']) {
        expect(find.descendant(of: _row(id), matching: find.textContaining(_noSale)), findsOneWidget, reason: id);
      }
      for (final id in ['accountant_csv', 'fr_ereporting', 'generic_journal_csv']) {
        expect(find.descendant(of: _row(id), matching: find.textContaining(_noSale)), findsNothing, reason: id);
      }
      await _tap(tester, _row('accountant_csv'));
      await _tap(tester, find.byKey(const ValueKey('handoff-save')));
      final files = {for (final f in ZipDecoder().decodeBytes(_saved.single.bytes)) f.name: utf8.decode(f.content as List<int>)};
      final csv = files.entries.singleWhere((f) => f.key.endsWith('.csv')).value.trim().split('\n');
      final header = csv.firstWhere((l) => l.startsWith('invoice_number')).split(',');
      expect(header.sublist(header.length - 2), ['VAT 20', 'VAT 10']);
      final rows = csv.sublist(csv.indexWhere((l) => l.startsWith('invoice_number')) + 1).map((l) => l.split(',')).toList();
      String cell(List<String> row, String column) => row[header.indexOf(column)].replaceAll('"', '');
      expect(
        [for (final r in rows) [for (final c in ['invoice_number', 'issued_on', 'currency', 'net', 'vat', 'gross', 'vat_rates', 'status']) cell(r, c)]],
        [
          ['Z7', '2027-03-06', 'EUR', '100.00', '20.00', '120.00', '20.00%', 'till'],
          ['Z7', '2027-03-06', 'EUR', '20.00', '2.00', '22.00', '10.00%', 'till'],
          ['R9', '2027-03-07', 'EUR', '-10.00', '-2.00', '-12.00', '20.00%', 'till'],
        ],
      );
      // the day nobody closed and the receipt without a rate, four sales of 10.00 together, are named and not in the list
      expect(files['till-sales.txt'], allOf(contains('4 ventes à la caisse'), contains('10,00')));
    });

    testWidgets('$page: without an invoice and with the till unread, the reason and a way to try again', (tester) async {
      final till = _till()..byDay.unreadable = true;
      await _app(tester, till, const [], books: books);
      expect(find.textContaining('Nothing to export'), findsNothing);
      expect(find.textContaining(_unread), findsOneWidget);
      till.byDay.unreadable = false;
      await _tap(tester, find.byKey(const ValueKey('export-till-retry')));
      expect(_row('accountant_csv'), findsOneWidget);
    });

    testWidgets('$page: with an invoice and the till unread, the files of its year and the reason', (tester) async {
      final till = _till()..byDay.unreadable = true;
      await _app(tester, till, [_december], books: books);
      expect(find.byKey(const ValueKey('export-till-year-unread')), findsOneWidget);
      expect(find.descendant(of: _row('fec'), matching: find.textContaining(_noSale)), findsNothing);
      till.byDay.unreadable = false;
      await _tap(tester, find.byKey(const ValueKey('export-till-retry')));
      expect(find.byKey(const ValueKey('export-till-year-unread')), findsNothing);
      expect(find.descendant(of: _row('fec'), matching: find.textContaining(_noSale)), findsOneWidget);
    });

    testWidgets('$page: a year in which only the till sold, after a year with invoices, is the year of the files', (tester) async {
      await _app(tester, _till(), [_december], books: books);
      expect(find.descendant(of: _row('fec'), matching: find.textContaining('There is no invoice in 2027')), findsOneWidget);
    });

    testWidgets('$page: without a sale at the till and without an invoice there is nothing to export', (tester) async {
      await _app(tester, FakeTill(), const [], books: books);
      expect(find.textContaining('Nothing to export'), findsOneWidget);
    });
  }
}
