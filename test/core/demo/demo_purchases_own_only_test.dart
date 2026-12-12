// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4857 -- the Demo reads purchases as the server's policy does: a viewer with
// finances or purchases rights reads every purchase of the business, a member
// without them only what they submitted (their own expense receipts).
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/seed/purchasing/demo_purchase_claims_seed.dart';
import 'package:deskilo/core/demo/seed/purchasing/demo_purchase_documents.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 5, 13);

  FakePurchaseRepository seeded() {
    final purchases = FakePurchaseRepository(workspaceId: 'ws-1')
      ..add(
        demoPurchaseDocument(
          'demo-bill-rent',
          PurchaseKind.bill,
          PurchaseState.approved,
          demoMeta('R-1', today),
          [demoBought(1, 'Rent of the premises', 222000, 20)],
        ),
      );
    seedDemoReimbursedReceipt(purchases, today);
    return purchases;
  }

  test('with finances or purchases rights, every purchase', () async {
    final purchases = seeded()..ownOnlyFor = () => null;
    expect((await purchases.fetchPurchases('ws-1')).length, 2);
  });

  test('a member without them reads what they submitted: the bill they captured and their receipt', () async {
    final purchases = seeded()..ownOnlyFor = () => 'member-3';
    final mine = await purchases.fetchPurchases('ws-1');
    expect(
      {for (final p in mine) p.kind},
      {PurchaseKind.memberReceipt, PurchaseKind.bill},
    );
  });

  test('another member reads none of them', () async {
    final purchases = seeded()..ownOnlyFor = () => 'member-2';
    expect(await purchases.fetchPurchases('ws-1'), isEmpty);
  });
}
