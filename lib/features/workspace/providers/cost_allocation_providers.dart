// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2582 C2 — the cost allocation: its repository (overridable in tests),
// the period's allocation shared by the card, and the rules for the editor.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/supabase_cost_allocation_repository.dart';
import '../data/supabase_kpi_repository.dart';
import '../domain/cost_allocation_rules.dart';
import 'kpi_providers.dart';
import 'operation_context_providers.dart';

part 'cost_allocation_providers.g.dart';

@Riverpod(keepAlive: true)
CostAllocationRepository costAllocationRepository(Ref ref) =>
    SupabaseCostAllocationRepository(
      ref.watch(selectedWorkspaceClientProvider),
    );

/// One read per workspace and months.
@Riverpod(retry: kpiRetry)
Future<CostAllocationKpi> costAllocation(
  Ref ref,
  String workspaceId,
  String fromMonth,
  String toMonth,
) {
  watchReaderRights(ref);
  return ref
      .watch(costAllocationRepositoryProvider)
      .summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth);
}

/// #5208 — the shares behind one resource's or one site's amount.
@Riverpod(retry: kpiRetry)
Future<CostAllocationLines> costAllocationLines(
  Ref ref,
  String workspaceId,
  String fromMonth,
  String toMonth,
  String resourceKind,
  String resourceId,
) {
  watchReaderRights(ref);
  return ref
      .watch(costAllocationRepositoryProvider)
      .lines(
        workspaceId,
        fromMonth: fromMonth,
        toMonth: toMonth,
        resourceKind: resourceKind,
        resourceId: resourceId,
      );
}

/// Every revision of the workspace's rules; the editor invalidates it
/// after a save.
@Riverpod(retry: kpiRetry)
Future<List<AllocationRule>> allocationRules(Ref ref, String workspaceId) =>
    ref.watch(costAllocationRepositoryProvider).rules(workspaceId);

/// What spreads the rent of one lease; a saved rule and a linked bill make it stale.
@Riverpod(retry: kpiRetry)
Future<LeaseRentSpread> leaseRentSpread(Ref ref, String workspaceId, String leaseId) {
  watchReaderRights(ref);
  return ref.watch(costAllocationRepositoryProvider).rentSpread(workspaceId, leaseId);
}
