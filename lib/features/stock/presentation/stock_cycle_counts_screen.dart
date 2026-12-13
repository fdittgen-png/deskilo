// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4295 -- Cycle counts (`/stock/cycle-counts`): scheduled spot checks of chosen places, items or
// high-value goods while the shop stays open. Whoever counts (the right `countStock`, or managing
// the stock) sees what is TO COUNT and opens a task to count it blind; whoever manages the stock also
// keeps the PLANS and reads the HISTORY (when each item at each place was last counted, how exact the
// counts were). Nothing here moves a balance: a difference goes through the counts of #4172 and their
// approval. A failed read says so and can be asked again, never shown as empty.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_tab_bar.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_config.dart';
import '../domain/stock_cycle_counts.dart';
import '../domain/stock_page.dart';
import '../providers/stock_providers.dart';
import 'stock_cycle_plan_sheet.dart';
import 'stock_day.dart';
import 'stock_read_failed.dart';
import 'stock_sheet_opener.dart';

class StockCycleCountsScreen extends ConsumerWidget {
  const StockCycleCountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final manages = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final tabs = [
      (l10n.stockCycleTabTasks, 'tasks', _Tasks.new),
      if (manages) ...[
        (l10n.stockCycleTabPlans, 'plans', _Plans.new),
        (l10n.stockCycleTabHistory, 'history', _History.new),
      ],
    ];
    // #4795 slice 4 -- a Records page in tabs: each tab a table at the desk and cards on a phone, "Add a plan"
    // worded in the bar for whoever keeps the plans
    return DefaultTabController(
      length: tabs.length,
      child: MasterListPage(
        title: l10n.stockCycleTitle,
        create: manages
            ? ListNew(
                key: const ValueKey('stock-cycle-add-plan'),
                label: l10n.stockCycleAddPlan,
                onPressed: workspaceId == null ? null : () => _PlanEditor(ref).edit(context, workspaceId, null),
              )
            : null,
        actions: [HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStockCycleCounts)],
        // a counter who only counts has one page: no tabs to choose between
        bottom: tabs.length < 2
            ? null
            : AppTabBar.bottom(context, tabs: [for (final t in tabs) AppTab(t.$1, key: ValueKey('stock-cycle-tab-${t.$2}'))]),
        table: workspaceId == null
            ? const LoadingView()
            : TabBarView(children: [for (final t in tabs) t.$3(workspaceId: workspaceId)]),
      ),
    );
  }
}

String _day(BuildContext context, String iso) {
  final at = DateTime.tryParse(iso);
  return at == null ? iso : appFormatOf(context).dates(DateShape.date).format(at);
}

/// The plan sheet of the cycle counts: [edit] adds a plan or changes one, and the plans are read again once saved.
class _PlanEditor {
  const _PlanEditor(this._ref);

  final WidgetRef _ref;

  /// Adds a plan ([plan] null) or changes [plan].
  Future<void> edit(BuildContext context, String workspaceId, CountPlan? plan) => StockSheetOpener(_ref).open(
    context,
    workspaceId,
    what: 'plan',
    sheet: (choices) => showCountPlanSheet(
      context,
      _ref.read(stockCycleCountsProvider),
      workspaceId: workspaceId,
      choices: (
        items: choices.items,
        places: choices.places,
        separator: choices.separator,
        currency: _ref.read(currentWorkspaceProvider).value?.currencyCode ?? '',
      ),
      today: isoDay(stockDayOf(_ref, _ref.read(clockProvider).now())),
      plan: plan,
    ),
    reads: [stockCountPlansProvider(workspaceId)],
  );
}

class _Tasks extends ConsumerWidget {
  const _Tasks({required this.workspaceId});

  final String workspaceId;

  String _progress(AppLocalizations l10n, CountTaskSummary task) => switch (task.state) {
    CountTaskState.open => l10n.stockCycleTaskProgress('${task.pending}', '${task.lines}'),
    CountTaskState.complete => l10n.stockCycleTaskComplete,
    CountTaskState.cancelled => l10n.stockCycleTaskCancelled,
    CountTaskState.unknown => l10n.stockStateUnknown,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = stockCountTasksProvider(workspaceId);
    String row(CountTaskSummary t) => l10n.stockCycleTaskRow(t.planName, _day(context, t.dueOn));
    return StockRead<List<CountTaskSummary>>(
      keyName: 'stock-cycle-tasks',
      fills: true,
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      data: (tasks) => RecordsTable<CountTaskSummary>(
        tableId: 'stock-cycle-tasks',
        rows: tasks,
        keyOf: (t) => t.taskId,
        searchText: row,
        // only an open task is counted
        onOpen: (t) {
          if (t.state == CountTaskState.open) unawaited(context.push(Routes.stockCycleCount(t.taskId)));
        },
        empty: EmptyState(key: const ValueKey('stock-cycle-no-tasks'), icon: Icons.fact_check_outlined, title: l10n.stockCycleNoTasks),
        columns: [
          RecordColumn(id: 'task', label: l10n.stockCycleTaskTitle, flex: 3, cell: (context, t) => Text(row(t), key: ValueKey('stock-cycle-task-${t.taskId}')), sortKey: (t) => t.dueOn),
          RecordColumn(id: 'progress', label: l10n.stockColState, flex: 2, cell: (context, t) => Text(_progress(l10n, t))),
        ],
        cardBuilder: (context, t) => ListTile(
          key: ValueKey('stock-cycle-task-${t.taskId}'),
          title: Text(row(t)),
          subtitle: Text(_progress(l10n, t)),
          trailing: t.state == CountTaskState.open ? const Icon(Icons.chevron_right) : null,
        ),
      ),
    );
  }
}

class _Plans extends ConsumerWidget {
  const _Plans({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = stockCountPlansProvider(workspaceId);
    return StockRead<List<CountPlan>>(
      keyName: 'stock-cycle-plans',
      fills: true,
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      data: (plans) => RecordsTable<CountPlan>(
        tableId: 'stock-cycle-plans',
        rows: plans,
        keyOf: (p) => p.id,
        searchText: (p) => p.name,
        onOpen: (p) => unawaited(_PlanEditor(ref).edit(context, workspaceId, p)),
        empty: EmptyState(key: const ValueKey('stock-cycle-no-plans'), icon: Icons.event_repeat_outlined, title: l10n.stockCycleNoPlans),
        columns: [
          RecordColumn(id: 'name', label: l10n.stockCyclePlanName, flex: 2, cell: (context, p) => Text(p.name, key: ValueKey('stock-cycle-plan-${p.id}')), sortKey: (p) => p.name),
          RecordColumn(id: 'summary', label: l10n.stockColPlan, flex: 5, cell: (context, p) => Text(_summary(context, ref, p))),
        ],
        cardBuilder: (context, p) => ListTile(
          key: ValueKey('stock-cycle-plan-${p.id}'),
          title: Text(p.name),
          subtitle: Text(_summary(context, ref, p)),
        ),
      ),
    );
  }

  /// What a plan counts, how often and when next: one line.
  String _summary(BuildContext context, WidgetRef ref, CountPlan p) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(ref.read(currentWorkspaceProvider).value?.currencyCode);
    return [
      switch (p.scope) {
        CountScope.places => l10n.stockCyclePlanPlacesCount(p.locationIds.length),
        CountScope.items => l10n.stockCyclePlanItemsCount(p.itemIds.length),
        CountScope.highValue => switch (p.highValueMinor) {
          final minor? => l10n.stockCyclePlanValue(money.formatMinor(minor)),
          null => l10n.stockCyclePlanValueSetting,
        },
        CountScope.unknown => l10n.stockStateUnknown,
      },
      if (p.intervalDays case final days?) l10n.stockCyclePlanEvery(days) else l10n.stockCyclePlanOnce,
      l10n.stockCyclePlanNext(_day(context, p.nextDueOn)),
      if (!p.active) l10n.stockCyclePlanOff,
    ].join(' · ');
  }
}

class _History extends ConsumerWidget {
  const _History({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = workspaceId;
    final provider = stockCountHistoryProvider(id);
    final items = {for (final i in ref.watch(stockItemsProvider(id)).value ?? const <StockItem>[]) i.id: i}; // empty-ok: a name falls back to its id
    final separator = ref.watch(stockAddressSeparatorProvider);
    final places = {
      for (final p in ref.watch(stockPlaceConfigsProvider(id)).value ?? const <StockPlaceConfig>[]) p.id: stockAddress(p, separator), // empty-ok: a place falls back to its id
    };
    final fmt = appFormatOf(context);
    String row(CountHistoryRow r) => l10n.stockCycleHistoryRow(items[r.itemId]?.name ?? r.itemId, places[r.locationId] ?? r.locationId);
    String last(CountHistoryRow r) => r.lastCountedAt == null ? '' : l10n.stockCycleHistoryLast(fmt.date(r.lastCountedAt!));
    String accuracy(CountHistoryRow r) => r.accuracyPercent == null ? '' : l10n.stockCycleHistoryAccuracy(r.counts, fmt.ratePercent(r.accuracyPercent!));
    return StockRead<List<CountHistoryRow>>(
      keyName: 'stock-cycle-history',
      fills: true,
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      data: (rows) => RecordsTable<CountHistoryRow>(
        tableId: 'stock-cycle-history',
        rows: rows,
        keyOf: (r) => '${r.itemId}-${r.locationId}',
        searchText: row,
        onOpen: (_) {},
        empty: EmptyState(key: const ValueKey('stock-cycle-history-empty'), icon: Icons.history, title: l10n.stockCycleHistoryEmpty),
        columns: [
          RecordColumn(
            id: 'what',
            label: l10n.acctMapKindItem,
            flex: 3,
            cell: (context, r) => Text(row(r), key: ValueKey('stock-cycle-history-${r.itemId}-${r.locationId}')),
            sortKey: row,
          ),
          RecordColumn(id: 'last', label: l10n.stockColLastCounted, flex: 2, cell: (context, r) => Text(last(r))),
          RecordColumn(id: 'accuracy', label: l10n.stockColAccuracy, flex: 2, cell: (context, r) => Text(accuracy(r))),
        ],
        cardBuilder: (context, r) => ListTile(
          key: ValueKey('stock-cycle-history-${r.itemId}-${r.locationId}'),
          title: Text(row(r)),
          subtitle: Text([last(r), accuracy(r)].where((t) => t.isNotEmpty).join(' · ')),
        ),
      ),
    );
  }
}
