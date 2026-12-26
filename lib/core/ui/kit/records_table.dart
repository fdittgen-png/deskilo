// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3606 (desk K1) — the records table: sort by a click on a header, filter
// by typing (/ goes to the filter), chips with their counts, a footer with
// the count and one total per currency of what it adds up, selection by
// ticks with a bar that names the action and the number, the keyboard
// (↑ ↓ move, Enter opens, Space ticks, Ctrl/⌘+A selects what is shown), one
// declared list of actions per row, rows 36 high with a mouse and 48 with
// touch, the loading, empty, failed and partly-read states, a header that
// stays, the column choice kept on the device, and cards on a phone.
//
// The rules (query, selection, totals) are records_table_model.dart; the
// drawn parts are records_table_parts.dart.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../navigation/page_left.dart';
import '../../storage/prefs_stores.dart';
import '../../theme/app_spacing.dart';
import '../adaptive/window_class.dart';
import '../mouse_presence.dart';
import 'kit_metrics.dart';
import 'list_detail_open.dart';
import 'records_table_cells.dart';
import 'records_table_controller.dart';
import 'records_table_footer.dart';
import 'records_table_model.dart';
import 'records_table_parts.dart';
import 'records_table_reveal.dart';
import 'records_table_toolbar.dart';
import 'row_menu.dart';

export 'records_table_controller.dart';
export 'records_table_model.dart';

/// Where the table's rows stand.
enum RecordsState { loading, failed, ready }

/// A desk table of records, cards on a phone.
class RecordsTable<T> extends StatefulWidget {
  const RecordsTable({
    required this.tableId,
    required this.rows,
    required this.keyOf,
    required this.columns,
    required this.searchText,
    this.rankOf,
    this.nameOf,
    required this.onOpen,
    required this.cardBuilder,
    this.cardAction,
    required this.empty,
    this.state = RecordsState.ready,
    this.error,
    this.onRetry,
    this.complete = true,
    this.counted = true,
    this.chips = const [],
    this.amountOf,
    this.amountColumn,
    this.formatAmount,
    this.rowActions,
    this.bulkActions = const [],
    this.columnStore,
    this.initialQuery = const RecordsQuery(),
    this.onShown,
    this.filterKey,
    this.filterHint,
    this.onFiltered,
    super.key,
  });

  /// The filter field's own key and hint, where a page names its search; the table's otherwise.
  final Key? filterKey;
  final String? filterHint;

  /// Told what stands in the filter field whenever it changes: a page that shows something else than the table in a narrow
  /// window keeps it for that, and for the table after it.
  final ValueChanged<String>? onFiltered;

  /// #3614 — told the keys of the rows shown, in their order, each time drawn: a record beside the table moves along them.
  final ValueChanged<List<String>>? onShown;

  /// The query the table opens with (its default sort).
  final RecordsQuery initialQuery;

  /// Names the table, for the column choice kept on the device.
  final String tableId;
  final List<T> rows;

  /// A stable key: qualified by source and workspace where rows come from several of them.
  final String Function(T row) keyOf;
  final List<RecordColumn<T>> columns;
  final String Function(T row) searchText;

  /// Which rows a typed text finds and which of them come first, in place of [searchText].
  final RecordRank<T>? rankOf;

  /// How a row is called ("Credit notes"): its menu says whose actions it holds. Every table with row actions gives it.
  final String Function(T row)? nameOf;
  final void Function(T row) onOpen;

  /// A row as a card, on a phone: the same data.
  final Widget Function(BuildContext context, T row) cardBuilder;

  /// #4951 — the row's own act on its card (book, cancel…), under its words and outside the card's merged words, so a
  /// screen reader reaches it as its own button rather than as part of the card's tap.
  final Widget Function(BuildContext context, T row)? cardAction;

  /// What an empty table says: one sentence and one action.
  final Widget empty;
  final RecordsState state;

  /// #4097 — why the read [RecordsState.failed]: a refusal is said as one,
  /// not as a failure. Null says the plain failure.
  final Object? error;
  final VoidCallback? onRetry;

  /// Whether every row the table could show is loaded.
  final bool complete;

  /// Whether the rows may be counted: false while a source they are read from has not answered. The footer then says
  /// that not everything is read, and neither it nor the chips give a number.
  final bool counted;
  final List<RecordChip<T>> chips;

  /// What a row adds to the totals, in its own currency.
  final RecordAmount? Function(T row)? amountOf;

  /// The column whose amounts [amountOf] adds up. When given, the total
  /// carries that column's name and is not shown while the column is not
  /// (hidden by the person, or giving way to a record open beside the
  /// table): a total never stands under another column's figures.
  final String? amountColumn;
  final String Function(String currency, int minor)? formatAmount;
  final List<RecordAction<T>> Function(T row)? rowActions;
  final List<RecordBulkAction> bulkActions;

  /// Where the hidden columns are kept; by default the device's preferences.
  final PrefsStringStore? columnStore;
  @override
  State<RecordsTable<T>> createState() => _RecordsTableState<T>();
}

class _RecordsTableState<T> extends State<RecordsTable<T>> {
  late final _c = RecordsController<T>(
    query: widget.initialQuery,
    keyOf: widget.keyOf,
    searchText: widget.searchText,
    rankOf: widget.rankOf,
    chips: widget.chips,
    columns: widget.columns,
  )..rowsChanged(widget.rows, chips: widget.chips, columns: widget.columns);
  // #3895 — a finger's sizes until a mouse is connected (or a mouse click
  // says so): the first tap of a tablet meets a 48 dp target.
  bool _touch = !MousePresence.connected;
  final _scroll = ScrollController();
  final _menus = <String, GlobalKey<RowMenuState>>{};

  late final _rows = RowReveal(_scroll, () => mounted); // #3619
  late final _filter = TextEditingController(text: widget.initialQuery.text); // #4876 opened on a search: shown
  final _filterFocus = FocusNode();
  final _rowsFocus = FocusNode();

  PrefsStringStore get _store =>
      widget.columnStore ??
      PrefsStringStore('records_columns_${widget.tableId}');

  bool get _selectable => widget.bulkActions.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _filter.addListener(() => widget.onFiltered?.call(_filter.text));
    unawaited(
      _store.read().then(
        (v) {
          if (!mounted || v == null || v.isEmpty) return;
          _c.restoreColumns(v);
        },
        // The column choice is a convenience: the table shows every column
        // when it cannot be read, and says why in the log.
        onError: (Object e, StackTrace s) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: e,
            stack: s,
            library: 'records table',
            context: ErrorDescription('reading the hidden columns'),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(RecordsTable<T> old) {
    super.didUpdateWidget(old);
    // New rows, chips or columns: the selection follows what is shown.
    if (!identical(old.rows, widget.rows) ||
        !identical(old.chips, widget.chips) ||
        !identical(old.columns, widget.columns)) {
      _c.rowsChanged(
        widget.rows,
        searchText: widget.searchText,
        rankOf: widget.rankOf,
        chips: widget.chips,
        columns: widget.columns,
      );
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _filter.dispose();
    _filterFocus.dispose();
    _rowsFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toggleColumn(String id) {
    _c.toggleColumn(id);
    _store.write(_c.columnChoice).ignore();
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.state) {
      case RecordsState.loading:
        return const Center(child: CircularProgressIndicator());
      case RecordsState.failed:
        return RecordsFailed(error: widget.error, onRetry: widget.onRetry);
      case RecordsState.ready:
        break;
    }
    if (widget.rows.isEmpty) return widget.empty;
    return PageLeft(
      onLeft: () => _clearFilter(chip: widget.initialQuery.chip),
      child: _shownRows(context),
    );
  }

  /// Takes the typed text away and sets the [chip], none for every row.
  void _clearFilter({String? chip}) {
    _filter.clear();
    _c.setQuery(_c.query.copyWith(text: '', chip: () => chip));
  }

  /// The table over its rows: the toolbar, the rows and the footer.
  Widget _shownRows(BuildContext context) {
    return Listener(
      // Rows follow the pointer, not the width: 36 with a mouse, 48 touched.
      onPointerDown: (e) {
        final touch = e.kind == PointerDeviceKind.touch;
        if (touch != _touch) setState(() => _touch = touch);
      },
      child: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => LayoutBuilder(
          builder: (context, box) {
            final shown = _c.shown;
            final selected = _c.selected;
            final room = WindowClass.ofWidth(box.maxWidth);
            widget.onShown?.call([for (final r in shown) widget.keyOf(r)]);
            // #4795 -- too short for its filter, rows and footer (a phone with its keyboard up): one scroll.
            final floor = MediaQuery.textScalerOf(context).scale(KitMetrics.recordsFloor);
            final column = Column(
              children: [
                // many chips take several lines: past half the table they scroll, so that the rows keep their room
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: math.max(box.maxHeight, floor) / 2),
                  child: SingleChildScrollView(
                    primary: false,
                    child: RecordsToolbar<T>(
                      controller: _c,
                      filter: (text: _filter, focus: _filterFocus),
                      columns: widget.columns,
                      onToggleColumn: _toggleColumn,
                      compact: room == WindowClass.compact,
                      counted: widget.counted,
                      fieldKey: widget.filterKey,
                      hint: widget.filterHint,
                    ),
                  ),
                ),
                if (selected.isNotEmpty && widget.bulkActions.isNotEmpty)
                  RecordsBulkBar(
                    count: selected.length,
                    actions: widget.bulkActions,
                    keys: selected,
                    onClear: _c.clear,
                  ),
                Expanded(
                  child: room == WindowClass.compact
                      ? _cards(shown)
                      : _table(context, shown, room, box.maxWidth),
                ),
                const Divider(height: 1),
                _footer(shown, room),
              ],
            );
            if (box.maxHeight >= floor) return column;
            return SingleChildScrollView(
              child: SizedBox(height: floor, child: column),
            );
          },
        ),
      ),
    );
  }

  Widget _table(
    BuildContext context,
    List<T> shown,
    WindowClass room,
    double width,
  ) {
    final rowHeight = _touch ? kMinInteractiveDimension : recordRowHeight;
    // #3860 — a record open beside the table: its staying columns; #3858 —
    // the columns the table has room for; #4035 — and whose words fit.
    final (:columns, :mins) = fitRecordColumns(
      context,
      columnsShown(
        widget.columns,
        _c.hidden,
        beside: ListDetailOpen.of(context),
        room: room,
      ),
      width -
          2 * AppSpacing.md -
          (_selectable ? rowHeight : 0) -
          recordActionsWidth(rowHeight),
    );
    final selected = _c.selected;
    final selectedShown = shown
        .where((r) => selected.contains(widget.keyOf(r)))
        .length;
    T? focusedRow() =>
        shown.isEmpty ? null : shown[_c.focused.clamp(0, shown.length - 1)];
    return Shortcuts(
      shortcuts: recordsShortcuts,
      child: Actions(
        actions: recordsActions(
          focusFilter: _filterFocus.requestFocus,
          move: (by) {
            _c.move(by);
            if (focusedRow() case final r?) {
              _rows.reveal(widget.keyOf(r), _c.focused, rowHeight, down: by > 0);
            }
          },
          rowMenu: () {
            if (focusedRow() case final r?) {
              unawaited(_menus[widget.keyOf(r)]?.currentState?.open());
            }
          },
          open: () {
            if (focusedRow() case final r?) widget.onOpen(r);
          },
          tick: () {
            if (!_selectable) return;
            if (focusedRow() case final r?) {
              final k = widget.keyOf(r);
              _c.tick(k, on: !selected.contains(k));
            }
          },
          selectShown: () {
            if (_selectable) _c.selectShown(on: true);
          },
        ),
        child: Focus(
          key: const ValueKey('records-rows'),
          focusNode: _rowsFocus,
          // #4689 -- a row stands focused only while the table holds the keys; coming back, the row is brought into view
          onFocusChange: (on) => setState(() {
            if (focusedRow() case final r? when on) _rows.bringIn(widget.keyOf(r));
          }),
          // #4795 -- squeezed below its header and a row, the table scrolls as a whole rather than overflow.
          child: atLeastHigh(
            kMinInteractiveDimension + 1 + rowHeight,
            Column(
            children: [
              // The header stays while the rows scroll under it.
              RecordsHeader<T>(
                columns: columns,
                query: _c.query,
                onSort: _c.sortBy,
                shown: shown.length,
                selectedShown: selectedShown,
                onSelectShown: (on) => _c.selectShown(on: on),
                selectable: _selectable,
                actionsWidth: recordActionsWidth(rowHeight),
                dense: !_touch,
                mins: mins,
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  controller: _scroll,
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final r = shown[i];
                    final key = widget.keyOf(r);
                    return KeyedSubtree(
                      key: _rows.keyOf(key),
                      child: RecordRow<T>(
                        key: ValueKey('records-row-$key'),
                        row: r,
                        name: widget.nameOf?.call(r),
                        columns: columns,
                        actions: widget.rowActions?.call(r) ?? const [],
                        onOpen: () {
                          // A clicked row brings the keyboard to the table.
                          _rowsFocus.requestFocus();
                          _c.focus(i);
                          widget.onOpen(r);
                        },
                        selected: selected.contains(key),
                        onTick: (on) => _c.tick(key, on: on),
                        focused: _rowsFocus.hasFocus && i == _c.focused,
                        minHeight: rowHeight,
                        selectable: _selectable,
                        menuKey: _menus.putIfAbsent(key, GlobalKey.new),
                        mins: mins,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _cards(List<T> shown) => ListView.separated(
    padding: const EdgeInsets.all(AppSpacing.md),
    itemCount: shown.length,
    separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
    itemBuilder: (context, i) {
      final r = shown[i];
      final key = widget.keyOf(r);
      final selected = _c.selected.contains(key);
      return RowAsCard(
        rowKey: key,
        words: widget.cardBuilder(context, r),
        act: widget.cardAction?.call(context, r),
        onOpen: () => widget.onOpen(r),
        selected: selected,
        onTick: _selectable ? (on) => _c.tick(key, on: on) : null,
      );
    },
  );

  Widget _footer(List<T> shown, WindowClass room) {
    final of = widget.columns
        .where((c) => c.id == widget.amountColumn)
        .firstOrNull;
    final totalHidden =
        of != null &&
        !columnsShown(
          widget.columns,
          _c.hidden,
          beside: ListDetailOpen.of(context),
          room: room,
        ).contains(of);
    final amountOf = totalHidden ? null : widget.amountOf;
    final selected = _c.selected;
    final selection = [
      for (final r in shown)
        if (selected.contains(widget.keyOf(r))) r,
    ];
    final scope = selection.isEmpty ? TotalScope.shown : TotalScope.selection;
    return RecordsFooter(
      shown: shown.length,
      loaded: widget.rows.length,
      complete: widget.complete,
      counted: widget.counted,
      // A filter that hides nothing leaves nothing to show again.
      filter: shown.length < widget.rows.length ? _c.filterWords : '',
      onShowAll: _clearFilter,
      totals: amountOf == null
          ? const {}
          : totalsByCurrency(
              scope == TotalScope.selection ? selection : shown,
              amountOf,
            ),
      scope: scope,
      totalOf: of?.label,
      format: widget.formatAmount ?? (c, m) => '$m $c',
      dropped: _c.dropped,
    );
  }
}
