// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the purchase orders of each purchasing space of the Demo, in its
// own currency, to its own suppliers, with its own catalogue; Leipzig
// orders nothing yet. Nothing is sent from the Demo.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/money/providers/purchase_order_providers.dart';
import 'data/demo_money.dart';
import 'data/purchase_order_repository.dart';
import 'demo_fixture.dart';
import 'demo_project_records.dart' show demoNameProjects;
import 'demo_space_pick.dart';
import 'routing/demo_space_stock_ports.dart' show demoItemVariants;
import 'seed/demo_purchase_order_seed.dart';
import 'seed/demo_purchase_seed.dart';

/// The purchase orders of each Demo space (#3307), kept on the fixture so the
/// vendor figures (#3294 step 5) read the same orders and receipts the
/// screens show.
typedef DemoPurchaseOrderSpaces = DemoSpaces<FakePurchaseOrderRepository>;

/// One space's orders to its own suppliers, over its own catalogue and in its
/// own currency; [seeded] orders come with the space, none otherwise.
FakePurchaseOrderRepository demoPurchaseOrders(
  DemoFixture fixture,
  DemoPurchasing purchasing,
  DemoMoney money,
  String currency, {
  bool seeded = false,
}) {
  final repo = FakePurchaseOrderRepository(
    suppliers: () => purchasing.suppliers.suppliers,
    services: () => money.services,
    now: () => fixture.seededAt,
    currency: currency,
  )
    ..orderBills = purchasing.purchases.orderBills
    ..drawNumber = (journal) => demoDrawNumber(money, journal); // #5002
  if (seeded) seedDemoPurchaseOrders(repo, fixture.seededAt);
  // #4968 -- an approved bill is matched against the goods its order accepted, as the server holds it
  purchasing.purchases.orderOfBill = (purchaseId) {
    final order = repo.orders.byId(repo.billOrders[purchaseId]);
    return order == null
        ? null
        : (
            orderId: order.id,
            acceptedCents: order.acceptedCents,
            acceptedGrossCents: order.acceptedGrossCents,
            acceptedLines: order.lines.where((l) => !l.receivedQuantity.isZero).length,
            currency: order.currency,
          );
  };
  return repo;
}

/// The orders of the space being looked at; an e-mail from its test side goes to the signed-in person of [fixture].
List<Override> demoPurchaseOrderOverrides(DemoFixture fixture, DemoPurchaseOrderSpaces spaces) => [
  purchaseOrderRepositoryProvider.overrideWith((ref) {
    final space = demoOpenSpace(ref);
    return demoNameProjects(fixture, ref, spaces.at(space))
      ..mailGoesTo = ((address) => fixture.workspaces.mailGoesTo(space.id, address, fixture.activeMemberId))
      ..variantsOf = demoItemVariants(ref);
  }),
];
