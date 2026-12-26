// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The orders and bills the Demo's projects read beside their own book: the ones of the business that is open, as far as the
// person who looks may see them and its functions are on, as the server's `project_documents` decides it.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../features/workspace/domain/workspace_feature.dart';
import 'data/demo_orders_domain.dart' show CustomerOrder;
import 'data/demo_project_documents.dart';
import 'data/demo_projects.dart' show demoProjectClosed;
import 'data/purchase_order_repository.dart';
import 'demo_fixture.dart';
import 'demo_space_orders.dart';
import 'demo_space_pick.dart';
import 'routing/demo_routing_features.dart'
    show WorkspacePermission, enabledFeaturesSyncProvider, standaloneInvoiceCommandsProvider;
import 'routing/demo_viewer.dart';
import 'seed/purchasing/demo_purchasing_domain.dart' show PurchaseDetail, PurchaseOrder;

/// What the business [workspace], open in [fixture], keeps beside its projects, for the person who looks through [ref].
Future<DemoProjectRecords> demoProjectRecords(DemoFixture fixture, Ref ref, String workspace) async {
  final on = ref.read(enabledFeaturesSyncProvider), viewer = DemoViewer.of(ref);
  // a business the visitor made is the one that is open
  final space = DemoSpaceKey.values.where((k) => k.id == workspace).firstOrNull ?? demoOpenSpace(ref);
  final held = viewer.permissions;
  final sells =
      on.contains(WorkspaceFeature.salesOrders) &&
      (held.contains(WorkspacePermission.issueInvoices) || held.contains(WorkspacePermission.viewFinances));
  final billed = viewer.managesPurchases && on.contains(WorkspaceFeature.purchases);
  final stores = fixture.stores.at(space);
  // the store asks the commands of the open business how its goods leave, and those answer only while somebody holds them
  final commands = ref.container.listen(standaloneInvoiceCommandsProvider, (_, _) {});
  final List<CustomerOrder> orders;
  try {
    orders = sells ? (await demoCustomerOrders(fixture, space).orders(workspace)).orders : const [];
  } finally {
    commands.close();
  }
  return (
    orders: orders,
    purchaseOrders: billed ? [...stores.orders.orders] : const <PurchaseOrder>[],
    bills: billed ? [...stores.buying.purchases.held] : const <PurchaseDetail>[],
    billOrders: stores.orders.billOrders,
    namesOrders: billed && on.contains(WorkspaceFeature.purchaseOrders),
  );
}

/// Lets [orders] name the projects of the book of [fixture], for the person who looks through [ref] and may read it.
FakePurchaseOrderRepository demoNameProjects(DemoFixture fixture, Ref ref, FakePurchaseOrderRepository orders) {
  final viewer = DemoViewer.of(ref);
  final bookOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing);
  return orders
    ..projectClosed = ((workspace, id) => demoProjectClosed(fixture, workspace, id))
    ..readsProjects = () => bookOn && viewer.permissions.contains(WorkspacePermission.issueInvoices);
}
