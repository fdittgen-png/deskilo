// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who may make one record of a kind by hand: what the business has switched on and what the person holds. The menu of
// what can be created and the page that brings records from a file ask the same functions, so neither offers what the
// other keeps back.
import '../core/navigation/routes.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import 'route_access.dart';

/// Whether whoever holds [held] may add a customer in a business with [features].
bool mayAddCustomer(Set<WorkspaceFeature> features, Set<WorkspacePermission> held) =>
    features.contains(WorkspaceFeature.billingCustomers) && held.contains(WorkspacePermission.manageBillingCustomers);

/// Whether whoever holds [held] may add a supplier in a business with [features].
bool mayAddSupplier(Set<WorkspaceFeature> features, Set<WorkspacePermission> held) =>
    suppliersOpenWith(features) && held.contains(WorkspacePermission.managePurchases);

/// Whether whoever holds [held] may add an item in a business with [features].
bool mayAddItem(Set<WorkspaceFeature> features, Set<WorkspacePermission> held) =>
    features.contains(WorkspaceFeature.stockManagement) && held.contains(WorkspacePermission.manageStock);

/// Whether whoever holds [held] may enter what is on the shelves on the first day in a business with [features]: the
/// page of the opening stock opens.
bool mayEnterOpeningStock(Set<WorkspaceFeature> features, Set<WorkspacePermission> held) =>
    features.contains(WorkspaceFeature.stockManagement) && mayOpen(Routes.stockOpening, held);
