// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo files a supplier bill only under an expense category the business offers, as the server's one rule at
// every door does: a retired category, an unknown id or another business's category is refused with DKX01, on the
// category change and on the draft save alike. A draft keeps the category it already holds, even once that category
// was retired. A refusal changes nothing.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_purchasing_overrides.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_seed.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../features/money/purchase_bill_form_kit.dart';

const _ws = 'ws-1';
const _supplies = '$_ws-cat-supplies';
const _equipment = '$_ws-cat-equipment';

final _refusedDkx01 = throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkx01));

void main() {
  late ProviderContainer container;
  late PurchaseRepository purchases;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        ...demoPurchasingOverrides(seedDemoPurchasing(DateTime(2026, 11, 2))),
        // the Demo edits a bill only for who holds the bills right, as the server does
        myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases}),
      ],
    );
    purchases = container.read(purchaseRepositoryProvider);
  });
  tearDown(() => container.dispose());

  Future<void> retire(String id) =>
      container.read(expenseCategoryRepositoryProvider).setRetired(_ws, id, retired: true, requestId: 'retire-$id');

  Future<PurchaseDetail> draft(String requestId, String reference, String? categoryId) async {
    final id = await purchases.saveDraft(
      _ws,
      requestId,
      oneLineBill(grossCents: 4200, reference: reference, supplierId: 's-1', categoryId: categoryId),
    );
    return purchases.fetchDetail(_ws, id);
  }

  test('a draft is saved under an active category of the business, and under none', () async {
    expect((await draft('r-1', 'CAT-1', _supplies)).summary.categoryId, _supplies);
    expect((await draft('r-2', 'CAT-2', null)).summary.categoryId, isNull);
  });

  test('the draft save refuses a retired category, an unknown id and another business\'s with DKX01', () async {
    await retire(_supplies);
    final before = (await purchases.fetchPurchases(_ws)).length;
    await expectLater(draft('r-retired', 'CAT-R', _supplies), _refusedDkx01);
    await expectLater(draft('r-unknown', 'CAT-U', '$_ws-cat-nothing'), _refusedDkx01);
    await expectLater(draft('r-foreign', 'CAT-F', 'ws-2-cat-supplies'), _refusedDkx01);
    expect((await purchases.fetchPurchases(_ws)).length, before);
  });

  test('the category change refuses a retired category, an unknown id and another business\'s with DKX01', () async {
    final bill = await draft('r-1', 'CAT-1', _equipment);
    await retire(_supplies);
    for (final (requestId, categoryId) in [
      ('c-retired', _supplies),
      ('c-unknown', '$_ws-cat-nothing'),
      ('c-foreign', 'ws-2-cat-supplies'),
    ]) {
      await expectLater(
        purchases.setBillCategory(_ws, requestId, PurchaseBillCategoryChange(detail: bill, categoryId: categoryId)),
        _refusedDkx01,
      );
    }
    final after = await purchases.fetchDetail(_ws, bill.summary.id);
    expect((after.summary.categoryId, after.revision), (_equipment, bill.revision));
  });

  test('a draft keeps a category retired after it was set: its save and its category change go through', () async {
    final bill = await draft('r-1', 'CAT-1', _supplies);
    await retire(_supplies);
    final kept = await purchases.setBillCategory(
      _ws,
      'c-kept',
      PurchaseBillCategoryChange(detail: bill, categoryId: _supplies),
    );
    expect(kept, (revision: bill.revision + 1, categoryId: _supplies));
    final saved = await purchases.saveDraft(
      _ws,
      'r-again',
      oneLineBill(
        purchaseId: bill.summary.id,
        expectedRevision: kept.revision,
        grossCents: 4300,
        reference: 'CAT-1',
        supplierId: 's-1',
        categoryId: _supplies,
      ),
    );
    expect((await purchases.fetchDetail(_ws, saved)).summary.categoryId, _supplies);
    // once moved off it, the retired category is a new pick again, and refused
    final moved = await purchases.fetchDetail(_ws, saved);
    final off = await purchases.setBillCategory(
      _ws,
      'c-off',
      PurchaseBillCategoryChange(detail: moved, categoryId: _equipment),
    );
    expect(off.categoryId, _equipment);
    final now = await purchases.fetchDetail(_ws, saved);
    await expectLater(
      purchases.setBillCategory(_ws, 'c-back', PurchaseBillCategoryChange(detail: now, categoryId: _supplies)),
      _refusedDkx01,
    );
  });
}
