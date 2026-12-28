// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

/// The flags of what a business keeps about its customers, after the app's own menu, in display order.
const Map<WorkspaceFeature, FeatureManifestEntry> recordsFeatureManifest = {
  // #4182 — a customer's client record: notes in revisions that are never overwritten, the consents the customer gave,
  // read by a practitioner only around their appointments or by an explicit assignment, and every read recorded.
  // Asked for: off, no record is kept or read.
  WorkspaceFeature.clientRecords: FeatureManifestEntry(
    feature: WorkspaceFeature.clientRecords,
    surface: FeatureSurface.members,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // An order for someone met once: the order makes its own customer, marked one-time, which no picker offers and the
  // customer list leaves out until the seller keeps it. Under the sales orders, which make it. Asked for.
  WorkspaceFeature.oneTimeCustomers: FeatureManifestEntry(
    feature: WorkspaceFeature.oneTimeCustomers,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.salesOrders,
    defaultOn: false,
    since: 1253,
  ),
  // Since when somebody is employed, on what monthly terms and to which bank account, under the two pay rights. Off, the
  // member's switch says only whether they are employed. Asked for.
  WorkspaceFeature.employees: FeatureManifestEntry(
    feature: WorkspaceFeature.employees,
    surface: FeatureSurface.members,
    tier: FeatureTier.platform,
    defaultOn: false,
    since: 1356,
  ),
  // Plan the tasks of a project and what waits for what. The chart shows the milestones, the end and the path that
  // decides it. Asked for.
  WorkspaceFeature.projectSchedule: FeatureManifestEntry(
    feature: WorkspaceFeature.projectSchedule,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.standaloneInvoicing,
    defaultOn: false,
    since: 1360,
  ),
  // The milestones of a project, the percentage delivered, and one line to invoice for each agreed price. Asked for. It does not
  // need the members' time: who works alone has milestones too.
  WorkspaceFeature.projectMilestones: FeatureManifestEntry(
    feature: WorkspaceFeature.projectMilestones,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.standaloneInvoicing,
    defaultOn: false,
    since: 1438,
  ),
  // Members on a project's team record their own hours. The hours count once somebody entitled accepts them. Asked for.
  WorkspaceFeature.projectTime: FeatureManifestEntry(
    feature: WorkspaceFeature.projectTime,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.standaloneInvoicing,
    defaultOn: false,
    since: 1407,
  ),
  // Customers, suppliers, items and opening stock come from files of another system. Every line is checked first, and a
  // person sees what would be refused before anything is written.
  WorkspaceFeature.dataTakeOn: FeatureManifestEntry(
    feature: WorkspaceFeature.dataTakeOn,
    surface: FeatureSurface.settings,
    tier: FeatureTier.core,
    since: 1393,
  ),
  // Freight, packing and handling come onto quotes and orders with the right VAT: by themselves where you set it so, or
  // typed by hand. A line, an order, a customer or a group can do without. Asked for.
  WorkspaceFeature.deliveryCharges: FeatureManifestEntry(
    feature: WorkspaceFeature.deliveryCharges,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.salesOrders,
    defaultOn: false,
    since: 1395,
  ),
  // A customer's own codes find your items on a quote or an order, and stand on what they receive. Your own codes and
  // tags come first. A feature names one it needs: this one also needs stockManagement, which the server asks for beside
  // it (customer_item_codes_on). Asked for.
  WorkspaceFeature.customerItemCodes: FeatureManifestEntry(
    feature: WorkspaceFeature.customerItemCodes,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.billingCustomers,
    // a customer's code stands for an article of the stock
    alsoNeeds: {WorkspaceFeature.stockManagement},
    defaultOn: false,
    since: 1399,
  ),
  // A quote, a sales order or a purchase order is proposed to the business linked at its other end, and accepting makes
  // the document there. Asked for, at both. It has no parent: the seller needs its sales orders, the buyer its purchase
  // orders, and no business needs both.
  WorkspaceFeature.interWorkspaceOrders: FeatureManifestEntry(
    feature: WorkspaceFeature.interWorkspaceOrders,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    defaultOn: false,
    since: 1411,
  ),
  // Connect a supplier or a customer with their business on another DesKilo server. Asked for.
  WorkspaceFeature.businessesOnOtherServers: FeatureManifestEntry(
    feature: WorkspaceFeature.businessesOnOtherServers,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.interWorkspaceOrders,
    defaultOn: false,
    since: 1489,
  ),
};
