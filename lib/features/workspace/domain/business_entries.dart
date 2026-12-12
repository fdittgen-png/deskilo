// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the direct entries of a business that sells services: its customers,
// its quotes, its invoices, a new invoice for a customer. One rule says when each
// is offered, for the menu and for the overview that opens a business without
// places: a feature that is on and a right the page itself asks. #4953: a shop's
// receiving, stock and reorder, and a studio's roster and timetable, come first.
import 'workspace_feature.dart';
import 'workspace_permission.dart';

enum BusinessEntry {
  // #4953 -- the day's work first where the business has it: its goods, its classes.
  receiving,
  stock,
  reorder,
  roster,
  timetable,
  newInvoice,
  quotes,
  orders,
  engagements,
  customers,
  invoices,
}

/// The entries [features] and [permissions] offer, in the order they are read.
List<BusinessEntry> businessEntriesFor(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) => [..._dayWork(features, permissions), ..._sales(features, permissions)];

/// #4953 -- a shop's goods and a studio's classes. Each asks what its menu entry and its route ask
/// (shell_stock_entries, shell_session_entries, purchase_routes): never the business kind.
List<BusinessEntry> _dayWork(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) {
  bool may(WorkspacePermission p) => permissions.contains(p);
  final stock = features.contains(WorkspaceFeature.stockManagement);
  final readsStock = may(WorkspacePermission.viewStock) || may(WorkspacePermission.manageStock);
  final sessions = features.contains(WorkspaceFeature.sessions);
  // receiving is done on a purchase order, by who buys AND keeps the stock
  final receives = features.containsAll({
        WorkspaceFeature.purchases,
        WorkspaceFeature.purchaseOrders,
        WorkspaceFeature.stockReceiving,
      }) &&
      may(WorkspacePermission.managePurchases) &&
      may(WorkspacePermission.manageStock);
  return [
    if (stock && receives) BusinessEntry.receiving,
    if (stock && readsStock) BusinessEntry.stock,
    if (stock &&
        features.contains(WorkspaceFeature.stockReorder) &&
        (readsStock || may(WorkspacePermission.managePurchases)))
      BusinessEntry.reorder,
    if (sessions && may(WorkspacePermission.viewRoster)) BusinessEntry.roster,
    if (sessions && may(WorkspacePermission.manageServices)) BusinessEntry.timetable,
  ];
}

/// The entries of a business that sells services (#4168).
List<BusinessEntry> _sales(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) {
  bool may(WorkspacePermission p) => permissions.contains(p);
  final sales = features.contains(WorkspaceFeature.invoicing);
  final reads = may(WorkspacePermission.viewFinances) || may(WorkspacePermission.issueInvoices);
  return [
    if (sales &&
        features.contains(WorkspaceFeature.moneyTab) &&
        features.contains(WorkspaceFeature.standaloneInvoicing) &&
        may(WorkspacePermission.issueInvoices))
      BusinessEntry.newInvoice,
    if (sales && features.contains(WorkspaceFeature.customerQuotes) && reads) BusinessEntry.quotes,
    // #4623 — what the billing customers ordered, between the offer and the invoice.
    if (sales && features.contains(WorkspaceFeature.salesOrders) && reads) BusinessEntry.orders,
    // #4178 — the services ordered, followed from the order to the work done.
    if (sales && features.contains(WorkspaceFeature.serviceFulfilment) && reads) BusinessEntry.engagements,
    if (sales &&
        features.contains(WorkspaceFeature.billingCustomers) &&
        (may(WorkspacePermission.manageBillingCustomers) || reads))
      BusinessEntry.customers,
    if (sales && features.contains(WorkspaceFeature.moneyTab) && reads) BusinessEntry.invoices,
  ];
}
