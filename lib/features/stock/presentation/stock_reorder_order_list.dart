// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What to order, on the Reorder page: a group per supplier that becomes a DRAFT purchase order with the supplier's
// prices, what is low but already on its way, and what has no supplier chosen. Nothing is ordered or sent from here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_reorder.dart';
import '../providers/stock_providers.dart';
import 'stock_config_text.dart';
import 'stock_place_text.dart';
import 'stock_read_failed.dart';
import 'stock_reorder_figures.dart';

/// The list of what to order in [workspaceId]: the groups to order, what is on its way, what has no supplier.
class StockReorderOrderList extends ConsumerWidget {
  const StockReorderOrderList({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayBuy = ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases);
    return StockRead(
      keyName: 'stock-reorder-order',
      value: ref.watch(stockReplenishmentProvider(workspaceId)).settledRead,
      onRetry: () => ref.invalidate(stockReplenishmentProvider(workspaceId)),
      isEmpty: (list) => list.isEmpty,
      empty: l10n.stockReorderToOrderEmpty,
      emptyIcon: Icons.shopping_cart_outlined,
      data: (list) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final g in list.groups)
            // each supplier's card holds the request of its own draft, wherever it stands after the next reading
            _GroupCard(
              key: ValueKey('stock-reorder-of-${g.supplierId}'),
              workspaceId: workspaceId,
              group: g,
              mayBuy: mayBuy,
            ),
          for (final w in list.onItsWay)
            ListTile(
              key: ValueKey('stock-on-its-way-${w.pointId}'),
              contentPadding: EdgeInsets.zero,
              title: Text(w.itemName),
              subtitle: Text(
                [w.siteCode, ...stockFiguresLines(context, onHand: w.onHand, unit: w.unit, outlook: w.outlook)].join('\n'),
              ),
              trailing: Text(l10n.stockReorderOnItsWay, style: Theme.of(context).textTheme.labelLarge),
            ),
          if (list.noSupplier.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.stockReorderNoSupplierTitle,
              key: const ValueKey('stock-reorder-no-supplier'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(l10n.stockReorderNoSupplierHelp, style: Theme.of(context).textTheme.bodySmall),
            for (final g in list.noSupplier)
              ListTile(
                key: ValueKey('stock-gap-${g.itemId}-${g.siteCode}'),
                contentPadding: EdgeInsets.zero,
                title: Text(g.itemName),
                subtitle: Text(
                  l10n.stockReorderGapRow(g.siteCode, stockQuantityShown(context, g.quantity, g.unit)),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// One supplier's lines, and the button that makes a draft order of them for whoever may buy.
class _GroupCard extends ConsumerStatefulWidget {
  const _GroupCard({super.key, required this.workspaceId, required this.group, required this.mayBuy});

  final String workspaceId;
  final ReplenishmentGroup group;
  final bool mayBuy;

  @override
  ConsumerState<_GroupCard> createState() => _GroupCardState();
}

class _GroupCardState extends ConsumerState<_GroupCard> {
  /// One per draft: a retry after a lost answer is the same request and answers once; it is renewed
  /// when a draft was made, so asking again later makes another deliberately.
  var _requestId = newRequestId();
  bool _busy = false;

  /// The draft just made while some of its lines still need a price; null when there is none.
  ReplenishmentDraft? _unpriced;

  Future<void> _draft(AppLocalizations l10n) async {
    setState(() => _busy = true);
    final problem = await guardSave(
      domain: 'stock',
      message: 'a replenishment draft was not made',
      requestId: _requestId,
      action: () async {
        final draft = await ref.read(stockReorderProvider).createDraft(
          widget.workspaceId,
          supplierId: widget.group.supplierId,
          lines: widget.group.lines,
          requestId: _requestId,
        );
        _requestId = newRequestId();
        if (!mounted) return;
        _unpriced = draft.withoutPrice > 0 ? draft : null;
        AppSnack.success(context, l10n.stockReorderDraftCreated(draft.number ?? ''));
        // the low list too: it shows what stands in drafts
        ref
          ..invalidate(stockReplenishmentProvider(widget.workspaceId))
          ..invalidate(stockLowProvider(widget.workspaceId));
      },
      problem: (e) => stockProblemText(l10n, e),
    );
    if (!mounted) return;
    if (problem != null) AppSnack.error(context, problem);
    setState(() => _busy = false);
  }

  /// [line] in the unit it is bought in and, where the stock is counted in another one, what the stock lacks in that
  /// unit: 5 bags and 25 kg are never left to be compared by eye. [stockUnits] are the inventory units by reorder point; a
  /// need whose unit is not known yet is left out rather than shown as a bare number.
  String _lineText(AppLocalizations l10n, ReplenishmentLine line, Map<String, String> stockUnits) {
    final bought = stockQuantityShown(context, line.quantity, line.unit);
    final stockUnit = stockUnits[line.pointId];
    final needed = line.needed;
    if (needed == null || stockUnit == null || stockUnit == line.unit) {
      return l10n.stockReorderGroupLine(line.itemName, bought, line.siteCode);
    }
    return l10n.stockReorderGroupLineNeeded(line.itemName, bought, line.siteCode, stockQuantityShown(context, needed, stockUnit));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final g = widget.group;
    final low = ref.watch(stockLowProvider(widget.workspaceId)).settled ?? const <StockLowRow>[]; // empty-ok: a need whose unit is not read is left out
    final stockUnits = {for (final row in low) row.pointId: row.unit};
    // a tinted block inside the block of what to order, not a second frame within the first
    return Card.filled(
      key: ValueKey('stock-order-group-${g.supplierId}'),
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(g.supplierName, style: Theme.of(context).textTheme.titleSmall),
            const FormGap.small(),
            for (final line in g.lines)
              Text(
                _lineText(l10n, line, stockUnits),
                key: ValueKey('stock-order-line-${line.pointId}'),
              ),
            const FormGap.small(),
            Text(l10n.stockReorderDraftHelp, style: Theme.of(context).textTheme.bodySmall),
            if (_unpriced case final draft?) ...[
              const FormGap.small(),
              Text(l10n.stockReorderWithoutPrice(draft.withoutPrice), key: ValueKey('stock-order-unpriced-${g.supplierId}')),
              if (draft.orderId case final order?)
                TextButton(
                  key: ValueKey('stock-order-open-draft-${g.supplierId}'),
                  onPressed: () => openRecordFrom(context, '/money/purchase-orders/order/$order'),
                  child: Text(l10n.stockReorderOpenDraft),
                ),
            ],
            if (widget.mayBuy)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: ValueKey('stock-order-draft-${g.supplierId}'),
                  onPressed: _busy ? null : () => _draft(l10n),
                  child: Text(l10n.stockReorderCreateDraft),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
