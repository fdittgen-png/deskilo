// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From a bill the VAT return leaves out to its VAT stated: the button, the sheet, the list, and the question before filing.
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/features/money/domain/purchase_tax_repository.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_tax_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_left_out_section.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'supplier_bill_vat_fixture.dart';

const _ws = 'ws-1';
final _start = DateTime(2026, 4);
final _end = DateTime(2026, 6, 30);
final _day = DateTime(2026, 5, 4);

/// The Demo's answers, with failures put in front of them and every request id kept.
class _Taxes implements PurchaseTaxRepository {
  _Taxes(this._held);

  final PurchaseTaxRepository _held;
  Object? failSave;
  Object? failRead;
  final requests = <String>[];

  @override
  Future<PurchaseTaxStated> stateTax(
    String workspaceId,
    String purchaseId, {
    required List<PurchaseTaxStatement> lines,
    required String requestId,
    DateTime? originalDate,
  }) async {
    requests.add(requestId);
    if (failSave case final e?) Error.throwWithStackTrace(e, StackTrace.current);
    return _held.stateTax(workspaceId, purchaseId, lines: lines, requestId: requestId, originalDate: originalDate);
  }

  @override
  Future<List<VatLeftOut>> leftOut(String workspaceId, DateTime start, DateTime end) async {
    if (failRead case final e?) Error.throwWithStackTrace(e, StackTrace.current);
    return _held.leftOut(workspaceId, start, end);
  }
}

void main() {
  late FakePurchaseRepository purchases;
  late _Taxes taxes;
  bool? filed;

  setUp(() {
    filed = null;
    purchases = FakePurchaseRepository();
    FakeBookProfileRepository(
      money: DemoMoney(clock: () => DateTime(2026, 7, 10), events: FakeEventRepository()),
      purchases: purchases,
    );
    purchases.held.clear();
    taxes = _Taxes(purchases.taxes);
  });

  /// The list of the quarter and a button that files its return.
  Future<void> show(WidgetTester tester, {bool mayState = true, double width = 1440, double scale = 1}) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          invalidationLookupProvider.overrideWithValue(invalidationFor),
          purchaseRepositoryProvider.overrideWithValue(purchases),
          purchaseTaxRepositoryProvider.overrideWithValue(taxes),
          purchaseApprovalAccessProvider.overrideWith((ref, ws) => mayState),
          businessChargesVatProvider.overrideWithValue(true),
          enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases}),
          vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'n', label: 'Standard', percent: 20, isDefault: true)]),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  VatLeftOutSection(workspaceId: _ws, start: _start, end: _end),
                  Consumer(
                    builder: (context, ref, _) => TextButton(
                      onPressed: () async => filed = await VatFilingQuestion(ref).mayFile(context, _ws, _start, _end),
                      child: const Text('file'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  for (final (width, scale) in const [(1440.0, 1.0), (390.0, 1.0), (390.0, 2.0)]) {
    testWidgets('a bill of 2,664.00 without rate becomes 444.00 deductible and leaves the list, $width at $scale', (tester) async {
      purchases.held.add(supplierBill('B', _day, [billLine(266400, 44400, null, null)]));
      await show(tester, width: width, scale: scale);
      expect(find.textContaining('1 bill is not in this return: VAT'), findsOneWidget);
      expect(find.text('No VAT rate is stated.'), findsOneWidget);
      await tap(tester, 'purchase-tax-state-B');
      expect(tester.widget<Text>(find.byKey(const ValueKey('purchase-vat-line'))).data, contains('444.00'));
      expect(find.byType(PurchaseTaxSheet), findsOneWidget);
      expect(find.byKey(const ValueKey('purchase-tax-date')), findsNothing);
      await tap(tester, 'purchase-tax-save');
      expect(find.byKey(const ValueKey('vat-left-out')), findsNothing);
      final line = purchases.held.single.lines.single;
      expect((line.grossCents, line.taxRatePercent, line.recoverableTaxCents), (266400, 20, 44400));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('who may not approve expenses reads what is missing and who can state it', (tester) async {
    purchases.held.add(supplierBill('B', _day, [billLine(12000, 2000, null, null)]));
    await show(tester, mayState: false);
    expect(find.byKey(const ValueKey('purchase-tax-state-B')), findsNothing);
    expect(find.textContaining('Somebody who approves expenses can state it'), findsOneWidget);
  });

  testWidgets('a refusal of one\'s own bill names who can, and a retry is the same request', (tester) async {
    purchases.held.add(supplierBill('B', _day, [billLine(12000, 2000, null, null)]));
    await show(tester);
    await tap(tester, 'purchase-tax-state-B');
    taxes.failSave = const PurchaseTaxRefused(PurchaseTaxRefusal.ownBill, waits: (who: ['Ada Holm'], more: 0));
    await tap(tester, 'purchase-tax-save');
    expect(find.textContaining('Ada Holm'), findsOneWidget);
    taxes.failSave = null;
    await tap(tester, 'purchase-tax-save');
    expect(taxes.requests.toSet(), hasLength(1));
    expect(taxes.requests, hasLength(2));
    expect(find.byKey(const ValueKey('vat-left-out')), findsNothing);
  });

  testWidgets('a VAT more than a cent off the rate is refused at its field', (tester) async {
    purchases.held.add(supplierBill('B', _day, [billLine(12000, 2000, null, null)]));
    await show(tester);
    await tap(tester, 'purchase-tax-state-B');
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('purchase-tax')), matching: find.byType(EditableText)),
      '20.02',
    );
    await tap(tester, 'purchase-tax-save');
    expect(find.textContaining('At this rate the VAT is between'), findsWidgets);
    expect(taxes.requests, isEmpty);
  });

  testWidgets('a bill without a date is asked for it', (tester) async {
    purchases.held.add(supplierBill('B', null, [billLine(12000, 2000, 20, 2000)]));
    purchases.approvedOn['B'] = _day;
    await show(tester);
    expect(find.textContaining('1 bill is counted without a date'), findsOneWidget);
    expect(find.textContaining('not in this return'), findsNothing);
    await tap(tester, 'purchase-tax-state-B');
    await tap(tester, 'purchase-tax-save');
    expect(find.text('Enter the date on the document, not after today.'), findsWidgets);
    expect(taxes.requests, isEmpty);
  });

  testWidgets('a credit note counts against its currency, and currencies are not added up', (tester) async {
    purchases.held
      ..add(supplierBill('B', _day, [billLine(12000, 2000, null, null)]))
      ..add(supplierBill('N', _day, [billLine(6000, 1000, null, null)], kind: PurchaseKind.creditNote))
      ..add(supplierBill('F', _day, [billLine(2400, 400, null, null)], currency: 'CHF'));
    await show(tester);
    final said = tester.widget<Text>(find.textContaining('3 bills are not in this return')).data!;
    expect(said, allOf(contains('10.00'), contains('4.00'), contains(' · ')));
    expect(find.byKey(const ValueKey('purchase-tax-state-N')), findsOneWidget);
  });

  testWidgets('an unread list says so and is read again', (tester) async {
    purchases.held.add(supplierBill('B', _day, [billLine(12000, 2000, null, null)]));
    taxes.failRead = StateError('offline');
    await show(tester);
    expect(find.byKey(const ValueKey('vat-left-out-unread')), findsOneWidget);
    taxes.failRead = null;
    await tap(tester, 'vat-left-out-retry');
    expect(find.byKey(const ValueKey('vat-left-out')), findsOneWidget);
  });

  testWidgets('filing asks while a bill is left out or the list is unread, and not otherwise', (tester) async {
    purchases.held.add(supplierBill('B', _day, [billLine(12000, 2000, null, null)]));
    await show(tester);
    Future<void> file() async {
      await tester.ensureVisible(find.text('file'));
      await tester.tap(find.text('file'));
      await tester.pumpAndSettle();
    }

    await file();
    expect(find.byType(VatFileAnywayDialog), findsOneWidget);
    await tap(tester, 'vat-file-anyway-cancel');
    expect(filed, isFalse);
    await file();
    await tap(tester, 'vat-file-anyway-confirm');
    expect(filed, isTrue);
    taxes.failRead = StateError('offline');
    await file();
    expect(find.descendant(of: find.byKey(const ValueKey('vat-file-anyway')), matching: find.textContaining('could not be read')), findsOneWidget);
    await tap(tester, 'vat-file-anyway-cancel');
    taxes.failRead = null;
    purchases.held.clear();
    filed = null;
    await file();
    expect(filed, isTrue);
  });
}
