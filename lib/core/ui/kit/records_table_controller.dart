// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The state of a records table (the query, the selection, the focused row and
// the column choice) apart from the rules it applies, which are
// records_table_model.dart's.
import 'package:flutter/foundation.dart';

import 'records_table_model.dart';

/// [selected] kept to the keys still among [present]: a row that left the
/// data (or the workspace) leaves the selection. [dropped] counts those.
({Set<String> kept, int dropped}) _reconcileSelection(
  Set<String> selected,
  Iterable<String> present,
) {
  final here = present.toSet();
  final kept = selected.intersection(here);
  return (kept: kept, dropped: selected.length - kept.length);
}

/// #3606 — a records table's state: the query, the selection (and how many
/// selected rows a reload dropped), the focused row and the hidden columns.
/// Every change reconciles the selection with what is SHOWN in one place,
/// so an action never reaches a row the table does not show.
class RecordsController<T> extends ChangeNotifier {
  RecordsController({
    required this._query,
    required this.keyOf,
    required this._searchText,
    this._rankOf,
    required this._chips,
    required this._columns,
    this.served = false,
  });

  /// Whether a server finds and sorts the rows: they are then shown as they came.
  final bool served;

  final String Function(T row) keyOf;
  String Function(T row) _searchText;
  RecordRank<T>? _rankOf;
  List<RecordChip<T>> _chips;
  List<RecordColumn<T>> _columns;
  List<T> _rows = const [];
  RecordsQuery _query;
  Set<String> _selected = {};
  int _dropped = 0;
  int _focused = 0;
  Set<String> _hidden = {};
  Set<String> _switchedOn = {};
  List<T>? _shown;

  RecordsQuery get query => _query;
  Set<String> get selected => Set.unmodifiable(_selected);
  int get dropped => _dropped;
  int get focused => _focused;

  /// The columns not drawn: those the person hid, and those off at first
  /// that they did not switch on.
  Set<String> get hidden => {
    ..._hidden,
    for (final c in _columns)
      if (!c.shownAtFirst && !_switchedOn.contains(c.id)) c.id,
  };

  /// The column choice as it is kept on the device, null while it is the
  /// table's own: the hidden ids, and with a plus the ones switched on.
  // The plus keeps apart a choice stored while such a column was still on at
  // first: hidden then stays hidden now.
  String? get columnChoice {
    final kept = [..._hidden, for (final id in _switchedOn) '+$id'];
    return kept.isEmpty ? null : kept.join(',');
  }

  /// What a typed text is looked for in: the page's newest, as what it reads
  /// (names, addresses) can arrive after the rows.
  String Function(T row) get searchText => _searchText;

  /// How well a row answers what is typed, where the page says so itself.
  RecordRank<T>? get rankOf => _rankOf;

  /// Every row the table holds, and its chips (#4858: the toolbar counts).
  List<T> get rows => _rows;
  List<RecordChip<T>> get chips => _chips;

  /// The rows the query keeps, in its order.
  List<T> get shown => _shown ??= served ? _rows : queryRows(
    _rows,
    _query,
    searchText: _searchText,
    rankOf: _rankOf,
    chips: _chips,
    columns: _columns,
  );

  /// The selection kept to what is shown. [said]: a row that left was
  /// taken away (a reload), not filtered out by the person.
  void _reconcile({required bool said}) {
    _shown = null;
    final r = _reconcileSelection(_selected, shown.map(keyOf));
    _selected = r.kept;
    if (said && r.dropped > 0) _dropped = r.dropped;
    _focused = shown.isEmpty ? 0 : _focused.clamp(0, shown.length - 1);
  }

  /// New rows, or new chips or columns: the selection follows what is shown.
  void rowsChanged(
    List<T> rows, {
    String Function(T row)? searchText,
    RecordRank<T>? rankOf,
    required List<RecordChip<T>> chips,
    required List<RecordColumn<T>> columns,
  }) {
    _rows = rows;
    _searchText = searchText ?? _searchText;
    _rankOf = rankOf ?? _rankOf;
    _chips = chips;
    _columns = columns;
    _reconcile(said: true);
    notifyListeners();
  }

  void setQuery(RecordsQuery query) {
    _query = query;
    _focused = 0;
    _reconcile(said: false);
    notifyListeners();
  }

  /// What hides rows, in the person's words: the chip and the typed text;
  /// empty when nothing does.
  String get filterWords => [
    for (final c in _chips) if (c.id == _query.chip) c.label,
    if (_query.text.trim() case final typed when typed.isNotEmpty) typed,
  ].join(', ');

  /// A click on column [id]: sorts by it, a second reverses.
  void sortBy(String id) => setQuery(
    _query.sortColumn == id
        ? _query.copyWith(ascending: !_query.ascending)
        : _query.copyWith(sortColumn: () => id, ascending: true),
  );

  void tick(String key, {required bool on}) {
    if (on && !shown.map(keyOf).contains(key)) return;
    _selected = on ? {..._selected, key} : ({..._selected}..remove(key));
    _dropped = 0;
    notifyListeners();
  }

  /// Every shown row, or none of them.
  void selectShown({required bool on}) {
    final keys = shown.map(keyOf).toSet();
    _selected = on ? {..._selected, ...keys} : _selected.difference(keys);
    _dropped = 0;
    notifyListeners();
  }

  void clear() {
    _selected = {};
    _dropped = 0;
    notifyListeners();
  }

  void move(int by) {
    if (shown.isEmpty) return;
    _focused = (_focused + by).clamp(0, shown.length - 1);
    notifyListeners();
  }

  void focus(int index) {
    _focused = index;
    notifyListeners();
  }

  /// Draws the column [id] when it is hidden, hides it when it is drawn.
  void toggleColumn(String id) {
    final show = hidden.contains(id);
    final offAtFirst = _columns.any((c) => c.id == id && !c.shownAtFirst);
    _hidden = {..._hidden}..remove(id);
    _switchedOn = {..._switchedOn}..remove(id);
    if (show && offAtFirst) _switchedOn.add(id);
    if (!show && !offAtFirst) _hidden.add(id);
    notifyListeners();
  }

  /// The [columnChoice] read back from the device.
  void restoreColumns(String choice) {
    final ids = choice.split(',');
    _hidden = {for (final id in ids) if (!id.startsWith('+')) id};
    _switchedOn = {
      for (final id in ids) if (id.startsWith('+')) id.substring(1),
    };
    notifyListeners();
  }
}
