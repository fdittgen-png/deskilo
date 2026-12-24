// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The purchase side of the demo space: the people it buys from, the supplier
// invoices that arrived by e-invoice, the bills captured from them and the
// receipts members paid out of pocket -- approved, waiting and refused -- with
// the claims they leave and a payment already made. Dates follow the seeded
// instant; a bill is due before the end of the year.
//
// #4718 -- the seeding is split by what it seeds: the suppliers, the e-invoice inbox, the bills and the claims live
// in purchasing/, the documents' pure shapes beside them; this file wires them into one purchase side.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;

import '../data/demo_money.dart';
import '../data/einvoice_inbox_repository.dart';
import '../data/floor_plan_repository.dart';
import '../data/purchase_receipt_line.dart';
import '../data/purchase_repository.dart';
import '../data/supplier_repository.dart';
import '../data/workspace_repository.dart';
import 'demo_party_seed.dart';
import 'demo_purchase_approval_seed.dart';
import 'demo_purchase_history_seed.dart';
import 'purchasing/demo_purchase_bills_seed.dart';
import 'purchasing/demo_purchase_claims_seed.dart';
import 'purchasing/demo_purchase_inbox_seed.dart';
import 'purchasing/demo_purchase_suppliers.dart';

/// The three in-memory repositories of the purchase side, seeded.
class DemoPurchasing {
  /// #5207 -- the inbox reads which purchase each invoice is the evidence
  /// of from the space's own purchases.
  DemoPurchasing({
    required this.suppliers,
    required this.inbox,
    required this.purchases,
  }) {
    inbox.evidenceOf = (id) => purchases.inboxEvidence[id];
    Supplier? byId(String id) => suppliers.suppliers.where((s) => s.id == id).firstOrNull;
    purchases.supplierCountry = (id) => byId(id)?.countryCode;
    purchases.supplierName = (id) => byId(id)?.name;
  }

  final FakeSupplierRepository suppliers;
  final FakeEInvoiceInboxRepository inbox;
  final FakePurchaseRepository purchases;
}

DemoPurchasing seedDemoPurchasing(
  DateTime now, {
  DemoMoney? money,
  (FakeWorkspaceRepository, FakeFloorPlanRepository)? plan,
  String Function()? actor,
  String? workspaceId,
}) {
  final suppliers = demoSuppliersWithParties(demoPurchaseSuppliers); // #4690
  final inbox = FakeEInvoiceInboxRepository();
  final today = DateTime(now.year, now.month, now.day);
  final purchases = FakePurchaseRepository.demo(actor: actor, today: today, workspaceId: workspaceId);
  // #2573 — a line names the demo space's own sites, levels and offices.
  if (plan != null) {
    purchases.placesOf = (ws) => demoPurchasePlaces(plan.$1, plan.$2, ws);
  }
  if (money != null) {
    purchases.onOffset = (invoiceId, cents) =>
        demoSettleOffset(money, invoiceId, cents, now);
  }
  seedDemoInbox(inbox, today);
  seedDemoBills(purchases, today);
  seedDemoPurchaseApproval(purchases, today, demoPurchaseSuppliers[2]);
  seedDemoReimbursedReceipt(purchases, today);
  seedDemoPurchaseHistory(purchases, now);
  return DemoPurchasing(suppliers: suppliers, inbox: inbox, purchases: purchases);
}
