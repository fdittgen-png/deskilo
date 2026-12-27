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
import '../../features/workspace/domain/waiting_figures.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/figured_attention_source.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The stock's sources, in the order lib/app registers them.
final stockAttentionSources = [
  _lowStockAttention,
  _recordedCountsAttention,
  _dueCountTasksAttention,
  _openTransfersAttention,
];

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
final _lowStockAttention = figuredAttentionSource(
  id: 'stockLow',
  feature: WorkspaceFeature.stockReorder,
  alsoNeeds: const {WorkspaceFeature.stockManagement},
  permissions: const {WorkspacePermission.managePurchases},
  reads: [stockLowProvider],
  single: (ref, workspaceId) async {
    final low = await ref.watch(stockLowProvider(workspaceId).future);
    return WaitingFigure(count: low.length, since: oldestOf([for (final r in low) r.since]));
  },
  lines: (_) => (figure) => _work(
    figure.count,
    subject: 'stockLow',
    action: AttentionAction.reorderStock,
    route: '/stock/reorder',
    since: figure.since,
  ),
);

/// The counts recorded and waiting for someone who may apply or reject
/// them, as the counts page shows them with their buttons. A count names
/// no day it was recorded, so the line prints no age.
final _recordedCountsAttention = figuredAttentionSource(
  id: 'stockCounts',
  feature: WorkspaceFeature.stockCounts,
  alsoNeeds: const {WorkspaceFeature.stockManagement},
  permissions: const {WorkspacePermission.approveStockAdjustments},
  reads: [stockCountsProvider],
  single: (ref, workspaceId) async {
    final counts = await ref.watch(stockCountsProvider(workspaceId).future);
    return WaitingFigure(count: counts.where((c) => c.state == StockCountState.recorded).length);
  },
  lines: (_) => (figure) => _work(
    figure.count,
    subject: 'stockCounts',
    action: AttentionAction.approveStockCounts,
    route: '/stock/counts',
  ),
);

/// The cycle counts still open whose due day has come, in the business's
/// calendar, for whoever counts the stock. The earliest due day is the
/// line's: a task past it ranks first. One task opens itself, several open
/// the list of tasks, as a tap on a row of that list does.
final _dueCountTasksAttention = figuredAttentionSource(
  id: 'stockCountTasks',
  feature: WorkspaceFeature.stockCycleCounts,
  alsoNeeds: const {WorkspaceFeature.stockManagement, WorkspaceFeature.stockCounts},
  permissions: const {WorkspacePermission.countStock},
  reads: [stockCountTasksProvider],
  single: (ref, workspaceId) async {
    final open = [
      for (final t in await ref.watch(stockCountTasksProvider(workspaceId).future))
        if (t.state == CountTaskState.open)
          if (DateTime.tryParse(t.dueOn) case final day?) (due: day, count: 1, task: t.taskId),
    ];
    return WaitingFigure(count: open.length, days: open);
  },
  lines: (ref) {
    final today = _businessToday(ref);
    return (figure) {
      final due = [
        for (final d in figure.days)
          if (!d.due.isAfter(today)) d,
      ];
      final task = due.length == 1 ? due.single.task : null;
      return _work(
        due.fold(0, (n, d) => n + d.count),
        subject: 'stockCountTasks',
        action: AttentionAction.makeStockCounts,
        route: task == null ? '/stock/cycle-counts' : Routes.stockCycleCount(task),
        dueOn: oldestOf([for (final d in due) d.due]),
      );
    };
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
final _openTransfersAttention = figuredAttentionSource(
  id: 'stockTransfers',
  feature: WorkspaceFeature.stockManagement,
  permissions: const {WorkspacePermission.manageStock},
  reads: [openTransfersProvider],
  single: (ref, workspaceId) async {
    final open = [
      for (final t in await ref.watch(openTransfersProvider(workspaceId).future))
        if (t.open) t,
    ];
    return WaitingFigure(count: open.length, since: oldestOf([for (final t in open) t.loadedAt]));
  },
  lines: (_) => (figure) => _work(
    figure.count,
    subject: 'stockTransfers',
    action: AttentionAction.receiveTransfers,
    route: '/stock/transfers',
    since: figure.since,
  ),
);
