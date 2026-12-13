// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4294 (G8, client) -- Reorder: what is at or below its reorder point, per site, and what to
// order from whom. "Low" is the server's reading of the ledger; the list of what to order groups it
// by the supplier whose article is preferred, in that article's purchase unit. A group becomes a
// DRAFT purchase order: nothing is ordered, priced or sent. A list that could not be read says so:
// it is never shown as "nothing is low".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_config.dart' show StockPlaceConfig, stockAddress;
import '../domain/stock_reorder.dart';
import '../providers/stock_providers.dart';
import 'stock_config_text.dart';
import 'stock_read_failed.dart';
import 'stock_reorder_point_sheet.dart';
import 'stock_sheet_opener.dart';

abstract final class _ReorderMetrics {
  // content-fit: two columns of rows a person reads as lines (a name, then a sentence); wider, the rows
  // would be spread across a large screen with nothing between their ends
  static const double maxWidth = 1280;

  /// What asks for something takes the larger share beside the reorder points.
  static const int asksFlex = 3;
  static const int pointsFlex = 2;
}

class StockReorderScreen extends ConsumerWidget {
  const StockReorderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.stockReorderTitle,
        actions: [
          HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStockReorder),
          if (workspaceId != null)
            StockReload(
              key: const ValueKey('stock-reorder-reload'),
              reads: [stockLowProvider(workspaceId), stockReplenishmentProvider(workspaceId)],
            ),
        ],
      ),
      body: workspaceId == null ? const LoadingView() : LayoutBuilder(
        builder: (context, box) {
          // At the desk, what asks for something (low now, what to order) stands on the left and the
          // reorder points that decide it on the right; on a phone and a narrow window they follow each
          // other. One tree for both, so a draft being made is not lost when the window is resized.
          final beside = WindowClass.ofWidth(box.maxWidth).index >= WindowClass.expanded.index;
          return SingleChildScrollView(
            key: const ValueKey('stock-reorder-scroll'),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _ReorderMetrics.maxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l10n.stockReorderIntro, style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: AppSpacing.md),
                    Flex(
                      direction: beside ? Axis.horizontal : Axis.vertical,
                      crossAxisAlignment: beside ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          flex: beside ? _ReorderMetrics.asksFlex : 0,
                          fit: beside ? FlexFit.tight : FlexFit.loose,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Panel(
                                keyName: 'stock-reorder-panel-low',
                                title: l10n.stockReorderLowTitle,
                                child: _LowList(workspaceId: workspaceId),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              _Panel(
                                keyName: 'stock-reorder-panel-order',
                                title: l10n.stockReorderToOrderTitle,
                                child: _ToOrder(workspaceId: workspaceId),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md, height: AppSpacing.md),
                        Flexible(
                          flex: beside ? _ReorderMetrics.pointsFlex : 0,
                          fit: beside ? FlexFit.tight : FlexFit.loose,
                          child: _PointsPanel(workspaceId: workspaceId),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One block of the page: its name, the action that belongs to it at the end of that line, and what it
/// holds, in a card.
class _Panel extends StatelessWidget {
  const _Panel({required this.keyName, required this.title, required this.child, this.action});

  final String keyName;
  final String title;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) => KitCard(
    key: ValueKey(keyName),
    // a row of the card answers a pointer with its own ink, drawn on the card
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // the action goes under the name where one line does not hold both (a long word, large text)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              // as tall as a button, so the names of two blocks side by side stand on one line whether
              // or not a block has an action
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  child: Text(title, style: Theme.of(context).textTheme.titleMedium),
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    ),
  );
}

/// A read that failed: said as such, with its retry; never an empty list.
class _LowList extends ConsumerWidget {
  const _LowList({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return StockRead(
      keyName: 'stock-reorder-low',
      value: ref.watch(stockLowProvider(workspaceId)),
      onRetry: () => ref.invalidate(stockLowProvider(workspaceId)),
      isEmpty: (rows) => rows.isEmpty,
      empty: l10n.stockReorderLowEmpty,
      emptyIcon: Icons.check_circle_outline,
      data: (rows) => Column(
        children: [
          for (final r in rows)
            ListTile(
              key: ValueKey('stock-low-${r.pointId}'),
              contentPadding: EdgeInsets.zero,
              title: Text(r.itemName),
              subtitle: Text(
                l10n.stockReorderLowRow(
                  r.siteCode,
                  l10n.stockQuantityWithUnit(appFormatOf(context).quantity(r.onHand), r.unit),
                  l10n.stockQuantityWithUnit(appFormatOf(context).quantity(r.reorderPoint), r.unit),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ToOrder extends ConsumerWidget {
  const _ToOrder({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayBuy = ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases);
    return StockRead(
      keyName: 'stock-reorder-order',
      value: ref.watch(stockReplenishmentProvider(workspaceId)),
      onRetry: () => ref.invalidate(stockReplenishmentProvider(workspaceId)),
      isEmpty: (list) => list.isEmpty,
      empty: l10n.stockReorderToOrderEmpty,
      emptyIcon: Icons.shopping_cart_outlined,
      data: (list) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final g in list.groups)
            _GroupCard(workspaceId: workspaceId, group: g, mayBuy: mayBuy),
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
                  l10n.stockReorderGapRow(g.siteCode, l10n.stockQuantityWithUnit(appFormatOf(context).quantity(g.quantity), g.unit)),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// The reorder points with the button that adds one, beside their name: found without reading to the end
/// of the list.
class _PointsPanel extends ConsumerWidget {
  const _PointsPanel({required this.workspaceId});

  final String workspaceId;

  /// The editor of [point] (null: a new one), for whoever may manage the stock.
  Future<void> _edit(BuildContext context, WidgetRef ref, StockReorderPoint? point) => StockSheetOpener(ref).open(
    context,
    workspaceId,
    what: 'reorder point',
    sheet: (choices) => showStockReorderPointSheet(
      context,
      ref.read(stockReorderProvider),
      ref.read(stockConfigCommandsProvider),
      workspaceId: workspaceId,
      choices: choices,
      point: point,
    ),
    reads: [stockReorderPointsProvider(workspaceId), stockLowProvider(workspaceId), stockReplenishmentProvider(workspaceId)],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayManage = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);
    return _Panel(
      keyName: 'stock-reorder-panel-points',
      title: l10n.stockReorderPointsTitle,
      action: mayManage
          ? TextButton.icon(
              key: const ValueKey('stock-point-add'),
              icon: const Icon(Icons.add),
              label: Text(l10n.stockReorderPointAdd),
              onPressed: () => _edit(context, ref, null),
            )
          : null,
      child: _PointsList(
        workspaceId: workspaceId,
        onEdit: mayManage ? (point) => _edit(context, ref, point) : null,
      ),
    );
  }
}

/// The reorder points: each opens its sheet for whoever may manage the stock. A list that could not be
/// read says so, never "no point is set".
class _PointsList extends ConsumerWidget {
  const _PointsList({required this.workspaceId, required this.onEdit});

  final String workspaceId;

  /// Opens a point's editor; null for a person who may only look.
  final void Function(StockReorderPoint point)? onEdit;

  String _rule(BuildContext context, AppLocalizations l10n, StockReorderPoint p, String unit) {
    if (p.targetQuantity != null) return l10n.stockReorderRuleTarget(l10n.stockQuantityWithUnit(appFormatOf(context).quantity(p.targetQuantity!), unit));
    if (p.reorderQuantity != null) return l10n.stockReorderRuleQuantity(l10n.stockQuantityWithUnit(appFormatOf(context).quantity(p.reorderQuantity!), unit));
    return l10n.stockReorderRuleNone;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = ref.watch(stockItemsProvider(workspaceId)).value ?? const []; // empty-ok: a name falls back to its id
    final places = ref.watch(stockPlaceConfigsProvider(workspaceId)).value ?? const <StockPlaceConfig>[]; // empty-ok: a site falls back to its id
    final separator = ref.watch(stockAddressSeparatorProvider);
    return StockRead(
      keyName: 'stock-reorder-points',
      value: ref.watch(stockReorderPointsProvider(workspaceId)),
      onRetry: () => ref.invalidate(stockReorderPointsProvider(workspaceId)),
      data: (points) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (points.isEmpty)
            Text(l10n.stockReorderPointsEmpty, key: const ValueKey('stock-reorder-points-empty'))
          else
            for (final p in points)
              () {
                final item = items.where((i) => i.id == p.itemId).firstOrNull;
                final site = places.where((s) => s.id == p.siteId).firstOrNull;
                final unit = item?.unit ?? '';
                return ListTile(
                  key: ValueKey('stock-point-${p.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(item?.name ?? p.itemId),
                  subtitle: Text(
                    [
                      l10n.stockReorderPointRow(
                        site == null ? p.siteId : stockAddress(site, separator),
                        l10n.stockQuantityWithUnit(appFormatOf(context).quantity(p.reorderPoint), unit),
                        _rule(context, l10n, p, unit),
                      ),
                      if (!p.active) l10n.stockReorderPointInactive,
                    ].join(' · '),
                  ),
                  // the arrow only where the row opens its editor
                  trailing: onEdit == null ? null : const Icon(Icons.chevron_right),
                  onTap: onEdit == null ? null : () => onEdit!(p),
                );
              }(),
        ],
      ),
    );
  }
}

class _GroupCard extends ConsumerStatefulWidget {
  const _GroupCard({required this.workspaceId, required this.group, required this.mayBuy});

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

  Future<void> _draft(AppLocalizations l10n) async {
    setState(() => _busy = true);
    final problem = await guardSave(
      domain: 'stock',
      message: 'a replenishment draft was not made',
      action: () async {
        final draft = await ref.read(stockReorderProvider).createDraft(
          widget.workspaceId,
          supplierId: widget.group.supplierId,
          lines: widget.group.lines,
          requestId: _requestId,
        );
        _requestId = newRequestId();
        if (!mounted) return;
        AppSnack.success(context, l10n.stockReorderDraftCreated(draft.number ?? ''));
        ref.invalidate(stockReplenishmentProvider(widget.workspaceId));
      },
      problem: (e) => stockProblemText(l10n, e),
    );
    if (!mounted) return;
    if (problem != null) AppSnack.error(context, problem);
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final g = widget.group;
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
                l10n.stockReorderGroupLine(
                  line.itemName,
                  l10n.stockQuantityWithUnit(appFormatOf(context).quantity(line.quantity), line.unit),
                  line.siteCode,
                ),
                key: ValueKey('stock-order-line-${line.pointId}'),
              ),
            const FormGap.small(),
            Text(l10n.stockReorderDraftHelp, style: Theme.of(context).textTheme.bodySmall),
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
