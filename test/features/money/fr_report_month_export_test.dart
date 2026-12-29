// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month of the French sales report, through the export a person makes: an invoice in December, only its payment in
// January, a new invoice in February. Each month can be chosen and holds its own days, once.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/presentation/accounting_export_till_sales.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/fr_report_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import 'goods_due_fixture.dart';
import 'till_in_returns_fake.dart';

const _month = ValueKey('sales-report-month');

/// The file [content] saved under [name].
typedef _Saved = ({String name, String content});

/// An invoice of [gross] cents for a service, issued on [day] to a private person in France.
Invoice _service(String id, DateTime day, int gross) =>
    dueInvoice(id, day, [dueLine('general', gross, 20, null)], legal: {...goodsApart, 'buyer_capacity': 'consumer', 'buyer_country': 'FR'}).copyWith(
      workspaceId: 'ws-1',
      memberId: 'member-1',
      buyerParty: const InvoiceParty(name: 'Ada', country: 'FR'),
    );

/// The app of a French business with [invoices], December's half paid in January, its invoice register open. What it
/// saves goes to the list that is returned.
Future<List<_Saved>> _register(WidgetTester tester, List<Invoice> invoices, {double width = 800, FakeTillInReturns? sold}) async {
  tester.view
    ..physicalSize = Size(width, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  money.invoices
    ..clear()
    ..addAll(invoices);
  money.invoiceMatchesStore
    ..clear()
    ..['DEC'] = InvoiceMatch(invoiceId: 'DEC', paidCents: 30000, resolution: 'under_accepted', matchedAt: DateTime(2027, 1, 10, 12));
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: 'FR', currencyCode: 'EUR');
  final saved = <_Saved>[];
  Future<String?> keep({required Uint8List bytes, required String fileName}) async {
    saved.add((name: fileName, content: String.fromCharCodes(bytes)));
    return '/saved/$fileName';
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        tillSalesLeftOutReaderProvider.overrideWithValue(FakeTill()),
        tillInReturnsReaderProvider.overrideWithValue(sold ?? FakeTillInReturns()),
        bookPeriodRepositoryProvider.overrideWithValue(FakeBookPeriodRepository(today: DateTime(2027, 2, 15))),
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
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/invoice-register');
  await tester.pumpAndSettle();
  return saved;
}

/// Opens the export sheet from the register.
Future<void> _openSheet(WidgetTester tester) async {
  // the message about the file before lies over the button
  tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first).clearSnackBars();
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const ValueKey('invoice-accounting-export')));
  await tester.ensureVisible(find.byKey(const ValueKey('accounting-export-fr_ereporting')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The days a report states, each with its amount.
List<String> _days(String xml) => [
  for (final m in RegExp(r'<(Transaction|Payment)>\s*<Date>([^<]+)</Date>[\s\S]*?<(?:TaxableAmount|Amount)>([^<]+)<').allMatches(xml))
    '${m[1]} ${m[2]} ${m[3]}',
];

void main() {
  final three = [
    _service('DEC', DateTime(2026, 12, 5, 12), 60000),
    _service('FEB', DateTime(2027, 2, 3, 12), 12000),
  ];

  for (final width in [390.0, 1280.0]) {
    testWidgets('December, January with only a payment, and February are each exported once, at ${width.toInt()}', (tester) async {
      final saved = await _register(tester, three, width: width);
      for (final month in [null, '2027-01', '2026-12']) {
        await _openSheet(tester);
        if (month != null) {
          await _tap(tester, find.byKey(_month));
          await _tap(tester, find.byKey(ValueKey('sales-report-month-$month')).last);
        }
        await _tap(tester, find.byKey(const ValueKey('accounting-export-fr_ereporting')));
      }
      expect(saved.map((f) => RegExp(r'\d{4}-\d{2}').firstMatch(f.name)?[0]), ['2027-02', '2027-01', '2026-12'], reason: 'the latest is chosen first');
      expect(saved.map((f) => _days(f.content)), [
        ['Transaction 2027-02-03 100.00'],
        ['Payment 2027-01-10 300.00'],
        ['Transaction 2026-12-05 500.00'],
      ]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the month is chosen with the keyboard alone', (tester) async {
    final saved = await _register(tester, three);
    await _openSheet(tester);
    bool onTheChoice() =>
        FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<AppDropdownField<DateTime>>() != null;
    for (var tabs = 0; tabs < 40 && !onTheChoice(); tabs++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(onTheChoice(), isTrue, reason: 'the choice is reached with the tab key');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('accounting-export-fr_ereporting')));
    expect(_days(saved.single.content), ['Payment 2027-01-10 300.00']);
  });

  testWidgets('with one month nothing is asked', (tester) async {
    final saved = await _register(tester, [three.last]);
    await _openSheet(tester);
    expect(find.byKey(_month), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('accounting-export-fr_ereporting')));
    expect(_days(saved.single.content), ['Transaction 2027-02-03 100.00']);
  });

  testWidgets('a month with nothing but sales at the till is offered and reported', (tester) async {
    final march = DateTime(2027, 3, 6);
    final sold = FakeTillInReturns()
      ..ofMonths = [DateTime(2027, 3)]
      ..held = TillInReturns(
        currency: 'EUR',
        sales: 40,
        salesMinor: 12000,
        days: [(day: march, goods: true, percent: 20, netCents: 10000, taxCents: 2000, receipts: 40)],
      );
    final saved = await _register(tester, [three.last], sold: sold);
    await _openSheet(tester);
    expect(find.textContaining('40 sales at the till'), findsWidgets);
    await _tap(tester, find.byKey(const ValueKey('accounting-export-fr_ereporting')));
    expect(saved.single.name, contains('2027-03'));
    expect(_days(saved.single.content), ['Transaction 2027-03-06 100.00']);
    expect(saved.single.content, contains('<Category>TLB1</Category>'));
  });

  testWidgets('a month that cannot be reported is offered and says why, and the others are still made', (tester) async {
    final open = three.last.copyWith(legalSnapshot: {...?three.last.legalSnapshot, 'buyer_capacity': 'unknown'});
    final saved = await _register(tester, [three.first, open]);
    await _openSheet(tester);
    await _tap(tester, find.byKey(const ValueKey('accounting-export-fr_ereporting')));
    expect(saved, isEmpty);
    expect(find.textContaining('FEB'), findsWidgets, reason: 'the refusal names the document');
    await _openSheet(tester);
    await _tap(tester, find.byKey(_month));
    await _tap(tester, find.byKey(const ValueKey('sales-report-month-2026-12')).last);
    await _tap(tester, find.byKey(const ValueKey('accounting-export-fr_ereporting')));
    expect(_days(saved.single.content), ['Transaction 2026-12-05 500.00']);
  });

  /// The choice alone, in [locale], over what [months] answers.
  Future<void> choice(WidgetTester tester, Locale locale, Future<({List<DateTime>? months})> Function() months, {double width = 320}) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          frReportMonthsProvider.overrideWith((ref, _) => months()),
          tillSalesLeftOutProvider.overrideWith((ref, _) async => const []),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SalesReportMonth(workspaceId: 'ws-1', invoices: three, onMonth: (_) {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (code, label) in [
    ('en', 'Month of the report'),
    ('de', 'Monat des Berichts'),
    ('es', 'Mes del informe'),
    ('fr', 'Mois du rapport'),
    ('it', 'Mese del rapporto'),
  ]) {
    testWidgets('the choice says what it is in $code, on the narrowest phone', (tester) async {
      await choice(tester, Locale(code), () async => (months: [DateTime(2027, 2), DateTime(2027)]));
      expect(find.textContaining(label), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('months that could not be read are asked for again', (tester) async {
    var asked = 0;
    await choice(tester, const Locale('en'), () async => asked++ == 0 ? throw StateError('no answer') : (months: [DateTime(2027, 2), DateTime(2027)]));
    expect(find.byKey(_month), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('sales-report-months-retry')));
    expect(find.byKey(_month), findsOneWidget);
  });

  testWidgets('books that no longer agree with the documents offer no month and say so', (tester) async {
    await choice(tester, const Locale('en'), () async => (months: null));
    expect(find.byKey(const ValueKey('sales-report-months-refused')), findsOneWidget);
  });
}
