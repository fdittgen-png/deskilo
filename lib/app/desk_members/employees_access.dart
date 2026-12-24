// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';

/// Whether the page of the employees is open to a reader: the business keeps employees, and the reader sees or manages
/// the pay.
bool readsPay(Set<WorkspaceFeature> features, Set<WorkspacePermission> permissions) =>
    features.contains(WorkspaceFeature.employees) &&
    (permissions.contains(WorkspacePermission.viewPay) || permissions.contains(WorkspacePermission.managePay));
