// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo files a member receipt under the expense category its text names as a code, as the server's one rule at
// every door does: the code is read trimmed and case-folded, the draft keeps the category's id and the text the server
// keeps (its label, or its code for a built-in one never renamed). An unknown or retired code is refused with DKX01
// and changes nothing; a draft keeps a code retired after it was set; a replayed request answers before any category
// is read.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_purchasing_overrides.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_seed.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _supplies = '$_ws-cat-supplies';
const _equipment = '$_ws-cat-equipment';

final _refusedDkx01 = throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', DkCode.dkx01)
      .having((e) => e.details, 'details', 'expense_category_unknown'),
);

void main() {
  late ProviderContainer container;
  late PurchaseRepository purchases;

  setUp(() {
    container = ProviderContainer(overrides: demoPurchasingOverrides(seedDemoPurchasing(DateTime(2026, 11, 2))));
    purchases = container.read(purchaseRepositoryProvider);
  });
  tearDown(() => container.dispose());

  Future<void> retire(String id) =>
      container.read(expenseCategoryRepositoryProvider).setRetired(_ws, id, retired: true, requestId: 'retire-$id');

  PurchaseReceiptDraft receipt(String category, {String? purchaseId, int expectedRevision = 0}) => PurchaseReceiptDraft(
    category: category,
    purchaseId: purchaseId,
    expectedRevision: expectedRevision,
    lines: const [PurchaseLineDraft(grossCents: 1250)],
  );

  Future<PurchaseDetail> save(String requestId, PurchaseReceiptDraft draft) async =>
      purchases.fetchDetail(_ws, await purchases.saveDraft(_ws, requestId, draft));

  test('the code is read trimmed and case-folded: the draft keeps the id and the text the server keeps', () async {
    final saved = await save('r-1', receipt('  Supplies '));
    expect((saved.summary.categoryId, saved.summary.category), (_supplies, 'supplies'));
  });

  test('a category of the business\'s own is kept under its label', () async {
    final made = await container.read(expenseCategoryRepositoryProvider).save(_ws, label: 'Snacks', requestId: 'c-1');
    final saved = await save('r-1', receipt(made.code));
    expect((saved.summary.categoryId, saved.summary.category), (made.id, 'Snacks'));
  });

  test('a receipt that names no category is a draft not yet filed', () async {
    final saved = await save('r-1', receipt('  '));
    expect(saved.summary.categoryId, isNull);
  });

  test('an unknown code and a retired one are refused with DKX01, and nothing is saved', () async {
    await retire(_supplies);
    final before = (await purchases.fetchPurchases(_ws)).length;
    await expectLater(save('r-unknown', receipt('nothing')), _refusedDkx01);
    await expectLater(save('r-retired', receipt('supplies')), _refusedDkx01);
    // another business's category is named by id, never by code: its id as text is no code of this one
    await expectLater(save('r-id', receipt('ws-2-cat-supplies')), _refusedDkx01);
    expect((await purchases.fetchPurchases(_ws)).length, before);
  });

  test('a draft keeps a code retired after it was set; once moved off it, the code is refused again', () async {
    final first = await save('r-1', receipt('supplies'));
    await retire(_supplies);
    final kept = await save('r-2', receipt('supplies', purchaseId: first.summary.id, expectedRevision: first.revision));
    expect((kept.summary.categoryId, kept.summary.category), (_supplies, 'supplies'));
    final moved = await save(
      'r-3',
      receipt('equipment', purchaseId: first.summary.id, expectedRevision: kept.revision),
    );
    expect(moved.summary.categoryId, _equipment);
    await expectLater(
      save('r-4', receipt('supplies', purchaseId: first.summary.id, expectedRevision: moved.revision)),
      _refusedDkx01,
    );
    final after = await purchases.fetchDetail(_ws, first.summary.id);
    expect((after.summary.categoryId, after.revision), (_equipment, moved.revision));
  });

  test('a replayed request answers before its category is read', () async {
    final first = await save('r-1', receipt('supplies'));
    await retire(_supplies);
    final again = await purchases.saveDraft(_ws, 'r-1', receipt('supplies'));
    expect(again, first.summary.id);
  });
}
