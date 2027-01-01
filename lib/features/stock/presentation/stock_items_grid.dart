// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The items of the stock at the desk (the expanded window class and wider): a grid of one dense row per item or variant
// (the name, its price and VAT, what is on hand, its home place, its group where the business keeps groups, and what it
// needs), sorted by a click on the name, price or on-hand heading. It answers as every other list: a click opens the
// item, the tick box selects it for the toolbar, the arrows walk the rows, Enter opens the row they stand on, Space ticks
// it, and a row's own actions stand in its menu. The toolbar acts on one item, so one row is ticked at a time; the tick
// is the page's, so it survives a save that reads the list again. The columns, the heading and the rows are the kit's.
// The columns are measured from every item loaded; the arrows and the keyboard's coming and going draw the rows alone, so
// that neither reads an item again.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/kit/records_table_fit.dart';
import '../../../core/ui/kit/records_table_model.dart';
import '../../../core/ui/kit/records_table_parts.dart';
import '../../../core/ui/kit/records_table_reveal.dart';
import '../../../core/ui/kit/row_menu.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../../core/ui/mouse_presence.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_item_attention.dart';
import '../domain/stock_registry.dart';
import '../providers/stock_item_providers.dart';
import 'stock_item_actions.dart';
import 'stock_item_card.dart';
import 'stock_item_price.dart';
import 'stock_item_view.dart';

/// [rows] in the order [sort] asks for, by the sort key of its column among [columns]; equal keys keep their order.
List<StockRegistryRow> _sortRows(
  List<StockRegistryRow> rows,
  List<RecordColumn<StockRegistryRow>> columns,
  RecordsQuery sort,
) {
  final column = columns
      .where((c) => c.id == sort.sortColumn && c.sortKey != null)
      .firstOrNull;
  if (column == null) return rows;
  final keys = sortKeysOf(column, rows);
  final order = [for (var i = 0; i < rows.length; i++) i]
    ..sort((a, b) {
      final c = keys[a].compareTo(keys[b]);
      final way = sort.ascending ? c : -c;
      return way != 0 ? way : a.compareTo(b);
    });
  return [for (final i in order) rows[i]];
}

/// The grid of [rows] (the items of [loaded] the filters keep), with the row ticked, [selected] (its `StockRegistryRow.key`).
class StockItemsGrid extends ConsumerStatefulWidget {
  const StockItemsGrid({
    super.key,
    required this.workspaceId,
    required this.loaded,
    required this.rows,
    required this.separator,
    required this.selected,
    required this.sort,
    required this.onSort,
    required this.onTick,
    required this.actionsOf,
    required this.onOpen,
  });

  final String workspaceId;

  /// Every item read so far: the columns are as wide as these need, so a search moves none.
  final List<StockRegistryRow> loaded;
  final List<StockRegistryRow> rows;

  /// The business's address separator, for the home place.
  final String separator;
  final String? selected;

  /// The column the rows are sorted by and its direction.
  final RecordsQuery sort;
  final ValueChanged<String> onSort;

  /// Ticks the row for the toolbar, or takes its tick away.
  final void Function(StockRegistryRow row, {required bool on}) onTick;

  /// The row's actions, for its menu; those the member may not use are left out.
  final List<StockItemAction> Function(StockRegistryRow row) actionsOf;

  /// Opens the item of the row beside the grid.
  final ValueChanged<StockRegistryRow> onOpen;

  @override
  ConsumerState<StockItemsGrid> createState() => _StockItemsGridState();
}

class _StockItemsGridState extends ConsumerState<StockItemsGrid> {
  final _focus = FocusNode(debugLabel: 'stock items grid');
  final _scroll = ScrollController();
  late final _reveal = RowReveal(_scroll, () => mounted);

  /// A finger's row height until a mouse is connected or used.
  bool _touch = !MousePresence.connected;

  /// The row the arrows stand on, by its place among the rows shown.
  final _at = ValueNotifier<int>(0);

  /// What draws the rows anew, and nothing else: another row under the arrows, and the keyboard coming or going.
  late final Listenable _keyboard = Listenable.merge([_at, _focus]);

  final _ruler = RecordRuler<StockRegistryRow>();

  /// The menu of each row, for the context-menu key.
  final _menus = <String, GlobalKey<RowMenuState>>{};

  /// The rows as shown, in their order: what the arrows walk.
  List<StockRegistryRow> _shown = const [];

  /// The row the arrows stand on; null in an empty list.
  StockRegistryRow? get _row => _shown.isEmpty ? null : _shown[_at.value.clamp(0, _shown.length - 1)];

  @override
  void dispose() {
    _at.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  double get _rowHeight => _touch ? kMinInteractiveDimension : recordRowHeight;

  /// The rows show no action of their own: the menu holds them all.
  double get _menuWidth => recordActionsWidth(_rowHeight, first: false);

  /// Opens the row at [index] and brings the keyboard to the list.
  void _open(int index) {
    _focus.requestFocus();
    _at.value = index;
    widget.onOpen(_shown[index]);
  }

  /// Moves the arrows' row [by] rows and keeps it in view.
  void _move(int by) {
    if (_shown.isEmpty) return;
    final at = _at.value = (_at.value.clamp(0, _shown.length - 1) + by).clamp(0, _shown.length - 1);
    _reveal.reveal(_shown[at].key, at, _rowHeight, down: by > 0);
  }

  /// What the keys do, as in the kit's records table; the filter and "select all" have nothing to do here: the search
  /// stands in the toolbar, which acts on one item.
  Map<Type, Action<Intent>> get _keys => recordsActions(
    focusFilter: () {},
    move: _move,
    open: () {
      if (_row case final row?) widget.onOpen(row);
    },
    tick: () {
      if (_row case final row?) widget.onTick(row, on: row.key != widget.selected);
    },
    selectShown: () {},
    rowMenu: () {
      if (_row case final row?) unawaited(_menus[row.key]?.currentState?.open());
    },
  );

  List<RecordColumn<StockRegistryRow>> _columns(BuildContext context) {
    final l10n = context.l10n;
    final prices = StockItemPrices.watch(ref);
    final several = ref.watch(stockSeveralPlacesProvider(widget.workspaceId));
    final scheme = Theme.of(context).colorScheme;
    final quiet = TextStyle(color: scheme.onSurfaceVariant);
    final groupsOn = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.stockItemGroups);
    final low = ref.watch(stockLowKeysProvider(widget.workspaceId));
    return [
      RecordColumn(
        id: 'name',
        label: l10n.stockItemNewName,
        flex: 3,
        hideable: false,
        sortKey: (r) => r.label,
        cell: (context, r) => Text(
          r.label,
          key: ValueKey('stock-item-name-${r.key}'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      RecordColumn(
        id: 'price',
        label: prices.label(l10n),
        kind: RecordColumnKind.number,
        rank: 1,
        staysBeside: false,
        sortKey: (r) => r.priceCents ?? -1,
        cell: (context, r) => Text(prices.price(context, r), textAlign: TextAlign.end, style: r.priceCents == null || !prices.sold(r) ? quiet : null),
      ),
      if (prices.chargesVat)
        RecordColumn(
          id: 'vat',
          label: l10n.stockItemFactVat,
          kind: RecordColumnKind.number,
          rank: 3,
          staysBeside: false,
          shownFrom: WindowClass.medium,
          cell: (context, r) => Text(prices.vat(context, r) ?? '', key: ValueKey('stock-item-vat-${r.key}')),
        ),
      RecordColumn(
        id: 'onHand',
        label: l10n.stockTabOnHand,
        kind: RecordColumnKind.number,
        rank: 0,
        sortKey: (r) => r.onHand,
        cell: (context, r) => Text(stockItemOnHand(context, r)),
      ),
      RecordColumn(
        id: 'home',
        label: l10n.stockRegistryHomePlace,
        flex: 2,
        staysBeside: false,
        shownFrom: WindowClass.medium,
        cell: (context, r) => Text(
          stockItemHome(context, r, widget.separator, several: several) ?? '',
          style: r.homeAddressPath == null ? quiet : null,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      if (groupsOn)
        RecordColumn(
          id: 'group',
          label: l10n.documentsColGroup,
          staysBeside: false,
          shownFrom: WindowClass.large,
          cell: (context, r) =>
              _GroupCell(workspaceId: widget.workspaceId, itemId: r.itemId),
        ),
      RecordColumn(
        id: 'status',
        label: l10n.membersColStatus,
        flex: 2,
        staysBeside: false,
        shownFrom: WindowClass.expanded,
        cell: (context, r) => switch (stockAttentionOf(r, low).firstOrNull) {
          final first? => StatusChip(
            key: ValueKey('stock-item-badge-${r.key}'),
            label: stockAttentionText(l10n, first),
            tone: StatusTone.warn,
          ),
          null => const SizedBox.shrink(),
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final all = _columns(context);
    _shown = _sortRows(widget.rows, all, widget.sort);
    final shown = _shown;
    return Listener(
      // Rows follow the pointer, as in the kit's tables: short with a mouse, a finger's height touched.
      onPointerDown: (e) {
        final touch = e.kind == PointerDeviceKind.touch;
        if (touch != _touch) setState(() => _touch = touch);
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final fit = _ruler.fit(
            context,
            columns: all,
            rows: widget.loaded,
            width: box.maxWidth,
            taken: _rowHeight + _menuWidth,
          );
          return Shortcuts(
            shortcuts: recordsShortcuts,
            child: Actions(
              actions: _keys,
              child: Focus(
            key: const ValueKey('stock-items-grid'),
            focusNode: _focus,
            child: Column(
              children: [
                // the room of the ticks, without a tick for all: the toolbar acts on one item
                Padding(
                  padding: EdgeInsetsDirectional.only(start: _rowHeight),
                  child: RecordsHeader<StockRegistryRow>(
                  fit: fit,
                  query: widget.sort,
                  onSort: widget.onSort,
                  shown: shown.length,
                  selectedShown: 0,
                  onSelectShown: (_) {},
                  selectable: false,
                  actionsWidth: _menuWidth,
                  dense: !_touch,
                ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    key: const ValueKey('stock-items-grid-rows'),
                    controller: _scroll,
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final r = shown[i];
                      final name = r.label;
                      final actions = [
                        for (final a in widget.actionsOf(r))
                          if (a.allowed)
                            RecordAction<StockRegistryRow>(
                              id: a.kind.name,
                              label: a.label,
                              icon: a.icon,
                              inRow: false,
                              onRun: (_) => unawaited(a.run()),
                            ),
                      ];
                      return KeyedSubtree(
                        key: _reveal.keyOf(r.key),
                        child: ListenableBuilder(
                          listenable: _keyboard,
                          builder: (context, _) => RecordRow<StockRegistryRow>(
                            key: ValueKey('stock-item-${r.key}'),
                            row: r,
                            name: name,
                            fit: fit,
                            actions: actions,
                            onOpen: () => _open(i),
                            selected: r.key == widget.selected,
                            onTick: (on) => widget.onTick(r, on: on),
                            focused: _focus.hasFocus && i == _at.value,
                            minHeight: _rowHeight,
                            actionsWidth: _menuWidth,
                            selectable: true,
                            menuKey: _menus.putIfAbsent(r.key, GlobalKey.new),
                          ),
                        ),
                      );
                    },
                  ),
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

/// The group the item is in, read when its row is shown; a failed read is said, never shown as no group.
class _GroupCell extends ConsumerWidget {
  const _GroupCell({required this.workspaceId, required this.itemId});

  final String workspaceId;
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return switch (ref.watch(
      stockItemGroupNameProvider((workspaceId: workspaceId, itemId: itemId)),
    )) {
      AsyncValue(hasValue: true, :final value) => Text(
        value ?? l10n.stockItemNoGroup,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      AsyncValue(hasError: true) => Tooltip(
        message: l10n.recordsFailed,
        child: Icon(Icons.error_outline, semanticLabel: l10n.recordsFailed),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
