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
// The rules (query, selection, totals) are records_table_model.dart; how
// wide a column is, measured from the rows loaded, is records_table_fit.dart;
// the rows at the desk and their one scroll are records_table_desk.dart; the
// drawn parts are records_table_parts.dart. New rows measure the columns
// again and touch nothing else: the selection, the sort, the row the arrows
// stand on and the place in the list stay, also where the rows become cards
// or cards rows (records_table_reveal.dart).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../navigation/page_left.dart';
import '../../storage/prefs_stores.dart';
import '../adaptive/window_class.dart';
import '../mouse_presence.dart';
import 'kit_metrics.dart';
import 'list_detail_open.dart';
import 'records_table_cards.dart';
import 'records_table_controller.dart';
import 'records_table_desk.dart';
import 'records_table_fit.dart';
import 'records_table_footer.dart';
import 'records_table_model.dart';
import 'records_table_parts.dart';
import 'records_table_reveal.dart';
import 'records_table_served.dart';
import 'records_table_toolbar.dart';

export 'records_table_controller.dart';
export 'records_table_fit.dart' show RecordWidth, columnsFitting, recordColumnWidths;
export 'records_table_model.dart';
export 'records_table_served.dart' show RecordsMore, RecordsServed;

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
    this.above,
    this.served,
    super.key,
  });

  /// The server that holds the records, of which [rows] are the first: it finds, sorts, counts and adds up, and the table asks
  /// it. Null: [rows] are the records, and the table does all that itself.
  final RecordsServed? served;

  /// What the page puts above its records (doors, a filter of its own): at the desk it scrolls away with the rows, so
  /// that the table has the height of the window; it stays while the records are read, failed or none.
  final Widget? above;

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
    served: widget.served != null,
  )..rowsChanged(widget.rows, chips: widget.chips, columns: widget.columns);
  // #3895 — a finger's sizes until a mouse is connected (or a mouse click
  // says so): the first tap of a tablet meets a 48 dp target.
  bool _touch = !MousePresence.connected;
  final _ruler = RecordRuler<T>();
  late final _place = RecordsPlace(() => mounted);

  /// What stands above the rows keeps its state (a typed text, an open menu) wherever the table draws it.
  final _aboveKey = GlobalKey();
  final _toolbarKey = GlobalKey();

  late final _filter = TextEditingController(text: widget.initialQuery.text); // #4876 opened on a search: shown
  final _filterFocus = FocusNode();

  /// What the person asks a server for.
  late final _asking = RecordsAsking(widget.initialQuery, (query) => widget.served?.onQuery(query));

  PrefsStringStore get _store =>
      widget.columnStore ??
      PrefsStringStore('records_columns_${widget.tableId}');

  bool get _selectable => widget.bulkActions.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _filter.addListener(() => widget.onFiltered?.call(_filter.text));
    if (widget.served != null) _c.addListener(() => _asking.changed(_c.query));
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
    _asking.dispose();
    _c.dispose();
    _place.dispose();
    _filter.dispose();
    _filterFocus.dispose();
    super.dispose();
  }

  void _toggleColumn(String id) {
    _c.toggleColumn(id);
    _store.write(_c.columnChoice).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final instead = switch (widget.state) {
      RecordsState.loading => const Center(child: CircularProgressIndicator()),
      RecordsState.failed => RecordsFailed(error: widget.error, onRetry: widget.onRetry),
      RecordsState.ready when widget.rows.isEmpty && !(widget.served?.narrowed ?? false) => widget.empty,
      RecordsState.ready => null,
    };
    if (instead == null) {
      return PageLeft(
        onLeft: () => _clearFilter(chip: widget.initialQuery.chip),
        child: _shownRows(context),
      );
    }
    final above = _keptAbove;
    if (above == null) return instead;
    return LayoutBuilder(
      builder: (context, box) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _atMost(box.maxHeight / 2, above),
          if (box.hasBoundedHeight) Expanded(child: instead) else instead,
        ],
      ),
    );
  }

  /// Takes the typed text away and sets the [chip], none for every row.
  void _clearFilter({String? chip}) {
    _filter.clear();
    _c.setQuery(_c.query.copyWith(text: '', chip: () => chip));
  }

  double get _rowHeight => _touch ? kMinInteractiveDimension : recordRowHeight;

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
        builder: (context, _) => LayoutBuilder(builder: _laidOut),
      ),
    );
  }

  /// The table in [box]: as high as it is given, or as its rows where the page around it scrolls.
  Widget _laidOut(BuildContext context, BoxConstraints box) {
    final shown = _c.shown;
    final keys = [for (final r in shown) widget.keyOf(r)];
    widget.onShown?.call(keys);
    // A phone, or a window in which even the last columns do not fit: cards.
    final fit = WindowClass.ofWidth(box.maxWidth) == WindowClass.compact ? null : _fit(context, box.maxWidth);
    final drawn = fit != null && fit.fits ? fit : null;
    final reveal = _place.drawn(cards: drawn == null, rowKeys: keys, focused: _c.focused);
    // #4795 -- too short for its filter, rows and footer (a phone with its keyboard up): one scroll.
    final floor = MediaQuery.textScalerOf(context).scale(KitMetrics.recordsFloor);
    final fills = box.hasBoundedHeight;
    // many chips take several lines: past half the height they scroll, so that the rows keep their room
    final half = fills ? math.max(box.maxHeight, floor) / 2 : double.infinity;
    final toolbar = KeyedSubtree(key: _toolbarKey, child: _atMost(half, _toolbar(compact: drawn == null)));
    final bar = _c.selected.isEmpty || widget.bulkActions.isEmpty
        ? null
        : RecordsBulkBar(
            count: _c.selected.length,
            actions: widget.bulkActions,
            keys: _c.selected,
            onClear: _c.clear,
          );
    final served = widget.served;
    final end = served == null ? null : RecordsEnd(served: served, none: shown.isEmpty);
    final rows = drawn == null
        ? RecordsCards<T>(
            controller: _c,
            place: _place,
            cards: reveal,
            above: _keptAbove,
            toolbar: toolbar,
            bar: bar,
            fills: fills,
            selectable: _selectable,
            cardOf: widget.cardBuilder,
            actOf: widget.cardAction,
            end: end,
            onOpen: widget.onOpen,
          )
        : RecordsDesk<T>(
            controller: _c,
            fit: drawn,
            place: _place,
            rows: reveal,
            above: _keptAbove,
            toolbar: toolbar,
            bar: bar,
            fills: fills,
            rowHeight: _rowHeight,
            selectable: _selectable,
            onFilter: _filterFocus.requestFocus,
            onOpen: widget.onOpen,
            nameOf: widget.nameOf,
            actionsOf: widget.rowActions,
            end: end,
          );
    final column = Column(
      mainAxisSize: fills ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (fills) Expanded(child: rows) else rows,
        if (served?.asking ?? false)
          const LinearProgressIndicator(key: ValueKey('records-asking'), minHeight: 1)
        else
          const Divider(height: 1),
        _footer(shown, drawn: drawn?.columns ?? _columnsOfCards(context)),
      ],
    );
    if (!fills || box.maxHeight >= floor) return column;
    return SingleChildScrollView(
      child: SizedBox(height: floor, child: column),
    );
  }

  /// The columns the table has the room for in [width], measured from the rows loaded: #3860 with a record open beside it
  /// those that stay, #3858 those its window is wide enough for.
  RecordFit<T> _fit(BuildContext context, double width) => _ruler.fit(
    context,
    columns: widget.columns,
    rows: widget.rows,
    width: width,
    taken: (_selectable ? _rowHeight : 0) + recordActionsWidth(_rowHeight, first: widget.rowActions != null),
    hidden: _c.hidden,
  );

  List<RecordColumn<T>> _columnsOfCards(BuildContext context) => columnsShown(
    widget.columns,
    _c.hidden,
    beside: ListDetailOpen.of(context),
    room: WindowClass.compact,
  );

  /// The page's own part above the records.
  Widget? get _keptAbove => widget.above == null ? null : KeyedSubtree(key: _aboveKey, child: widget.above!);

  /// [child] at most [most] high, past which it scrolls.
  static Widget _atMost(double most, Widget child) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: most),
    child: SingleChildScrollView(primary: false, child: child),
  );

  Widget _toolbar({required bool compact}) => RecordsToolbar<T>(
    controller: _c,
    filter: (text: _filter, focus: _filterFocus),
    columns: widget.columns,
    onToggleColumn: _toggleColumn,
    compact: compact,
    counted: widget.counted,
    complete: widget.complete,
    served: widget.served?.counts,
    fieldKey: widget.filterKey,
    hint: widget.filterHint,
  );

  Widget _footer(List<T> shown, {required List<RecordColumn<T>> drawn}) {
    final of = widget.columns
        .where((c) => c.id == widget.amountColumn)
        .firstOrNull;
    final totalHidden = of != null && !drawn.contains(of);
    final amountOf = totalHidden ? null : widget.amountOf;
    final selected = _c.selected;
    final selection = [
      for (final r in shown)
        if (selected.contains(widget.keyOf(r))) r,
    ];
    final scope = selection.isEmpty ? TotalScope.shown : TotalScope.selection;
    final added = selection.isEmpty ? shown : selection;
    final served = widget.served;
    return RecordsFooter(
      shown: shown.length,
      loaded: widget.rows.length,
      found: served?.matched,
      complete: served == null ? widget.complete : served.more == null,
      counted: widget.counted,
      // A filter that hides nothing leaves nothing to show again.
      filter: served != null || shown.length < widget.rows.length ? _c.filterWords : '',
      onShowAll: _clearFilter,
      totals: amountOf == null
          ? const {}
          // a selection is among the rows here, whoever holds the rest
          : served != null && selection.isEmpty
          ? served.totals
          : totalsByCurrency(added, amountOf),
      sums: [
        for (final c in widget.columns)
          for (final sum in c.sums) (id: sum.id, label: sum.label, totals: totalsByCurrency(added, sum.of)),
      ],
      scope: scope,
      totalOf: of?.label,
      format: widget.formatAmount ?? (c, m) => '$m $c',
      dropped: _c.dropped,
    );
  }
}
