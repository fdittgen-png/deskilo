// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4299 -- Items: the item registry of the stock, on a page of its own
// (`/stock/items`). Each item opens its settings, its variants and its supplier
// articles; a person who may only look sees the list and no editor. A list that
// could not be read says so: it is never shown as "no items".
// #4293 -- and it is the product and place registry: per item (per variant) the barcode, unit,
// retail price, last known cost (or "cost not shown"), home address and what is on hand, filtered
// by a place or by "no home place", read in bounded pages. A barcode typed or scanned into the
// search opens its item.
// #4480 -- a row reads at a glance (the name, one line of facts, a badge for what the item needs) and opens the
// item at its own address, `/stock/items/<id>`: beside the list from the expanded window class, a page of its own
// below it. The item's editors are reached from its page, one worded action per section; "no home place" is a chip.
// #4483 -- laid out per form factor. On a phone (compact, medium) each item is a card whose chips open its editors;
// at the desk (expanded and wider) the items are a grid at the page's measure, one row selected at a time, with a
// toolbar above it that holds the filters and acts on the selected row. The selection, the sort and the rows last
// read are the page's: a save that reads the list again keeps the row selected and shows its new values.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/from_file_page.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/scan/scan_scope.dart';
import '../../../core/storage/pane_width_store.dart';
import '../../../core/text/collation.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/from_file_button.dart';
import '../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/records_table_model.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_walk.dart';
import '../domain/stock_code_resolver.dart';
import '../domain/stock_config.dart';
import '../domain/stock_item_attention.dart';
import '../domain/stock_registry.dart';
import '../providers/stock_item_providers.dart';
import '../providers/stock_providers.dart';
import 'print_labels_sheet.dart';
import 'stock_item_actions.dart';
import 'stock_item_add.dart';
import 'stock_item_card.dart';
import 'stock_item_page.dart';
import 'stock_item_price.dart';
import 'stock_items_grid.dart';
import 'stock_items_toolbar.dart';
import 'stock_read_failed.dart';
import 'stock_screen_scan.dart';

class StockItemsScreen extends ConsumerWidget {
  const StockItemsScreen({super.key, this.addFirst = false, this.free = false});

  /// #4350 -- the first-run link: the page opens with "Add an item" already asked.
  final bool addFirst;

  /// Whether the page opens with the filter "Free of charge".
  final bool free;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    return Scaffold(
      appBar: pageBar(context, title: l10n.stockItemsTitle, actions: [HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStockRegistry)]),
      body: workspaceId == null ? const LoadingView() : OpenRecord(
        listPath: Routes.stockItems,
        builder: (context, id) {
          final desk = stockItemBesideList(context);
          final open = desk ? id : null;
          final items = _Items(workspaceId: workspaceId, addFirst: addFirst, free: free, open: open, desk: desk);
          return ListDetailScaffold(
            id: 'stock-items',
            paneStore: ref.watch(paneWidthStoreProvider),
            selected: open,
            onClose: () => closeRecord(context, Routes.stockItems),
            detail: (context, id) => StockItemPage(
              key: ValueKey('stock-item-panel-$id'),
              itemId: id,
              onClose: () => closeRecord(context, Routes.stockItems),
            ),
            // the grid at the desk and the cards on a phone both take the page's measure, its route's
            list: items,
          );
        },
      ),
    );
  }
}

class _Items extends ConsumerStatefulWidget {
  const _Items({required this.workspaceId, required this.desk, this.addFirst = false, this.free = false, this.open});

  final String workspaceId;
  final bool addFirst;
  final bool free;

  /// The grid with its toolbar (the desk), else the cards (a phone).
  final bool desk;

  /// The item open beside the grid.
  final String? open;

  @override
  ConsumerState<_Items> createState() => _ItemsState();
}

class _ItemsState extends ConsumerState<_Items> {
  final _search = TextEditingController();
  String? _place;

  /// Which items were asked for; "Without a home place" counts only while it is offered ([_homeless]).
  late StockItemsKeep _keep = widget.free ? StockItemsKeep.free : StockItemsKeep.all;
  String _query = '';

  /// The ticked row of the grid (its `StockRegistryRow.key`).
  String? _selected;

  /// The grid's sort: the registry's own order (by name) until a heading is clicked.
  RecordsQuery _sort = const RecordsQuery();

  /// The rows last read under the filters: shown while a save reads them again, so the list does not blink.
  List<StockRegistryRow> _kept = const [];

  /// Whether the list keeps only what has no home place: chosen, and still offered. A choice whose filter is gone, as
  /// the second place closed, would narrow the list with nothing on the page to say so.
  bool get _homeless => _keep == StockItemsKeep.noHome && ref.read(stockSeveralPlacesProvider(widget.workspaceId));

  /// #4401 -- the registry under the filters chosen, read by the one stock walk: a filter changed is another walk.
  ({String workspaceId, String? placeId, bool noHome}) get _filter => (workspaceId: widget.workspaceId, placeId: _place, noHome: _homeless);

  StockWalkState<StockRegistryRow> get _walk => ref.read(stockRegistryWalkProvider(_filter));

  /// Reads the registry again from its first page.
  void _reload() => unawaited(ref.read(stockRegistryWalkProvider(_filter).notifier).reload());

  @override
  void initState() {
    super.initState();
    if (widget.addFirst) WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_add()));
  }

  @override
  void didUpdateWidget(_Items old) {
    super.didUpdateWidget(old);
    // the address of the filter was opened while the list was shown
    if (widget.free && !old.free) _keep = StockItemsKeep.free;
  }

  /// Chooses a service to keep in stock; the list is read again when an item was made.
  Future<void> _add() async {
    if (!mounted) return;
    if (await StockItemAdd(ref).run(context, widget.workspaceId)) _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(StockRegistryRow r, String separator) {
    final q = foldForSearch(_query.trim());
    if (q.isEmpty) return true;
    return foldForSearch(r.label).contains(q) ||
        foldForSearch(r.barcode ?? '').contains(q) ||
        foldForSearch((r.homeAddressPath ?? '').split(stockAddressJoint).join(separator)).contains(q);
  }

  /// A search submitted that is a whole barcode, or shows nothing, is a code typed by hand: it goes the way a scanner's goes.
  void _submitted(String text) {
    final code = text.trim();
    if (code.isEmpty) return;
    final separator = ref.read(stockAddressSeparatorProvider);
    final shown = _walk.rows.where((r) => _matches(r, separator)).toList();
    // A list that still shows rows is a search by name or address; only a whole barcode among them, or nothing shown at
    // all, is a code typed by hand.
    if (shown.isNotEmpty && !shown.any((r) => r.barcode == code)) return;
    unawaited(_fromScanner(code));
  }

  /// A scanner's code (#4359): an item opens its page (#4480), a place filters the list by it.
  Future<void> _fromScanner(String code) async {
    final answer = await StockScreenScan(ref).resolve(context, widget.workspaceId, code);
    if (answer == null || !mounted) return;
    final item = answer.item;
    final place = answer.place;
    if (answer.kind == ScannedKind.place && place != null && !_homeless) {
      _setFilter(() => _place = place.id);
    } else if (item != null && item.id.isNotEmpty) {
      openRecord(context, Routes.stockItems, item.id);
    }
  }

  /// Another filter is another list: the rows kept from the last one are not shown under it.
  void _setFilter(VoidCallback change) => setState(() {
    change();
    _kept = const [];
  });

  /// Ticks [row] for the toolbar, or takes its tick away; nothing opens. The toolbar acts on one item, so the tick of
  /// another row goes.
  void _tick(StockRegistryRow row, {required bool on}) => setState(() => _selected = on ? row.key : null);

  /// Opens the item of [row] at its own address (beside the grid at the desk, a page of its own on a phone).
  void _open(StockRegistryRow row) => widget.open == null
      ? openRecord(context, Routes.stockItems, row.itemId)
      : moveToRecord(context, Routes.stockItems, row.itemId);

  /// Takes the tick away; an item open beside the grid stays open.
  void _clear() => setState(() => _selected = null);

  void _sortBy(String column) => setState(
    () => _sort = _sort.sortColumn == column
        ? _sort.copyWith(ascending: !_sort.ascending)
        : RecordsQuery(sortColumn: column),
  );

  void _loadMore() => unawaited(ref.read(stockRegistryWalkProvider(_filter).notifier).loadMore());

  @override
  Widget build(BuildContext context) => ScanScope(
    enabled: StockScreenScan(ref).on,
    onScan: (code) => unawaited(_fromScanner(code)),
    child: _content(context),
  );

  /// The search and the filters above the list; "Without a home place" only with [severalPlaces].
  Widget _filters(List<StockPlaceConfig> places, String separator, {required bool severalPlaces}) => StockItemsFilters(
    key: const ValueKey('stock-items-filters'),
    search: _search,
    places: places,
    separator: separator,
    place: _place,
    keep: _homeless || _keep == StockItemsKeep.free ? _keep : StockItemsKeep.all,
    offersNoHome: severalPlaces,
    wide: widget.desk,
    onQuery: (v) => setState(() => _query = v),
    onSubmitted: _submitted,
    onPlace: (v) => _setFilter(() => _place = v),
    onKeep: (v) => _setFilter(() {
      _keep = v;
      if (v == StockItemsKeep.noHome) _place = null;
    }),
  );

  /// The rows to show: those read under the filters, or while a save reads them again the rows read before.
  List<StockRegistryRow> _rows(StockWalkState<StockRegistryRow> walk) {
    final rows = walk.rows.isEmpty && walk.loading ? _kept : walk.rows;
    if (!walk.loading || walk.rows.isNotEmpty) _kept = walk.rows;
    return rows;
  }

  /// Those of [rows] the search and the filter "Free of charge" keep.
  List<StockRegistryRow> _shown(List<StockRegistryRow> rows, String separator) {
    final prices = StockItemPrices.watch(ref);
    return [
      for (final r in rows)
        if (_matches(r, separator) && (_keep != StockItemsKeep.free || prices.free(r))) r,
    ];
  }

  /// Whether the filter "Free of charge" has more of the registry to look through, and reads the next page of it: "nothing
  /// is free" is true only once all of it was read.
  bool _seeks(StockWalkState<StockRegistryRow> walk) {
    if (_keep != StockItemsKeep.free || walk.complete || walk.next == null) return false;
    if (!walk.loading) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _loadMore() : null);
    return true;
  }

  Widget _content(BuildContext context) {
    final l10n = context.l10n;
    final separator = ref.watch(stockAddressSeparatorProvider);
    final places = ref.watch(stockPlaceConfigsProvider(widget.workspaceId)).value ?? const <StockPlaceConfig>[]; // empty-ok: the places only feed a filter and a choice
    final services = ref.watch(allServicesProvider).value ?? const <ServiceItem>[]; // empty-ok: no Edit of name, price and VAT then
    final mayAdd = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);
    final acts = StockItemActions(context, ref, workspaceId: widget.workspaceId, services: services);
    // watched here, so that a second place opened or closed draws the filters and the list anew
    final severalPlaces = ref.watch(stockSeveralPlacesProvider(widget.workspaceId));
    final walk = ref.watch(stockRegistryWalkProvider(_filter));
    if (walk.error != null) {
      return Center(
        child: StockReadFailed(
          keyName: 'stock-items',
          error: walk.error!,
          // the page that failed is asked again; the first, when nothing was read
          onRetry: walk.rows.isEmpty ? _reload : _loadMore,
        ),
      );
    }
    final rows = _rows(walk);
    final shown = _shown(rows, separator);
    final seeks = shown.isEmpty && _seeks(walk);
    final selected = shown.where((r) => r.key == _selected).firstOrNull;
    final more = !walk.complete && walk.next != null
        ? TextButton(
            key: const ValueKey('stock-registry-more'),
            onPressed: walk.loading ? null : _loadMore,
            child: Text(l10n.stockRegistryMore),
          )
        : null;
    final actionsOf = acts.offer();
    final add = mayAdd ? () => unawaited(_add()) : null;
    final list = seeks || (rows.isEmpty && walk.loading)
        ? const LoadingView()
        : shown.isEmpty
        ? _empty(l10n, filtered: rows.isNotEmpty || _homeless || _place != null, add: add)
        : widget.desk
        ? StockItemsGrid(
            workspaceId: widget.workspaceId,
            loaded: rows,
            rows: shown,
            separator: separator,
            selected: selected?.key,
            sort: _sort,
            onSort: _sortBy,
            onTick: _tick,
            actionsOf: actionsOf,
            onOpen: _open,
          )
        : _cards(shown, separator, actionsOf, more);
    final intro = Padding(
      padding: AppSpacing.mdAll,
      child: Text(l10n.stockItemsIntro, style: Theme.of(context).textTheme.bodyMedium),
    );
    final print = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockLabels) ? () => _printLabels(shown, selected) : null;
    final filters = _filters(places, separator, severalPlaces: severalPlaces);
    if (!widget.desk) return _phone(l10n, intro: intro, filters: filters, list: list, add: add, print: print);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        intro,
        Padding(
          padding: AppSpacing.mdH,
          child: StockItemsToolbar(
            filters: filters,
            selected: selected == null ? null : acts.nameOf(selected),
            actions: selected == null ? const [] : actionsOf(selected),
            onOpen: () => _open(selected!),
            onClear: _clear,
            onAdd: add,
            onPrintLabels: print,
          ),
        ),
        const FormGap.small(),
        Expanded(child: list),
        ?more,
      ],
    );
  }

  /// The page on a phone: the buttons and the [filters] one under the other, then the [list].
  Widget _phone(
    AppLocalizations l10n, {
    required Widget intro,
    required Widget filters,
    required Widget list,
    required VoidCallback? add,
    required VoidCallback? print,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        intro,
        Padding(
          padding: AppSpacing.mdH,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (add != null) ...[
                FilledButton.icon(
                  key: const ValueKey('stock-item-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.stockItemAddButton),
                  onPressed: add,
                ),
                const FormGap.small(),
              ],
              if (print != null) ...[
                OutlinedButton.icon(
                  key: const ValueKey('stock-items-print-labels'),
                  icon: const Icon(Icons.local_offer_outlined),
                  label: Text(l10n.printLabelsAction),
                  onPressed: print,
                ),
                const FormGap.small(),
              ],
              filters,
            ],
          ),
        ),
        Expanded(child: list),
      ],
    );
  }

  /// What a list without a row says: that the filters keep nothing, or that there is no item yet, with the button that
  /// makes the first one ([add], null for who may not) and the one that brings them from a file.
  Widget _empty(AppLocalizations l10n, {required bool filtered, required VoidCallback? add}) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EmptyState(
            key: const ValueKey('stock-items-empty'),
            icon: Icons.inventory_2_outlined,
            title: filtered ? l10n.stockEmptyFiltered : l10n.stockItemsEmpty,
          ),
          if (add != null && !filtered)
            FilledButton.icon(
              key: const ValueKey('stock-items-empty-add'),
              icon: const Icon(Icons.add),
              label: Text(l10n.stockItemAddButton),
              onPressed: add,
            ),
          if (!filtered) const FromFileButton(FromFile.items),
        ],
      ),
    ),
  );

  /// #4523 -- Print labels of the items [shown], the [selected] one ticked.
  void _printLabels(List<StockRegistryRow> shown, StockRegistryRow? selected) => unawaited(
    showPrintLabels(
      context,
      workspaceId: widget.workspaceId,
      items: [for (final r in {for (final r in shown) r.itemId: r}.values) (id: r.itemId, name: r.itemName)],
      selected: {?selected?.itemId},
    ),
  );

  /// The phone's cards, with "Show more" after the last while the registry has more.
  Widget _cards(
    List<StockRegistryRow> shown,
    String separator,
    List<StockItemAction> Function(StockRegistryRow row) actionsOf,
    Widget? more,
  ) {
    final low = ref.watch(stockLowKeysProvider(widget.workspaceId));
    final prices = StockItemPrices.watch(ref);
    final several = ref.watch(stockSeveralPlacesProvider(widget.workspaceId));
    return ListView.separated(
      key: const ValueKey('stock-items-list'),
      padding: AppSpacing.mdAll,
      itemCount: shown.length + (more == null ? 0 : 1),
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, i) {
        if (i == shown.length) return more!;
        final r = shown[i];
        return StockItemCard(
          row: r,
          attention: stockAttentionOf(r, low),
          price: prices.sentence(context, r),
          home: stockItemHome(context, r, separator, several: several),
          actions: actionsOf(r),
          onOpen: () => _open(r),
        );
      },
    );
  }
}
