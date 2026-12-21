// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The stock's work on What needs you: goods at or below their reorder point,
// counts recorded and waiting for approval, cycle counts due, and transfers
// on their way. Each source reads the provider its own Stock page reads and
// counts what that page shows as waiting. Built here, where the features are
// composed, so neither the stock nor the workspace imports the other for it
// (attention_wiring.dart registers them).
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../core/navigation/routes.dart';
import '../../core/time/clock.dart';
import '../../features/stock/domain/stock_cycle_counts.dart';
import '../../features/stock/domain/stock_reversals.dart';
import '../../features/stock/providers/stock_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The stock's sources, in the order lib/app registers them.
final stockAttentionSources = [
  _lowStockAttention,
  _recordedCountsAttention,
  _dueCountTasksAttention,
  _openTransfersAttention,
];

/// The open business's id when every one of [features] is on, else null:
/// a Stock page sits behind the stock itself as well as its own function,
/// and a source asks only for the one it is named by.
Future<String?> _stockWorkspace(
  Ref ref,
  List<WorkspaceFeature> features,
) async {
  final on = ref.watch(enabledFeaturesSyncProvider);
  if (!features.every(on.contains)) return null;
  return (await ref.watch(currentWorkspaceProvider.future))?.id;
}

/// One line of work that waits, counting [count] things, or none when
/// nothing waits.
List<Attention> _work(
  int count, {
  required String subject,
  required AttentionAction action,
  required String route,
  DateTime? since,
  DateTime? dueOn,
}) => [
  if (count > 0)
    Attention(
      kind: AttentionKind.work,
      subject: subject,
      action: action,
      count: count,
      route: route,
      waitingSince: since,
      dueOn: dueOn,
    ),
];

/// The goods at or below their reorder point, as the reorder page lists
/// them, for whoever may order them. Each point says since when it is low;
/// the oldest is the line's age.
final _lowStockAttention = AttentionSource(
  id: 'stockLow',
  feature: WorkspaceFeature.stockReorder,
  permissions: const {WorkspacePermission.managePurchases},
  reads: [stockLowProvider],
  lines: (ref) async {
    final id = await _stockWorkspace(ref, const [
      WorkspaceFeature.stockManagement,
    ]);
    if (id == null) return const [];
    final low = await ref.watch(stockLowProvider(id).future);
    return _work(
      low.length,
      subject: 'stockLow',
      action: AttentionAction.reorderStock,
      route: '/stock/reorder',
      since: oldestOf([for (final r in low) r.since]),
    );
  },
);

/// The counts recorded and waiting for someone who may apply or reject
/// them, as the counts page shows them with their buttons. A count names
/// no day it was recorded, so the line prints no age.
final _recordedCountsAttention = AttentionSource(
  id: 'stockCounts',
  feature: WorkspaceFeature.stockCounts,
  permissions: const {WorkspacePermission.approveStockAdjustments},
  reads: [stockCountsProvider],
  lines: (ref) async {
    final id = await _stockWorkspace(ref, const [
      WorkspaceFeature.stockManagement,
    ]);
    if (id == null) return const [];
    final counts = await ref.watch(stockCountsProvider(id).future);
    return _work(
      counts.where((c) => c.state == StockCountState.recorded).length,
      subject: 'stockCounts',
      action: AttentionAction.approveStockCounts,
      route: '/stock/counts',
    );
  },
);

/// The cycle counts still open whose due day has come, in the business's
/// calendar, for whoever counts the stock. The earliest due day is the
/// line's: a task past it ranks first. One task opens itself, several open
/// the list of tasks, as a tap on a row of that list does.
final _dueCountTasksAttention = AttentionSource(
  id: 'stockCountTasks',
  feature: WorkspaceFeature.stockCycleCounts,
  permissions: const {WorkspacePermission.countStock},
  reads: [stockCountTasksProvider],
  lines: (ref) async {
    // Today is watched before the first await, as every watch should be.
    final today = _businessToday(ref);
    final id = await _stockWorkspace(ref, const [
      WorkspaceFeature.stockManagement,
      WorkspaceFeature.stockCounts,
    ]);
    if (id == null) return const [];
    final due = [
      for (final t in await ref.watch(stockCountTasksProvider(id).future))
        if (t.state == CountTaskState.open)
          if (DateTime.tryParse(t.dueOn) case final day?
              when !day.isAfter(today))
            (task: t, day: day),
    ];
    return _work(
      due.length,
      subject: 'stockCountTasks',
      action: AttentionAction.makeStockCounts,
      route: due.length == 1
          ? Routes.stockCycleCount(due.single.task.taskId)
          : '/stock/cycle-counts',
      dueOn: oldestOf([for (final d in due) d.day]),
    );
  },
);

/// Today in the business's calendar, as the cycle counts page dates its
/// tasks; watched, so the line moves to the next day at the business's
/// midnight with no data change.
DateTime _businessToday(Ref ref) {
  final day = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
  return DateTime(day.year, day.month, day.day);
}

/// The transfers loaded and not fully received, as the transfers page lists
/// them, for whoever may receive them; the oldest load is the line's age.
final _openTransfersAttention = AttentionSource(
  id: 'stockTransfers',
  feature: WorkspaceFeature.stockManagement,
  permissions: const {WorkspacePermission.manageStock},
  reads: [openTransfersProvider],
  lines: (ref) async {
    final id = await _stockWorkspace(ref, const []);
    if (id == null) return const [];
    final open = [
      for (final t in await ref.watch(openTransfersProvider(id).future))
        if (t.open) t,
    ];
    return _work(
      open.length,
      subject: 'stockTransfers',
      action: AttentionAction.receiveTransfers,
      route: '/stock/transfers',
      since: oldestOf([for (final t in open) t.loadedAt]),
    );
  },
);
