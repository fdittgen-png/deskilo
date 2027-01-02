// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3606 (desk K1) — what a records table decides, apart from how it draws:
// the columns, the row actions, the query (text, chip, sort), the selection
// and the totals. Pure, so the rules are tested without a widget.
//
// Rows have stable keys (a page whose rows come from several sources or
// workspaces qualifies them); the selection is a set of those keys,
// reconciled when the rows or the query change, never row positions. A
// total carries its scope (what it adds up) and whether everything it could
// add is loaded; it is per currency and never one sum across currencies.
//
// A column says what its values are ([RecordColumnKind]) and how early it goes
// ([RecordColumn.rank]); how wide it is follows from the values loaded and is
// measured by records_table_fit.dart, never typed.
import 'package:flutter/widgets.dart';

import '../../text/collation.dart';
import '../adaptive/window_class.dart';

/// What the values of a column are. A number, a date, a document's number and a state are read whole: the column is as
/// wide as the longest value loaded, on one line, never broken and never cut. Words end in "…" where the room is short.
enum RecordColumnKind {
  /// Words (a name, a category, a second state such as "not paid"): one line, cut with "…" where they do not fit.
  text,

  /// An amount, a count, a rate: at the end of its column, in figures of one width. A text without a digit, where the
  /// number is missing, is words.
  number,

  /// A day, or a moment.
  date,

  /// The number a document, a tax registration or a booking is known by.
  documentNumber,

  /// Where a row stands, as ONE pill (a `StatusChip`) of one or two words. A second state is a [text] column of its own.
  state;

  /// Whether a value is read whole: the column leaves before it is broken or cut.
  bool get readWhole => this != text;
}

/// One column of a records table.
@immutable
class RecordColumn<T> {
  const RecordColumn({
    required this.id,
    required this.label,
    required this.cell,
    this.kind = RecordColumnKind.text,
    this.rank,
    this.flex = 1,
    this.sortKey,
    this.sortsAsWritten = false,
    this.sums = const [],
    this.hideable = true,
    this.shownAtFirst = true,
    this.staysBeside = true,
    this.shownFrom = WindowClass.compact,
  });

  /// Stable, for the column choice kept on the device.
  final String id;
  final String label;

  /// What a row says in this column. The table measures it where it is made of texts, pills and icons (a `Text`, a
  /// `StatusChip`, a row or a column of them); a cell of a [kind] that is read whole has to be.
  final Widget Function(BuildContext context, T row) cell;

  /// What the values are, which says how much room they need.
  final RecordColumnKind kind;

  /// How early the column goes where the room is short: the highest goes first; 0 never goes, and where the columns that
  /// never go do not fit, the rows are cards. A list gives it to each of its columns that may go; what names the row, its
  /// total and its state have the lowest. Null: words and dates before figures and states, the right-most first; but one
  /// whose cells draw themselves (a button, a widget of the list's own) stays, as the table cannot tell what it holds.
  final int? rank;
  final int flex;

  /// Whether head and values stand at the end of the column.
  bool get atEnd => kind == RecordColumnKind.number;

  /// Sortable when given: the value the column sorts by. A text is handed in as it is shown: the table compares names, so
  /// `Élodie` stands under E whichever way it is written.
  final Comparable<Object?> Function(T row)? sortKey;

  /// Whether the texts of [sortKey] are codes, numbers or addresses of places, which are compared character by character:
  /// `A_1` and `a1` stay apart from `AB1` as they always did.
  final bool sortsAsWritten;

  /// The sums of this column in the footer, each under its own name, beside the total of the table and per currency like
  /// it; empty: the column is not summed. A column whose amounts go both ways has one for each.
  final List<RecordColumnSum<T>> sums;

  /// Whether the person may hide it (the first column may not).
  final bool hideable;

  /// Whether it is drawn before the person chose their columns. One that is
  /// off at first (a private address) stands in the column choice, and each
  /// person switches it on for themselves.
  final bool shownAtFirst;

  /// #3860 — whether it stays while a record is open beside the table (the
  /// table is then narrow). A page declares it for each of its columns: the
  /// one that names the row and the one a person scans for stay; the rest
  /// come back when the pane closes. A column that may not be hidden stays.
  final bool staysBeside;

  /// #3858 — the narrowest table it is drawn in, by the table's own width:
  /// a column of the lowest priority gives way first, and never squeezes
  /// the others (an amount is never cut). A column that may not be hidden
  /// is always drawn.
  final WindowClass shownFrom;
}

/// The columns drawn: those the person has not hidden and the table has
/// [room] for, and while a record is open [beside] the table only those
/// that stay. A table where none would stay keeps all of what the person
/// left, never an empty table.
List<RecordColumn<T>> columnsShown<T>(
  List<RecordColumn<T>> columns,
  Set<String> hidden, {
  required bool beside,
  WindowClass room = WindowClass.extraLarge,
}) {
  final chosen = [
    for (final c in columns)
      if (!c.hideable ||
          (!hidden.contains(c.id) && room.index >= c.shownFrom.index))
        c,
  ];
  if (!beside) return chosen;
  final staying = [
    for (final c in chosen)
      if (c.staysBeside || !c.hideable) c,
  ];
  return staying.isEmpty ? chosen : staying;
}

/// One action on a row, declared once: the ⋯ button, the secondary click
/// and the long press all offer it (the shape the row menu takes, #3611).
@immutable
class RecordAction<T> {
  const RecordAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onRun,
    this.destructive = false,
    this.inRow = true,
    this.unavailable,
  });

  final String id;
  final String label;
  final IconData icon;
  final void Function(T row) onRun;
  final bool destructive;

  /// Whether the row itself may offer it, beside its menu; false where a cell
  /// already holds the same control (a switch).
  final bool inRow;

  /// Why it cannot run now; null when it can.
  final String? unavailable;
}

/// An action on the selected rows: it receives exactly their keys.
@immutable
class RecordBulkAction {
  const RecordBulkAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onRun,
    this.takes,
  });

  final String id;

  /// The action's words for [count] rows ("Export 3 invoices").
  final String Function(int count) label;
  final IconData icon;
  final void Function(Set<String> keys) onRun;

  /// Whether the action is for the row of a key; null: for every row. The others are left out, and an action that is for
  /// none of the selected rows is not offered.
  final bool Function(String key)? takes;

  /// Those of the [selected] rows the action is for.
  Set<String> taken(Set<String> selected) => {
    for (final key in selected)
      if (takes?.call(key) ?? true) key,
  };
}

/// A filter chip: its words and which rows it keeps.
@immutable
class RecordChip<T> {
  const RecordChip({
    required this.id,
    required this.label,
    required this.keeps,
    this.total,
  });

  final String id;
  final String label;
  final bool Function(T row) keeps;

  /// How many records the chip holds as their source counted them (a server
  /// that answers its counts with its rows); shown while nothing is typed. Null:
  /// the table counts the rows it holds.
  final int? total;
}

/// The sort key of a column whose rows a server sorts: it says that the column sorts, and is asked for no value.
Comparable<Object?> sortedByServer(Object? row) => 0;

/// An amount a row adds to the totals.
typedef RecordAmount = ({String currency, int minor});

/// #4840 -- the address parameter naming the chip a list opens with
/// (`/members?chip=pending`).
const recordsChipParameter = 'chip';

/// What the table shows: the typed text, the chip, the sort.
@immutable
class RecordsQuery {
  const RecordsQuery({
    this.text = '',
    this.chip,
    this.sortColumn,
    this.ascending = true,
  });

  final String text;
  final String? chip;
  final String? sortColumn;
  final bool ascending;

  RecordsQuery copyWith({
    String? text,
    String? Function()? chip,
    String? Function()? sortColumn,
    bool? ascending,
  }) => RecordsQuery(
    text: text ?? this.text,
    chip: chip == null ? this.chip : chip(),
    sortColumn: sortColumn == null ? this.sortColumn : sortColumn(),
    ascending: ascending ?? this.ascending,
  );
}

/// How well a row answers what is typed, where a list says so itself: the lowest first, null for a row that is not found.
typedef RecordRank<T> = int? Function(T row, String typed);

/// The place of [row] among the rows [typed] finds: what [rankOf] says, else 0 where [searchText] holds the typed text;
/// null when it is not found.
int? _rankOf<T>(T row, String typed, {required String Function(T row) searchText, RecordRank<T>? rankOf}) {
  final text = typed.trim();
  if (text.isEmpty) return 0;
  if (rankOf != null) return rankOf(row, text);
  return foldForSearch(searchText(row)).contains(foldForSearch(text)) ? 0 : null;
}

/// What each of [rows] is sorted by in [column], in the order of [rows]: a text as a name, prepared once so that a long list
/// does not fold it for every comparison; a code, a number and a date as the column hands them in.
List<Comparable<Object?>> sortKeysOf<T>(RecordColumn<T> column, List<T> rows) => [
  for (final r in rows)
    switch (column.sortKey!(r)) {
      final String text when !column.sortsAsWritten => FoldedName(text),
      final key => key,
    },
];

/// The rows [query] keeps of [rows], in its order. [searchText] is what a
/// typed text is looked for in; [rankOf], where a list gives it, decides
/// instead which rows are found and which of them come first.
List<T> queryRows<T>(
  List<T> rows,
  RecordsQuery query, {
  required String Function(T row) searchText,
  RecordRank<T>? rankOf,
  required List<RecordChip<T>> chips,
  required List<RecordColumn<T>> columns,
}) {
  final chip = chips.where((c) => c.id == query.chip).firstOrNull;
  final kept = <T>[];
  final ranks = <int>[];
  for (final r in rows) {
    if (chip != null && !chip.keeps(r)) continue;
    final rank = _rankOf(r, query.text, searchText: searchText, rankOf: rankOf);
    if (rank == null) continue;
    kept.add(r);
    ranks.add(rank);
  }
  final sortBy = columns
      .where((c) => c.id == query.sortColumn && c.sortKey != null)
      .firstOrNull;
  if (sortBy != null || ranks.any((rank) => rank != 0)) {
    // Stable: equal keys keep the order the rows came in. The rank goes before the column, whichever way that is sorted.
    final keys = sortBy == null ? null : sortKeysOf(sortBy, kept);
    final order = [for (var i = 0; i < kept.length; i++) i]
      ..sort((a, b) {
        final rank = ranks[a].compareTo(ranks[b]);
        if (rank != 0) return rank;
        final c = keys == null ? 0 : keys[a].compareTo(keys[b]);
        final way = query.ascending ? c : -c;
        return way != 0 ? way : a.compareTo(b);
      });
    return [for (final i in order) kept[i]];
  }
  return kept;
}

/// How many of [rows] each chip keeps (with the typed text applied).
Map<String, int> chipCounts<T>(
  List<T> rows,
  String text, {
  required String Function(T row) searchText,
  RecordRank<T>? rankOf,
  required List<RecordChip<T>> chips,
}) {
  final matching = [
    for (final r in rows)
      if (_rankOf(r, text, searchText: searchText, rankOf: rankOf) != null) r,
  ];
  // a source's own count holds for the whole list; typed text narrows the rows, which are counted then
  return {for (final c in chips) c.id: (text.trim().isEmpty ? c.total : null) ?? matching.where(c.keeps).length};
}

/// What a total adds up: the rows shown, or the selection.
enum TotalScope { shown, selection }

/// One sum of a column: its name in the footer, and what a row adds to it (null: nothing).
typedef RecordColumnSum<T> = ({String id, String label, RecordAmount? Function(T row) of});

/// The sum of one column over the rows a total adds up, per currency, under the name of the column.
typedef RecordSum = ({String id, String label, Map<String, int> totals});

/// The totals of [rows], one per currency, never one across them.
Map<String, int> totalsByCurrency<T>(
  Iterable<T> rows,
  RecordAmount? Function(T row) amountOf,
) {
  final out = <String, int>{};
  for (final r in rows) {
    final a = amountOf(r);
    if (a == null) continue;
    out[a.currency] = (out[a.currency] ?? 0) + a.minor;
  }
  return out;
}
