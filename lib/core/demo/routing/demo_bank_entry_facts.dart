// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's bank asks its space before it books a cost: the categories, the rates and the limit of a decision
// taken alone. Read at each booking, so a changed setting counts at once.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/bank_statement_repository.dart';
import '../data/purchase_repository.dart';
import '../data/purchases/demo_purchase_tax.dart' show demoInputVatOn;
import '../demo_fixture.dart';
import '../demo_space_pick.dart';
import 'demo_routing_features.dart';

/// The purchases of the space of [fixture] that is open.
FakePurchaseRepository demoOpenPurchases(Ref ref, DemoFixture fixture) =>
    demoPickSpace(ref, demoMapSpaces(fixture.stores, (s) => s.buying)).purchases;

/// [bank], booking a cost under the rules of the open space, whose bills are [purchases].
FakeBankStatementRepository demoBankWithEntries(
  Ref ref,
  FakeBankStatementRepository bank,
  FakePurchaseRepository purchases,
) {
  String open() => ref.read(currentWorkspaceProvider).value?.id ?? 'ws-1';
  return bank
    ..entryCategories = (() => ref.read(expenseCategoryRepositoryProvider).categories(open()))
    ..entryRates = (() async => [
      if (demoInputVatOn(bank.money))
        for (final r in await ref.read(vatRatesProvider.future))
          if (r.active) (id: r.id, percent: r.percent, deductiblePct: 100.0),
    ])
    ..requireCostAlone = ((cents) => purchases.requireCostAlone(open(), cents));
}
