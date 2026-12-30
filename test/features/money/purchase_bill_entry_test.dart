// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's bill typed by hand: what stands on the paper is enough, and every line says its VAT.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/purchase_draft.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();
const _rates = [
  VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true),
  VatRate(id: 'r-10', label: 'Reduced', percent: 10),
];
final _now = DateTime(2026, 12, 23, 10);

/// The purchases of a business, which also keep every draft they were sent.
class _Purchases extends FakePurchaseRepository {
  final sent = <PurchaseBillDraft>[];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) {
    sent.add(draft as PurchaseBillDraft);
    return super.saveDraft(workspaceId, requestId, draft);
  }
}

Finder _field(String key) => find.byKey(ValueKey(key));

/// Opens the form of a new bill in a window of [size], with text at [scale].
Future<_Purchases> _open(WidgetTester tester, {Size size = const Size(1440, 900), double scale = 1, List<VatRate> rates = _rates}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final purchases = _Purchases();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
        purchaseRepositoryProvider.overrideWithValue(purchases),
        suppliersProvider.overrideWith((ref, ws) async => const [Supplier(id: 's-1', number: '401', name: 'Agence Numa')]),
        supplierCountryProvider.overrideWith((ref, key) async => ''),
        supplierTermsProvider.overrideWith((ref, key) async => const SupplierTerms(paymentTermDays: 30)),
        paymentTermProfilesProvider.overrideWith((ref, ws) async => const []),
        vatRatesProvider.overrideWith(
          (ref) async => rates,
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('open'),
              onPressed: () => unawaited(showPurchaseBillDialog(context, 'ws')),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, _field('open'));
  return purchases;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Types [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_field(key));
  await tester.enterText(_field(key), text);
  await tester.pumpAndSettle();
}

/// Picks [choice] in the list [key].
Future<void> _pick(WidgetTester tester, String key, String choice) async {
  await _tap(tester, _field(key));
  await tester.tap(find.textContaining(choice).last);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()} px the supplier and the amount are enough', (tester) async {
      final purchases = await _open(tester, size: size);
      await _pick(tester, 'purchase-supplier', 'Agence Numa');
      await _type(tester, 'purchase-gross', '2664.00');
      await _tap(tester, _field('purchase-save'));
      final draft = purchases.sent.single;
      final line = draft.lines.single;
      expect((line.taxRatePercent, line.taxCents, line.recoverableTaxCents), (20, 44400, 44400));
      expect(draft.originalDate, DateTime(2026, 12, 23));
      expect(draft.dueOn, DateTime(2027, 1, 22));
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${size.width.toInt()} px a VAT two cents off its rate is refused with what is allowed, one cent is kept', (tester) async {
      final purchases = await _open(tester, size: size, scale: 2);
      await _type(tester, 'purchase-gross', '2664.00');
      await _tap(tester, _field('purchase-line-more'));
      await _type(tester, 'purchase-tax', '444.02');
      await _tap(tester, _field('purchase-save'));
      expect(purchases.sent, isEmpty);
      expect(find.textContaining('443.99'), findsOneWidget);
      await _type(tester, 'purchase-tax', '444.01');
      await _tap(tester, _field('purchase-save'));
      expect((purchases.sent.single.lines.single.taxCents, purchases.sent.single.lines.single.taxRatePercent), (44401, 20));
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${size.width.toInt()} px a second line has a rate of its own and can be removed', (tester) async {
      final purchases = await _open(tester, size: size);
      expect(_field('purchase-remove-line-0'), findsNothing);
      await _type(tester, 'purchase-gross', '120.00');
      for (var i = 0; i < 2; i++) {
        await _tap(tester, _field('purchase-add-line'));
      }
      await _tap(tester, _field('purchase-remove-line-2'));
      await _type(tester, 'purchase-gross-1', '110.00');
      await _pick(tester, 'purchase-vat-1', 'Reduced');
      await _tap(tester, _field('purchase-save'));
      expect([for (final l in purchases.sent.single.lines) (l.taxRatePercent, l.taxCents)], [(20, 2000), (10, 1000)]);
    });
  }

  testWidgets('without a rate the bill is refused at the rate; "No VAT" is an answer', (tester) async {
    final purchases = await _open(tester, rates: const [VatRate(id: 'r-10', label: 'Reduced', percent: 10)]);
    await _type(tester, 'purchase-gross', '120.00');
    await _tap(tester, _field('purchase-save'));
    expect(purchases.sent, isEmpty);
    expect(_field('purchase-vat-undecided'), findsOneWidget);
    await _pick(tester, 'purchase-vat', _en.expenseVatNone);
    await _tap(tester, _field('purchase-save'));
    expect((purchases.sent.single.lines.single.taxRatePercent, purchases.sent.single.lines.single.taxCents), (0, 0));
  });
}
