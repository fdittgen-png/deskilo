// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4492 — a Demo purchase that names a supplier carries that supplier's id:
// the purchases table resolves the name by the id, and without it every bill
// of a known supplier read "No supplier" beside a suppliers list that showed
// the same bills as open.
//
// The same holds for its orders: the coffee comes from the roaster and not from the landlord, and each bill of the beans
// is compared with the order it charges.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_seed.dart';
import 'package:deskilo/features/money/application/purchase_bill_match.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a purchase is listed under the supplier its document names', () async {
    final demo = seedDemoPurchasing(DateTime(2026, 5, 13), workspaceId: 'ws-1');
    final suppliers = {for (final s in demo.suppliers.suppliers) s.id: s.name};
    final listed = await demo.purchases.fetchPurchases('ws-1');
    var named = 0;
    for (final purchase in listed) {
      final detail = await demo.purchases.fetchDetail('ws-1', purchase.id);
      final name = detail.supplierName;
      if (name == null || !suppliers.containsValue(name)) continue;
      named++;
      expect(
        suppliers[purchase.supplierId],
        name,
        reason: '${purchase.reference} names $name on its document',
      );
    }
    expect(named, greaterThan(3), reason: 'the seed links bills to suppliers');
  });

  test('coffee, mugs and milk are ordered from the roaster, and nothing from the landlord', () async {
    final orders = await DemoFixture.build().stores.at(DemoSpaceKey.home).orders.fetchOrders(demoFirstSpaceId);
    final sellers = {for (final o in orders) o.supplierName};
    // Bruno Kessler's business has the two orders it shares with the Atelier
    expect(sellers, {'Torréfacteur du Midi', 'Net & Clair SARL', 'Bruno Kessler'});
    for (final o in orders.where((o) => o.lines.any((l) => l.serviceId == 'demo-item-beans'))) {
      expect(o.supplierName, 'Torréfacteur du Midi', reason: o.reference);
    }
  });

  test('the bill of the full delivery matches its order, and the held one charges the four rejected kilos', () async {
    final store = DemoFixture.build().stores.at(DemoSpaceKey.home);
    Future<BillMatchView> match(String bill) =>
        readBillMatch(store.orders, workspaceId: demoFirstSpaceId, billId: bill, currency: 'EUR');

    final paid = await match('demo-bill-beans');
    expect((paid.of?.order.state, paid.comparison.matches), (PurchaseOrderState.received, true));

    final held = await match('demo-bill-beans-held');
    expect(held.of?.order.state, PurchaseOrderState.partlyReceived);
    expect(held.comparison.notCompared, isEmpty);
    final line = held.comparison.lines.single;
    expect((line.proposed.text, line.accepted.text, line.unmatched.text, line.exposureCents), ('24', '20', '4', 360));

    // the amount the payable is held against is what the comparison expects
    final owed = (await store.buying.purchases.fetchDetail(demoFirstSpaceId, 'demo-bill-beans-held')).obligations.single;
    expect(owed.hold.expectedCents, line.expectedCents);
  });
}
