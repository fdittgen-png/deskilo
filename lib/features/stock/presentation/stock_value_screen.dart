// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4173 -- the operational value of the stock on hand, at `/stock/value`: the known-cost total, and
// the goods whose cost is unknown, listed by quantity and left OUT of the total (a mixed selection is
// never shown as a complete total). It says what it is: a qualified calculation from the recorded
// movements at their recorded lot costs, as of a cutoff and the time it was calculated, never a
// posted stock-book balance and never a cost of goods. Seeing what goods cost needs the right to
// manage purchases or to read the finances; a failed read can be asked again.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/kit/dashboard_grid.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_page.dart';
import '../domain/stock_trace.dart';
import '../providers/stock_providers.dart';
import 'stock_day.dart';
import 'stock_place_text.dart';
import 'stock_read_failed.dart';

class StockValueScreen extends ConsumerWidget {
  const StockValueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final seesCost = held.contains(WorkspacePermission.viewFinances) || held.contains(WorkspacePermission.managePurchases);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final Widget body;
    if (workspaceId == null) {
      body = const LoadingView();
    } else if (!seesCost) {
      body = Center(key: const ValueKey('stock-value-needs-right'), child: Text(l10n.stockValueNeedsRight));
    } else {
      final provider = stockValuationProvider(workspaceId);
      body = StockRead<StockValuation>(
        keyName: 'stock-value',
        fills: true,
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        data: (value) => _Value(valuation: value, workspaceId: workspaceId),
      );
    }
    // #4795 slice 4 -- a dashboard: the known-cost figure as a tile, what it says of itself beside it, and the goods
    // valued and unpriced in one table below
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.stockValueTitle,
        actions: [HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStockValue)],
      ),
      body: Padding(padding: AppSpacing.gutterAll, child: body),
    );
  }
}

/// One row of the stock value table: a valued lot, or goods whose cost is unknown (left out of the total).
typedef _StockValueRow = ({String key, String itemId, ExactQuantity quantity, int? valueMinor, bool noLot});

class _Value extends ConsumerWidget {
  const _Value({required this.valuation, required this.workspaceId});

  final StockValuation valuation;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final v = valuation;
    final fmt = appFormatOf(context);
    final money = fmt.moneyIn(v.currency);
    final items = {for (final i in ref.watch(stockItemsProvider(workspaceId)).value ?? const <StockItem>[]) i.id: i}; // empty-ok: a name falls back to its id
    String name(String id) => items[id]?.name ?? id;
    String unit(String id) => items[id]?.unit ?? '';
    final dates = fmt.dates(DateShape.date);
    String stamp(DateTime at) => dates.format(stockDayOf(ref, at));
    String quantity(_StockValueRow g) => stockQuantityShown(context, g.quantity, unit(g.itemId));
    String worth(_StockValueRow g) => switch (g.valueMinor) {
      final minor? => money.formatMinor(minor),
      null => g.noLot ? l10n.stockValueUncostedNoLot : l10n.stockValueUncostedNoCost,
    };
    final goods = <_StockValueRow>[
      for (final u in v.uncosted)
        (key: 'stock-value-uncosted-${u.itemId}-${u.variantId ?? ''}', itemId: u.itemId, quantity: u.quantity, valueMinor: null, noLot: u.noLot),
      for (final line in v.lines)
        (key: 'stock-value-line-${line.lotId ?? line.itemId}', itemId: line.itemId, quantity: line.quantity, valueMinor: line.valueMinor, noLot: false),
    ];
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashboardGrid(
          minTileWidth: kpiTileMinWidth,
          children: [
            KpiTile(
              label: l10n.stockValueTitle,
              figure: l10n.stockValueKnownTotal(money.formatMinor(v.knownTotalMinor)),
              figureKey: const ValueKey('stock-value-total'),
              note: stamp(v.cutoff),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v.complete ? l10n.stockValueComplete : l10n.stockValueIncomplete,
                  key: ValueKey(v.complete ? 'stock-value-complete' : 'stock-value-incomplete'),
                  style: v.complete ? null : TextStyle(color: Theme.of(context).colorScheme.error).emphasised,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(l10n.stockValueCutoff(stamp(v.cutoff), stamp(v.calculatedAt), v.movementsCounted), key: const ValueKey('stock-value-cutoff')),
                Text(l10n.stockValueMovesLater, style: small),
                const SizedBox(height: AppSpacing.xs),
                Text(l10n.stockValueBasis, key: const ValueKey('stock-value-basis'), style: small),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: RecordsTable<_StockValueRow>(
            tableId: 'stock-value',
            rows: goods,
            keyOf: (g) => g.key,
            searchText: (g) => name(g.itemId),
            onOpen: (_) {},
            empty: const SizedBox.shrink(),
            chips: [
              RecordChip(id: 'unpriced', label: l10n.stockValueUncostedTitle, keeps: (g) => g.valueMinor == null),
              RecordChip(id: 'priced', label: l10n.stockValueLinesTitle, keeps: (g) => g.valueMinor != null),
            ],
            amountOf: (g) => switch (g.valueMinor) {
              final minor? => (currency: v.currency, minor: minor),
              null => null,
            },
            amountColumn: 'value',
            formatAmount: (currency, minor) => fmt.moneyIn(currency).formatMinor(minor),
            columns: [
              RecordColumn(id: 'item', label: l10n.acctMapKindItem, rank: 0, flex: 3, cell: (context, g) => Text(name(g.itemId), key: ValueKey(g.key)), sortKey: (g) => name(g.itemId)),
              RecordColumn(id: 'quantity', label: l10n.standaloneInvoiceLineQuantity, kind: RecordColumnKind.number, rank: 1, cell: (context, g) => Text(quantity(g))),
              RecordColumn(id: 'value', label: l10n.biPrintColValue, kind: RecordColumnKind.number, rank: 0, flex: 2, cell: (context, g) => Text(worth(g))),
            ],
            cardBuilder: (context, g) => ListTile(
              key: ValueKey(g.key),
              title: Text(name(g.itemId)),
              subtitle: Text('${quantity(g)} · ${worth(g)}'),
            ),
          ),
        ),
        if (v.linesTruncated || v.uncostedTruncated)
          Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: Text(l10n.stockTraceMore)),
      ],
    );
  }
}
