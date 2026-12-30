// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a VAT return and the check of the period name the same bills: the ones left out and the ones counted without a
// date, each with the way to state it; and filing a return, whichever way it leaves the app, asks first.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/vat_return_documents.dart';
import 'package:deskilo/features/money/presentation/screens/vat_return_page.dart';
import 'package:deskilo/features/money/presentation/widgets/period_check_panel.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_tax_sheet.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/period_check_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/features/money/providers/vat_declaration_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/replacing_overrides.dart';
import 'period_check_answers.dart';
import 'purchase_tax_kit.dart';
import 'supplier_bill_vat_fixture.dart';

/// The prepared return of May 2026, with one rate on each side so that its file can be written.
VatDeclaration _may(String currency) => VatDeclaration(
  id: 'd1',
  workspaceId: 'ws-1',
  periodStart: DateTime(2026, 5),
  periodEnd: DateTime(2026, 5, 31),
  status: 'prepared',
  lines: const [
    VatDeclarationLine(percent: 20, category: 'S', netCents: 100000, vatCents: 20000, grossCents: 120000, invoiceCount: 1),
  ],
  totalNetCents: 100000,
  totalVatCents: 20000,
  currency: currency,
  invoiceCount: 1,
  createdAt: DateTime.utc(2026, 6, 2),
);

/// The till's count as the test sets it; nothing was sold unless it says so.
class _Till implements TillSalesLeftOutReader {
  List<TillSalesLeftOut> left = const [];
  final asked = <TillSalesPeriod>{};

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    asked.add(period);
    return left;
  }
}

void main() {
  late _Till till;
  setUp(() => till = _Till());
  late FakePurchaseRepository purchases;
  late TaxesUnderTest taxes;

  setUp(() {
    purchases = purchasesWithoutDocument();
    taxes = TaxesUnderTest(purchases.taxes);
  });

  /// A bill of May that nobody stated the VAT of, in [currency].
  void leaveOut(String ref, {String currency = 'EUR', int gross = 12000, int tax = 2000}) =>
      purchases.held.add(supplierBill(ref, DateTime(2026, 5, 4), [billLine(gross, tax, null, null)], currency: currency));

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  /// Shows the page of the return of May, or the check of May with its answer.
  Future<void> show(WidgetTester tester, {required bool theReturn}) async {
    await pumpPurchaseTax(
      tester,
      theReturn ? const VatReturnPage(declarationId: 'd1') : const PeriodCheckPanel(workspaceId: 'ws-1'),
      page: theReturn,
      overrides: [
        ...purchaseTaxOverrides(purchases, taxes),
        invoicingBusinessProvider.overrideWithValue((
          id: 'ws-1',
          currency: 'EUR',
          country: 'FR',
          dayOf: (d) => DateTime(d.year, d.month, d.day),
        )),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 6, 10))), realClockProvider.overrideWithValue(FixedClock(DateTime(2026, 6, 10))),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases}),
        enabledFeatureKeysProvider.overrideWithValue(const {accountingBookKey}),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances}),
        vatReturnBoxesProvider.overrideWith((ref, id) async => (declaration: _may('EUR'), boxes: const <VatBoxDocuments>[])),
        sitesProvider.overrideWith((ref) async => const [Site(id: 's1', workspaceId: 'ws-1', name: 'Studio', isDefault: true)]),
        periodCheckReaderProvider.overrideWithValue(ScriptedPeriodCheck([periodAnswer()])),
        tillSalesLeftOutReaderProvider.overrideWithValue(till),
      ],
    );
    if (!theReturn) await tap(tester, 'period-check-run');
  }

  for (final theReturn in const [true, false]) {
    group(theReturn ? 'the page of the return' : 'the check of the period', () {
      for (final width in [390.0, 1440.0]) {
        testWidgets('says the sales at the till that are missing, at ${width.toInt()}', (tester) async {
          tester.view
            ..physicalSize = Size(width, 900)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          till.left = [(currency: 'EUR', sales: 40, salesMinor: 12970, corrections: 0, correctionsMinor: 0)];
          await show(tester, theReturn: theReturn);
          expect(find.textContaining('40 sales at the till'), findsOneWidget);
          expect(till.asked, {
            (workspaceId: 'ws-1', from: DateTime(2026, 5), to: DateTime(2026, 5, 31), issuerSiteId: theReturn ? null : 's1'),
          });
        });
      }

      testWidgets('names a bill left out and one without a date, and leads from each to its VAT', (tester) async {
        leaveOut('OUT');
        purchases.held.add(supplierBill('DATE', null, [billLine(6000, 1000, 20, 1000)]));
        purchases.approvedOn['DATE'] = DateTime(2026, 5, 6);
        await show(tester, theReturn: theReturn);
        expect(find.textContaining('1 bill is not in this return: VAT'), findsOneWidget);
        expect(find.textContaining('1 bill is counted without a date'), findsOneWidget);
        expect(find.byKey(const ValueKey('purchase-tax-state-DATE')), findsOneWidget);
        await tap(tester, 'purchase-tax-state-OUT');
        expect(find.byType(PurchaseTaxSheet), findsOneWidget);
        await tap(tester, 'purchase-tax-save');
        expect(find.textContaining('not in this return'), findsNothing);
        expect(find.textContaining('1 bill is counted without a date'), findsOneWidget);
      });

      testWidgets('says nothing when no bill is missing', (tester) async {
        purchases.held.add(supplierBill('OK', DateTime(2026, 5, 4), [billLine(12000, 2000, 20, 2000)]));
        await show(tester, theReturn: theReturn);
        expect(find.byKey(ValueKey(theReturn ? 'vat-return-boxes' : 'period-check-run')), findsOneWidget);
        expect(find.byKey(const ValueKey('vat-left-out')), findsNothing);
        expect(find.byKey(const ValueKey('vat-left-out-unread')), findsNothing);
      });

      testWidgets('keeps two currencies apart', (tester) async {
        leaveOut('EURO');
        leaveOut('SWISS', currency: 'CHF', gross: 2400, tax: 400);
        await show(tester, theReturn: theReturn);
        final said = tester.widget<Text>(find.textContaining('2 bills are not in this return')).data!;
        expect(said, allOf(contains('20.00'), contains('4.00'), isNot(contains('24.00'))));
      });

      testWidgets('says that the list was not read, and reads it again', (tester) async {
        leaveOut('OUT');
        taxes.failRead = StateError('offline');
        await show(tester, theReturn: theReturn);
        expect(find.byKey(const ValueKey('vat-left-out-unread')), findsOneWidget);
        taxes.failRead = null;
        await tap(tester, 'vat-left-out-retry');
        expect(find.byKey(const ValueKey('vat-left-out-unread')), findsNothing);
        expect(find.byKey(const ValueKey('purchase-tax-state-OUT')), findsOneWidget);
      });
    });
  }

  group('a British business with a bill left out', () {
    /// Opens the declarations with the return of May; gives what was saved as a file, by name.
    Future<Map<String, List<int>>> open(WidgetTester tester) async {
      leaveOut('OUT', currency: 'GBP');
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(
        vatRegime: 'vat_registered',
        countryCode: 'GB',
        vatId: 'GB123456789',
        featureFlags: {...workspace.workspaces[0].featureFlags, WorkspaceFeature.mtdSubmission.dbKey: true},
      );
      final saved = <String, List<int>>{};
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: replacingOverrides(
            standardTestOverrides(money: DemoMoney()..vatDeclarations.add(_may('GBP')), workspace: workspace),
            [
              purchaseTaxRepositoryProvider.overrideWithValue(taxes),
              fileSaverProvider.overrideWithValue(({required List<int> bytes, required String fileName}) async {
                saved[fileName] = bytes;
                return '/tmp/$fileName';
              }),
            ],
          ),
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/vat-declarations'));
      await tester.pumpAndSettle();
      return saved;
    }

    testWidgets('is asked before the filing file is written; "Cancel" writes none', (tester) async {
      final saved = await open(tester);
      await tap(tester, 'vat-decl-filing-d1');
      expect(find.byKey(const ValueKey('vat-file-anyway')), findsOneWidget);
      await tap(tester, 'vat-file-anyway-cancel');
      expect(saved, isEmpty);
      await tap(tester, 'vat-decl-filing-d1');
      await tap(tester, 'vat-file-anyway-confirm');
      expect(saved.keys, ['mtd-vat-return-2026-05-01.csv']);
    });

    testWidgets('is asked before the return goes to HMRC; "Cancel" opens nothing', (tester) async {
      await open(tester);
      await tap(tester, 'vat-decl-mtd-d1');
      expect(find.byKey(const ValueKey('vat-file-anyway')), findsOneWidget);
      await tap(tester, 'vat-file-anyway-cancel');
      expect(find.byKey(const ValueKey('hmrc-box-vatDueSales')), findsNothing);
      await tap(tester, 'vat-decl-mtd-d1');
      await tap(tester, 'vat-file-anyway-confirm');
      expect(find.byKey(const ValueKey('hmrc-box-vatDueSales')), findsOneWidget);
    });
  });
}
