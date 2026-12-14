// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4161 (B) -- Stock: what is on hand by item, lot and place, and the
// movements behind it, with the exact quantity of each. Read through the
// bounded pages of the stock reads, a page at a time: a list that is not
// complete says so and offers the next page; a failed read says so and is
// never shown as empty. The server decides who may read; this screen asks
// the same (the entry, the route and the read agree).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_view.dart';
import '../application/stock_walk.dart';
import '../domain/stock_page.dart';
import '../providers/stock_providers.dart';
import 'stock_day.dart';
import 'stock_first_run.dart';
import 'stock_loss_text.dart';
import 'stock_place_text.dart';
import 'stock_read_failed.dart';
import 'stock_track_find_sheet.dart';

class StockScreen extends ConsumerWidget {
  /// The balances (`/stock`) or the movement log (`/stock/movements`): the
  /// route names the page, the control beside the title only moves between them.
  const StockScreen({super.key, this.tab = StockTab.onHand});

  final StockTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(stockViewProvider);
    final readsStock = _readsStock(ref.watch(myPermissionsProvider));
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    // #4795 slice 4 -- a Records page: what is on hand, or the movements, in a table at the desk and cards on a phone
    return MasterListPage(
      title: tab == StockTab.onHand ? l10n.permModuleStock : l10n.stockTabMovements,
      actions: [
        if (workspaceId != null) ...[
          // #4436 -- what carries a track ID, for whom the server lets read the stock
          if (readsStock)
            IconButton(
              key: const ValueKey('stock-track-find-open'),
              icon: const Icon(Icons.qr_code_2),
              tooltip: l10n.stockTrackFindTitle,
              onPressed: () => showStockTrackFindSheet(context, workspaceId: workspaceId),
            ),
          StockReload(
            key: const ValueKey('stock-reload'),
            reads: [
              stockOnHandWalkProvider(_filtersOf(workspaceId, view)),
              stockMovementsWalkProvider(_filtersOf(workspaceId, view)),
              stockItemsProvider(workspaceId),
              stockPlacesProvider(workspaceId),
            ],
          ),
        ],
      ],
      table: workspaceId == null
          ? const LoadingView()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<StockTab>(
                  key: const ValueKey('stock-tabs'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: StockTab.onHand, label: Text(l10n.stockTabOnHand)),
                    ButtonSegment(value: StockTab.movements, label: Text(l10n.stockTabMovements)),
                  ],
                  selected: {tab},
                  onSelectionChanged: (s) => context.go(s.first == StockTab.movements ? '/stock/movements' : '/stock'),
                ),
                const SizedBox(height: AppSpacing.md),
                _Filters(workspaceId: workspaceId, view: view),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: tab == StockTab.onHand
                      ? _OnHandList(workspaceId: workspaceId, view: view)
                      : _MovementsList(workspaceId: workspaceId, view: view),
                ),
              ],
            ),
    );
  }
}

/// Whether [held] reads the stock's trace, as the server's own guard asks.
bool _readsStock(Set<WorkspacePermission> held) =>
    held.contains(WorkspacePermission.viewStock) || held.contains(WorkspacePermission.manageStock);

StockFilters _filtersOf(String workspaceId, StockView view) => (
  workspaceId: workspaceId,
  itemId: view.itemId,
  locationId: view.locationId,
);

/// The item and place filters. A filter list that could not be read is
/// simply absent: the lists below still read everything.
class _Filters extends ConsumerWidget {
  const _Filters({required this.workspaceId, required this.view});

  final String workspaceId;
  final StockView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // A filter list that could not be read is absent: the lists below still
    // read everything.
    final items = ref.watch(stockItemsProvider(workspaceId)).value ?? const []; // empty-ok: no item filter is offered
    final places = ref.watch(stockPlacesProvider(workspaceId)).value ?? const []; // empty-ok: no place filter is offered
    final addresses = stockPlaceWords(ref, l10n, workspaceId);
    final notifier = ref.read(stockViewProvider.notifier);
    Widget pick<T>(
      Key key,
      String label,
      String? value,
      List<(String, String)> options,
      void Function(String? id) onChanged,
    ) => ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 200, maxWidth: kFilterFieldMaxWidth),
      child: DropdownButtonFormField<String?>(
        key: key,
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          DropdownMenuItem<String?>(child: Text(l10n.inboxFilterAll)),
          for (final (id, text) in options)
            DropdownMenuItem<String?>(value: id, child: Text(text)),
        ],
        onChanged: onChanged,
      ),
    );
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        pick<StockItem>(
          const ValueKey('stock-filter-item'),
          l10n.expenseSupplyItem,
          view.itemId,
          [for (final i in items) (i.id, i.name)],
          (id) => notifier.filter(itemId: id, locationId: view.locationId),
        ),
        pick<StockPlace>(
          const ValueKey('stock-filter-place'),
          l10n.calendarDeskColumnPlace,
          view.locationId,
          [for (final p in places) (p.id, addresses[p.id] ?? p.label)],
          (id) => notifier.filter(itemId: view.itemId, locationId: id),
        ),
      ],
    );
  }
}

class _OnHandList extends ConsumerWidget {
  const _OnHandList({required this.workspaceId, required this.view});

  final String workspaceId;
  final StockView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = stockOnHandWalkProvider(_filtersOf(workspaceId, view));
    final addresses = stockPlaceWords(ref, l10n, workspaceId);
    final walk = ref.watch(provider);
    final fmt = appFormatOf(context);
    String where(StockOnHandRow row) =>
        '${addresses[row.locationId] ?? row.locationLabel} · '
        '${row.lotCode == null ? l10n.stockNoLot : l10n.stockLotLabel(row.lotCode!)}';
    String quantity(StockOnHandRow row) => l10n.stockQuantityWithUnit(fmt.shownQuantity(row.quantity), stockUnitWord(l10n, row.unit));
    String key(StockOnHandRow row) => 'stock-onhand-${row.itemId}-${row.locationId}-${row.lotId}';
    final strong = Theme.of(context).textTheme.titleMedium;
    return _Walk<StockOnHandRow>(
      walk: walk,
      emptyText: view.filtered ? l10n.stockEmptyFiltered : l10n.stockEmpty,
      empty: view.filtered ? null : StockFirstRun(workspaceId: workspaceId),
      onRetry: () => ref.read(provider.notifier).loadMore(first: walk.rows.isEmpty),
      onMore: () => ref.read(provider.notifier).loadMore(),
      table: (rows, {required complete}) => RecordsTable<StockOnHandRow>(
        tableId: 'stock-on-hand',
        rows: rows,
        complete: complete,
        keyOf: key,
        searchText: (row) => '${row.itemLabel} ${where(row)}',
        // #4434 -- where else the item is, and where it was on a past day
        onOpen: (row) => context.push(Routes.stockWhere(row.itemId, lotId: row.lotId)),
        empty: const SizedBox.shrink(),
        columns: [
          RecordColumn(id: 'item', label: l10n.acctMapKindItem, flex: 3, cell: (context, row) => Text(row.itemLabel, key: ValueKey(key(row))), sortKey: (row) => row.itemLabel),
          RecordColumn(id: 'where', label: l10n.stockColWhere, flex: 3, cell: (context, row) => Text(where(row)), sortKey: where),
          RecordColumn(id: 'quantity', label: l10n.standaloneInvoiceLineQuantity, numeric: true, cell: (context, row) => Text(quantity(row))),
        ],
        cardBuilder: (context, row) => ListTile(
          key: ValueKey(key(row)),
          title: Text(row.itemLabel),
          subtitle: Text(where(row)),
          trailing: Text(quantity(row), style: strong),
        ),
      ),
    );
  }
}

class _MovementsList extends ConsumerWidget {
  const _MovementsList({required this.workspaceId, required this.view});

  final String workspaceId;
  final StockView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = stockMovementsWalkProvider(_filtersOf(workspaceId, view));
    final addresses = stockPlaceWords(ref, l10n, workspaceId);
    final walk = ref.watch(provider);
    final fmt = appFormatOf(context);
    final day = fmt.dates(DateShape.numeric);
    String route(StockMovementRow m) =>
        '${addresses[m.fromLocationId] ?? m.fromLocationCode} → ${addresses[m.toLocationId] ?? m.toLocationCode}';
    String when(StockMovementRow m) => day.format(stockDayOf(ref, m.occurredAt));
    // a loss says why it was one
    String cause(StockMovementRow m) => m.lossCause == null ? '' : stockLossCauseText(l10n, m.lossCause!);
    String quantity(StockMovementRow m) => l10n.stockQuantityWithUnit(fmt.shownQuantity(m.quantity), stockUnitWord(l10n, m.unit));
    final strong = Theme.of(context).textTheme.titleMedium;
    return _Walk<StockMovementRow>(
      walk: walk,
      emptyText: view.filtered ? l10n.stockEmptyFiltered : l10n.stockMovementsEmpty,
      onRetry: () => ref.read(provider.notifier).loadMore(first: walk.rows.isEmpty),
      onMore: () => ref.read(provider.notifier).loadMore(),
      table: (rows, {required complete}) => RecordsTable<StockMovementRow>(
        tableId: 'stock-movements',
        rows: rows,
        complete: complete,
        keyOf: (m) => m.id,
        searchText: (m) => '${m.itemLabel} ${route(m)} ${cause(m)}',
        onOpen: (m) => context.push(Routes.stockMovement(m.id)),
        empty: const SizedBox.shrink(),
        columns: [
          RecordColumn(id: 'item', label: l10n.acctMapKindItem, flex: 3, cell: (context, m) => Text(m.itemLabel, key: ValueKey('stock-movement-${m.id}')), sortKey: (m) => m.itemLabel),
          RecordColumn(id: 'route', label: l10n.stockColRoute, flex: 3, cell: (context, m) => Text(route(m)), sortKey: route),
          RecordColumn(id: 'day', label: l10n.numberSequenceDatePart, flex: 2, cell: (context, m) => Text(when(m)), sortKey: (m) => m.occurredAt),
          RecordColumn(id: 'cause', label: l10n.stockColCause, flex: 2, cell: (context, m) => Text(cause(m))),
          RecordColumn(id: 'quantity', label: l10n.standaloneInvoiceLineQuantity, numeric: true, cell: (context, m) => Text(quantity(m))),
        ],
        cardBuilder: (context, m) => ListTile(
          key: ValueKey('stock-movement-${m.id}'),
          title: Text(m.itemLabel),
          subtitle: Text('${route(m)} · ${when(m)}${m.lossCause == null ? '' : ' · ${cause(m)}'}'),
          trailing: Text(quantity(m), style: strong),
        ),
      ),
    );
  }
}

/// A walk's rows with its states: loading, failed, empty, the rows' table, and the next page when one follows.
class _Walk<T> extends StatelessWidget {
  const _Walk({
    required this.walk,
    required this.emptyText,
    required this.table,
    this.empty,
    required this.onRetry,
    required this.onMore,
  });

  final StockWalkState<T> walk;
  final String emptyText;

  /// #4350 -- what an empty list shows instead of [emptyText] (the first-run page).
  final Widget? empty;

  /// The table of the rows read so far; [complete] when no page follows.
  final Widget Function(List<T> rows, {required bool complete}) table;
  final VoidCallback onRetry;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (walk.isFirstLoad) return const LoadingView();
    if (walk.failedFirst) {
      return StockReadFailed(keyName: 'stock', error: walk.error!, onRetry: onRetry);
    }
    if (walk.rows.isEmpty && walk.complete) {
      return empty ?? EmptyState(key: const ValueKey('stock-empty'), icon: Icons.inventory_2_outlined, title: emptyText);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: table(walk.rows, complete: walk.complete)),
        if (walk.error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: StockReadFailed(keyName: 'stock-more', error: walk.error!, onRetry: onRetry),
          )
        else if (walk.loading)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.sm),
            child: LoadingView(),
          )
        else if (walk.canLoadMore)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('stock-more'),
              onPressed: onMore,
              child: Text(l10n.portalDirectoryShowMore),
            ),
          ),
      ],
    );
  }
}
