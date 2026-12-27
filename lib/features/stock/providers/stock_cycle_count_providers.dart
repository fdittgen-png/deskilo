// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The readings of the cycle counts of a business: its plans, its tasks and what was counted before.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_stock_cycle_counts.dart';
import '../domain/stock_cycle_counts.dart';

/// The cycle counts of the selected business: its plans, tasks and history. The Demo and the
/// tests replace it.
final stockCycleCountsProvider = Provider<StockCycleCounts>(
  (ref) => SupabaseStockCycleCounts(ref.watch(selectedWorkspaceClientProvider)),
);

/// The count plans of a business.
final stockCountPlansProvider = FutureProvider.autoDispose.family<List<CountPlan>, String>(
  (ref, workspaceId) => ref.watch(stockCycleCountsProvider).plans(workspaceId),
  retry: (_, _) => null,
  name: 'stockCountPlansProvider',
);

/// The count tasks of a business, newest due day first.
final stockCountTasksProvider = FutureProvider.autoDispose.family<List<CountTaskSummary>, String>(
  (ref, workspaceId) => ref.watch(stockCycleCountsProvider).tasks(workspaceId),
  retry: (_, _) => null,
  name: 'stockCountTasksProvider',
);

/// One task's lines (what to count and where; never what the ledger expects).
final stockCountTaskProvider = FutureProvider.autoDispose.family<CountTask, ({String workspaceId, String taskId})>(
  (ref, key) => ref.watch(stockCycleCountsProvider).task(key.workspaceId, key.taskId),
  retry: (_, _) => null,
  name: 'stockCountTaskProvider',
);

/// When each item at each place was last counted and how exact the counts were.
final stockCountHistoryProvider = FutureProvider.autoDispose.family<List<CountHistoryRow>, String>(
  (ref, workspaceId) => ref.watch(stockCycleCountsProvider).history(workspaceId),
  retry: (_, _) => null,
  name: 'stockCountHistoryProvider',
);
