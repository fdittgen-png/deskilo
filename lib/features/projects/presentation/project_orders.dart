// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Ordering from a supplier on the page of a project: who may, and for which project.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/presentation/widgets/purchase_order_project.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';

/// Whether the person may order from suppliers: who may from the menu of new records may from a project.
bool mayOrderFromProject(WidgetRef ref) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  return features.contains(WorkspaceFeature.purchases) &&
      features.contains(WorkspaceFeature.purchaseOrders) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases);
}

/// Whether an order can be made for [project]: a closed one takes none, and the server has to keep the project of an order.
bool mayOrderForProject(WidgetRef ref, Project project) =>
    !project.closed && mayOrderFromProject(ref) && mayReadOrderProjects(ref) && keepsOrderProject(ref);
