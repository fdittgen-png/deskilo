// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5282 -- the bill dialog files the bill under one of the business's expense categories. The category of the
// supplier's last bill is proposed, and follows the supplier until the person chooses one; the bill is saved with the
// category shown. A bill recorded from a bank debit gets the same proposal. With the expense categories switched off
// there is no field and the bill names no category.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart' show BankBillProposal;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';

final _en = AppLocalizationsEn();
const _ws = 'ws';

/// The bills the dialog sent, as the server would read them.
class _Recording extends FakePurchaseRepository {
  final sent = <Map<String, Object?>>[];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) {
    sent.add(draft.toPayload());
    return super.saveDraft(workspaceId, requestId, draft);
  }
}

Future<_Recording> _open(
  WidgetTester tester, {
  bool categoriesOn = true,
  BankBillProposal? proposal,
}) async {
  tester.view.physicalSize = const Size(1440, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Recording();
  // The last bill of each supplier: Martin's under supplies, Durand's under equipment.
  await repo.saveDraft(_ws, 'r-1', oneLineBill(grossCents: 1000, supplierId: 's-1', categoryId: '$_ws-cat-coffee'));
  await repo.saveDraft(_ws, 'r-2', oneLineBill(grossCents: 1000, supplierId: 's-1', categoryId: '$_ws-cat-supplies'));
  await repo.saveDraft(_ws, 'r-3', oneLineBill(grossCents: 1000, supplierId: 's-2', categoryId: '$_ws-cat-equipment'));
  repo.sent.clear();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        purchaseRepositoryProvider.overrideWithValue(repo),
        vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true)]),
        expenseCategoryRepositoryProvider.overrideWith((ref) => InMemoryExpenseCategories()),
        enabledFeaturesSyncProvider.overrideWithValue({
          ...WorkspaceFeature.values,
        }..removeWhere((f) => !categoriesOn && f == WorkspaceFeature.expenseCategories)),
        suppliersProvider.overrideWith(
          (ref, ws) async => const [
            Supplier(id: 's-1', number: '401', name: 'Papeterie Martin'),
            Supplier(id: 's-2', number: '402', name: 'Durand Bureautique'),
          ],
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('open'),
              onPressed: () => unawaited(showPurchaseBillDialog(context, _ws, proposal: proposal)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _choose(WidgetTester tester, String field, String option) async {
  await tester.ensureVisible(find.byKey(ValueKey(field)));
  await tester.tap(find.byKey(ValueKey(field)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Finder _shown(String text) =>
    find.descendant(of: find.byKey(const ValueKey('purchase-category')), matching: find.text(text));

Future<Map<String, Object?>> _save(WidgetTester tester, _Recording repo) async {
  await tester.enterText(find.byKey(const ValueKey('purchase-gross')), '49.90');
  await tester.ensureVisible(find.byKey(const ValueKey('purchase-save')));
  await tester.tap(find.byKey(const ValueKey('purchase-save')));
  await tester.pumpAndSettle();
  expect(repo.sent, hasLength(1));
  return repo.sent.single;
}

void main() {
  testWidgets("the supplier's last bill proposes its category, and the bill is saved with it", (tester) async {
    final repo = await _open(tester);
    expect(find.byKey(const ValueKey('purchase-category')), findsOneWidget);
    expect(_shown(_en.purchaseBillNoCategory), findsOneWidget, reason: 'no supplier, no proposal');

    await _choose(tester, 'purchase-supplier', 'Papeterie Martin');
    expect(_shown(_en.expenseCategorySupplies), findsOneWidget, reason: 'the last of its two bills');
    expect(find.text(_en.purchaseBillCategoryProposed), findsOneWidget);

    await _choose(tester, 'purchase-supplier', 'Durand Bureautique');
    expect(_shown(_en.expenseCategoryEquipment), findsOneWidget, reason: 'the proposal follows the supplier');

    expect((await _save(tester, repo))['category_id'], '$_ws-cat-equipment');
  });

  testWidgets('a category chosen stays when the supplier changes, and is the one saved', (tester) async {
    final repo = await _open(tester);
    await _choose(tester, 'purchase-supplier', 'Papeterie Martin');
    await _choose(tester, 'purchase-category', _en.expenseCategoryOther);
    expect(find.text(_en.purchaseBillCategoryProposed), findsNothing);

    await _choose(tester, 'purchase-supplier', 'Durand Bureautique');
    expect(_shown(_en.expenseCategoryOther), findsOneWidget);

    expect((await _save(tester, repo))['category_id'], '$_ws-cat-other');
  });

  testWidgets('a bill recorded from a bank debit gets the proposal of the supplier the debit names', (tester) async {
    final repo = await _open(
      tester,
      proposal: BankBillProposal(lineId: 'line-1', grossCents: 4990, day: DateTime(2026, 12, 3), supplierId: 's-1'),
    );
    expect(_shown(_en.expenseCategorySupplies), findsOneWidget);
    final sent = await _save(tester, repo);
    expect(sent['category_id'], '$_ws-cat-supplies');
    expect(sent['source_bank_line_id'], 'line-1');
  });

  testWidgets('with the expense categories off there is no field and the bill names no category', (tester) async {
    final repo = await _open(tester, categoriesOn: false);
    await _choose(tester, 'purchase-supplier', 'Papeterie Martin');
    expect(find.byKey(const ValueKey('purchase-category')), findsNothing);
    expect((await _save(tester, repo)).containsKey('category_id'), isFalse);
  });
}
