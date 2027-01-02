// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A records table drawn at the desk: the header, the rows under it and the
// keys that walk them. There is ONE scroll. Where the table fills its page it
// takes the height of the window: what stands above the rows scrolls away
// with them and the header stays on top. Where it is a part of a page that
// scrolls itself, it is as high as its rows and the page scrolls: a table is
// never a small box with a scroll of its own.
import 'dart:async';

import 'package:flutter/material.dart';

import 'records_table_controller.dart';
import 'records_table_fit.dart';
import 'records_table_model.dart';
import 'records_table_parts.dart';
import 'records_table_reveal.dart';
import 'records_table_served.dart';
import 'row_menu.dart';

/// The header and the rows of [controller], in the columns of [fit].
class RecordsDesk<T> extends StatefulWidget {
  const RecordsDesk({
    required this.controller,
    required this.fit,
    required this.place,
    required this.rows,
    required this.above,
    required this.toolbar,
    required this.bar,
    required this.fills,
    required this.rowHeight,
    required this.selectable,
    required this.onFilter,
    this.end,
    required this.onOpen,
    required this.nameOf,
    required this.actionsOf,
    super.key,
  });

  final RecordsController<T> controller;
  final RecordFit<T> fit;

  /// The keyboard and the scroll of the table, and what brings one of its rows into view (#3619): they outlive the rows,
  /// which become cards where there is no room for them.
  final RecordsPlace place;
  final RowReveal rows;

  /// What stands above the rows and scrolls away with them: the page's own part, if it has one, and the filters.
  final Widget? above;
  final Widget toolbar;

  /// What stays with the header: the actions on the selection. Null while nothing is selected.
  final Widget? bar;

  /// Whether the table fills a height it is given, and scrolls; otherwise it is as high as its rows.
  final bool fills;

  final double rowHeight;
  final bool selectable;

  /// Brings the keyboard to the filter.
  final VoidCallback onFilter;

  /// What stands under the last row of a table a server holds the rows of.
  final RecordsEnd? end;
  final void Function(T row) onOpen;
  final String Function(T row)? nameOf;
  final List<RecordAction<T>> Function(T row)? actionsOf;

  @override
  State<RecordsDesk<T>> createState() => _RecordsDeskState<T>();
}

class _RecordsDeskState<T> extends State<RecordsDesk<T>> {
  final _menus = <String, GlobalKey<RowMenuState>>{};

  RecordsController<T> get _c => widget.controller;
  RowReveal get _rows => widget.rows;
  FocusNode get _focus => widget.place.focus;

  /// The row the arrows stand on; null in a table without rows.
  T? get _row {
    final shown = _c.shown;
    return shown.isEmpty ? null : shown[_c.focused.clamp(0, shown.length - 1)];
  }

  Map<Type, Action<Intent>> get _keys => recordsActions(
    focusFilter: widget.onFilter,
    move: (by) {
      _c.move(by);
      if (_row case final r?) _rows.reveal(_c.keyOf(r), _c.focused, widget.rowHeight, down: by > 0);
    },
    rowMenu: () {
      if (_row case final r?) unawaited(_menus[_c.keyOf(r)]?.currentState?.open());
    },
    open: () {
      if (_row case final r?) widget.onOpen(r);
    },
    tick: () {
      if (!widget.selectable) return;
      if (_row case final r?) {
        final key = _c.keyOf(r);
        _c.tick(key, on: !_c.selected.contains(key));
      }
    },
    selectShown: () {
      if (widget.selectable) _c.selectShown(on: true);
    },
  );

  /// [header] with the keys of the table. It is the one Tab stop of the rows: always in view, where a stop as high as the
  /// rows would scroll to their end when the keyboard comes to it. The rows take no focus of their own.
  Widget _keyed(Widget header) => Shortcuts(
    shortcuts: recordsShortcuts,
    child: Actions(
      actions: _keys,
      child: Focus(
        key: const ValueKey('records-keys'),
        focusNode: _focus,
        // #4689 -- a row stands focused only while the table holds the keys; coming back, the row is brought into view
        onFocusChange: (on) => setState(() {
          if (_row case final r? when on) _rows.bringIn(_c.keyOf(r));
        }),
        child: header,
      ),
    ),
  );

  double get _actionsWidth => recordActionsWidth(widget.rowHeight, first: widget.actionsOf != null);

  Widget _header(List<T> shown) => RecordsHeader<T>(
    fit: widget.fit,
    query: _c.query,
    onSort: _c.sortBy,
    shown: shown.length,
    selectedShown: _c.selected.length,
    onSelectShown: (on) => _c.selectShown(on: on),
    selectable: widget.selectable,
    actionsWidth: _actionsWidth,
    dense: widget.rowHeight < kMinInteractiveDimension,
  );

  Widget _built(List<T> shown, int i) {
    final r = shown[i];
    final key = _c.keyOf(r);
    return KeyedSubtree(
      key: _rows.keyOf(key),
      child: RecordRow<T>(
        key: ValueKey('records-row-$key'),
        row: r,
        name: widget.nameOf?.call(r),
        fit: widget.fit,
        actions: widget.actionsOf?.call(r) ?? const [],
        onOpen: () {
          // A clicked row brings the keyboard to the table.
          _focus.requestFocus();
          _c.focus(i);
          widget.onOpen(r);
        },
        selected: _c.selected.contains(key),
        onTick: (on) => _c.tick(key, on: on),
        focused: _focus.hasFocus && i == _c.focused,
        minHeight: widget.rowHeight,
        actionsWidth: _actionsWidth,
        selectable: widget.selectable,
        menuKey: _menus.putIfAbsent(key, GlobalKey.new),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _c.shown;
    final head = Column(
      mainAxisSize: MainAxisSize.min,
      children: [?widget.bar, _keyed(_header(shown)), const Divider(height: 1)],
    );
    if (!widget.fills) {
      return Column(
        key: const ValueKey('records-rows'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?widget.above,
          widget.toolbar,
          head,
          for (var i = 0; i < shown.length; i++) ...[if (i > 0) const Divider(height: 1), _built(shown, i)],
          ?widget.end,
        ],
      );
    }
    final rows = CustomScrollView(
      key: const ValueKey('records-rows'),
      controller: widget.place.scroll,
      slivers: [
        if (widget.above case final above?) SliverToBoxAdapter(child: above),
        SliverToBoxAdapter(child: widget.toolbar),
        // The rows pass under the header, which is as opaque as what the table lies on.
        PinnedHeaderSliver(
          child: ColoredBox(color: recordsGround(context), child: head),
        ),
        SliverList.separated(
          itemCount: shown.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) => _built(shown, i),
        ),
        if (widget.end case final end?) SliverToBoxAdapter(child: end),
      ],
    );
    return widget.end?.watching(rows) ?? rows;
  }
}
