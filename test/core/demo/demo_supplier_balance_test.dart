// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3070 — Demo balances use scoped obligations, preserve currencies and page beyond 2000 rows.

import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_balance_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/to_pay.dart';
import 'package:deskilo/features/money/providers/supplier_balance_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

PayableRow _row(
  String id,
  String supplier,
  String currency,
  int remaining, {
  ObligationState state = ObligationState.open,
}) => PayableRow(
  obligation: PurchaseObligation(
    id: id,
    purchaseId: 'purchase-$id',
    creditorKind: CreditorKind.supplier,
    creditorId: supplier,
    amountCents: 1000,
    currency: currency,
    state: state,
    appliedCents: 0,
    remainingCents: remaining,
  ),
  purchase: PurchaseSummary(
    id: 'purchase-$id',
    kind: PurchaseKind.bill,
    state: PurchaseState.approved,
    category: '',
    reference: id,
    currency: currency,
    grossCents: 1000,
  ),
);

void main() {
  test('Demo scope uses the fake and refuses another workspace', () async {
    final container = ProviderContainer(
      overrides: demoOverrides(DemoFixture.build()),
    );
    addTearDown(container.dispose);
    final repo = container.read(supplierBalanceRepositoryProvider);
    expect(repo, isA<FakeSupplierBalanceRepository>());
    final balances = await repo.fetchBalances('ws-1');
    expect(
      balances
          .singleWhere((b) => b.supplierId == 'demo-supplier-cleaning')
          .remainingCents,
      4400,
    );
    await expectLater(repo.fetchBalances('ws-2'), throwsStateError);
  });
  test('continuation reaches every Demo payable beyond 2000 rows', () async {
    final purchases = FakePurchaseRepository();
    for (var i = 0; i < 2101; i++) {
      purchases.payables.add(_row(i.toString().padLeft(4, '0'), 's', 'EUR', 1));
    }
    final repo = FakeSupplierBalanceRepository(
      workspaceId: 'ws',
      purchases: purchases,
    );
    const all = (list: ToPayList.open, kind: null, supplierId: 's');
    var page = await purchases.fetchToPay('ws', all);
    var count = page.rows.length;
    while (page.next != null) {
      page = await purchases.fetchToPay('ws', all, after: page.next);
      count += page.rows.length;
    }
    expect(count, 2101);
    expect((await repo.fetchBalances('ws')).single.remainingCents, 2101);
  });

  test(
    'Demo reads partial and settled obligations by supplier and currency',
    () async {
      final purchases = FakePurchaseRepository()
        ..payables.addAll([
          _row('partial', 's', 'EUR', 400),
          _row('settled', 's', 'EUR', 0),
          _row('held', 's', 'EUR', 100, state: ObligationState.held),
          _row('cancelled', 's', 'EUR', 300, state: ObligationState.cancelled),
          _row('other-currency', 's', 'GBP', 200),
          _row('negative', 's', 'CHF', -25),
          _row('other-supplier', 'other', 'EUR', 900),
        ]);
      final repo = FakeSupplierBalanceRepository(
        workspaceId: 'ws',
        purchases: purchases,
      );
      final balances = await repo.fetchBalances('ws');
      expect(
        {
          for (final b in balances)
            (b.supplierId, b.currency): b.remainingCents,
        },
        {
          ('s', 'EUR'): 500,
          ('s', 'GBP'): 200,
          ('s', 'CHF'): -25,
          ('other', 'EUR'): 900,
        },
      );
      expect(
        balances
            .singleWhere((b) => b.supplierId == 's' && b.currency == 'EUR')
            .heldCents,
        100,
      );
      final page = await purchases.fetchToPay('ws', (list: ToPayList.open, kind: null, supplierId: 's'));
      expect(page.rows.map((r) => r.obligation.id).toSet(), {'partial', 'held', 'other-currency', 'negative'});
      final paid = await purchases.fetchToPay('ws', (list: ToPayList.paid, kind: null, supplierId: 's'));
      expect(paid.rows.map((r) => r.obligation.id), ['settled']);
      expect(page.next, isNull);
      await expectLater(
        repo.fetchBalances('another-workspace'),
        throwsStateError,
      );
    },
  );
}
