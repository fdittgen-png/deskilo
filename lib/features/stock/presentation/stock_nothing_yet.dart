// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The stock page of a business that has places and items and nothing in stock yet: it says so and offers the two
// ways goods come in, to enter what lies on the shelves already and to order from a supplier.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/empty_state.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';

/// "Nothing is in stock yet." with the ways to change that, each only for whom its page would let in.
class StockNothingYet extends ConsumerWidget {
  const StockNothingYet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final features = ref.watch(enabledFeaturesSyncProvider);
    // Goods that lie on a shelf without a purchase come in by a count: nothing was known there, so all that is counted
    // is added once the count is applied. A move cannot do this, it takes from a place that holds the goods.
    final mayCount = features.contains(WorkspaceFeature.stockCounts) && held.contains(WorkspacePermission.manageStock);
    final mayOrder =
        features.contains(WorkspaceFeature.purchases) &&
        features.contains(WorkspaceFeature.purchaseOrders) &&
        held.contains(WorkspacePermission.managePurchases);
    return Center(
      key: const ValueKey('stock-empty'),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyState(icon: Icons.inventory_2_outlined, title: l10n.stockEmpty),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (mayCount)
                    FilledButton.icon(
                      key: const ValueKey('stock-empty-count'),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: Text(l10n.stockEmptyCount),
                      onPressed: () => context.push(Routes.stockCountsAdd),
                    ),
                  if (mayOrder)
                    OutlinedButton.icon(
                      key: const ValueKey('stock-empty-order'),
                      icon: const Icon(Icons.local_shipping_outlined),
                      label: Text(l10n.stockEmptyOrder),
                      onPressed: () => context.push(Routes.purchaseOrderNew),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
